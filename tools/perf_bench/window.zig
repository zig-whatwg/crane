//! `perf_bench window`: a lane's cost window, run the way docs/performance.md
//! ("A lane's cost pair") says, in one committed tool (lane tool1,
//! 2026-11-24). It replaces the per-lane costwin.sh copies (vm1 -> edit4 ->
//! tpc -> mem1 -> hard1 -> cs1), whose faults it exists to refuse:
//!
//! - an OUT an earlier run left (hard1, 2026-11-24: a window re-queued under
//!   the same name after a cancel printed a verdict over the cancelled run's
//!   52 records) is refused, or moved aside with a stamp;
//! - each pass's records are counted against runs x workloads x consoles,
//!   one per (engine, workload, run), before any verdict is printed;
//! - a pass that perf_bench run ended early - a STOP file (exit 3) or its
//!   guard, N launches of one engine in a row timed out or crashed (exit 4;
//!   2026-11-23: a broken console timed out every workload for 7 h) - ends
//!   the window with no verdict;
//! - each console is checked against its SHA256SUMS, its modes and its CPU
//!   target, and `perf_bench check` launches one page in each before the
//!   window starts;
//! - a mirror whose tree.head is not the measured tip is refused unless the
//!   window is told the exact reason;
//! - every line a person reads has its time from the clock, 12-hour US
//!   Eastern (AGENTS.md, "Times are US Eastern").
//!
//!   perf_bench window --tip=<console dir> --tip-commit=<sha> [--tip-args=<flags>]
//!       [--base=<console dir> --base-commit=<sha> | --alone]
//!       --out=<dir> [--out-exists=refuse|move-aside]
//!       [--tree-head=<file> [--tree-differs=<reason>]]
//!       [--steps=D,M,C | ...,P,...] [--runs=7] [--memory-runs=9] [--round=10]
//!       [--suite=tests/perf/suite.json] [--root=tests/perf] [--only=<text>]
//!       [--stop-file=<f> ...] [--load-max=3] [--quiet-wait-s=3600]
//!       [--max-timeouts=3] [--check-timeout-s=60] [--any-host] [--same-commit]
//!       [--dry-run]
//!
//! `--tip-args=<flags>` runs the tip's console with more flags (its pin's
//! `args`, engines.Pin): another CONFIGURATION of the tip - a cost window's
//! Profile row runs the tip with `--renderer-process-limit=2`, which gives
//! its Browser a Profile (lane conc1 B6a-1, [ruling conc1-49]). Its rows
//! measure that configuration against the base, not a change of the tip:
//! the window says so on every line about it, and in its WINDOW
//! (`tip_args=`). In a shared window it joins beside the tip run plainly
//! from a byte copy of the tip's console dir: a record names its pin by its
//! binary's path (runner.pinOf), so one console dir is one tip.
//!
//! `--same-commit` makes the pair base-vs-base: the tip and the base are one
//! commit (one console dir twice, or two builds of it), so the pair measures
//! its own noise; without it a pair of one commit or one binary is refused.
//!
//! A console dir is a frozen release build of Crane: the crane binary and
//! crane.modes (GitHub #549: the binary that ships is the one timed; a dir
//! frozen before holds the retired console, repl and repl.modes, and is read
//! and launched as it was timed - `retired_console_files`, engines.zig
//! `craneBinaryOf`) - and gc_bench, perf_bench, and the snapshot file a
//! console from before GitHub #211 read beside itself (a later one carries its
//! snapshot inside) - SHA256SUMS over them, and BUILD_INFO naming the commit
//! it was built from and `v8=<version>`. That each build started from its
//! snapshot is `perf_bench check`'s to say, from the build's own output. A
//! pair is two builds of one program: the retired console against the crane
//! is refused, but at one commit (`--same-commit`), where it is the change of
//! instrument's own window ([ruling norepl1-1] Q8: `pairProblem`).
//! Steps: D the default pass (time, CPU, instructions), M the memory pass
//! (MallocLargeCache=0 MallocMaxMagazines=1, --collected), C the verdict
//! (`perf_bench cost`). P, the pressure pass ([ruling mempress1-3]: the
//! memory pass's settings with --pressure - Crane in its remote-debugging
//! mode, the critical memory-pressure notice after each collection - whose
//! collected figure alone rule (b) reads), runs ON DEMAND before C: for just
//! the pages whose memory figures are over the bar and not cleared by rule
//! (a) (`onDemandPressure`), when there are any; `--steps` naming P runs a
//! full one where it stands instead. `--steps=M,C` gives the memory verdict
//! alone, time and instructions not judged. Exit: 0 within the bar; 1 the cost verdict is over
//! the bar; 2 an input check failed; 3 a STOP file; 4 a pass is incomplete
//! (no verdict); 5 the host never went quiet.

const std = @import("std");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const journal = @import("journal.zig");
const suite_mod = @import("suite.zig");
const engines = @import("engines.zig");
const runner = @import("runner.zig");
const cost = @import("cost.zig");
const common = @import("window_common");
const easternTime = common.easternTime;
const utcStamp = common.utcStamp;
const sameCommit = common.sameCommit;
const mentionsCommit = common.mentionsCommit;
const parseSums = common.parseSums;
const SumLine = common.SumLine;

pub const Exit = enum(u8) {
    within = 0,
    over = 1,
    input = 2,
    stopped = 3,
    incomplete = 4,
    not_quiet = 5,
};

/// What a pass is ([ruling mempress1-3]: the pressure pass is a pass of its own).
pub const PassKind = enum { default, memory, pressure };

/// A pass's records, or how the window ends.
const PassOutcome = union(enum) { ok: []const journal.Record, end: Exit };

pub const Step = enum {
    /// The default pass.
    D,
    /// The memory pass.
    M,
    /// The pressure pass, every page ([ruling mempress1-3]).
    P,
    /// The verdict.
    C,
};

pub const Options = struct {
    tip: []const u8,
    tip_commit: []const u8,
    /// `--tip-args`: the tip console's flags beyond the suite's (its pin's
    /// `args`); null: none.
    tip_args: ?[]const u8 = null,
    base: ?[]const u8 = null,
    base_commit: ?[]const u8 = null,
    out: []const u8,
    move_aside: bool = false,
    tree_head: ?[]const u8 = null,
    tree_differs: ?[]const u8 = null,
    steps: []const Step = &.{ .D, .M, .C },
    runs: u32 = 7,
    memory_runs: u32 = 9,
    round: u32 = 10,
    suite_path: []const u8 = "tests/perf/suite.json",
    root: []const u8 = "tests/perf",
    only: ?[]const u8 = null,
    stop_files: []const []const u8 = &.{},
    load_max: f64 = 3,
    quiet_wait_s: u32 = 3600,
    max_timeouts: u32 = 3,
    check_timeout_s: u32 = 60,
    any_host: bool = false,
    /// `--same-commit`: a base-vs-base pair, the base console against itself
    /// or another build of its commit (`pairProblem`).
    same_commit: bool = false,
    /// `--same-console` (lane build435, [ruling build435-7]): a two-commit
    /// pair whose console bytes are one - the change touches no console byte,
    /// only the harness - so the pair measures the harness (`pairCheck`).
    same_console: bool = false,
    dry_run: bool = false,
    /// Adaptive launches (lane costfast1, [ruling costfast1-1]): every page
    /// starts at cost.start_launches a side and only a page whose verdict is
    /// not clear goes on to `runs` / `memory_runs` (`--launches=full`: every
    /// page to the full count, as before).
    adaptive: bool = true,
    /// The hosts a cost pair is timed on (`timing_hosts`).
    timing_hosts: []const []const u8 = &timing_hosts,
    /// What the verdict reads (`--verdict=instructions`: a Linux job).
    verdict: Verdict = .full,
};

/// What a window's verdict reads (lane linperf1; the user's approval of
/// 2026-12-10 8:26 PM ET of lane icount1's proposal, docs/performance.md
/// "A Linux instruction verdict").
pub const Verdict = enum {
    /// Time, instructions and memory, on a Mac timing host (`timing_hosts`),
    /// each pass after a quiet-host gate.
    full,
    /// Instructions alone, on a Linux server (`linux_instruction_hosts`), as
    /// a job beside the builds: no quiet gate - instruction counts carry
    /// under load where time does not - and time reported, never judged;
    /// the default pass only (memory stays on the Macs until the Linux
    /// memory pass is calibrated); both consoles built on one of the servers
    /// and copied byte for byte (SHA256SUMS hold on the timing host).
    instructions,
};

/// The hosts an instruction verdict is timed on: the two Linux servers, as
/// `hostname -s` names them (`canonicalHost`: server1 and server2 before
/// the 2026-12-15 rename). Each joins with an A/A of its own, run as a job
/// under real load (docs/performance.md).
pub const linux_instruction_hosts = [_][]const u8{ "linux-1", "linux-2" };

/// The pool's host rename (the user, 2026-12-15): an old name is its
/// machine's (tools/window_common.zig, shared with wpt_ab's base store).
pub const canonicalHost = common.canonicalHost;
pub const sameHost = common.sameHost;

/// Why `host_name` (on `os`) may not time a window of `verdict`, or null.
pub fn hostProblem(arena: Allocator, verdict: Verdict, hosts: []const []const u8, host_name: []const u8, os: TimingOs) Allocator.Error!?[]const u8 {
    switch (verdict) {
        .full => {
            if (isTimingHost(hosts, host_name)) return null;
            return try std.fmt.allocPrint(arena, "a cost pair is timed on {s} only; this is {s} (--any-host: a mechanism run, never a published figure)", .{ try timingHostsText(arena, hosts), host_name });
        },
        .instructions => {
            if (os == .linux and isTimingHost(&linux_instruction_hosts, host_name)) return null;
            return try std.fmt.allocPrint(arena, "an instruction verdict is timed on linux-1 or linux-2 only, as a job; this is {s} ({t})", .{ host_name, os });
        },
    }
}

/// `consoleHostProblem` for a window of `verdict`: an instruction verdict
/// takes a console built on either Linux server - a byte-identical copy of
/// one build, its SHA256SUMS checked on the timing host - since a count, not
/// a layout's time, is judged.
pub fn consoleHostProblemFor(arena: Allocator, c: Console, host: []const u8, verdict: Verdict) Allocator.Error!?[]const u8 {
    switch (verdict) {
        .full => return consoleHostProblem(arena, c, host),
        .instructions => {
            const built = hostOf(c.build_info) orelse return try std.fmt.allocPrint(arena, "{s}/BUILD_INFO names no host=<name>: an instruction verdict's console is built on linux-1 or linux-2 and says which", .{c.dir});
            if (!isTimingHost(&linux_instruction_hosts, built)) return try std.fmt.allocPrint(arena, "{s} was built on {s}: an instruction verdict's console is built on linux-1 or linux-2 (a byte copy of that build may be timed on the other)", .{ c.dir, built });
            return null;
        },
    }
}

/// Why `steps` do not fit `verdict`, or null: an instruction verdict has no
/// memory or pressure pass.
pub fn stepsProblem(verdict: Verdict, steps: []const Step) ?[]const u8 {
    if (verdict == .full) return null;
    for (steps) |st| switch (st) {
        .M, .P => return "an instruction verdict runs the default pass and the verdict (--steps=D,C): the memory pass stays on the Macs until the Linux memory pass is calibrated",
        .D, .C => {},
    };
    return null;
}

/// Whether a window of `verdict` waits for a quiet host before each pass.
pub fn quietGateFor(verdict: Verdict) bool {
    return verdict == .full;
}

/// "D,M,C" (or "D M C"): the steps, in order.
pub fn parseSteps(arena: Allocator, text: []const u8) error{ OutOfMemory, UnknownStep, NoSteps }![]const Step {
    var out: std.ArrayList(Step) = .empty;
    var it = std.mem.tokenizeAny(u8, text, ", ");
    while (it.next()) |name| try out.append(arena, std.meta.stringToEnum(Step, name) orelse return error.UnknownStep);
    if (out.items.len == 0) return error.NoSteps;
    return out.items;
}

// ---------------------------------------------------------------------------
// Commits, consoles and the record count: what the window checks.

/// BUILD_INFO's `v8=<version>`.
pub fn v8Of(build_info: []const u8) ?[]const u8 {
    var it = std.mem.tokenizeAny(u8, build_info, " \t\r\n,;");
    while (it.next()) |tok| if (std.mem.startsWith(u8, tok, "v8=") and tok.len > 3) return tok[3..];
    return null;
}

/// BUILD_INFO's `host=<name>`: the host that built the console (every freeze
/// recipe writes `host=$(scutil --get LocalHostName)`).
pub fn hostOf(build_info: []const u8) ?[]const u8 {
    var it = std.mem.tokenizeAny(u8, build_info, " \t\r\n,;");
    while (it.next()) |tok| if (std.mem.startsWith(u8, tok, "host=") and tok.len > 5) return tok[5..];
    return null;
}

/// BUILD_INFO's `toolchain=<16 hex>`: the build environment's fingerprint
/// (`perf_bench toolchain`, toolchain.zig; lane build435, GitHub #435) - the
/// Zig, the target it resolved on the build host, the V8 archives and, on
/// macOS, the SDK and ld64. A freeze from before #435 has none.
pub fn toolchainOf(build_info: []const u8) ?[]const u8 {
    var it = std.mem.tokenizeAny(u8, build_info, " \t\r\n,;");
    while (it.next()) |tok| if (std.mem.startsWith(u8, tok, "toolchain=") and tok.len > "toolchain=".len) return tok["toolchain=".len..];
    return null;
}

/// Whether BUILD_INFO says the console was copied to `host`: a
/// `copied_to=<host>` token, which `crane-pool.sh copy` appends after the
/// copy's SHA256SUMS held on that host (the window checks them again).
pub fn copiedTo(build_info: []const u8, host: []const u8) bool {
    var it = std.mem.tokenizeAny(u8, build_info, " \t\r\n,;");
    while (it.next()) |tok| if (std.mem.startsWith(u8, tok, "copied_to=") and sameHost(tok["copied_to=".len..], host)) return true;
    return false;
}

/// The hosts a lane's cost pair is timed on (docs/performance.md, "The
/// rules"): macos-1.local, and macos-2.local since the user's "allow" of
/// 2026-12-02 (lane chat3cal1; chat.local and chat3.local before the
/// 2026-12-15 rename, `canonicalHost`). Published rounds and the browser
/// comparisons stay on macos-1.local, the perf role. chat3's A/A - two files of
/// one console of main d186db350, wpt-results/lanes/chat3cal1/evidence/
/// aa2-d186db350 - read mean |tip/base - 1| time .0081, memory-pass steady
/// .0018 and peak .0010, against chat.local's own A/A (lane tools3,
/// control-f598cee2b) .0113, .0043 and .0029; and two real pairs measured on
/// both hosts (lanes smalls3 and retain1) read chat.local's verdict, every
/// real row reproduced. A host joins the list only with an A/A of its own.
/// The names are the Macs' LocalHostNames (`hostName`).
pub const timing_hosts = [_][]const u8{ "macos-1", "macos-2" };

/// Whether `name` is one of `hosts` (`sameHost`: an old name is its
/// machine's).
pub fn isTimingHost(hosts: []const []const u8, name: []const u8) bool {
    for (hosts) |h| if (sameHost(h, name)) return true;
    return false;
}

/// The list as a message names it: "macos-1.local or macos-2.local".
pub fn timingHostsText(arena: Allocator, hosts: []const []const u8) Allocator.Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (hosts, 0..) |h, i| {
        if (i > 0) try out.appendSlice(arena, if (i + 1 == hosts.len) " or " else ", ");
        try out.appendSlice(arena, h);
        try out.appendSlice(arena, ".local");
    }
    return out.items;
}

/// The window's host, from `scutil --get LocalHostName`'s output (null
/// where there is none: Linux) and `hostname -s`'s. A Mac's LocalHostName
/// is set by hand and is the name BUILD_INFO's `host=` records; `hostname -s`
/// follows the network when the Mac's HostName is unset (chat3 read "Mac" on
/// 2026-12-01, lane chat3cal1).
pub fn hostNameFrom(local_host_name: ?[]const u8, hostname_s: []const u8) []const u8 {
    if (local_host_name) |l| {
        const t = std.mem.trim(u8, l, " \t\r\n");
        if (t.len > 0) return t;
    }
    return std.mem.trim(u8, hostname_s, " \t\r\n");
}

/// The host this process runs on, as a window and its journals name it
/// (`hostNameFrom`).
pub fn hostName(arena: Allocator, io: Io) ![]const u8 {
    const local: ?[]const u8 = if (std.process.run(arena, io, .{ .argv = &.{ "scutil", "--get", "LocalHostName" } })) |r|
        (if (r.term.success()) r.stdout else null)
    else |_|
        null;
    const short = (try std.process.run(arena, io, .{ .argv = &.{ "hostname", "-s" } })).stdout;
    return hostNameFrom(local, short);
}

/// A console timed on `host` was built there, or is a byte copy of a build
/// made elsewhere that names its toolchain (lane build435, GitHub #435,
/// [rulings build435-1..3]). Its BUILD_INFO names the build host; a copy's
/// also names `copied_to=<host>` and `toolchain=`.
///
/// The rule was "built on the host that times it" (docs/performance.md, "A
/// micro row is one build's layout") because two hosts' builds were two
/// layouts: in lane perf2's case (lesson testing-a-frozen-console-is-one-
/// builds-layout.md) the tip was built natively on chat2's M2 with Xcode's
/// SDK 27.0 and the base natively on chat.local's M4 Pro with the 27.2
/// Command Line Tools. What made the layouts differ was the CPU target
/// (`modesProblem` refuses native) and the toolchain (`pairProblem` compares
/// `toolchain=`), never where the bytes are timed: a copy is the same bytes,
/// and `checkConsole` hashes every file against SHA256SUMS on this host.
/// A copy without `toolchain=` (a freeze from before #435) is refused: what
/// built it is not said.
pub fn consoleHostProblem(arena: Allocator, c: Console, host: []const u8) Allocator.Error!?[]const u8 {
    const built = hostOf(c.build_info) orelse return try std.fmt.allocPrint(arena, "{s}/BUILD_INFO names no host=<name>: where the console was built is not said (a timed console is built on the host that times it; freeze it with host=$(scutil --get LocalHostName))", .{c.dir});
    if (sameHost(built, host)) return null;
    if (copiedTo(c.build_info, host)) {
        if (toolchainOf(c.build_info) == null) return try std.fmt.allocPrint(arena, "{s} was built on {s} and copied to {s}, but its BUILD_INFO names no toolchain=: a byte copy is timed only when the build's toolchain is recorded (perf_bench toolchain in the freeze; GitHub #435) - a freeze from before that is built again", .{ c.dir, built, host });
        return null;
    }
    return try std.fmt.allocPrint(arena, "{s} was built on {s}, timed on {s}: a timed console is built on the host that times it, or copied there with its toolchain= recorded (tmp/remote/crane-pool.sh copy writes copied_to=<host> after its SHA256SUMS hold there)", .{ c.dir, built, host });
}

/// The window log's line for a console timed as a byte copy, or null when it
/// was built here.
pub fn copyNote(arena: Allocator, c: Console, host: []const u8) Allocator.Error!?[]const u8 {
    const built = hostOf(c.build_info) orelse return null;
    if (sameHost(built, host) or !copiedTo(c.build_info, host)) return null;
    return try std.fmt.allocPrint(arena, "check: {s} was built on {s} (toolchain {s}) and is timed on {s} as a byte copy: its SHA256SUMS hold here", .{ c.dir, built, toolchainOf(c.build_info) orelse "?", host });
}

/// The operating system a cost pair is timed on, and what it fixes for the
/// pair (lane costfast1, [ruling costfast1-1]: lane cost pairs on Linux too).
pub const TimingOs = enum {
    macos,
    linux,

    /// This host's.
    pub fn host() TimingOs {
        return if (builtin.os.tag == .linux) .linux else .macos;
    }

    /// The CPU model a timed console is built for (docs/performance.md, "The
    /// CPU target"): apple_m1 on macOS; on Linux the published Linux
    /// console's, -Dcpu=baseline, which Zig resolves to the model x86_64.
    pub fn model(os: TimingOs) []const u8 {
        return switch (os) {
            .macos => "apple_m1",
            .linux => "x86_64",
        };
    }

    pub fn cpuFlag(os: TimingOs) []const u8 {
        return switch (os) {
            .macos => "-Dcpu=apple_m1",
            .linux => "-Dcpu=baseline",
        };
    }

    /// The memory pass's allocator settings, on both sides (AGENTS.md, "The
    /// 3% memory bar reads what Crane holds"). macOS: the deferred-
    /// reclamation ring off and one malloc magazine. Linux: glibc has
    /// neither; its own mmap and trim thresholds, which it raises by itself
    /// as large blocks come and go, are fixed at their initial 128 KiB, so a
    /// large block is unmapped at its free and the heap's free top is
    /// trimmed (docs/performance.md, "perf_bench on Linux"). The arenas are
    /// capped by Crane itself at process start (M_ARENA_MAX 2).
    pub fn memoryEnv(os: TimingOs) []const [2][]const u8 {
        return switch (os) {
            .macos => &.{ .{ "MallocLargeCache", "0" }, .{ "MallocMaxMagazines", "1" } },
            .linux => &.{.{ "GLIBC_TUNABLES", "glibc.malloc.mmap_threshold=131072:glibc.malloc.trim_threshold=131072" }},
        };
    }

    /// The settings as a log line says them.
    pub fn memoryEnvText(os: TimingOs) []const u8 {
        return switch (os) {
            .macos => "MallocLargeCache=0 MallocMaxMagazines=1",
            .linux => "GLIBC_TUNABLES=glibc.malloc.mmap_threshold=131072:glibc.malloc.trim_threshold=131072",
        };
    }
};

/// The OS a console's `target_cpu` line is for: the fixed model of macOS or
/// of Linux; null for any other.
pub fn targetOs(target_cpu: []const u8) ?TimingOs {
    inline for (.{ TimingOs.macos, TimingOs.linux }) |os| {
        const m = os.model();
        if (std.mem.startsWith(u8, target_cpu, m) and (target_cpu.len == m.len or target_cpu[m.len] == '+' or target_cpu[m.len] == '-')) return os;
    }
    return null;
}

/// A release build's modes, as its modes file (`crane.modes`; a retired
/// console's `repl.modes`) names them: its first line, and a CPU target of a
/// fixed model - apple_m1 (macOS) or x86_64 (Linux's baseline) - with +/-
/// features, never native (docs/performance.md, "The CPU target").
pub fn modesProblem(modes: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, modes, "\n"), '\n');
    const optimize = lines.next() orelse return "the modes file is empty";
    const cpu = lines.next() orelse return "the modes file has no target_cpu line";
    if (lines.next() != null) return "the modes file has more than its two lines";
    if (!std.mem.startsWith(u8, optimize, "optimize=") or !std.mem.eql(u8, optimize["optimize=".len..], engines.craneModes(.crane))) return "the modes file is not the ReleaseSafe release build's";
    if (!std.mem.startsWith(u8, cpu, "target_cpu=")) return "the modes file has no target_cpu line";
    const os = targetOs(cpu["target_cpu=".len..]) orelse return "the modes file's target is not apple_m1 (macOS) or x86_64 (Linux's -Dcpu=baseline)";
    const rest = cpu["target_cpu=".len + os.model().len ..];
    var i: usize = 0;
    while (i < rest.len) {
        if (rest[i] != '+' and rest[i] != '-') return "the modes file's target is not apple_m1 or x86_64 with features (a native build, or another model)";
        i += 1;
        const start = i;
        while (i < rest.len and (std.ascii.isLower(rest[i]) or std.ascii.isDigit(rest[i]) or rest[i] == '_')) i += 1;
        if (i == start) return "the modes file's target has an empty feature";
    }
    return null;
}

/// The files a console's SHA256SUMS must cover: the crane binary and its
/// modes (GitHub #549, the binary that ships is the one timed). Every other
/// file it lists is checked too - a snapshot file beside a console from
/// before GitHub #211. This line is the marker tmp/remote's scripts read
/// (`git show <commit>:tools/perf_bench/window.zig`, a line starting
/// `pub const console_files = ` that names "crane.modes"): a commit whose
/// line names it times the crane, and its consoles are frozen as the crane;
/// an older commit's, as the retired console ([ruling norepl1-4]).
pub const console_files = [_][]const u8{ "crane", "crane.modes" };

/// A console frozen before GitHub #549: the retired console's files, read
/// and launched as it was timed (an earlier round's control, the day
/// before's console in the first round after the change, the instrument
/// step's base: [ruling norepl1-1] Q4).
pub const retired_console_files = [_][]const u8{ "repl", "repl.modes" };

/// What a checked console dir is.
pub const Console = struct {
    dir: []const u8,
    commit: []const u8,
    /// Its binary's file name: `crane`, or `repl` in a console frozen before
    /// GitHub #549 (`retired_console_files`); the pins name it.
    binary: []const u8 = "crane",
    binary_sha256: []const u8,
    optimize: []const u8,
    target_cpu: []const u8,
    v8: []const u8,
    build_info: []const u8,
    /// The OS its CPU target is for (`targetOs`).
    os: TimingOs = .macos,
    /// Its SHA256SUMS lines (`checkConsole`), every file the dir holds.
    files: []const common.SumLine = &.{},
};

/// A check's answer: the value, or why not.
pub fn Checked(comptime T: type) type {
    return union(enum) { ok: T, problem: []const u8 };
}

/// `dir` as a window's side: its SHA256SUMS hold (every file listed matches,
/// and the crane and crane.modes are listed - or, in a dir frozen before
/// GitHub #549, the retired console's repl and repl.modes), its modes are
/// the release build's for apple_m1 or x86_64, its BUILD_INFO names `commit`
/// and a V8 whose version the binary's bytes hold.
pub fn checkConsole(arena: Allocator, io: Io, dir: []const u8, commit: []const u8) !Checked(Console) {
    const bad = struct {
        fn f(a: Allocator, comptime fmt: []const u8, args: anytype) !Checked(Console) {
            return .{ .problem = try std.fmt.allocPrint(a, fmt, args) };
        }
    }.f;
    if (!std.fs.path.isAbsolute(dir)) return bad(arena, "{s}: a console dir is named by its absolute path (the pins name its binary)", .{dir});
    const read = struct {
        fn f(a: Allocator, i: Io, d: []const u8, name: []const u8) ?[]const u8 {
            const p = std.fs.path.join(a, &.{ d, name }) catch return null;
            return Io.Dir.cwd().readFileAlloc(i, p, a, .limited(1 << 20)) catch null;
        }
    }.f;
    const sums_text = read(arena, io, dir, "SHA256SUMS") orelse return bad(arena, "{s}/SHA256SUMS missing", .{dir});
    const sums = parseSums(arena, sums_text) catch return bad(arena, "{s}/SHA256SUMS: a line is not \"<sha256>  <file>\"", .{dir});
    // The crane's files, or a retired console's where the dir lists repl and
    // no crane: a dir frozen before GitHub #549.
    const listed = struct {
        fn f(all: []const common.SumLine, name: []const u8) bool {
            for (all) |s| if (std.mem.eql(u8, s.file, name)) return true;
            return false;
        }
    }.f;
    const files: []const []const u8 = if (!listed(sums, console_files[0]) and listed(sums, retired_console_files[0])) &retired_console_files else &console_files;
    const binary = files[0];
    const modes_file = files[1];
    for (files) |need| {
        if (!listed(sums, need)) return bad(arena, "{s}/SHA256SUMS does not cover {s}", .{ dir, need });
    }
    var binary_sha: []const u8 = "";
    for (sums) |s| {
        const p = try std.fs.path.join(arena, &.{ dir, s.file });
        var hex: [64]u8 = undefined;
        engines.sha256File(io, p, &hex) catch |err| return bad(arena, "{s}: {t}", .{ p, err });
        if (!std.mem.eql(u8, &hex, s.sha256)) return bad(arena, "{s} does not match its SHA256SUMS (sha256 {s}, listed {s})", .{ p, &hex, s.sha256 });
        if (std.mem.eql(u8, s.file, binary)) binary_sha = try arena.dupe(u8, &hex);
    }
    const modes = read(arena, io, dir, modes_file) orelse return bad(arena, "{s}/{s} unreadable", .{ dir, modes_file });
    if (modesProblem(modes)) |p| return bad(arena, "{s}/{s}: {s}: {s}", .{ dir, modes_file, p, std.mem.trim(u8, modes, "\n") });
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, modes, "\n"), '\n');
    const optimize = lines.next().?["optimize=".len..];
    const target_cpu = lines.next().?["target_cpu=".len..];
    const info = read(arena, io, dir, "BUILD_INFO") orelse return bad(arena, "{s}/BUILD_INFO missing: what the console was built from is not said", .{dir});
    if (!mentionsCommit(info, commit)) return bad(arena, "{s}/BUILD_INFO does not name commit {s}: {s}", .{ dir, commit, std.mem.trim(u8, info, "\n") });
    const v8 = v8Of(info) orelse return bad(arena, "{s}/BUILD_INFO names no v8=<version>", .{dir});
    const binary_path = try std.fs.path.join(arena, &.{ dir, binary });
    if (!(fileContains(arena, io, binary_path, v8) catch false)) return bad(arena, "{s} does not hold the string {s}: not that V8", .{ binary_path, v8 });
    return .{ .ok = .{ .dir = dir, .commit = commit, .binary = binary, .binary_sha256 = binary_sha, .optimize = optimize, .target_cpu = target_cpu, .v8 = v8, .build_info = std.mem.trim(u8, info, " \t\r\n"), .os = targetOs(target_cpu).?, .files = sums } };
}

/// Whether the file at `path` holds `needle` (read in pieces that overlap
/// by the needle's length; the piece from `gpa`, never the stack:
/// tools/lint_stack_arrays.zig).
pub fn fileContains(gpa: Allocator, io: Io, path: []const u8, needle: []const u8) !bool {
    if (needle.len == 0) return true;
    var file = try Io.Dir.cwd().openFile(io, path, .{});
    defer file.close(io);
    const buf = try gpa.alloc(u8, 256 * 1024);
    defer gpa.free(buf);
    var rbuf: [4096]u8 = undefined;
    var reader = file.reader(io, &rbuf);
    var kept: usize = 0;
    while (true) {
        const n = reader.interface.readSliceShort(buf[kept..]) catch |err| return err;
        const have = kept + n;
        if (std.mem.indexOf(u8, buf[0..have], needle) != null) return true;
        if (n == 0) return false;
        kept = @min(needle.len - 1, have);
        std.mem.copyForwards(u8, buf[0..kept], buf[have - kept .. have]);
    }
}

/// What is wrong with `tip` and `base` as a pair, or null. A cost pair is
/// two commits, two binaries. With `same_commit` (`--same-commit`, main
/// 2026-11-29, lane gatefix2) it is a base-vs-base pair: one commit against
/// itself - the same console dir twice, or two builds of it - which measures
/// the pair's own noise, never a change's cost; two commits are refused.
/// How a pair's two consoles may relate (`pairCheck`).
pub const PairOptions = struct {
    same_commit: bool = false,
    same_console: bool = false,
};

/// `pairProblem` with the window's pairing options. `--same-console`
/// (lane build435, [ruling build435-7]): two commits whose console bytes are
/// one - every file of the two SHA256SUMS but the harness (perf_bench) listed
/// on both sides with one sha256, the binary, its modes and a snapshot - which a
/// change that touches no console byte makes (an instrument-only change: its
/// diff touches tools/perf_bench or the build of perf_bench alone). The pair
/// then measures the harness, which drives both sides; any console byte that
/// differs is refused, and one commit is `--same-commit`'s pair.
pub fn pairCheck(arena: Allocator, tip: Console, base: Console, o: PairOptions) !?[]const u8 {
    if (!o.same_console) return pairProblem(arena, tip, base, o.same_commit);
    if (o.same_commit) return "--same-console and --same-commit name two kinds of pair; give one";
    if (sameCommit(tip.commit, base.commit)) return try std.fmt.allocPrint(arena, "--same-console, but the tip and the base are one commit ({s}): that is --same-commit's pair", .{tip.commit});
    if (try sameConsoleProblem(arena, tip, base)) |p| return p;
    // The host and toolchain rules hold as for any pair; only the "one
    // binary" refusal is what this pair is for.
    var t = tip;
    t.binary_sha256 = "same-console: the tip's binary";
    return pairProblem(arena, t, base, false);
}

/// The window log's line on what kind of pair it is, or null where an earlier
/// line said it (`--same-console`'s own check line).
pub fn pairKindNote(arena: Allocator, tip: Console, base: Console, same_commit: bool, same_console: bool) Allocator.Error!?[]const u8 {
    if (same_console) return null;
    // The instrument step ([ruling norepl1-1] Q8): one commit's retired
    // console against its crane - the change of what the suite times.
    if (same_commit and !std.mem.eql(u8, tip.binary, base.binary)) return try std.fmt.allocPrint(arena, "check: --same-commit: an INSTRUMENT STEP, {s}'s {s} against its {s} (GitHub #549): its rows are the change of the program the suite times, never a change of Crane", .{ tip.commit, base.binary, tip.binary });
    if (same_commit) return try std.fmt.allocPrint(arena, "check: --same-commit: a BASE-VS-BASE pair, {s} against itself ({s}): its rows are the pair's noise, never a change's cost", .{ tip.commit, if (std.mem.eql(u8, tip.binary_sha256, base.binary_sha256)) try std.fmt.allocPrint(arena, "one {s} binary", .{tip.binary}) else "two builds of it" });
    return try std.fmt.allocPrint(arena, "check: two different {s} binaries", .{tip.binary});
}

/// Why `tip` and `base` are not one console's bytes, or null: every file
/// either SHA256SUMS lists, the harness (perf_bench) aside, must be listed by
/// both with one sha256 ([ruling build435-7] guard (a): whole files, never a
/// part of one).
pub fn sameConsoleProblem(arena: Allocator, tip: Console, base: Console) Allocator.Error!?[]const u8 {
    const sides = [_]struct { Console, Console, []const u8 }{ .{ tip, base, "the base" }, .{ base, tip, "the tip" } };
    for (sides) |side| for (side[0].files) |f| {
        if (std.mem.eql(u8, f.file, "perf_bench")) continue;
        for (side[1].files) |g| {
            if (!std.mem.eql(u8, g.file, f.file)) continue;
            if (!std.mem.eql(u8, g.sha256, f.sha256)) return try std.fmt.allocPrint(arena, "--same-console, but {s} differs: {s} {s} against {s} {s} - a pair whose console bytes differ measures the console, not the harness", .{ f.file, side[0].dir, f.sha256, side[1].dir, g.sha256 });
            break;
        } else return try std.fmt.allocPrint(arena, "--same-console, but {s} lists {s} and {s} does not: one console's bytes are the same files on both sides", .{ side[0].dir, f.file, side[2] });
    };
    if (!std.mem.eql(u8, tip.binary_sha256, base.binary_sha256)) return try std.fmt.allocPrint(arena, "--same-console, but the {s} differs: {s} against {s}", .{ tip.binary, tip.binary_sha256, base.binary_sha256 });
    return null;
}

pub fn pairProblem(arena: Allocator, tip: Console, base: Console, same_commit: bool) !?[]const u8 {
    // A pair's two consoles come from one build environment (docs/
    // performance.md, "A micro row is one build's layout"), base-vs-base
    // pairs included: two toolchains are two layouts, on one host or two
    // (lane build435, GitHub #435). Two hosts are one environment only when
    // both consoles name the same `toolchain=`; a console from before #435
    // names none, and then the two must name one host, as before. A console
    // that names no host is the timing host's question (`consoleHostProblem`).
    const tt = toolchainOf(tip.build_info);
    const bt = toolchainOf(base.build_info);
    if (tt != null and bt != null and !std.mem.eql(u8, tt.?, bt.?))
        return try std.fmt.allocPrint(arena, "the tip was built with toolchain {s} (on {s}) and the base with {s} (on {s}): two toolchains are two build environments, never one pair (two layouts)", .{ tt.?, hostOf(tip.build_info) orelse "?", bt.?, hostOf(base.build_info) orelse "?" });
    if (hostOf(tip.build_info)) |th| if (hostOf(base.build_info)) |bh| if (!sameHost(th, bh) and (tt == null or bt == null))
        return try std.fmt.allocPrint(arena, "the tip was built on {s} and the base on {s}: a pair's consoles are built on one host, never two hosts (two layouts), unless both BUILD_INFOs name one toolchain= (the {s} names none)", .{ th, bh, if (tt == null and bt == null) "two" else if (tt == null) "tip" else "base" });
    // Two builds of one program ([ruling norepl1-1] Q8): the retired console
    // against the crane measures the change of program - the instrument
    // step, one commit's window - and a pair of two commits across it would
    // read that step as the change's cost.
    if (!std.mem.eql(u8, tip.binary, base.binary) and !same_commit) return try std.fmt.allocPrint(arena, "the base is {s} and the tip {s}: a pair across GitHub #549's change of the program the suite times (the retired console before, the crane after) reads that change as the tip's cost - pair two builds of one program (a base frozen from a commit whose perf_bench times what the tip's does: costbase.sh, console-store.sh), or measure the step itself at one commit with --same-commit", .{ programName(base.binary), programName(tip.binary) });
    if (same_commit) {
        if (!sameCommit(tip.commit, base.commit)) return try std.fmt.allocPrint(arena, "--same-commit, but the tip ({s}) and the base ({s}) are two commits: a base-vs-base pair is one commit against itself", .{ tip.commit, base.commit });
        return null;
    }
    if (std.mem.eql(u8, tip.binary_sha256, base.binary_sha256)) return try std.fmt.allocPrint(arena, "the tip and the base are one binary (sha256 {s}): the pair compares nothing", .{tip.binary_sha256});
    if (sameCommit(tip.commit, base.commit)) return try std.fmt.allocPrint(arena, "the tip and the base are one commit ({s})", .{tip.commit});
    return null;
}

/// How a pair's refusal names a console's program.
fn programName(binary: []const u8) []const u8 {
    return if (std.mem.eql(u8, binary, "repl")) "the retired console (repl)" else "the crane";
}

/// A pin of a checked console, as the window writes it.
pub fn pinText(arena: Allocator, name: engines.Name, c: Console, installed: []const u8, args: ?[]const u8) ![]const u8 {
    const text = try pinTextPlain(arena, name, c, installed);
    const flags = args orelse return text;
    return std.fmt.allocPrint(arena, "{s}args={s}\n", .{ text, flags });
}

/// The words that tell a reader a tip pin runs with `--tip-args` (every line
/// the window says about it, and its verdict's).
pub fn argsNote(arena: Allocator, args: ?[]const u8) Allocator.Error![]const u8 {
    const flags = args orelse return "";
    return std.fmt.allocPrint(arena, " - RUN WITH {s}: another configuration of the tip, its rows that configuration's cost against the base, not a change of the tip", .{flags});
}

/// Whether two tip consoles of a shared window are one: one console dir,
/// whatever their `--tip-args` - a record names its pin by its binary's path
/// (runner.pinOf), so another configuration runs a byte copy of the dir.
pub fn sameTipConsole(dir_a: []const u8, dir_b: []const u8) bool {
    return std.mem.eql(u8, dir_a, dir_b);
}

fn pinTextPlain(arena: Allocator, name: engines.Name, c: Console, installed: []const u8) ![]const u8 {
    return std.fmt.allocPrint(arena,
        \\name={s}
        \\version={s}
        \\commit={s}
        \\build=release: -Dwpt-runner-release {s} (ReleaseSafe everywhere, C .trap, libc malloc); {s}
        \\optimize={s}
        \\target_cpu={s}
        \\v8={s} static
        \\binary={s}/{s}
        \\sha256={s}
        \\installed={s}
        \\
    , .{ @tagName(name), c.commit, c.commit, c.os.cpuFlag(), c.build_info[0..@min(c.build_info.len, 200)], c.optimize, c.target_cpu, c.v8, c.dir, c.binary, c.binary_sha256, installed });
}

/// The mirror's tree.head against the measured tip: null when they are one
/// commit, or when told why not (`reason`); else the problem.
pub fn treeHeadProblem(arena: Allocator, tree_head: []const u8, tip_commit: []const u8, reason: ?[]const u8) !?[]const u8 {
    const head = std.mem.trim(u8, tree_head, " \t\r\n");
    if (sameCommit(head, tip_commit)) return null;
    if (reason) |r| if (std.mem.trim(u8, r, " \t").len > 0) return null;
    return try std.fmt.allocPrint(arena, "the mirror's tree is {s}, the measured tip {s}: its pages (tests/perf) are not the tip's - re-sync the mirror, or say why with --tree-differs=<reason>", .{ head, tip_commit });
}

/// One pass's records against what it should hold.
pub const Count = struct {
    expected: u32 = 0,
    /// Records of a selected workload, of a pinned engine.
    found: u32 = 0,
    not_ok: u32 = 0,
    /// (engine, workload, run) with no record, and with two.
    missing: u32 = 0,
    duplicate: u32 = 0,
    /// Records of an engine the window did not pin, or a run beyond its
    /// runs: another window's.
    foreign: u32 = 0,
    first_missing: []const u8 = "",

    pub fn complete(c: Count) bool {
        return c.found == c.expected and c.missing == 0 and c.duplicate == 0 and c.foreign == 0;
    }
};

/// The selected workloads of `s` (`--only` selects whole pages): the
/// records a launch makes for itself, its page's own row (`page.<file>`)
/// aside - a launch that timed out writes none.
pub fn selectedWorkloads(arena: Allocator, s: suite_mod.Suite, only: ?[]const u8) ![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    for (s.pages) |p| if (runner.pageSelected(p, only)) try out.appendSlice(arena, p.workloads);
    return out.items;
}

/// `records` counted against runs x workloads x consoles: exactly one per
/// (console, workload, run). A record's console is its pin (`runner.pinOf`:
/// by engine, and by binary among a shared window's tips).
pub fn countRecords(arena: Allocator, records: []const journal.Record, workloads: []const []const u8, runs: u32, sides: []const engines.Pin) !Count {
    return countRecordsFrom(arena, records, workloads, 0, runs, sides);
}

/// `countRecords` over the runs `first_run` to `end_run - 1`: an adaptive
/// pass's extension (`perf_bench run --first-run`).
pub fn countRecordsFrom(arena: Allocator, records: []const journal.Record, workloads: []const []const u8, first_run: u32, end_run: u32, sides: []const engines.Pin) !Count {
    const runs = end_run -| first_run;
    var c: Count = .{ .expected = @intCast(workloads.len * runs * sides.len) };
    const seen = try arena.alloc(u32, workloads.len * runs * sides.len);
    @memset(seen, 0);
    for (records) |r| {
        const wi = for (workloads, 0..) |w, i| {
            if (std.mem.eql(u8, w, r.workload)) break i;
        } else continue;
        const si = runner.pinOf(sides, r) orelse {
            c.foreign += 1;
            continue;
        };
        if (r.run < first_run or r.run >= end_run) {
            c.foreign += 1;
            continue;
        }
        c.found += 1;
        if (r.status != .ok) c.not_ok += 1;
        seen[(si * runs + (r.run - first_run)) * workloads.len + wi] += 1;
    }
    for (sides, 0..) |_, si| for (0..runs) |ri| for (workloads, 0..) |w, wi| {
        const n = seen[(si * runs + ri) * workloads.len + wi];
        if (n == 0) {
            if (c.missing == 0) c.first_missing = try std.fmt.allocPrint(arena, "{s} {s} run {d}", .{ try engines.pinLabel(arena, sides, si), w, ri + first_run });
            c.missing += 1;
        } else if (n > 1) c.duplicate += n - 1;
    };
    return c;
}

/// The END line's count: "532 of 532 records (7 runs x 38 workloads x 2
/// consoles), 0 not ok" and what is wrong when it is not complete.
pub fn writeCount(w: *Io.Writer, c: Count, runs: u32, workloads: usize, consoles: usize) !void {
    try w.print("{d} of {d} records ({d} runs x {d} workloads x {d} consoles), {d} not ok", .{ c.found, c.expected, runs, workloads, consoles, c.not_ok });
    if (c.complete()) return;
    try w.writeAll(" - INCOMPLETE:");
    if (c.missing > 0) try w.print(" {d} missing (the first: {s})", .{ c.missing, c.first_missing });
    if (c.duplicate > 0) try w.print(" {d} duplicated", .{c.duplicate});
    if (c.foreign > 0) try w.print(" {d} of another window (an engine or a run this window did not pin)", .{c.foreign});
}

// ---------------------------------------------------------------------------
// The window.

extern "c" fn getloadavg(loadavg: [*]f64, nelem: c_int) c_int;

/// The host's 1-minute load; null when it cannot be read.
fn loadNow() ?f64 {
    var l: [3]f64 = undefined;
    if (getloadavg(&l, 3) < 1) return null;
    return l[0];
}

const Window = struct {
    gpa: Allocator,
    arena: Allocator,
    io: Io,
    opts: Options,
    environ: *const std.process.Environ.Map,
    self_exe: []const u8,
    log: ?Io.File = null,
    /// A shared window's members' own logs (each member's window.log): every
    /// line the window says goes to each, a member's own lines to its own.
    member_logs: []const Io.File = &.{},
    /// A shared window ([ruling tools3-1]): `perf_bench run` and `check`
    /// take several tips (`--shared`) in the balanced order.
    shared: bool = false,
    /// The suite, for an adaptive pass's extension (`selectedWorkloads`).
    suite: suite_mod.Suite = .{ .format = "", .pages = &.{} },

    fn nowS(w: *const Window) i64 {
        return @intCast(@divFloor(Io.Clock.real.now(w.io).nanoseconds, std.time.ns_per_s));
    }

    fn when(w: *const Window, date: bool) []const u8 {
        const buf = w.arena.alloc(u8, 48) catch return "?";
        return easternTime(buf, w.nowS(), date);
    }

    /// One line to stdout and the window's log (and every member's).
    fn say(w: *Window, comptime fmt: []const u8, args: anytype) void {
        const text = std.fmt.allocPrint(w.arena, fmt ++ "\n", args) catch return;
        w.writeAll(text);
    }

    fn writeAll(w: *Window, text: []const u8) void {
        Io.File.stdout().writeStreamingAll(w.io, text) catch {};
        if (w.log) |f| f.writeStreamingAll(w.io, text) catch {};
        for (w.member_logs) |f| f.writeStreamingAll(w.io, text) catch {};
    }

    /// One line of member `m`'s own: stdout, the window's log and that
    /// member's log.
    fn sayMember(w: *Window, m: usize, comptime fmt: []const u8, args: anytype) void {
        const text = std.fmt.allocPrint(w.arena, fmt ++ "\n", args) catch return;
        w.writeMember(m, text);
    }

    fn writeMember(w: *Window, m: usize, text: []const u8) void {
        Io.File.stdout().writeStreamingAll(w.io, text) catch {};
        if (w.log) |f| f.writeStreamingAll(w.io, text) catch {};
        if (m < w.member_logs.len) w.member_logs[m].writeStreamingAll(w.io, text) catch {};
    }

    fn stopFile(w: *const Window) ?[]const u8 {
        for (w.opts.stop_files) |f| {
            if (Io.Dir.cwd().access(w.io, f, .{})) |_| return f else |_| {}
        }
        return null;
    }

    fn loadText(w: *const Window) []const u8 {
        const l = loadNow() orelse return "unknown";
        return std.fmt.allocPrint(w.arena, "{d:.2}", .{l}) catch "?";
    }

    /// Runs this binary with `args`, its output to `log_path` (and, with
    /// `echo`, then to stdout); its exit status (128 + n for signal n).
    fn child(w: *Window, args: []const []const u8, log_path: []const u8, env: ?*const std.process.Environ.Map, echo: bool) !u8 {
        const argv = try w.arena.alloc([]const u8, args.len + 1);
        argv[0] = w.self_exe;
        @memcpy(argv[1..], args);
        var file = try Io.Dir.cwd().createFile(w.io, log_path, .{ .exclusive = true });
        defer file.close(w.io);
        var c = try std.process.spawn(w.io, .{
            .argv = argv,
            .environ_map = env orelse w.environ,
            .stdin = .ignore,
            .stdout = .{ .file = file },
            .stderr = .{ .file = file },
        });
        const term = try c.wait(w.io);
        if (echo) w.writeAll(Io.Dir.cwd().readFileAlloc(w.io, log_path, w.arena, .limited(64 << 20)) catch "");
        return switch (term) {
            .exited => |code| code,
            .signal, .stopped => |s| 128 +| @as(u8, @truncate(@backingInt(s))),
            .unknown => 255,
        };
    }

    /// One pass of `perf_bench run` - the default, memory or pressure pass -
    /// over `workloads` (the pages `only` selects), its records counted
    /// against runs x workloads x consoles before anything reads them; the
    /// records, or how the window ends.
    fn runPass(w: *Window, kind: PassKind, step: Step, only: ?[]const u8, workloads: []const []const u8, pin_args: []const []const u8, sides: []const engines.Pin) !PassOutcome {
        const arena = w.arena;
        const runs = if (kind == .default) w.opts.runs else w.opts.memory_runs;
        const pass_dir = try std.fs.path.join(arena, &.{ w.opts.out, @tagName(kind) });
        // Adaptive launches (lane costfast1): the default and memory passes
        // start every page at cost.start_launches a side; the pressure pass,
        // run only where rule (b) is asked, keeps its count.
        const adaptive = w.opts.adaptive and kind != .pressure and runs > cost.start_launches;
        const first: u32 = if (adaptive) cost.start_launches else runs;
        const records = switch (try w.runPart(kind, step, only, workloads, pin_args, sides, 0, first, pass_dir)) {
            .end => |code| return .{ .end = code },
            .ok => |r| r,
        };
        if (!adaptive) return .{ .ok = records };
        const extend = try w.extendPages(records, sides, kind == .memory);
        if (extend.len == 0) {
            w.say("-- {t} adaptive: every row is clear at {d} launches a side - no page goes on to {d}", .{ step, first, runs });
            return .{ .ok = records };
        }
        var pages: std.ArrayList([]const u8) = .empty;
        for (extend) |e| try pages.append(arena, e.page);
        const more_only = try onlyOf(arena, pages.items);
        const more_workloads = try selectedWorkloads(arena, w.suite, more_only);
        w.say("-- {t} adaptive: {d} page(s) go on to {d} launches a side, a row on each not yet clear at {d} (cost.rowUnclear); the rest stop at {d}:", .{ step, extend.len, runs, first, first });
        for (extend) |e| w.say("   {s}: {s} {t} {d:.3} ({s})", .{ e.page, e.workload, e.measure, e.ratio, unclearText(e.why) });
        const more = switch (try w.runPart(kind, step, more_only, more_workloads, pin_args, sides, first, runs, try std.fs.path.join(arena, &.{ pass_dir, "more" }))) {
            .end => |code| return .{ .end = code },
            .ok => |r| r,
        };
        const all = try arena.alloc(journal.Record, records.len + more.len);
        @memcpy(all[0..records.len], records);
        @memcpy(all[records.len..], more);
        return .{ .ok = all };
    }

    /// The pages whose rows are not all clear after the first launches:
    /// the tip against the base, or in a shared window each tip against the
    /// base, a page going on for any of them (cost.pagesToExtend).
    fn extendPages(w: *Window, records: []const journal.Record, sides: []const engines.Pin, memory: bool) ![]const cost.Extend {
        const arena = w.arena;
        if (!w.shared) {
            const pass = cost.passOf(arena, records) catch |err| switch (err) {
                error.OutOfMemory => return err,
                else => return &.{},
            };
            return cost.pagesToExtend(arena, &pass, memory, cost.default_bar);
        }
        var out: std.ArrayList(cost.Extend) = .empty;
        // A shared window's pins: the base first, then each tip.
        for (1..sides.len) |i| {
            const own = try recordsOf(arena, records, sides, &.{ 0, i });
            const pass = cost.passOf(arena, own) catch |err| switch (err) {
                error.OutOfMemory => return err,
                else => continue,
            };
            for (try cost.pagesToExtend(arena, &pass, memory, cost.default_bar)) |e| {
                for (out.items) |o| {
                    if (std.mem.eql(u8, o.page, e.page)) break;
                } else try out.append(arena, e);
            }
        }
        return out.items;
    }

    /// One `perf_bench run` of a pass: runs `first_run` to `end_run - 1` of
    /// the pages `only` selects, into `dir`; its records counted before
    /// anything reads them.
    fn runPart(w: *Window, kind: PassKind, step: Step, only: ?[]const u8, workloads: []const []const u8, pin_args: []const []const u8, sides: []const engines.Pin, first_run: u32, end_run: u32, dir: []const u8) !PassOutcome {
        const arena = w.arena;
        const io = w.io;
        const opts = w.opts;
        if (quietGateFor(opts.verdict)) {
            if (w.quietGate(step)) |code| return .{ .end = code };
        } else w.say("-- no quiet gate for {t} (an instruction verdict, a job): load {s}", .{ step, w.loadText() });
        const runs = end_run - first_run;
        const pass_dir = dir;
        var args: std.ArrayList([]const u8) = .empty;
        try args.appendSlice(arena, &.{
            "run",
            try std.fmt.allocPrint(arena, "--suite={s}", .{opts.suite_path}),
            try std.fmt.allocPrint(arena, "--root={s}", .{opts.root}),
            try std.fmt.allocPrint(arena, "--out={s}", .{pass_dir}),
            try std.fmt.allocPrint(arena, "--round={d}", .{opts.round}),
            try std.fmt.allocPrint(arena, "--runs={d}", .{end_run}),
            try std.fmt.allocPrint(arena, "--max-timeouts={d}", .{opts.max_timeouts}),
        });
        if (first_run > 0) try args.append(arena, try std.fmt.allocPrint(arena, "--first-run={d}", .{first_run}));
        try args.appendSlice(arena, pin_args);
        // The run's own pin check takes the pair as the window did.
        if (opts.same_commit) try args.append(arena, "--same-commit");
        // A shared window: several tips, in the balanced order ([ruling
        // tools3-1]).
        if (w.shared) try args.appendSlice(arena, &.{ "--shared", "--order=balanced" });
        if (only) |o| try args.append(arena, try std.fmt.allocPrint(arena, "--only={s}", .{o}));
        for (opts.stop_files) |f| try args.append(arena, try std.fmt.allocPrint(arena, "--stop-file={s}", .{f}));
        var env: ?std.process.Environ.Map = null;
        if (kind != .default) {
            // The memory pass as it always was; the pressure pass a collected
            // pass of its own, whose consoles get the critical notice
            // ([ruling mempress1-3]).
            try args.append(arena, if (kind == .memory) "--collected" else "--pressure");
            // The allocator's settings, on every side (AGENTS.md, "The 3%
            // memory bar reads what Crane holds"; TimingOs.memoryEnv).
            var m = try w.environ.clone(arena);
            for (TimingOs.host().memoryEnv()) |kv| try m.put(kv[0], kv[1]);
            env = m;
        }
        const label: []const u8 = switch (kind) {
            .default => "default",
            .memory => "memory",
            .pressure => "pressure",
        };
        const part = if (first_run > 0) try std.fmt.allocPrint(arena, " (runs {d}-{d})", .{ first_run + 1, end_run }) else "";
        w.say("-- {t} {s} pass{s} START {s}: {d} runs x {d} workloads x {d} consoles{s}, load {s}", .{ step, label, part, w.when(false), runs, workloads.len, sides.len, switch (kind) {
            .default => "",
            .memory => try std.fmt.allocPrint(arena, ", {s} on every side, --collected", .{TimingOs.host().memoryEnvText()}),
            .pressure => try std.fmt.allocPrint(arena, ", {s} on every side, --pressure (Crane in its remote-debugging mode, the critical notice after each collection)", .{TimingOs.host().memoryEnvText()}),
        }, w.loadText() });
        const pass_log = try std.fmt.allocPrint(arena, "{s}.log", .{pass_dir});
        const rc = try w.child(args.items, pass_log, if (env) |*m| m else null, false);
        // Its records, counted before anything reads them.
        const jpath = try std.fs.path.join(arena, &.{ pass_dir, "journal.jsonl" });
        const bytes = Io.Dir.cwd().readFileAlloc(io, jpath, arena, .limited(1 << 30)) catch "";
        var failure: journal.Failure = .{};
        const records = journal.parseJournal(arena, bytes, &failure) catch |err| {
            w.say("-- {t} END {s} rc={d}: {s}:{d}: {t} - the journal is unreadable", .{ step, w.when(false), rc, jpath, failure.line, err });
            return .{ .end = .incomplete };
        };
        const count = try countRecordsFrom(arena, records, workloads, first_run, end_run, sides);
        var line: Io.Writer.Allocating = .init(arena);
        try writeCount(&line.writer, count, runs, workloads.len, sides.len);
        w.say("-- {t} END {s} rc={d}: {s}, load {s}", .{ step, w.when(false), rc, line.written(), w.loadText() });
        if (rc != 0) {
            // perf_bench run's own last word (its STOPPED line).
            const log_text = Io.Dir.cwd().readFileAlloc(io, pass_log, arena, .limited(64 << 20)) catch "";
            var last: []const u8 = "";
            var it = std.mem.splitScalar(u8, log_text, '\n');
            while (it.next()) |l| if (std.mem.indexOf(u8, l, "STOPPED") != null or (std.mem.startsWith(u8, l, "perf_bench: ") and std.mem.indexOf(u8, l, "error") != null)) {
                last = l;
            };
            w.say("   {t} did not finish: perf_bench run exited {d}{s}{s} ({s})", .{ step, rc, if (last.len > 0) ": " else "", last, pass_log });
            return .{ .end = if (rc == 3) .stopped else .incomplete };
        }
        if (!count.complete()) {
            w.say("   {t} is not the whole pass: NO VERDICT is read from it", .{step});
            return .{ .end = .incomplete };
        }
        {
            // The kernel's high-water peak beside the sampler's ([ruling
            // tools3-2]): read on macOS where libproc's reset is found.
            var with_memory: u32 = 0;
            var with_hw: u32 = 0;
            for (records) |r| if (r.memory) |m| {
                with_memory += 1;
                if (m.footprint_peak_hw != null) with_hw += 1;
            };
            w.say("   records with the kernel's high-water peak (footprint_peak_hw): {d} of the {d} with memory", .{ with_hw, with_memory });
        }
        if (kind != .default) {
            var collected: u32 = 0;
            var noticed: u32 = 0;
            for (records) |r| if (r.memory) |m| if (m.footprint_collected != null) {
                collected += 1;
                if (cost.readAfterNotice(r)) noticed += 1;
            };
            if (kind == .pressure) {
                w.say("   records with a collected figure: {d}, read after the critical notice: {d}", .{ collected, noticed });
            } else w.say("   records with a collected figure: {d}", .{collected});
        }
        return .{ .ok = records };
    }

    /// Waits for a quiet host before `step`.
    fn quietGate(w: *Window, step: Step) ?Exit {
        var waited: u32 = 0;
        while (true) {
            if (w.stopFile()) |f| {
                w.say("STOP ({s}) while {t} waited for a quiet host", .{ f, step });
                return .stopped;
            }
            const l = loadNow() orelse {
                w.say("-- quiet gate for {t}: the load cannot be read; going on {s}", .{ step, w.when(false) });
                return null;
            };
            if (l < w.opts.load_max) {
                w.say("-- quiet gate for {t} passed {s}: load {d:.2} < {d:.2} (waited {d} s)", .{ step, w.when(false), l, w.opts.load_max, waited });
                return null;
            }
            if (waited >= w.opts.quiet_wait_s) {
                w.say("QUIET GATE FAILED for {t} {s}: load {d:.2} after {d} s - {t} not started", .{ step, w.when(false), l, waited, step });
                return .not_quiet;
            }
            if (waited % 300 == 0) w.say("   (waiting for a quiet host before {t}: load {d:.2}, {s})", .{ step, l, w.when(false) });
            Io.sleep(w.io, .fromSeconds(20), .awake) catch {};
            waited += 20;
        }
    }
};

/// The whole window; its exit status.
pub fn run(gpa: Allocator, arena: Allocator, io: Io, opts: Options, s: suite_mod.Suite, environ: *const std.process.Environ.Map) !Exit {
    const self_exe = try std.process.executablePathAlloc(io, arena);
    var w: Window = .{ .gpa = gpa, .arena = arena, .io = io, .opts = opts, .environ = environ, .self_exe = self_exe, .suite = s };
    const alone = opts.base == null;
    var steps_text: std.ArrayList(u8) = .empty;
    for (opts.steps, 0..) |st, i| {
        if (i > 0) try steps_text.append(arena, ' ');
        try steps_text.appendSlice(arena, @tagName(st));
    }
    w.say("== perf_bench window {s}: tip {s} ({s}){s}{s}{s}, steps {s}, runs {d} + {d} collected, load {s}{s}", .{
        w.when(true),                                              opts.tip,                                            opts.tip_commit,
        if (alone) ", ALONE (no base, no verdict)" else ", base ", opts.base orelse "",                                 if (alone) "" else try std.fmt.allocPrint(arena, " ({s})", .{opts.base_commit orelse "?"}),
        steps_text.items,                                          opts.runs,                                           opts.memory_runs,
        w.loadText(),                                              if (opts.dry_run) " (DRY RUN: checks only)" else "",
    });
    const input = struct {
        fn f(win: *Window, comptime fmt: []const u8, args: anytype) Exit {
            win.say("INPUT CHECK FAILED: " ++ fmt, args);
            return .input;
        }
    }.f;

    if (w.stopFile()) |f| {
        w.say("STOP ({s}) present: not started", .{f});
        return .stopped;
    }
    // The hosts a pair is timed on (docs/performance.md, "The rules").
    const host_name = try hostName(arena, io);
    if (try hostProblem(arena, opts.verdict, opts.timing_hosts, host_name, TimingOs.host())) |p| {
        if (!opts.any_host) return input(&w, "{s}", .{p});
        w.say("check: --any-host - A MECHANISM RUN, never a published figure: {s}", .{p});
    }
    if (stepsProblem(opts.verdict, opts.steps)) |p| return input(&w, "{s}", .{p});
    if (opts.verdict == .instructions) w.say("check: an INSTRUCTION VERDICT on {s}: a job beside the builds, no quiet gate; instructions judged, time reported and never judged; memory judged on a Mac", .{host_name});
    if (!std.fs.path.isAbsolute(opts.out)) return input(&w, "--out={s}: name it by its absolute path", .{opts.out});

    // The consoles.
    const tip = switch (try checkConsole(arena, io, opts.tip, opts.tip_commit)) {
        .ok => |c| c,
        .problem => |p| return input(&w, "{s}", .{p}),
    };
    w.say("check: tip {s} OK: {s}{s}", .{ tip.dir, tip.build_info[0..@min(tip.build_info.len, 200)], try argsNote(arena, opts.tip_args) });
    // A console is timed on the OS its CPU target is for (lane costfast1).
    if (tip.os != TimingOs.host()) {
        if (!opts.any_host) return input(&w, "{s} is built for {s}, the {t} consoles' CPU; this host is {t}", .{ tip.dir, tip.os.model(), tip.os, TimingOs.host() });
        w.say("check: --any-host: {s} is built for {t}, timed on {t}", .{ tip.dir, tip.os, TimingOs.host() });
    }
    if (try consoleHostProblemFor(arena, tip, host_name, opts.verdict)) |p| {
        if (!opts.any_host) return input(&w, "{s}", .{p});
        w.say("check: --any-host: {s}", .{p});
    }
    // A byte copy built on a sibling (lane build435) says so.
    if (opts.verdict == .full) if (try copyNote(arena, tip, host_name)) |n| w.say("{s}", .{n});
    var base: ?Console = null;
    if (opts.base) |dir| {
        const commit = opts.base_commit orelse return input(&w, "--base needs --base-commit=<sha>", .{});
        base = switch (try checkConsole(arena, io, dir, commit)) {
            .ok => |c| c,
            .problem => |p| return input(&w, "{s}", .{p}),
        };
        w.say("check: base {s} OK: {s}", .{ base.?.dir, base.?.build_info[0..@min(base.?.build_info.len, 200)] });
        if (try consoleHostProblemFor(arena, base.?, host_name, opts.verdict)) |p| {
            if (!opts.any_host) return input(&w, "{s}", .{p});
            w.say("check: --any-host: {s}", .{p});
        }
        if (opts.verdict == .full) if (try copyNote(arena, base.?, host_name)) |n| w.say("{s}", .{n});
        if (try pairCheck(arena, tip, base.?, .{ .same_commit = opts.same_commit, .same_console = opts.same_console })) |p| return input(&w, "{s}", .{p});
        if (opts.same_console) w.say("check: --same-console: the tip ({s}) and the base ({s}) are ONE console's bytes ({s} {s}): this pair measures the harness - the tip's perf_bench drives both - never the console", .{ tip.commit, base.?.commit, tip.binary, tip.binary_sha256 });
        if (opts.verdict == .instructions) if (hostOf(tip.build_info)) |built| if (!sameHost(built, host_name))
            w.say("check: both consoles were built on {s} and are timed on {s}: byte copies of that build (their SHA256SUMS hold here)", .{ built, host_name });
        if (try pairKindNote(arena, tip, base.?, opts.same_commit, opts.same_console)) |n| w.say("{s}", .{n});
    }
    // The mirror's tree is the tip's: the pages it serves are the tip's.
    if (opts.tree_head) |path| {
        const head = Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(4096)) catch |err| return input(&w, "--tree-head={s}: {t}", .{ path, err });
        if (try treeHeadProblem(arena, head, opts.tip_commit, opts.tree_differs)) |p| return input(&w, "{s}", .{p});
        if (sameCommit(head, opts.tip_commit)) {
            w.say("check: the mirror's tree.head {s} is the tip", .{std.mem.trim(u8, head, " \t\r\n")});
        } else w.say("check: the mirror's tree.head {s} is NOT the tip {s}, measured anyway: {s}", .{ std.mem.trim(u8, head, " \t\r\n"), opts.tip_commit, opts.tree_differs.? });
    } else if (opts.tree_differs != null) return input(&w, "--tree-differs needs --tree-head=<file>", .{});
    const workloads = try selectedWorkloads(arena, s, opts.only);
    if (workloads.len == 0) return input(&w, "--only={s} selects no page of {s}", .{ opts.only orelse "", opts.suite_path });
    w.say("check: suite {s}: {d} workloads selected{s}{s}", .{ opts.suite_path, workloads.len, if (opts.only != null) " by --only=" else "", opts.only orelse "" });

    // A fresh OUT every window: an earlier run's records would be read as
    // this one's.
    if (Io.Dir.cwd().access(io, opts.out, .{})) |_| {
        if (!opts.move_aside) return input(&w, "{s} exists: an earlier run's records would be read as this window's - give it a fresh --out, or --out-exists=move-aside", .{opts.out});
        var sb: [32]u8 = undefined;
        const aside = try std.fmt.allocPrint(arena, "{s}.moved-{s}", .{ opts.out, utcStamp(&sb, w.nowS()) });
        try Io.Dir.cwd().rename(opts.out, Io.Dir.cwd(), aside, io);
        w.say("check: {s} existed: moved aside to {s}", .{ opts.out, aside });
    } else |_| {}
    try Io.Dir.cwd().createDirPath(io, opts.out);
    var keep_out = !opts.dry_run;
    defer if (!keep_out) Io.Dir.cwd().deleteTree(io, opts.out) catch {};
    const log_path = try std.fs.path.join(arena, &.{ opts.out, "window.log" });
    w.log = try Io.Dir.cwd().createFile(io, log_path, .{ .exclusive = true });
    defer if (w.log) |f| f.close(io);

    // The pins, and what the window is.
    const pins_dir = try std.fs.path.join(arena, &.{ opts.out, "pins" });
    try Io.Dir.cwd().createDirPath(io, pins_dir);
    var ub: [32]u8 = undefined;
    const installed = try arena.dupe(u8, utcStamp(&ub, w.nowS()));
    var pin_args: std.ArrayList([]const u8) = .empty;
    var sides: std.ArrayList(engines.Pin) = .empty;
    for ([_]struct { engines.Name, ?Console }{ .{ .crane, tip }, .{ .crane_base, base } }) |side| {
        const c = side[1] orelse continue;
        const path = try std.fs.path.join(arena, &.{ pins_dir, try std.fmt.allocPrint(arena, "{t}.pin", .{side[0]}) });
        const text = try pinText(arena, side[0], c, installed, if (side[0] == .crane) opts.tip_args else null);
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = text });
        try pin_args.append(arena, try std.fmt.allocPrint(arena, "--pin={s}", .{path}));
        try sides.append(arena, try engines.parsePin(arena, text));
    }
    {
        var text: Io.Writer.Allocating = .init(arena);
        try text.writer.print("tip={s} {s}\nbase={s} {s}\nsteps={s}\nruns={d}\nmemory_runs={d}\nround={d}\nsuite={s}\nonly={s}\ntree_head={s}\ntree_differs={s}\nhost={s}\n{s}{s}", .{
            tip.dir, tip.commit, if (base) |b| b.dir else "(alone)", if (base) |b| b.commit else "", steps_text.items, opts.runs, opts.memory_runs, opts.round, opts.suite_path, opts.only orelse "", opts.tree_head orelse "", opts.tree_differs orelse "", host_name, try windowTail(arena, opts, workloads, tip.os), try tipArgsLine(arena, opts.tip_args),
        });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(arena, &.{ opts.out, "WINDOW" }), .data = text.written() });
    }

    // perf_bench check: the pins, and one page launched in each console.
    {
        var args: std.ArrayList([]const u8) = .empty;
        try args.appendSlice(arena, &.{ "check", try std.fmt.allocPrint(arena, "--suite={s}", .{opts.suite_path}), try std.fmt.allocPrint(arena, "--root={s}", .{opts.root}), try std.fmt.allocPrint(arena, "--check-timeout-s={d}", .{opts.check_timeout_s}) });
        try args.appendSlice(arena, pin_args.items);
        if (opts.same_commit) try args.append(arena, "--same-commit");
        for (opts.stop_files) |f| try args.append(arena, try std.fmt.allocPrint(arena, "--stop-file={s}", .{f}));
        const rc = try w.child(args.items, try std.fs.path.join(arena, &.{ opts.out, "check.log" }), null, true);
        if (rc == 3) {
            w.say("STOP during perf_bench check: not started", .{});
            return .stopped;
        }
        if (rc != 0) return input(&w, "perf_bench check exited {d} (its output above)", .{rc});
    }
    if (opts.dry_run) {
        w.say("== checks passed {s} (DRY RUN: nothing measured, {s} removed)", .{ w.when(false), opts.out });
        return .within;
    }
    keep_out = true;

    w.say("WINDOW START {s}: tip {s} ({s}), base {s}{s}; out {s}{s}{s}", .{
        w.when(true), tip.dir, tip.commit, if (base) |b| b.dir else "(alone)", if (base) |b| try std.fmt.allocPrint(arena, " ({s})", .{b.commit}) else "", opts.out, if (opts.tree_differs != null) "; tree differs: " else "", opts.tree_differs orelse "",
    });
    const ended = struct {
        fn f(win: *Window, out: []const u8, code: Exit) Exit {
            win.say("WINDOW END {s} -> {s}: exit {d} ({t})", .{ win.when(true), out, @backingInt(code), code });
            return code;
        }
    }.f;
    var have_default = false;
    var have_memory = false;
    var have_pressure = false;
    var memory_records: []const journal.Record = &.{};
    var default_records: []const journal.Record = &.{};
    // --steps naming P: a full pressure pass, where the steps put it (the
    // base-vs-base proof, a re-measure). Otherwise P runs on demand, before
    // the verdict, for just the pages it is needed for ([ruling mempress1-3]).
    const forced_pressure = for (opts.steps) |st| {
        if (st == .P) break true;
    } else false;
    for (opts.steps) |step| {
        if (w.stopFile()) |f| {
            w.say("STOP ({s}) before {t}", .{ f, step });
            return ended(&w, opts.out, .stopped);
        }
        switch (step) {
            .D, .M, .P => {
                const kind: PassKind = switch (step) {
                    .D => .default,
                    .M => .memory,
                    .P => .pressure,
                    .C => unreachable,
                };
                switch (try w.runPass(kind, step, opts.only, workloads, pin_args.items, sides.items)) {
                    .end => |code| return ended(&w, opts.out, code),
                    .ok => |records| switch (kind) {
                        .default => {
                            have_default = true;
                            default_records = records;
                        },
                        .memory => {
                            have_memory = true;
                            memory_records = records;
                        },
                        .pressure => have_pressure = true,
                    },
                }
            },
            .C => {
                if (alone) {
                    w.say("== C: ALONE - one console, no pair: no verdict (the journals are in {s})", .{opts.out});
                    continue;
                }
                // The pressure pass on demand ([ruling mempress1-3]): rule (b)
                // is only a clearing rule, so it runs only for the pages whose
                // memory figures are over the bar and not cleared by (a).
                if (have_memory and !have_pressure and !forced_pressure) {
                    const plan = try onDemandPressure(arena, memory_records, cost.default_bar);
                    if (plan.pages.len == 0) {
                        w.say("== P: not needed - no memory figure is over the bar and left uncleared by rule (a)", .{});
                    } else {
                        const only = try onlyOf(arena, plan.pages);
                        w.say("== P on demand {s}: {d} page(s), {s} - the memory pass's figures over the bar that rule (a) does not clear:", .{ w.when(false), plan.pages.len, only });
                        for (plan.triggers) |t| w.say("   {s} {t} {d:.3} ({s})", .{ t.workload, t.measure, t.ratio, t.page });
                        const p_workloads = try selectedWorkloads(arena, s, only);
                        switch (try w.runPass(.pressure, .P, only, p_workloads, pin_args.items, sides.items)) {
                            .end => |code| return ended(&w, opts.out, code),
                            .ok => have_pressure = true,
                        }
                    }
                }
                // The near-bar second read (lane nearbar1, [ruling nearbar1-1]):
                // the pages of the default pass's rows over the bar by at most
                // 1.065, timed
                // again at the full launch count, before the verdict reads them.
                var have_second = false;
                if (have_default) {
                    const plan = try nearBarPlanFor(arena, default_records, opts.verdict);
                    if (plan.rows.len > 0) {
                        const only = try onlyOf(arena, plan.pages);
                        w.say("== SECOND READ {s}: {d} row(s) over the bar by at most {d:.3}, are read again - {s}, {d} launches a side (--launches=full), the verdict reads them over only if this read is over too:", .{ w.when(false), plan.rows.len, cost.nearBarLimit(cost.default_bar), only, opts.runs });
                        for (plan.rows) |r| w.say("   {s} {t} {d:.3} ({s})", .{ r.workload, r.measure, r.ratio, r.page });
                        const second_workloads = try selectedWorkloads(arena, s, only);
                        switch (try w.runPart(.default, .D, only, second_workloads, pin_args.items, sides.items, 0, opts.runs, try std.fs.path.join(arena, &.{ opts.out, "second" }))) {
                            .end => |code| return ended(&w, opts.out, code),
                            .ok => have_second = true,
                        }
                    }
                }
                const args = (try costArgsFor(arena, opts.out, have_default, have_memory, have_pressure, have_second, opts.verdict)) orelse {
                    w.say("== C: no complete pass in this window: no verdict", .{});
                    return ended(&w, opts.out, .incomplete);
                };
                w.say("==== THE VERDICT {s}: perf_bench cost, the tip (crane) against the base (crane_base){s}{s}{s}", .{
                    w.when(false),
                    if (!have_default) " - NO DEFAULT PASS: memory only, time and instructions not judged" else if (have_memory) "" else " - NO MEMORY PASS: memory not judged",
                    if (have_pressure) "; rule (b) reads the pressure pass" else "",
                    try argsNote(arena, opts.tip_args),
                });
                const rc = try w.child(args, try std.fs.path.join(arena, &.{ opts.out, "cost-tip-vs-base.txt" }), null, true);
                w.say("==== cost exit status {d} (1 = a row is over the bar and not cleared; the VERDICT line above is the pair's)", .{rc});
                switch (rc) {
                    0 => {},
                    1 => return ended(&w, opts.out, .over),
                    else => return ended(&w, opts.out, .incomplete),
                }
            },
        }
    }
    return ended(&w, opts.out, .within);
}

/// Why a row is not clear, as the log says it.
pub fn unclearText(u: cost.Unclear) []const u8 {
    return switch (u) {
        .not_within => "not within the bar",
        .two_levels => "two levels",
        .near_bar => "above half the bar",
        .wide => "launches more than 5% apart",
    };
}

/// The on-demand pressure pass ([ruling mempress1-3]): the pages whose
/// memory-pass figures are over the bar and not cleared by rule (a), and
/// those figures. Rule (b) is only a clearing rule, so a window whose
/// memory figures are all within the bar or cleared by (a) runs no pressure
/// pass, and one that needs it runs it for just those pages.
pub fn onDemandPressure(arena: Allocator, memory_records: []const journal.Record, bar: f64) !struct { pages: []const []const u8, triggers: []const cost.Trigger } {
    const pass = cost.passOf(arena, memory_records) catch |err| switch (err) {
        error.OutOfMemory => return err,
        // No pair to judge (the window says why elsewhere).
        else => return .{ .pages = &.{}, .triggers = &.{} },
    };
    const triggers = try cost.pressureTriggers(arena, &pass, bar);
    return .{ .pages = try cost.triggerPages(arena, triggers), .triggers = triggers };
}

/// The verdict's command, `perf_bench cost` over the window's whole passes:
/// the default pass with the memory pass, either alone, and the pressure
/// pass beside them where it ran; null when the window has neither D nor M.
/// The memory pass alone (--steps=M,C: a base-vs-base memory pass, the
/// 15-launch re-measure of one page) gets the memory verdict, time and
/// instructions not judged (main, 2026-11-30: a whole memory pass with no
/// default pass still gives the memory verdict).
pub fn costArgs(arena: Allocator, out: []const u8, have_default: bool, have_memory: bool, have_pressure: bool) Allocator.Error!?[]const []const u8 {
    return costArgsWith(arena, out, have_default, have_memory, have_pressure, false);
}

/// `costArgs`, and the near-bar second read's pass (`<out>/second`) where
/// the window ran one: the verdict reads it for the rows it was run for
/// (cost.Options.second).
pub fn costArgsWith(arena: Allocator, out: []const u8, have_default: bool, have_memory: bool, have_pressure: bool, have_second: bool) Allocator.Error!?[]const []const u8 {
    if (!have_default and !have_memory) return null;
    var args: std.ArrayList([]const u8) = .empty;
    try args.append(arena, "cost");
    if (have_default) try args.append(arena, try std.fmt.allocPrint(arena, "--default={s}/default", .{out}));
    if (have_memory) try args.append(arena, try std.fmt.allocPrint(arena, "--memory={s}/memory", .{out}));
    if (have_pressure) try args.append(arena, try std.fmt.allocPrint(arena, "--pressure={s}/pressure", .{out}));
    if (have_second and have_default) try args.append(arena, try std.fmt.allocPrint(arena, "--second={s}/second", .{out}));
    return args.items;
}

/// `costArgsWith` for a window of `verdict`: an instruction verdict's cost
/// judges instructions alone (`--judge=instructions`).
pub fn costArgsFor(arena: Allocator, out: []const u8, have_default: bool, have_memory: bool, have_pressure: bool, have_second: bool, verdict: Verdict) Allocator.Error!?[]const []const u8 {
    const base = (try costArgsWith(arena, out, have_default, have_memory, have_pressure, have_second)) orelse return null;
    if (verdict == .full) return base;
    var args: std.ArrayList([]const u8) = .empty;
    try args.appendSlice(arena, base);
    try args.append(arena, "--judge=instructions");
    return args.items;
}

/// The rows of the default pass that are read a second time, with their
/// pages (cost.nearBarRows): none when the pass has no pair to judge (the
/// window says why elsewhere).
pub fn nearBarPlan(arena: Allocator, default_records: []const journal.Record) !NearBarPlan {
    return nearBarPlanFor(arena, default_records, .full);
}

/// The rows a second read takes, and their pages.
pub const NearBarPlan = struct { rows: []const cost.SecondRow, pages: []const []const u8 };

/// `nearBarPlan` for a window of `verdict`: an instruction verdict reads its
/// instruction rows a second time, never its time rows.
pub fn nearBarPlanFor(arena: Allocator, default_records: []const journal.Record, verdict: Verdict) !NearBarPlan {
    const pass = cost.passOf(arena, default_records) catch |err| switch (err) {
        error.OutOfMemory => return err,
        else => return .{ .rows = &.{}, .pages = &.{} },
    };
    const rows = try cost.nearBarRowsFor(arena, &pass, cost.default_bar, verdict == .full);
    return .{ .rows = rows, .pages = try cost.nearBarPages(arena, rows) };
}

/// The pressure pass's --only for `pages`: comma-separated (runner.pageSelected).
pub fn onlyOf(arena: Allocator, pages: []const []const u8) Allocator.Error![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    for (pages, 0..) |p, i| {
        if (i > 0) try out.append(arena, ',');
        try out.appendSlice(arena, p);
    }
    return out.items;
}

// ---------------------------------------------------------------------------
// The shared window ([ruling tools3-1], lane tools3, 2026-11-30): one base
// console and the tips of several lanes that wait on chat.local with the
// same base, in ONE run per pass - every launch interleaved, page by page and
// run by run, in the balanced order (runner.Order.balanced) - and for each
// lane an out of its own that is exactly a pair window's: its WINDOW, its
// window.log ending in its own WINDOW END line, its journals (the base's
// records and its tip's, byte for byte) and `perf_bench cost` over them in
// cost-tip-vs-base.txt. merge_gate reads a member's out as it reads a pair's.
//
//   perf_bench window --group=<file> --group-out=<dir> [--dry-run]
//   perf_bench window --group-plan=<file>
//
// The group file has one line per member, the head first: its owner, its
// mirror and its own queued command (`<perf_bench> window --tip=...`), TAB-
// separated. `--group-plan` checks every member against the head and prints
// `join <owner>` or `no <owner>: <reason>`; the window queue's keeper runs
// it and groups only the members that join.

/// The most tips a shared window measures ([ruling tools3-1]: about 2.5 h).
pub const max_members = 4;

/// A window's options from its words (`--key=value` and flags, the words
/// after `window`): the single window's command line and each member's.
/// `strict`: an unknown option is a problem (a member's command).
pub const ParsedOptions = union(enum) { ok: Options, problem: []const u8 };

const option_keys = [_][]const u8{
    "tip",       "tip-commit",   "base",      "base-commit", "alone",        "out",          "out-exists",
    "tree-head", "tree-differs", "steps",     "runs",        "memory-runs",  "round",        "suite",
    "root",      "only",         "stop-file", "load-max",    "quiet-wait-s", "max-timeouts", "check-timeout-s",
    "any-host",  "same-commit",  "dry-run",   "launches",    "verdict",      "tip-args",     "same-console",
};

pub fn parseOptions(arena: Allocator, words: []const []const u8, strict: bool) Allocator.Error!ParsedOptions {
    const bad = struct {
        fn f(a: Allocator, comptime fmt: []const u8, args: anytype) Allocator.Error!ParsedOptions {
            return .{ .problem = try std.fmt.allocPrint(a, fmt, args) };
        }
    }.f;
    var keys: std.ArrayList([]const u8) = .empty;
    var values: std.ArrayList([]const u8) = .empty;
    for (words) |word| {
        if (!std.mem.startsWith(u8, word, "--")) {
            if (strict) return bad(arena, "{s}: not an option of perf_bench window", .{word});
            continue;
        }
        const eq = std.mem.indexOfScalar(u8, word, '=');
        const key = word[2 .. eq orelse word.len];
        if (strict) for (option_keys) |k| {
            if (std.mem.eql(u8, k, key)) break;
        } else return bad(arena, "--{s}: not an option of perf_bench window", .{key});
        try keys.append(arena, key);
        try values.append(arena, if (eq) |e| word[e + 1 ..] else "");
    }
    const get = struct {
        fn f(ks: []const []const u8, vs: []const []const u8, key: []const u8) ?[]const u8 {
            var i = ks.len;
            while (i > 0) {
                i -= 1;
                if (std.mem.eql(u8, ks[i], key)) return vs[i];
            }
            return null;
        }
    }.f;
    const k = keys.items;
    const v = values.items;
    var stop_files: std.ArrayList([]const u8) = .empty;
    for (k, v) |key, value| if (std.mem.eql(u8, key, "stop-file")) try stop_files.append(arena, value);
    const steps = parseSteps(arena, get(k, v, "steps") orelse "D,M,C") catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return bad(arena, "--steps: {t} (D, M, P and C, comma-separated)", .{err}),
    };
    const out_exists = get(k, v, "out-exists") orelse "refuse";
    const move_aside = if (std.mem.eql(u8, out_exists, "move-aside")) true else if (std.mem.eql(u8, out_exists, "refuse")) false else return bad(arena, "--out-exists={s}: refuse or move-aside", .{out_exists});
    const alone = get(k, v, "alone") != null;
    if (alone and get(k, v, "base") != null) return bad(arena, "--alone and --base: one or the other", .{});
    if (get(k, v, "same-console") != null and get(k, v, "same-commit") != null) return bad(arena, "--same-console and --same-commit name two kinds of pair; give one", .{});
    if (!alone and get(k, v, "base") == null) return bad(arena, "--base=<console dir> --base-commit=<sha> is required (or --alone: the tip by itself, no verdict)", .{});
    inline for (.{ "tip", "tip-commit", "out" }) |need| {
        if (get(k, v, need) == null) return bad(arena, "--" ++ need ++ " is required", .{});
    }
    const Num = struct {
        fn of(comptime T: type, ks: []const []const u8, vs: []const []const u8, key: []const u8, default: T) ?T {
            var i = ks.len;
            while (i > 0) {
                i -= 1;
                if (std.mem.eql(u8, ks[i], key)) return std.fmt.parseInt(T, vs[i], 10) catch null;
            }
            return default;
        }
    };
    const runs = Num.of(u32, k, v, "runs", 7) orelse return bad(arena, "--runs is not a number", .{});
    const memory_runs = Num.of(u32, k, v, "memory-runs", 9) orelse return bad(arena, "--memory-runs is not a number", .{});
    const round = Num.of(u32, k, v, "round", 10) orelse return bad(arena, "--round is not a number", .{});
    const quiet_wait_s = Num.of(u32, k, v, "quiet-wait-s", 3600) orelse return bad(arena, "--quiet-wait-s is not a number", .{});
    const max_timeouts = Num.of(u32, k, v, "max-timeouts", 3) orelse return bad(arena, "--max-timeouts is not a number", .{});
    const check_timeout_s = Num.of(u32, k, v, "check-timeout-s", runner.check_page.timeout_s) orelse return bad(arena, "--check-timeout-s is not a number", .{});
    const verdict_text = get(k, v, "verdict") orelse "full";
    const verdict = std.meta.stringToEnum(Verdict, verdict_text) orelse return bad(arena, "--verdict={s}: full or instructions", .{verdict_text});
    // An instruction verdict runs seven launches a side (the user's approval
    // of 2026-12-10), unless --launches says otherwise.
    const launches = get(k, v, "launches") orelse if (verdict == .instructions) "full" else "adaptive";
    const adaptive = if (std.mem.eql(u8, launches, "adaptive")) true else if (std.mem.eql(u8, launches, "full")) false else return bad(arena, "--launches={s}: adaptive or full", .{launches});
    const load_text = get(k, v, "load-max") orelse "3";
    const load_max = std.fmt.parseFloat(f64, load_text) catch return bad(arena, "--load-max={s} is not a number", .{load_text});
    return .{ .ok = .{
        .tip = get(k, v, "tip").?,
        .tip_commit = get(k, v, "tip-commit").?,
        .tip_args = get(k, v, "tip-args"),
        .base = get(k, v, "base"),
        .base_commit = get(k, v, "base-commit"),
        .out = get(k, v, "out").?,
        .move_aside = move_aside,
        .tree_head = get(k, v, "tree-head"),
        .tree_differs = get(k, v, "tree-differs"),
        .steps = steps,
        .runs = runs,
        .memory_runs = memory_runs,
        .round = round,
        .suite_path = get(k, v, "suite") orelse "tests/perf/suite.json",
        .root = get(k, v, "root") orelse "tests/perf",
        .only = get(k, v, "only"),
        .stop_files = stop_files.items,
        .load_max = load_max,
        .quiet_wait_s = quiet_wait_s,
        .max_timeouts = max_timeouts,
        .check_timeout_s = check_timeout_s,
        .any_host = get(k, v, "any-host") != null,
        .same_commit = get(k, v, "same-commit") != null,
        .same_console = get(k, v, "same-console") != null,
        .dry_run = get(k, v, "dry-run") != null,
        .adaptive = adaptive,
        .verdict = verdict,
    } };
}

/// One lane in a shared window: its own window command, parsed.
pub const Member = struct {
    owner: []const u8,
    /// Its mirror (~/crane-work/<owner>): a relative --tree-head or
    /// --stop-file of its command is its mirror's.
    mirror: []const u8,
    opts: Options,
};

/// A group file's line: a member, or why its line is not one.
pub const MemberLine = union(enum) { ok: Member, problem: struct { owner: []const u8, why: []const u8 } };

/// The group file (`<owner>\t<mirror>\t<command>` per line, the head first).
pub fn parseGroupFile(arena: Allocator, text: []const u8) Allocator.Error![]const MemberLine {
    var out: std.ArrayList(MemberLine) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \r");
        if (line.len == 0 or line[0] == '#') continue;
        var fields = std.mem.splitScalar(u8, line, '\t');
        const owner = std.mem.trim(u8, fields.next() orelse "", " ");
        const mirror = std.mem.trim(u8, fields.next() orelse "", " ");
        const command = fields.rest();
        const problem = struct {
            fn f(a: Allocator, o: []const u8, comptime fmt: []const u8, args: anytype) Allocator.Error!MemberLine {
                return .{ .problem = .{ .owner = o, .why = try std.fmt.allocPrint(a, fmt, args) } };
            }
        }.f;
        if (owner.len == 0 or mirror.len == 0 or command.len == 0) {
            try out.append(arena, try problem(arena, if (owner.len > 0) owner else "?", "the group file's line is not <owner> TAB <mirror> TAB <command>: {s}", .{line}));
            continue;
        }
        var words: std.ArrayList([]const u8) = .empty;
        var it = std.mem.tokenizeAny(u8, command, " \t");
        while (it.next()) |word| try words.append(arena, word);
        if (words.items.len < 2 or !std.mem.eql(u8, words.items[1], "window") or !std.mem.endsWith(u8, words.items[0], "perf_bench")) {
            try out.append(arena, try problem(arena, owner, "its command is not one `<perf_bench> window ...`: {s}", .{command}));
            continue;
        }
        switch (try parseOptions(arena, words.items[2..], true)) {
            .ok => |o| try out.append(arena, .{ .ok = .{ .owner = owner, .mirror = mirror, .opts = o } }),
            .problem => |p| try out.append(arena, try problem(arena, owner, "{s}", .{p})),
        }
    }
    return out.items;
}

/// A path of a member's command: an absolute one as it is, a relative one in
/// its mirror.
pub fn inMirror(arena: Allocator, mirror: []const u8, path: []const u8) Allocator.Error![]const u8 {
    if (std.fs.path.isAbsolute(path)) return path;
    return std.fs.path.join(arena, &.{ mirror, path });
}

/// What keeps `m`'s options from the head's window, or null: one base
/// commit, and the same passes over the same pages (v1: the same --only).
pub fn optionsProblem(arena: Allocator, head: Options, m: Options) Allocator.Error!?[]const u8 {
    const hb = head.base_commit orelse "";
    const mb = m.base_commit orelse return "it runs --alone: no base to share";
    if (!sameCommit(hb, mb)) return try std.fmt.allocPrint(arena, "its base is {s}, the head's {s}", .{ mb, hb });
    if (!std.mem.eql(Step, head.steps, m.steps)) return "its --steps differ from the head's";
    if (head.runs != m.runs or head.memory_runs != m.memory_runs) return try std.fmt.allocPrint(arena, "its runs ({d} + {d}) differ from the head's ({d} + {d})", .{ m.runs, m.memory_runs, head.runs, head.memory_runs });
    if (head.round != m.round) return "its --round differs from the head's";
    if (!std.mem.eql(u8, head.suite_path, m.suite_path) or !std.mem.eql(u8, head.root, m.root)) return "its --suite or --root differs from the head's";
    if (head.same_console != m.same_console) return "--same-console on one side only";
    if (!std.mem.eql(u8, head.only orelse "", m.only orelse "")) return try std.fmt.allocPrint(arena, "its --only ({s}) differs from the head's ({s}): v1 shares a window only over the same pages", .{ m.only orelse "every page", head.only orelse "every page" });
    if (head.same_commit != m.same_commit) return "--same-commit on one side only";
    if (head.adaptive != m.adaptive) return "its --launches differ from the head's";
    if (head.verdict != m.verdict) return try std.fmt.allocPrint(arena, "its --verdict ({t}) differs from the head's ({t})", .{ m.verdict, head.verdict });
    return null;
}

/// SHA-256 over what measures: the pages served (`tests/perf/**`) and the
/// tool (`tools/perf_bench/**.zig`) in `mirror`, each file's path and bytes,
/// in path order. A shared window serves the head's pages and runs the
/// head's perf_bench, so a member whose hash differs runs alone.
pub fn instrumentHash(gpa: Allocator, io: Io, mirror: []const u8) ![64]u8 {
    var arena_state: std.heap.ArenaAllocator = .init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var paths: std.ArrayList([]const u8) = .empty;
    var root = try Io.Dir.cwd().openDir(io, mirror, .{});
    defer root.close(io);
    for ([_]struct { []const u8, ?[]const u8 }{ .{ "tests/perf", null }, .{ "tools/perf_bench", ".zig" } }) |part| {
        var dir = root.openDir(io, part[0], .{ .iterate = true }) catch |err| switch (err) {
            error.FileNotFound => continue,
            else => return err,
        };
        defer dir.close(io);
        var walker = try dir.walk(arena);
        defer walker.deinit();
        while (try walker.next(io)) |e| {
            if (e.kind != .file) continue;
            if (part[1]) |ext| if (!std.mem.endsWith(u8, e.basename, ext)) continue;
            try paths.append(arena, try std.fmt.allocPrint(arena, "{s}/{s}", .{ part[0], e.path }));
        }
    }
    std.mem.sort([]const u8, paths.items, {}, struct {
        fn lt(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.order(u8, a, b) == .lt;
        }
    }.lt);
    var hasher = std.crypto.hash.sha2.Sha256.init(.{});
    for (paths.items) |p| {
        const bytes = try root.readFileAlloc(io, p, arena, .limited(256 << 20));
        var len: [8]u8 = undefined;
        std.mem.writeInt(u64, &len, bytes.len, .little);
        hasher.update(p);
        hasher.update(&.{0});
        hasher.update(&len);
        hasher.update(bytes);
    }
    var digest: [32]u8 = undefined;
    hasher.final(&digest);
    return std.fmt.bytesToHex(digest, .lower);
}

/// A checked member: its tip console, and its tree.head and stop files in
/// its mirror.
pub const Joined = struct {
    member: Member,
    tip: Console,
    tree_head: ?[]const u8,
    stop_files: []const []const u8,
};

/// What keeps member `m` out of the head's window, or null (then `joined`
/// holds it checked). `base` is the head's base console; `head_hash` the
/// head's instrument hash; `earlier`, the members already in.
pub fn memberProblem(arena: Allocator, io: Io, head: Member, head_hash: [64]u8, base: Console, earlier: []const Joined, m: Member, joined: *Joined) !?[]const u8 {
    if (try optionsProblem(arena, head.opts, m.opts)) |p| return p;
    const tip = switch (try checkConsole(arena, io, m.opts.tip, m.opts.tip_commit)) {
        .ok => |c| c,
        .problem => |p| return p,
    };
    if (try pairCheck(arena, tip, base, .{ .same_commit = m.opts.same_commit, .same_console = m.opts.same_console })) |p| return p;
    // The base names the host it was built on, so the tip must name it too
    // (`pairProblem` compares the two; the window checks the base's).
    if (hostOf(base.build_info)) |bh| if (hostOf(tip.build_info) == null)
        return try std.fmt.allocPrint(arena, "{s}/BUILD_INFO names no host=<name>, and the base was built on {s}: a pair's consoles are built on one host", .{ tip.dir, bh });
    for (earlier) |e| {
        // One console dir is one tip: another configuration (--tip-args) runs
        // a byte copy of it (runner.pinOf tells pins apart by binary).
        if (sameTipConsole(e.tip.dir, tip.dir)) return try std.fmt.allocPrint(arena, "its tip console {s} is {s}'s too (another configuration runs a byte copy of the dir: a record names its pin by its binary)", .{ tip.dir, e.member.owner });
        if (std.mem.eql(u8, e.member.owner, m.owner)) return "its owner is in the group already";
        if (std.mem.eql(u8, e.member.opts.out, m.opts.out)) return try std.fmt.allocPrint(arena, "its --out {s} is {s}'s too", .{ m.opts.out, e.member.owner });
    }
    if (!std.fs.path.isAbsolute(m.opts.out)) return try std.fmt.allocPrint(arena, "--out={s}: name it by its absolute path", .{m.opts.out});
    if (!m.opts.move_aside) {
        if (Io.Dir.cwd().access(io, m.opts.out, .{})) |_| {
            return try std.fmt.allocPrint(arena, "{s} exists: an earlier run's records would be read as this window's", .{m.opts.out});
        } else |_| {}
    }
    var tree_head: ?[]const u8 = null;
    if (m.opts.tree_head) |rel| {
        const path = try inMirror(arena, m.mirror, rel);
        const text = Io.Dir.cwd().readFileAlloc(io, path, arena, .limited(4096)) catch |err| return try std.fmt.allocPrint(arena, "--tree-head={s}: {t}", .{ path, err });
        if (try treeHeadProblem(arena, text, m.opts.tip_commit, m.opts.tree_differs)) |p| return p;
        tree_head = path;
    } else if (m.opts.tree_differs != null) return "--tree-differs needs --tree-head=<file>";
    const hash = instrumentHash(arena, io, m.mirror) catch |err| return try std.fmt.allocPrint(arena, "its mirror {s}: {t}", .{ m.mirror, err });
    if (!std.mem.eql(u8, &hash, &head_hash)) return try std.fmt.allocPrint(arena, "its mirror's tests/perf or tools/perf_bench differ from the head's (instrument {s}, the head's {s}): the head's pages and tool would measure it", .{ hash[0..12], head_hash[0..12] });
    var stops: std.ArrayList([]const u8) = .empty;
    for (m.opts.stop_files) |f| try stops.append(arena, try inMirror(arena, m.mirror, f));
    joined.* = .{ .member = m, .tip = tip, .tree_head = tree_head, .stop_files = stops.items };
    return null;
}

/// One member's place in a plan.
pub const Plan = struct { owner: []const u8, problem: ?[]const u8 };

/// The group as the head would run it: the head's base checked, then each
/// line checked against the head, in order, at most `max_members` joining.
/// A head that cannot run makes every line `no` (the keeper then runs the
/// head's own command alone, which says why).
pub fn planGroup(arena: Allocator, io: Io, lines: []const MemberLine, joined_out: *std.ArrayList(Joined)) ![]const Plan {
    var out: std.ArrayList(Plan) = .empty;
    if (lines.len == 0) return out.items;
    const head = switch (lines[0]) {
        .ok => |m| m,
        .problem => |p| {
            for (lines) |l| try out.append(arena, .{ .owner = ownerOf(l), .problem = try std.fmt.allocPrint(arena, "the head's line: {s}", .{p.why}) });
            return out.items;
        },
    };
    const head_problem: ?[]const u8 = blk: {
        const base_dir = head.opts.base orelse break :blk "the head runs --alone: no base";
        const base = switch (try checkConsole(arena, io, base_dir, head.opts.base_commit orelse "")) {
            .ok => |c| c,
            .problem => |p| break :blk p,
        };
        const hash = instrumentHash(arena, io, head.mirror) catch |err| break :blk try std.fmt.allocPrint(arena, "the head's mirror {s}: {t}", .{ head.mirror, err });
        for (lines) |l| {
            const m = switch (l) {
                .ok => |m| m,
                .problem => |p| {
                    try out.append(arena, .{ .owner = p.owner, .problem = p.why });
                    continue;
                },
            };
            if (joined_out.items.len >= max_members) {
                try out.append(arena, .{ .owner = m.owner, .problem = try std.fmt.allocPrint(arena, "the group is full ({d} tips)", .{max_members}) });
                continue;
            }
            var j: Joined = undefined;
            if (try memberProblem(arena, io, head, hash, base, joined_out.items, m, &j)) |p| {
                // The head must run: a group without it is no group.
                if (joined_out.items.len == 0) break :blk try std.fmt.allocPrint(arena, "the head: {s}", .{p});
                try out.append(arena, .{ .owner = m.owner, .problem = p });
                continue;
            }
            try joined_out.append(arena, j);
            try out.append(arena, .{ .owner = m.owner, .problem = null });
        }
        break :blk null;
    };
    if (head_problem) |hp| {
        out.clearRetainingCapacity();
        joined_out.clearRetainingCapacity();
        for (lines) |l| try out.append(arena, .{ .owner = ownerOf(l), .problem = hp });
    }
    return out.items;
}

fn ownerOf(l: MemberLine) []const u8 {
    return switch (l) {
        .ok => |m| m.owner,
        .problem => |p| p.owner,
    };
}

/// `--group-plan`'s lines: `join <owner>` or `no <owner>: <reason>`.
pub fn writePlan(w: *Io.Writer, p: []const Plan) Io.Writer.Error!void {
    for (p) |e| if (e.problem) |why| try w.print("no {s}: {s}\n", .{ e.owner, why }) else try w.print("join {s}\n", .{e.owner});
}

/// The lines of a shared pass's journal that are the base's and member
/// `tip`'s (each kept byte for byte): the journal a pair window of that tip
/// would have written.
pub fn projectJournal(arena: Allocator, text: []const u8, pins: []const engines.Pin, keep: []const usize) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) continue;
        const r = try journal.parseLine(arena, line);
        const at = runner.pinOf(pins, r) orelse continue;
        if (std.mem.indexOfScalar(usize, keep, at) == null) continue;
        try out.appendSlice(arena, raw);
        try out.append(arena, '\n');
    }
    return out.items;
}

/// The records of `records` whose pin is in `keep`.
pub fn recordsOf(arena: Allocator, records: []const journal.Record, pins: []const engines.Pin, keep: []const usize) Allocator.Error![]const journal.Record {
    var out: std.ArrayList(journal.Record) = .empty;
    for (records) |r| {
        const at = runner.pinOf(pins, r) orelse continue;
        if (std.mem.indexOfScalar(usize, keep, at) != null) try out.append(arena, r);
    }
    return out.items;
}

/// A member's WINDOW: a pair window's lines - the ones merge_gate reads,
/// `tip=<dir> <commit>`, `base=<dir> <commit>` and `only=`, among them - and
/// what group it ran in.
pub fn memberWindowText(arena: Allocator, j: Joined, base: Console, steps_text: []const u8, group_out: []const u8, members: usize, index: usize, host: []const u8, workloads: []const []const u8) Allocator.Error![]const u8 {
    const o = j.member.opts;
    return std.fmt.allocPrint(arena, "tip={s} {s}\nbase={s} {s}\nsteps={s}\nruns={d}\nmemory_runs={d}\nround={d}\nsuite={s}\nonly={s}\ntree_head={s}\ntree_differs={s}\nhost={s}\nshared={s}\nmembers={d}\nmember={d} {s}\n{s}{s}", .{
        j.tip.dir, j.tip.commit, base.dir, base.commit, steps_text, o.runs, o.memory_runs, o.round, o.suite_path, o.only orelse "", j.tree_head orelse "", o.tree_differs orelse "", host, group_out, members, index + 1, j.member.owner, try windowTail(arena, o, workloads, j.tip.os), try tipArgsLine(arena, o.tip_args),
    });
}

/// The WINDOW line of a tip run with `--tip-args` (none without): what a
/// reader - and merge_gate - needs to read its rows as another
/// configuration's, never the tip's regression.
pub fn tipArgsLine(arena: Allocator, args: ?[]const u8) Allocator.Error![]const u8 {
    const flags = args orelse return "";
    return std.fmt.allocPrint(arena, "tip_args={s}\nconfiguration=the tip run with tip_args: its rows are that configuration's cost against the base, not a change of the tip\n", .{flags});
}

/// The WINDOW lines lane costfast1 added, which merge_gate reads: how the
/// launches were counted, the workloads the window measured, and the OS
/// that timed it, and that a verdict over a near-bar row is read a second time
/// (lane nearbar1: a window without this line has no second read).
pub fn windowTail(arena: Allocator, opts: Options, workloads: []const []const u8, os: TimingOs) Allocator.Error![]const u8 {
    const launches = if (opts.adaptive) try std.fmt.allocPrint(arena, "adaptive {d}", .{cost.start_launches}) else "full";
    return std.fmt.allocPrint(arena, "launches={s}\nworkloads={s}\nos={t}\nsecond_read=near-bar, full launches\n{s}{s}", .{ launches, try std.mem.join(arena, ",", workloads), os, if (opts.verdict == .instructions) "verdict=instructions\n" else "", if (opts.same_console) "same_console=1\n" else "" });
}

/// The rows a cost report puts over the bar and leaves uncleared, as
/// "<workload> <measure>": the time and instructions rows, and each memory
/// row whose VERDICT says OVER (merge_gate's reading, in brief).
pub fn overRows(arena: Allocator, text: []const u8) Allocator.Error![]const []const u8 {
    var out: std.ArrayList([]const u8) = .empty;
    const Sec = enum { none, time, memory };
    var sec: Sec = .none;
    var pending: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        const l = std.mem.trimEnd(u8, raw, "\r");
        if (std.mem.startsWith(u8, l, "TIME AND INSTRUCTIONS OVER THE BAR")) {
            sec = .time;
            continue;
        }
        if (std.mem.startsWith(u8, l, "MEMORY ABOVE THE BAR ON STEADY OR PEAK")) {
            sec = .memory;
            continue;
        }
        if (l.len > 0 and l[0] != ' ') {
            sec = .none;
            continue;
        }
        const top = std.mem.startsWith(u8, l, "  ") and !std.mem.startsWith(u8, l, "   ");
        switch (sec) {
            .none => {},
            .time => if (top) {
                var it = std.mem.tokenizeAny(u8, l, " :");
                const workload = it.next() orelse continue;
                const measure = it.next() orelse continue;
                if (std.mem.eql(u8, measure, "time") or std.mem.eql(u8, measure, "instructions")) try out.append(arena, try std.fmt.allocPrint(arena, "{s} {s}", .{ workload, measure }));
            },
            .memory => if (top) {
                // "  <workload>  memory pass, <steady|peak>: ..."
                var it = std.mem.tokenizeAny(u8, l, " ,:");
                const workload = it.next() orelse continue;
                _ = it.next();
                _ = it.next();
                const measure = it.next() orelse continue;
                pending = try std.fmt.allocPrint(arena, "{s} {s}", .{ workload, measure });
            } else if (std.mem.indexOf(u8, l, "VERDICT: OVER THE BAR") != null) {
                if (pending) |p| try out.append(arena, p);
                pending = null;
            } else if (std.mem.indexOf(u8, l, "VERDICT: ") != null) {
                pending = null;
            },
        }
    }
    return out.items;
}

/// The group's exit: a member's input check, STOP, incomplete pass or
/// noisy host first, then over the bar, then within.
pub fn groupExit(exits: []const Exit) Exit {
    var worst: Exit = .within;
    for (exits) |e| switch (e) {
        .within => {},
        .over => if (worst == .within) {
            worst = .over;
        },
        else => if (worst == .within or worst == .over) {
            worst = e;
        },
    };
    return worst;
}

/// The whole shared window; the group's exit status (each member's own is
/// in its out's EXIT and its window.log's last line).
pub fn runGroup(gpa: Allocator, arena: Allocator, io: Io, lines: []const MemberLine, group_out: []const u8, dry_run: bool, s: suite_mod.Suite, environ: *const std.process.Environ.Map) !Exit {
    const self_exe = try std.process.executablePathAlloc(io, arena);
    if (lines.len == 0 or lines[0] != .ok) {
        std.debug.print("perf_bench window --group: the group file's first line is the head's, and it is not a member line\n", .{});
        return .input;
    }
    const head = lines[0].ok;
    var opts = head.opts;
    opts.out = group_out;
    opts.dry_run = dry_run;
    opts.move_aside = false;
    var w: Window = .{ .gpa = gpa, .arena = arena, .io = io, .opts = opts, .environ = environ, .self_exe = self_exe, .shared = true, .suite = s };
    var steps_text: std.ArrayList(u8) = .empty;
    for (opts.steps, 0..) |st, i| {
        if (i > 0) try steps_text.append(arena, ' ');
        try steps_text.appendSlice(arena, @tagName(st));
    }
    w.say("== perf_bench window --group {s}: {d} member line(s), base {s} ({s}), steps {s}, runs {d} + {d} collected, load {s}{s}", .{ w.when(true), lines.len, opts.base orelse "?", opts.base_commit orelse "?", steps_text.items, opts.runs, opts.memory_runs, w.loadText(), if (dry_run) " (DRY RUN: checks only)" else "" });
    const input = struct {
        fn f(win: *Window, comptime fmt: []const u8, args: anytype) Exit {
            win.say("INPUT CHECK FAILED: " ++ fmt, args);
            return .input;
        }
    }.f;
    // The host, as a pair window checks it.
    const host_name = try hostName(arena, io);
    const hosts_text = try timingHostsText(arena, opts.timing_hosts);
    if (!isTimingHost(opts.timing_hosts, host_name)) {
        if (!opts.any_host) return input(&w, "a cost pair is timed on {s} only; this is {s} (--any-host: a mechanism run, never a published figure)", .{ hosts_text, host_name });
        w.say("check: host {s}, not {s}: --any-host - A MECHANISM RUN, never a published figure", .{ host_name, hosts_text });
    }
    if (!std.fs.path.isAbsolute(group_out)) return input(&w, "--group-out={s}: name it by its absolute path", .{group_out});
    // Every member, checked as the plan checked it: a member the keeper
    // grouped that no longer joins fails the whole window, which every
    // member's queue-wait then reads.
    var joined: std.ArrayList(Joined) = .empty;
    const planned = try planGroup(arena, io, lines, &joined);
    for (planned) |p| if (p.problem) |why| return input(&w, "member {s}: {s}", .{ p.owner, why });
    const members = joined.items;
    const base = switch (try checkConsole(arena, io, opts.base.?, opts.base_commit.?)) {
        .ok => |c| c,
        .problem => |p| return input(&w, "{s}", .{p}),
    };
    w.say("check: base {s} OK: {s}", .{ base.dir, base.build_info[0..@min(base.build_info.len, 200)] });
    // The base built here (or a byte copy, lane build435); each member's tip
    // from the base's build environment (`pairProblem` and `memberProblem`
    // kept any other out of the plan).
    if (try consoleHostProblem(arena, base, host_name)) |p| {
        if (!opts.any_host) return input(&w, "{s}", .{p});
        w.say("check: --any-host: {s}", .{p});
    }
    if (try copyNote(arena, base, host_name)) |n| w.say("{s}", .{n});
    for (members) |j| {
        if (try consoleHostProblem(arena, j.tip, host_name)) |p| {
            if (!opts.any_host) return input(&w, "member {s}: {s}", .{ j.member.owner, p });
            w.say("check: --any-host: member {s}: {s}", .{ j.member.owner, p });
        }
        if (try copyNote(arena, j.tip, host_name)) |n| w.say("member {s}: {s}", .{ j.member.owner, n });
    }
    var stops: std.ArrayList([]const u8) = .empty;
    for (members, 0..) |j, i| {
        w.say("check: member {d} {s}: tip {s} OK ({s}){s}{s}{s}", .{ i + 1, j.member.owner, j.tip.dir, j.tip.commit, if (j.tree_head != null) ", tree.head is its tip" else "", if (j.member.opts.tree_differs) |r| try std.fmt.allocPrint(arena, " (tree differs: {s})", .{r}) else "", try argsNote(arena, j.member.opts.tip_args) });
        for (j.stop_files) |f| try stops.append(arena, f);
    }
    w.opts.stop_files = stops.items;
    if (w.stopFile()) |f| {
        w.say("STOP ({s}) present: not started", .{f});
        return .stopped;
    }
    const workloads = try selectedWorkloads(arena, s, opts.only);
    if (workloads.len == 0) return input(&w, "--only={s} selects no page of {s}", .{ opts.only orelse "", opts.suite_path });
    w.say("check: suite {s}: {d} workloads selected{s}{s}; {d} tips against one base, in the balanced order", .{ opts.suite_path, workloads.len, if (opts.only != null) " by --only=" else "", opts.only orelse "", members.len });

    // The outs: the group's, and each member's, all fresh.
    if (Io.Dir.cwd().access(io, group_out, .{})) |_| return input(&w, "{s} exists: an earlier run's records would be read as this window's", .{group_out}) else |_| {}
    var sb: [32]u8 = undefined;
    for (members) |j| if (Io.Dir.cwd().access(io, j.member.opts.out, .{})) |_| {
        const aside = try std.fmt.allocPrint(arena, "{s}.moved-{s}", .{ j.member.opts.out, utcStamp(&sb, w.nowS()) });
        try Io.Dir.cwd().rename(j.member.opts.out, Io.Dir.cwd(), aside, io);
        w.say("check: {s} existed (--out-exists=move-aside): moved aside to {s}", .{ j.member.opts.out, aside });
    } else |_| {};
    try Io.Dir.cwd().createDirPath(io, group_out);
    for (members) |j| try Io.Dir.cwd().createDirPath(io, j.member.opts.out);
    var keep_out = !dry_run;
    defer if (!keep_out) {
        Io.Dir.cwd().deleteTree(io, group_out) catch {};
        for (members) |j| Io.Dir.cwd().deleteTree(io, j.member.opts.out) catch {};
    };
    w.log = try Io.Dir.cwd().createFile(io, try std.fs.path.join(arena, &.{ group_out, "window.log" }), .{ .exclusive = true });
    defer if (w.log) |f| f.close(io);
    const member_logs = try arena.alloc(Io.File, members.len);
    for (members, 0..) |j, i| member_logs[i] = try Io.Dir.cwd().createFile(io, try std.fs.path.join(arena, &.{ j.member.opts.out, "window.log" }), .{ .exclusive = true });
    defer for (member_logs) |f| f.close(io);
    w.member_logs = member_logs;

    // The pins: the base first, then the tips in the group's order.
    var ub: [32]u8 = undefined;
    const installed = try arena.dupe(u8, utcStamp(&ub, w.nowS()));
    const pins_dir = try std.fs.path.join(arena, &.{ group_out, "pins" });
    try Io.Dir.cwd().createDirPath(io, pins_dir);
    var pin_args: std.ArrayList([]const u8) = .empty;
    var pins: std.ArrayList(engines.Pin) = .empty;
    const base_text = try pinText(arena, .crane_base, base, installed, null);
    {
        const path = try std.fs.path.join(arena, &.{ pins_dir, "crane_base.pin" });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = base_text });
        try pin_args.append(arena, try std.fmt.allocPrint(arena, "--pin={s}", .{path}));
        try pins.append(arena, try engines.parsePin(arena, base_text));
    }
    for (members, 0..) |j, i| {
        const text = try pinText(arena, .crane, j.tip, installed, j.member.opts.tip_args);
        const path = try std.fs.path.join(arena, &.{ pins_dir, try std.fmt.allocPrint(arena, "crane-{d}.pin", .{i + 1}) });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = text });
        try pin_args.append(arena, try std.fmt.allocPrint(arena, "--pin={s}", .{path}));
        try pins.append(arena, try engines.parsePin(arena, text));
        // The member's own pins, as a pair window writes them.
        const own = try std.fs.path.join(arena, &.{ j.member.opts.out, "pins" });
        try Io.Dir.cwd().createDirPath(io, own);
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(arena, &.{ own, "crane.pin" }), .data = text });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(arena, &.{ own, "crane_base.pin" }), .data = base_text });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(arena, &.{ j.member.opts.out, "WINDOW" }), .data = try memberWindowText(arena, j, base, steps_text.items, group_out, members.len, i, host_name, workloads) });
    }
    {
        var text: Io.Writer.Allocating = .init(arena);
        try text.writer.print("base={s} {s}\nsteps={s}\nruns={d}\nmemory_runs={d}\nround={d}\nsuite={s}\nonly={s}\nhost={s}\nmembers={d}\n", .{ base.dir, base.commit, steps_text.items, opts.runs, opts.memory_runs, opts.round, opts.suite_path, opts.only orelse "", host_name, members.len });
        for (members, 0..) |j, i| try text.writer.print("member={d} {s} tip={s} {s} out={s}\n", .{ i + 1, j.member.owner, j.tip.dir, j.tip.commit, j.member.opts.out });
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(arena, &.{ group_out, "WINDOW" }), .data = text.written() });
    }

    // perf_bench check over every console.
    {
        var args: std.ArrayList([]const u8) = .empty;
        try args.appendSlice(arena, &.{ "check", try std.fmt.allocPrint(arena, "--suite={s}", .{opts.suite_path}), try std.fmt.allocPrint(arena, "--root={s}", .{opts.root}), try std.fmt.allocPrint(arena, "--check-timeout-s={d}", .{opts.check_timeout_s}), "--shared" });
        try args.appendSlice(arena, pin_args.items);
        if (opts.same_commit) try args.append(arena, "--same-commit");
        for (w.opts.stop_files) |f| try args.append(arena, try std.fmt.allocPrint(arena, "--stop-file={s}", .{f}));
        const rc = try w.child(args.items, try std.fs.path.join(arena, &.{ group_out, "check.log" }), null, true);
        if (rc == 3) {
            w.say("STOP during perf_bench check: not started", .{});
            return .stopped;
        }
        if (rc != 0) return input(&w, "perf_bench check exited {d} (its output above)", .{rc});
    }
    if (dry_run) {
        w.say("== checks passed {s} (DRY RUN: nothing measured; {s} and the {d} member outs removed)", .{ w.when(false), group_out, members.len });
        return .within;
    }
    keep_out = true;

    w.say("WINDOW START {s}: shared window, base {s} ({s}), {d} tips; out {s}", .{ w.when(true), base.dir, base.commit, members.len, group_out });
    for (members, 0..) |j, i| w.sayMember(i, "WINDOW START {s}: tip {s} ({s}), base {s} ({s}); out {s} - member {d} of {d} of the shared window {s}{s}{s}", .{ w.when(true), j.tip.dir, j.tip.commit, base.dir, base.commit, j.member.opts.out, i + 1, members.len, group_out, if (j.member.opts.tree_differs != null) "; tree differs: " else "", j.member.opts.tree_differs orelse "" });

    const exits = try arena.alloc(Exit, members.len);
    @memset(exits, .within);
    const Ended = struct {
        fn all(win: *Window, js: []const Joined, ex: []Exit, out: []const u8, code: Exit) Exit {
            for (ex) |*e| e.* = code;
            return finishGroup(win, js, ex, out);
        }
    };
    const forced_pressure = for (opts.steps) |st| {
        if (st == .P) break true;
    } else false;
    var have_default = false;
    var have_memory = false;
    const have_pressure = try arena.alloc(bool, members.len);
    @memset(have_pressure, false);
    const have_second = try arena.alloc(bool, members.len);
    @memset(have_second, false);
    var memory_records: []const journal.Record = &.{};
    var default_records: []const journal.Record = &.{};
    for (opts.steps) |step| {
        if (w.stopFile()) |f| {
            w.say("STOP ({s}) before {t}", .{ f, step });
            return Ended.all(&w, members, exits, group_out, .stopped);
        }
        switch (step) {
            .D, .M, .P => {
                const kind: PassKind = switch (step) {
                    .D => .default,
                    .M => .memory,
                    .P => .pressure,
                    .C => unreachable,
                };
                const every = try arena.alloc(usize, members.len);
                for (every, 0..) |*e, i| e.* = i;
                switch (try w.runPass(kind, step, opts.only, workloads, pin_args.items, pins.items)) {
                    .end => |code| return Ended.all(&w, members, exits, group_out, code),
                    .ok => |records| {
                        try projectPass(&w, kind, members, pins.items, every);
                        switch (kind) {
                            .default => {
                                have_default = true;
                                default_records = records;
                            },
                            .memory => {
                                have_memory = true;
                                memory_records = records;
                            },
                            .pressure => @memset(have_pressure, true),
                        }
                    },
                }
            },
            .C => {
                // The pressure pass on demand, once for the group: the pages
                // each member's own memory figures need, together, run by the
                // base and the members that need any ([ruling mempress1-3]).
                if (have_memory and !forced_pressure) {
                    var union_pages: std.ArrayList([]const u8) = .empty;
                    var needing: std.ArrayList(usize) = .empty;
                    for (members, 0..) |j, i| {
                        const own = try recordsOf(arena, memory_records, pins.items, &.{ 0, i + 1 });
                        const p = try onDemandPressure(arena, own, cost.default_bar);
                        if (p.pages.len == 0) continue;
                        try needing.append(arena, i);
                        w.sayMember(i, "== P on demand for {s}: {d} page(s), {s} - its memory pass's figures over the bar that rule (a) does not clear:", .{ j.member.owner, p.pages.len, try onlyOf(arena, p.pages) });
                        for (p.triggers) |t| w.sayMember(i, "   {s} {t} {d:.3} ({s})", .{ t.workload, t.measure, t.ratio, t.page });
                        for (p.pages) |page| {
                            for (union_pages.items) |u| {
                                if (std.mem.eql(u8, u, page)) break;
                            } else try union_pages.append(arena, page);
                        }
                    }
                    if (needing.items.len == 0) {
                        w.say("== P: not needed - no member's memory figure is over the bar and left uncleared by rule (a)", .{});
                    } else {
                        const only = try onlyOf(arena, union_pages.items);
                        // The base and the members that need it: their pins,
                        // in the group's order.
                        var p_args: std.ArrayList([]const u8) = .empty;
                        var p_pins: std.ArrayList(engines.Pin) = .empty;
                        try p_args.append(arena, pin_args.items[0]);
                        try p_pins.append(arena, pins.items[0]);
                        for (needing.items) |i| {
                            try p_args.append(arena, pin_args.items[i + 1]);
                            try p_pins.append(arena, pins.items[i + 1]);
                        }
                        w.say("== P on demand {s}: {s}, the base and {d} member(s)", .{ w.when(false), only, needing.items.len });
                        const p_workloads = try selectedWorkloads(arena, s, only);
                        switch (try w.runPass(.pressure, .P, only, p_workloads, p_args.items, p_pins.items)) {
                            .end => |code| return Ended.all(&w, members, exits, group_out, code),
                            .ok => {
                                try projectPass(&w, .pressure, members, pins.items, needing.items);
                                for (needing.items) |i| have_pressure[i] = true;
                            },
                        }
                    }
                }
                // The near-bar second read, once for the group: the pages each
                // member's own rows need, together, run by the base and the
                // members that need any, at the full launch count.
                if (have_default) {
                    var union_pages: std.ArrayList([]const u8) = .empty;
                    var needing: std.ArrayList(usize) = .empty;
                    for (members, 0..) |j, i| {
                        const own = try recordsOf(arena, default_records, pins.items, &.{ 0, i + 1 });
                        const plan = try nearBarPlan(arena, own);
                        if (plan.rows.len == 0) continue;
                        try needing.append(arena, i);
                        w.sayMember(i, "== SECOND READ for {s}: {d} row(s) over the bar by at most {d:.3}, are read again - {s}, {d} launches a side (--launches=full):", .{ j.member.owner, plan.rows.len, cost.nearBarLimit(cost.default_bar), try onlyOf(arena, plan.pages), opts.runs });
                        for (plan.rows) |r| w.sayMember(i, "   {s} {t} {d:.3} ({s})", .{ r.workload, r.measure, r.ratio, r.page });
                        for (plan.pages) |page| {
                            for (union_pages.items) |u| {
                                if (std.mem.eql(u8, u, page)) break;
                            } else try union_pages.append(arena, page);
                        }
                    }
                    if (needing.items.len > 0) {
                        const only = try onlyOf(arena, union_pages.items);
                        var p_args: std.ArrayList([]const u8) = .empty;
                        var p_pins: std.ArrayList(engines.Pin) = .empty;
                        try p_args.append(arena, pin_args.items[0]);
                        try p_pins.append(arena, pins.items[0]);
                        for (needing.items) |i| {
                            try p_args.append(arena, pin_args.items[i + 1]);
                            try p_pins.append(arena, pins.items[i + 1]);
                        }
                        w.say("== SECOND READ {s}: {s}, the base and {d} member(s), {d} launches a side", .{ w.when(false), only, needing.items.len, opts.runs });
                        const second_workloads = try selectedWorkloads(arena, s, only);
                        switch (try w.runPart(.default, .D, only, second_workloads, p_args.items, p_pins.items, 0, opts.runs, try std.fs.path.join(arena, &.{ group_out, "second" }))) {
                            .end => |code| return Ended.all(&w, members, exits, group_out, code),
                            .ok => {
                                try projectDir(&w, "second", members, pins.items, needing.items);
                                for (needing.items) |i| have_second[i] = true;
                            },
                        }
                    }
                }
                // Each member's verdict: perf_bench cost over its own journals.
                var overs: std.ArrayList([]const []const u8) = .empty;
                for (members, 0..) |j, i| {
                    const out = j.member.opts.out;
                    const args = (try costArgsWith(arena, out, have_default, have_memory, have_pressure[i], have_second[i])) orelse {
                        w.sayMember(i, "== C: no complete pass in this window: no verdict", .{});
                        exits[i] = .incomplete;
                        try overs.append(arena, &.{});
                        continue;
                    };
                    w.sayMember(i, "==== THE VERDICT {s} for {s}: perf_bench cost, its tip (crane) against the base (crane_base){s}{s}{s}", .{
                        w.when(false),
                        j.member.owner,
                        if (!have_default) " - NO DEFAULT PASS: memory only, time and instructions not judged" else if (have_memory) "" else " - NO MEMORY PASS: memory not judged",
                        if (have_pressure[i]) "; rule (b) reads the pressure pass" else "",
                        try argsNote(arena, j.member.opts.tip_args),
                    });
                    const cost_path = try std.fs.path.join(arena, &.{ out, "cost-tip-vs-base.txt" });
                    const rc = try w.child(args, cost_path, null, false);
                    const text = Io.Dir.cwd().readFileAlloc(io, cost_path, arena, .limited(64 << 20)) catch "";
                    w.writeMember(i, text);
                    w.sayMember(i, "==== cost exit status {d} (1 = a row is over the bar and not cleared; the VERDICT line above is {s}'s)", .{ rc, j.member.owner });
                    exits[i] = switch (rc) {
                        0 => .within,
                        1 => .over,
                        else => .incomplete,
                    };
                    try overs.append(arena, try overRows(arena, text));
                }
                // A row over the bar for several members: the base's launches
                // are theirs in common (information; each verdict is the pair
                // rule).
                for (overs.items, 0..) |rows, i| for (rows) |row| {
                    var seen_before = false;
                    for (overs.items[0..i]) |earlier| for (earlier) |e| {
                        if (std.mem.eql(u8, e, row)) seen_before = true;
                    };
                    if (seen_before) continue;
                    var who: std.ArrayList(u8) = .empty;
                    var n: usize = 0;
                    for (overs.items, 0..) |other, k| for (other) |o| if (std.mem.eql(u8, o, row)) {
                        if (n > 0) try who.appendSlice(arena, ", ");
                        try who.appendSlice(arena, members[k].member.owner);
                        n += 1;
                    };
                    if (n >= 2) w.say("== NOTE: {s} is over the bar for {d} of {d} members ({s}): the base's launches are common to all of them - read the base's figures before the tips'", .{ row, n, members.len, who.items });
                };
            },
        }
    }
    return finishGroup(&w, members, exits, group_out);
}

/// Each member's projection of a whole pass: `<out>/<pass>/journal.jsonl`,
/// the base's records and its tip's, byte for byte (`members_in` the
/// members whose tips ran it).
fn projectPass(w: *Window, kind: PassKind, members: []const Joined, pins: []const engines.Pin, members_in: []const usize) !void {
    return projectDir(w, @tagName(kind), members, pins, members_in);
}

/// `projectPass` for the pass in `<out>/<name>`: a kind's own, or the
/// near-bar second read's (`second`).
fn projectDir(w: *Window, pass_name: []const u8, members: []const Joined, pins: []const engines.Pin, members_in: []const usize) !void {
    const arena = w.arena;
    const io = w.io;
    const pass_dir = try std.fs.path.join(arena, &.{ w.opts.out, pass_name });
    // The pass's journal, and an adaptive pass's extension beside it.
    for ([_][]const u8{ "journal.jsonl", "more/journal.jsonl" }, 0..) |name, n| {
        const text = Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(arena, &.{ pass_dir, name }), arena, .limited(1 << 30)) catch |err| {
            if (n > 0 and err == error.FileNotFound) continue;
            return err;
        };
        for (members_in) |i| {
            const own = try projectJournal(arena, text, pins, &.{ 0, i + 1 });
            const path = try std.fs.path.join(arena, &.{ members[i].member.opts.out, pass_name, name });
            try Io.Dir.cwd().createDirPath(io, std.fs.path.dirname(path).?);
            try Io.Dir.cwd().writeFile(io, .{ .sub_path = path, .data = own });
        }
    }
}

/// Every member's end - its WINDOW END line last in its window.log, and its
/// EXIT - then the group's.
fn finishGroup(w: *Window, members: []const Joined, exits: []const Exit, group_out: []const u8) Exit {
    for (members, 0..) |j, i| {
        w.sayMember(i, "WINDOW END {s} -> {s}: exit {d} ({t})", .{ w.when(true), j.member.opts.out, @backingInt(exits[i]), exits[i] });
        const path = std.fs.path.join(w.arena, &.{ j.member.opts.out, "EXIT" }) catch continue;
        const text = std.fmt.allocPrint(w.arena, "{d}\n", .{@backingInt(exits[i])}) catch continue;
        Io.Dir.cwd().writeFile(w.io, .{ .sub_path = path, .data = text }) catch {};
    }
    const code = groupExit(exits);
    // The group's last line, in the group's log alone.
    const line = std.fmt.allocPrint(w.arena, "WINDOW END {s} -> {s}: exit {d} ({t}) - the shared window of {d} member(s)\n", .{ w.when(true), group_out, @backingInt(code), code, members.len }) catch return code;
    Io.File.stdout().writeStreamingAll(w.io, line) catch {};
    if (w.log) |f| f.writeStreamingAll(w.io, line) catch {};
    return code;
}

// ---------------------------------------------------------------------------

const testing = std.testing;

test "BUILD_INFO's V8 version" {
    const info = "host=chat built on chat 2026-11-24 22:41:00 UTC zig=0.17.1-dev+77c319a0f0 v8=15.7.112.43 tree=lane/hard1-b e87fbe638, round 10's sequence";
    try testing.expectEqualStrings("15.7.112.43", v8Of(info).?);
    try testing.expectEqual(@as(?[]const u8, null), v8Of("tree=main 8d44f5f90"));
}

test "a console's modes: the ReleaseSafe release build for apple_m1 and nothing else" {
    const safe = "optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc";
    try testing.expectEqual(@as(?[]const u8, null), modesProblem(safe ++ "\ntarget_cpu=apple_m1-fuse_aes\n"));
    try testing.expectEqual(@as(?[]const u8, null), modesProblem(safe ++ "\ntarget_cpu=apple_m1\n"));
    try testing.expect(modesProblem(safe ++ "\ntarget_cpu=apple_m4-fuse_aes (native)\n") != null);
    try testing.expect(modesProblem(safe ++ "\ntarget_cpu=apple_m1-fuse_aes (native)\n") != null);
    try testing.expect(modesProblem("optimize=root ReleaseFast, Crane modules ReleaseFast, C libraries ReleaseFast, sanitize_c off, libc malloc\ntarget_cpu=apple_m1\n") != null);
    try testing.expect(modesProblem(safe ++ "\n") != null);
    try testing.expect(modesProblem(safe ++ "\ntarget_cpu=apple_m1\nextra=1\n") != null);
}

test "a console dir: its sums, its modes and its BUILD_INFO are checked, and the first fault is named" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const safe = "optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc\ntarget_cpu=apple_m1-fuse_aes\n";
    try tmp.dir.writeFile(io, .{ .sub_path = "crane", .data = "\x7fELF...V8 15.7.112.43..." });
    try tmp.dir.writeFile(io, .{ .sub_path = "crane.modes", .data = safe });
    // A console from before GitHub #211 kept its snapshot beside it; its
    // sums cover the file, and the file is checked like the rest.
    try tmp.dir.writeFile(io, .{ .sub_path = "old_snapshot.bin", .data = "snapshot" });
    try tmp.dir.writeFile(io, .{ .sub_path = "BUILD_INFO", .data = "host=chat zig=0.17.1 v8=15.7.112.43 tree=lane/tool1 635d7dfd6\n" });
    const dir = try tmp.dir.realPathFileAlloc(io, ".", a);
    var sums: Io.Writer.Allocating = .init(a);
    for ([_][]const u8{ "crane", "crane.modes", "old_snapshot.bin" }) |f| {
        var hex: [64]u8 = undefined;
        try engines.sha256File(io, try std.fs.path.join(a, &.{ dir, f }), &hex);
        try sums.writer.print("{s}  {s}\n", .{ &hex, f });
    }
    try tmp.dir.writeFile(io, .{ .sub_path = "SHA256SUMS", .data = sums.written() });

    const ok = (try checkConsole(a, io, dir, "635d7dfd6")).ok;
    try testing.expectEqualStrings("15.7.112.43", ok.v8);
    try testing.expectEqualStrings("apple_m1-fuse_aes", ok.target_cpu);
    try testing.expectEqualStrings("root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc", ok.optimize);
    // The browser's own binary (GitHub #549).
    try testing.expectEqualStrings("crane", ok.binary);
    // The pin it makes is one perf_bench reads as a Crane release build.
    const pin = try engines.parsePin(a, try pinText(a, .crane, ok, "20261124T220000Z", null));
    try testing.expectEqualStrings("635d7dfd6", pin.commit.?);
    try testing.expectEqualStrings(try std.fs.path.join(a, &.{ dir, "crane" }), pin.binary);
    try testing.expectEqual(engines.CraneBinary.crane, engines.craneBinaryOf(pin.binary));
    try testing.expectEqualStrings(ok.binary_sha256, pin.sha256);
    try testing.expect(pin.args == null);
    // --tip-args: the tip's pin runs its console with more flags.
    const profile_pin = try engines.parsePin(a, try pinText(a, .crane, ok, "20261124T220000Z", "--renderer-process-limit=2"));
    try testing.expectEqualStrings("--renderer-process-limit=2", profile_pin.args.?);
    try testing.expectEqualStrings(pin.sha256, profile_pin.sha256);

    // Another commit's console.
    try testing.expect(std.mem.indexOf(u8, (try checkConsole(a, io, dir, "8d44f5f90")).problem, "does not name commit 8d44f5f90") != null);
    // A relative path.
    try testing.expect(std.mem.indexOf(u8, (try checkConsole(a, io, "rel/dir", "635d7dfd6")).problem, "absolute path") != null);
    // A file changed after it was frozen.
    try tmp.dir.writeFile(io, .{ .sub_path = "old_snapshot.bin", .data = "another snapshot" });
    try testing.expect(std.mem.indexOf(u8, (try checkConsole(a, io, dir, "635d7dfd6")).problem, "does not match its SHA256SUMS") != null);
    // Sums that leave out crane.modes.
    try tmp.dir.writeFile(io, .{ .sub_path = "SHA256SUMS", .data = sums.written()[0 .. 64 + 2 + "crane".len + 1] });
    try testing.expect(std.mem.indexOf(u8, (try checkConsole(a, io, dir, "635d7dfd6")).problem, "does not cover crane.modes") != null);
    // Sums that list no binary at all.
    try tmp.dir.writeFile(io, .{ .sub_path = "SHA256SUMS", .data = "" });
    try testing.expect(std.mem.indexOf(u8, (try checkConsole(a, io, dir, "635d7dfd6")).problem, "does not cover crane") != null);
}

test "a console dir frozen before GitHub #549: the retired console, repl and repl.modes, is still read, and its pin names repl ([ruling norepl1-1] Q4)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const safe = "optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc\ntarget_cpu=x86_64+sse4_2\n";
    try tmp.dir.writeFile(io, .{ .sub_path = "repl", .data = "\x7fELF...V8 15.7.112.43..." });
    try tmp.dir.writeFile(io, .{ .sub_path = "repl.modes", .data = safe });
    try tmp.dir.writeFile(io, .{ .sub_path = "BUILD_INFO", .data = "host=linux-2 built_on=linux-2 v8=15.7.112.43 commit=9e612343f15 tree=main\n" });
    const dir = try tmp.dir.realPathFileAlloc(io, ".", a);
    var sums: Io.Writer.Allocating = .init(a);
    for (retired_console_files) |f| {
        var hex: [64]u8 = undefined;
        try engines.sha256File(io, try std.fs.path.join(a, &.{ dir, f }), &hex);
        try sums.writer.print("{s}  {s}\n", .{ &hex, f });
    }
    try tmp.dir.writeFile(io, .{ .sub_path = "SHA256SUMS", .data = sums.written() });
    const ok = (try checkConsole(a, io, dir, "9e612343f15")).ok;
    try testing.expectEqualStrings("repl", ok.binary);
    try testing.expectEqual(TimingOs.linux, ok.os);
    const pin = try engines.parsePin(a, try pinText(a, .crane_base, ok, "20261217T060000Z", null));
    try testing.expectEqualStrings(try std.fs.path.join(a, &.{ dir, "repl" }), pin.binary);
    try testing.expectEqualStrings(ok.binary_sha256, pin.sha256);
    // Launched as it was timed: the console's command line.
    try testing.expectEqual(engines.CraneBinary.repl, engines.craneBinaryOf(pin.binary));
    // Its modes file is its own: sums leaving out repl.modes are refused.
    try tmp.dir.writeFile(io, .{ .sub_path = "SHA256SUMS", .data = sums.written()[0 .. 64 + 2 + "repl".len + 1] });
    try testing.expect(std.mem.indexOf(u8, (try checkConsole(a, io, dir, "9e612343f15")).problem, "does not cover repl.modes") != null);
}

test "the files a console is frozen with are the crane's, and their line is what tmp/remote's scripts read to know what a commit's perf_bench times" {
    // costbase.sh, daily-cost.sh, daily-linux.sh, safari-weekly.sh and
    // console-store.sh build and freeze the binary a commit's perf_bench
    // times ([ruling norepl1-4]): the crane where this line names
    // crane.modes, the retired console before (`git show <commit>:
    // tools/perf_bench/window.zig`). Keep it one line, its name first.
    try testing.expectEqual(@as(usize, 2), console_files.len);
    try testing.expectEqualStrings("crane", console_files[0]);
    try testing.expectEqualStrings("crane.modes", console_files[1]);
    const source = @embedFile("window.zig");
    var lines = std.mem.splitScalar(u8, source, '\n');
    var marked: usize = 0;
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, "pub const console_files = ")) continue;
        try testing.expect(std.mem.indexOf(u8, line, "\"crane.modes\"") != null);
        marked += 1;
    }
    try testing.expectEqual(@as(usize, 1), marked);
    try testing.expectEqualStrings("repl", retired_console_files[0]);
    try testing.expectEqualStrings("repl.modes", retired_console_files[1]);
}

test "a pair: two commits and two binaries; --same-commit is a base-vs-base pair, of one commit only (main, 2026-11-29, lane gatefix2)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base: Console = .{ .dir = "/b/main-1", .commit = "1111111aa", .binary_sha256 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "" };
    const tip: Console = .{ .dir = "/b/tip-2", .commit = "2222222bb", .binary_sha256 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "" };
    try testing.expect((try pairProblem(a, tip, base, false)) == null);
    // Without the flag, one binary or one commit compares nothing.
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, base, base, false)).?, "one binary") != null);
    var rebuilt = base;
    rebuilt.dir = "/b/main-1-again";
    rebuilt.binary_sha256 = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, rebuilt, base, false)).?, "one commit") != null);
    // With it: the base against itself, or another build of its commit.
    try testing.expect((try pairProblem(a, base, base, true)) == null);
    try testing.expect((try pairProblem(a, rebuilt, base, true)) == null);
    // The flag says what the pair is: two commits are no base-vs-base pair.
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, base, true)).?, "--same-commit") != null);
    // A pair across GitHub #549's change of program - the retired console
    // against the crane - measures the program, never a change: refused...
    var retired = base;
    retired.binary = "repl";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, retired, false)).?, "the retired console") != null);
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, retired, tip, false)).?, "the retired console") != null);
    // ... but at one commit it is the instrument step's window ([ruling
    // norepl1-1] Q8), and the window says so.
    var step_tip = rebuilt;
    step_tip.binary = "crane";
    try testing.expect((try pairProblem(a, step_tip, retired, true)) == null);
    const note = (try pairKindNote(a, step_tip, retired, true, false)).?;
    try testing.expect(std.mem.indexOf(u8, note, "INSTRUMENT STEP") != null);
    try testing.expect(std.mem.indexOf(u8, note, "BASE-VS-BASE") == null);
    // Two retired consoles still pair, as they always did.
    var retired_tip = tip;
    retired_tip.binary = "repl";
    try testing.expect((try pairProblem(a, retired_tip, retired, false)) == null);
}

test "a file holds a string across the reader's pieces" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const big = try testing.allocator.alloc(u8, 600 * 1024);
    defer testing.allocator.free(big);
    @memset(big, 'x');
    // Across the first piece's end (256 KiB).
    @memcpy(big[256 * 1024 - 3 ..][0..11], "15.7.112.43");
    try tmp.dir.writeFile(io, .{ .sub_path = "f", .data = big });
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const path = try tmp.dir.realPathFileAlloc(io, "f", arena.allocator());
    try testing.expect(try fileContains(testing.allocator, io, path, "15.7.112.43"));
    try testing.expect(!try fileContains(testing.allocator, io, path, "13.1.203"));
}

test "the mirror's tree.head: the tip's commit, or measured only with a reason" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqual(@as(?[]const u8, null), try treeHeadProblem(a, "635d7dfd6\n", "635d7dfd6", null));
    const p = (try treeHeadProblem(a, "a2dcf460d\n", "635d7dfd6", null)).?;
    try testing.expect(std.mem.indexOf(u8, p, "a2dcf460d") != null and std.mem.indexOf(u8, p, "--tree-differs") != null);
    try testing.expectEqual(@as(?[]const u8, null), try treeHeadProblem(a, "a2dcf460d", "635d7dfd6", "the mirror synced tool1's tree after cs1's consoles were frozen; tests/perf is unchanged between them"));
    // An empty reason is no reason.
    try testing.expect((try treeHeadProblem(a, "a2dcf460d", "635d7dfd6", "  ")) != null);
}

test "steps" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualSlices(Step, &.{ .D, .M, .C }, try parseSteps(a, "D,M,C"));
    try testing.expectEqualSlices(Step, &.{ .M, .C }, try parseSteps(a, "M C"));
    try testing.expectError(error.UnknownStep, parseSteps(a, "D,X"));
    try testing.expectError(error.NoSteps, parseSteps(a, ","));
    // The pressure pass, forced ([ruling mempress1-3]).
    try testing.expectEqualSlices(Step, &.{ .M, .P, .C }, try parseSteps(a, "M,P,C"));
}

fn testPin(name: engines.Name, binary: []const u8) engines.Pin {
    return .{ .name = name, .version = "v", .build = "release", .binary = binary, .sha256 = "abababababababababababababababababababababababababababababababab" };
}

fn countRecord(name: engines.Name, workload: []const u8, run_index: u32, status: journal.Status) journal.Record {
    return .{
        .format = journal.format_name,
        .round = 10,
        .time = "2026-11-24T22:00:00Z",
        .host = .{ .name = "chat", .os = "macOS", .arch = "aarch64", .cpu = "M4 Pro", .cores = 14, .memory_bytes = 1 },
        .engine = .{ .name = name, .version = "v", .build = "release", .binary = "/b/crane", .binary_sha256 = "abababababababababababababababababababababababababababababababab", .flags = &.{} },
        .page = "workloads/observers.html",
        .workload = workload,
        .kind = .timed,
        .run = run_index,
        .status = status,
    };
}

test "a pass's records against runs x workloads x consoles: hard1's re-queued window, a timed-out launch, another window's records" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const workloads = [_][]const u8{ "observers.mutation-construct", "observers.resize-construct" };
    const names = [_]engines.Name{ .crane, .crane_base };
    const sides = [_]engines.Pin{ testPin(.crane, "/b/crane"), testPin(.crane_base, "/b/crane") };
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..3) |r| for (names) |s| {
        for (workloads) |wl| try records.append(a, countRecord(s, wl, @intCast(r), .ok));
        // The page's own row is not counted (a timed-out launch has none).
        try records.append(a, countRecord(s, "page.observers", @intCast(r), .ok));
    };
    const whole = try countRecords(a, records.items, &workloads, 3, &sides);
    try testing.expect(whole.complete());
    try testing.expectEqual(@as(u32, 12), whole.expected);
    var line: Io.Writer.Allocating = .init(a);
    try writeCount(&line.writer, whole, 3, workloads.len, sides.len);
    try testing.expectEqualStrings("12 of 12 records (3 runs x 2 workloads x 2 consoles), 0 not ok", line.written());

    // hard1, 2026-11-24: a cancelled run's records, 1-2 launches a console
    // of 7, read as a whole pass.
    const short = try countRecords(a, records.items[0..8], &workloads, 7, &sides);
    try testing.expect(!short.complete());
    try testing.expectEqual(@as(u32, 28), short.expected);
    try testing.expectEqual(@as(u32, 6), short.found);
    var line2: Io.Writer.Allocating = .init(a);
    try writeCount(&line2.writer, short, 7, workloads.len, sides.len);
    try testing.expectEqualStrings("6 of 28 records (7 runs x 2 workloads x 2 consoles), 0 not ok - INCOMPLETE: 22 missing (the first: crane observers.mutation-construct run 2)", line2.written());

    // A launch that timed out still writes its workloads' records: whole,
    // with its not-ok count.
    records.items[0].status = .timeout;
    const timed_out = try countRecords(a, records.items, &workloads, 3, &sides);
    try testing.expect(timed_out.complete());
    try testing.expectEqual(@as(u32, 1), timed_out.not_ok);

    // Records of an engine or a run this window did not pin: another
    // window's journal.
    try records.append(a, countRecord(.chrome, workloads[0], 0, .ok));
    try records.append(a, countRecord(.crane, workloads[0], 5, .ok));
    const foreign = try countRecords(a, records.items, &workloads, 3, &sides);
    try testing.expect(!foreign.complete());
    try testing.expectEqual(@as(u32, 2), foreign.foreign);
    // A record twice.
    _ = records.pop();
    _ = records.pop();
    try records.append(a, countRecord(.crane, workloads[1], 2, .ok));
    const twice = try countRecords(a, records.items, &workloads, 3, &sides);
    try testing.expect(!twice.complete());
    try testing.expectEqual(@as(u32, 1), twice.duplicate);
}

test "the selected workloads: --only selects whole pages" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const s: suite_mod.Suite = .{ .format = "crane-perf-suite/1", .pages = &.{
        .{ .page = "workloads/overhead.html", .kind = .timed, .workloads = &.{"overhead.empty"} },
        .{ .page = "workloads/observers.html", .kind = .timed, .workloads = &.{ "observers.mutation-construct", "observers.resize-construct" } },
    } };
    try testing.expectEqual(@as(usize, 3), (try selectedWorkloads(a, s, null)).len);
    const only = try selectedWorkloads(a, s, "resize");
    try testing.expectEqual(@as(usize, 2), only.len);
    try testing.expectEqualStrings("observers.mutation-construct", only[0]);
    try testing.expectEqual(@as(usize, 0), (try selectedWorkloads(a, s, "nothing")).len);
}

test "the verdict's command: both passes, or the memory pass alone (main, 2026-11-30: a whole memory pass with no default pass still gives the memory verdict)" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const both = (try costArgs(a, "/o", true, true, false)).?;
    try testing.expectEqual(@as(usize, 3), both.len);
    try testing.expectEqualStrings("cost", both[0]);
    try testing.expectEqualStrings("--default=/o/default", both[1]);
    try testing.expectEqualStrings("--memory=/o/memory", both[2]);
    const default_only = (try costArgs(a, "/o", true, false, false)).?;
    try testing.expectEqual(@as(usize, 2), default_only.len);
    try testing.expectEqualStrings("--default=/o/default", default_only[1]);
    // --steps=M,C: the memory verdict, no --default.
    const memory_only = (try costArgs(a, "/o", false, true, false)).?;
    try testing.expectEqual(@as(usize, 2), memory_only.len);
    try testing.expectEqualStrings("cost", memory_only[0]);
    try testing.expectEqualStrings("--memory=/o/memory", memory_only[1]);
    // Neither: nothing to judge.
    try testing.expect((try costArgs(a, "/o", false, false, false)) == null);
}

fn pressureRecord(arena: Allocator, name: engines.Name, page: []const u8, workload: []const u8, run_index: u32, settled: u64, peak: u64) !journal.Record {
    var r = countRecord(name, workload, run_index, .ok);
    r.page = page;
    r.engine.version = if (name == .crane) "tip" else "base";
    r.ops = 1;
    r.wall_ms = try arena.dupe(f64, &.{1});
    r.memory = .{ .footprint_start = settled, .footprint_end = settled, .footprint_peak = peak, .resident_end = settled, .processes = 1, .footprint_settled = settled, .footprint_collected = settled / 2 };
    return r;
}

test "the on-demand pressure pass: a memory figure over the bar that (a) does not clear asks for P on exactly its page; a clean pass asks for none ([ruling mempress1-3])" {
    var arena_state: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    const mib: u64 = 1024 * 1024;
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..9) |i| {
        const run_index: u32 = @intCast(i);
        const j: u64 = @as(u64, i) * 4096;
        // workloads/blob.html: a real 5% on steady, one level - over, (a) cannot clear it.
        try records.append(a, try pressureRecord(a, .crane, "workloads/blob.html", "blob.slice", run_index, 315 * mib / 10 + j, 60 * mib));
        try records.append(a, try pressureRecord(a, .crane_base, "workloads/blob.html", "blob.slice", run_index, 30 * mib + j, 60 * mib));
        // workloads/events.html: two shared levels, the tip high more often - over, cleared by (a).
        const tip_level: u64 = if (i < 2) 17 else 19;
        const base_level: u64 = if (i < 6) 17 else 19;
        try records.append(a, try pressureRecord(a, .crane, "workloads/events.html", "events.custom-event", run_index, tip_level * mib + j, 40 * mib));
        try records.append(a, try pressureRecord(a, .crane_base, "workloads/events.html", "events.custom-event", run_index, base_level * mib + j, 40 * mib));
        // workloads/timers.html: clean.
        try records.append(a, try pressureRecord(a, .crane, "workloads/timers.html", "timers.message-channel", run_index, 20 * mib + j, 50 * mib));
        try records.append(a, try pressureRecord(a, .crane_base, "workloads/timers.html", "timers.message-channel", run_index, 20 * mib + j, 50 * mib));
    }
    const plan = try onDemandPressure(a, records.items, cost.default_bar);
    try testing.expectEqual(@as(usize, 1), plan.pages.len);
    try testing.expectEqualStrings("workloads/blob.html", plan.pages[0]);
    try testing.expectEqual(@as(usize, 1), plan.triggers.len);
    try testing.expectEqualStrings("blob.slice", plan.triggers[0].workload);
    // The pressure pass's --only names exactly those pages.
    try testing.expectEqualStrings("workloads/blob.html", try onlyOf(a, plan.pages));
    // A clean memory pass: no pressure pass.
    var clean: std.ArrayList(journal.Record) = .empty;
    for (records.items) |r| if (std.mem.eql(u8, r.page, "workloads/timers.html")) try clean.append(a, r);
    const none = try onDemandPressure(a, clean.items, cost.default_bar);
    try testing.expectEqual(@as(usize, 0), none.pages.len);
    // The verdict then reads the pressure pass beside the other two.
    const all = (try costArgs(a, "/o", true, true, true)).?;
    try testing.expectEqual(@as(usize, 4), all.len);
    try testing.expectEqualStrings("--pressure=/o/pressure", all[3]);
    const memory_pressure = (try costArgs(a, "/o", false, true, true)).?;
    try testing.expectEqual(@as(usize, 3), memory_pressure.len);
    try testing.expectEqualStrings("--memory=/o/memory", memory_pressure[1]);
    try testing.expectEqualStrings("--pressure=/o/pressure", memory_pressure[2]);
    // Several pages: comma-separated, as runner.pageSelected reads --only.
    try testing.expectEqualStrings("workloads/blob.html,workloads/events.html", try onlyOf(a, &.{ "workloads/blob.html", "workloads/events.html" }));
}

// ---------------------------------------------------------------------------
// The shared window's tests ([ruling tools3-1]).

test "a member's command: a window's options, every one known; a pair window's command line reads as it always did" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const words = [_][]const u8{ "--tip=/w/icon2-m-bins/tip-aa3c9ffd5", "--tip-commit=aa3c9ffd5", "--base=/w/icon2-m-bins/main-0d3ce3b39", "--base-commit=0d3ce3b39", "--out=/w/icon2-m-bins/costpair-aa3c9ffd5", "--tree-head=.icon2/tree.head", "--stop-file=/w/icon2-m-bins/STOP-chat.local", "--stop-file=/w/STOP" };
    const o = (try parseOptions(a, &words, true)).ok;
    try testing.expectEqualStrings("/w/icon2-m-bins/tip-aa3c9ffd5", o.tip);
    try testing.expectEqualStrings("0d3ce3b39", o.base_commit.?);
    try testing.expectEqualStrings(".icon2/tree.head", o.tree_head.?);
    try testing.expectEqual(@as(usize, 2), o.stop_files.len);
    try testing.expectEqualSlices(Step, &.{ .D, .M, .C }, o.steps);
    try testing.expectEqual(@as(u32, 7), o.runs);
    try testing.expectEqual(@as(u32, 9), o.memory_runs);
    try testing.expectEqual(@as(?[]const u8, null), o.only);
    // A member's unknown option is refused; the single window's command
    // line ignores one, as it always did.
    const typo = words ++ [_][]const u8{"--memory-run=15"};
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &typo, true)).problem, "--memory-run") != null);
    try testing.expect((try parseOptions(a, &typo, false)) == .ok);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, words[1..], true)).problem, "--tip is required") != null);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &(words ++ [_][]const u8{"--runs=x"}), true)).problem, "--runs") != null);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &(words ++ [_][]const u8{"--alone"}), true)).problem, "--alone and --base") != null);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &(words ++ [_][]const u8{"--steps=D,X"}), true)).problem, "--steps") != null);
}

test "a member joins only with the head's base commit and the head's passes over the head's pages (v1: one --only)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const head: Options = .{ .tip = "/h/tip", .tip_commit = "aa3c9ffd5", .base = "/h/main", .base_commit = "0d3ce3b39cf", .out = "/h/out" };
    var m: Options = .{ .tip = "/m/tip", .tip_commit = "b14b57373", .base = "/m/main", .base_commit = "0d3ce3b39", .out = "/m/out" };
    // One base commit, in any abbreviation; its own base dir is not used.
    try testing.expectEqual(@as(?[]const u8, null), try optionsProblem(a, head, m));
    var other = m;
    other.base_commit = "3cc4f12cf";
    try testing.expect(std.mem.indexOf(u8, (try optionsProblem(a, head, other)).?, "its base is 3cc4f12cf") != null);
    other = m;
    other.base = null;
    other.base_commit = null;
    try testing.expect(std.mem.indexOf(u8, (try optionsProblem(a, head, other)).?, "--alone") != null);
    other = m;
    other.only = "dom,events,observers";
    try testing.expect(std.mem.indexOf(u8, (try optionsProblem(a, head, other)).?, "--only (dom,events,observers)") != null);
    other = m;
    other.steps = &.{ .M, .C };
    try testing.expect((try optionsProblem(a, head, other)) != null);
    other = m;
    other.memory_runs = 15;
    try testing.expect(std.mem.indexOf(u8, (try optionsProblem(a, head, other)).?, "runs (7 + 15)") != null);
    other = m;
    other.same_commit = true;
    try testing.expect((try optionsProblem(a, head, other)) != null);
    m.round = 11;
    try testing.expect((try optionsProblem(a, head, m)) != null);
}

test "the group file: one member per line, owner TAB mirror TAB its own command; a line that is not one is that owner's problem" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const text = "icon2-m\t/w/icon2-m\t/w/icon2-m-bins/tip-aa3c9ffd5/perf_bench window --tip=/t1 --tip-commit=aa3c9ffd5 --base=/b --base-commit=0d3ce3b39 --out=/o1\n" ++
        "# a comment\n" ++
        "netthread1-c\t/w/netthread1-c\t/w/nt-bins/tip/perf_bench window --tip=/t2 --tip-commit=b14b57373 --base=/b2 --base-commit=0d3ce3b39 --out=/o2 --tree-head=.nt/tree.head\n" ++
        "flakes4-c3\t/w/flakes4-c3\tbash costwin.sh\n" ++
        "broken\n";
    const lines = try parseGroupFile(a, text);
    try testing.expectEqual(@as(usize, 4), lines.len);
    try testing.expectEqualStrings("icon2-m", lines[0].ok.owner);
    try testing.expectEqualStrings("/t1", lines[0].ok.opts.tip);
    try testing.expectEqualStrings("/w/netthread1-c", lines[1].ok.mirror);
    try testing.expectEqualStrings("/w/netthread1-c/.nt/tree.head", try inMirror(a, lines[1].ok.mirror, lines[1].ok.opts.tree_head.?));
    try testing.expectEqualStrings("/abs/STOP", try inMirror(a, lines[1].ok.mirror, "/abs/STOP"));
    try testing.expectEqualStrings("flakes4-c3", lines[2].problem.owner);
    try testing.expect(std.mem.indexOf(u8, lines[2].problem.why, "not one `<perf_bench> window") != null);
    try testing.expectEqualStrings("broken", lines[3].problem.owner);
}

test "a member's journal: the base's records and its own tip's, byte for byte - the journal a pair window of that tip writes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pins = [_]engines.Pin{ testPin(.crane_base, "/b/crane"), testPin(.crane, "/t1/crane"), testPin(.crane, "/t2/crane") };
    var text: Io.Writer.Allocating = .init(a);
    for (0..2) |run_index| for ([_]usize{ 0, 2, 1 }) |p| {
        var r = try pressureRecord(a, pins[p].name, "workloads/tree.html", "dom.build-tree", @intCast(run_index), 30 << 20, 60 << 20);
        r.cpu_ms = 1;
        // A Crane row's build identity (journal.validate).
        r.engine.commit = "c0ffee0";
        r.engine.optimize = "o";
        r.engine.v8 = "15.7";
        r.engine.binary = pins[p].binary;
        r.engine.version = if (p == 0) "base1" else if (p == 1) "tip1" else "tip2";
        try journal.writeLine(&text.writer, r);
    };
    const own = try projectJournal(a, text.written(), &pins, &.{ 0, 1 });
    var failure: journal.Failure = .{};
    const records = try journal.parseJournal(a, own, &failure);
    try testing.expectEqual(@as(usize, 4), records.len);
    for (records) |r| try testing.expect(!std.mem.eql(u8, r.engine.binary, "/t2/crane"));
    // Each line as the shared pass wrote it.
    var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, own, "\n"), '\n');
    while (lines.next()) |l| try testing.expect(std.mem.indexOf(u8, text.written(), l) != null);
    // perf_bench cost reads it as a pair: one tip, one base.
    const pass = try cost.passOf(a, records);
    try testing.expectEqualStrings("tip1", pass.tip_version);
    try testing.expectEqualStrings("base1", pass.base_version);
    // The whole shared journal is no pair: two tips.
    var all_failure: journal.Failure = .{};
    try testing.expectError(error.TwoTips, cost.passOf(a, try journal.parseJournal(a, text.written(), &all_failure)));
    // recordsOf picks the same records from parsed ones.
    try testing.expectEqual(@as(usize, 4), (try recordsOf(a, try journal.parseJournal(a, text.written(), &all_failure), &pins, &.{ 0, 2 })).len);
}

test "the instrument: the pages served and the tool, in path order; one changed page is another instrument" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const files = [_][2][]const u8{
        .{ "tests/perf/suite.json", "{}" },
        .{ "tests/perf/workloads/dom.html", "<p>dom" },
        .{ "tools/perf_bench/window.zig", "// tool" },
        .{ "tools/perf_bench/README.md", "not hashed" },
    };
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    for ([_][]const u8{ "m1", "m2" }) |m| for (files) |f| {
        const path = try std.fmt.allocPrint(a, "{s}/{s}", .{ m, f[0] });
        try tmp.dir.createDirPath(io, std.fs.path.dirname(path).?);
        try tmp.dir.writeFile(io, .{ .sub_path = path, .data = f[1] });
    };
    const root = try tmp.dir.realPathFileAlloc(io, ".", a);
    const m1 = try std.fs.path.join(a, &.{ root, "m1" });
    const m2 = try std.fs.path.join(a, &.{ root, "m2" });
    const h1 = try instrumentHash(testing.allocator, io, m1);
    try testing.expectEqualStrings(&h1, &(try instrumentHash(testing.allocator, io, m2)));
    // A file outside the instrument changes nothing.
    try tmp.dir.writeFile(io, .{ .sub_path = "m2/tools/perf_bench/README.md", .data = "changed" });
    try testing.expectEqualStrings(&h1, &(try instrumentHash(testing.allocator, io, m2)));
    // A page, or the tool, does.
    try tmp.dir.writeFile(io, .{ .sub_path = "m2/tests/perf/workloads/dom.html", .data = "<p>dom2" });
    const h2 = try instrumentHash(testing.allocator, io, m2);
    try testing.expect(!std.mem.eql(u8, &h1, &h2));
    try tmp.dir.writeFile(io, .{ .sub_path = "m2/tests/perf/workloads/dom.html", .data = "<p>dom" });
    try tmp.dir.writeFile(io, .{ .sub_path = "m2/tools/perf_bench/window.zig", .data = "// tool 2" });
    try testing.expect(!std.mem.eql(u8, &h1, &(try instrumentHash(testing.allocator, io, m2))));
}

/// A frozen console dir in `tmp` at `sub`: its crane names V8 15.7.112.43;
/// its SHA256SUMS hold. Its absolute path.
fn makeConsole(a: Allocator, tmp: *testing.TmpDir, sub: []const u8, commit: []const u8, binary: []const u8) ![]const u8 {
    const io = testing.io;
    try tmp.dir.createDirPath(io, sub);
    const safe = "optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc\ntarget_cpu=apple_m1-fuse_aes\n";
    const j = struct {
        fn f(al: Allocator, d: []const u8, n: []const u8) ![]const u8 {
            return std.fs.path.join(al, &.{ d, n });
        }
    }.f;
    try tmp.dir.writeFile(io, .{ .sub_path = try j(a, sub, "crane"), .data = binary });
    try tmp.dir.writeFile(io, .{ .sub_path = try j(a, sub, "crane.modes"), .data = safe });
    try tmp.dir.writeFile(io, .{ .sub_path = try j(a, sub, "BUILD_INFO"), .data = try std.fmt.allocPrint(a, "host=chat zig=0.17.1 v8=15.7.112.43 tree=lane/x {s}\n", .{commit}) });
    const dir = try tmp.dir.realPathFileAlloc(io, sub, a);
    var sums: Io.Writer.Allocating = .init(a);
    for (console_files) |f| {
        var hex: [64]u8 = undefined;
        try engines.sha256File(io, try std.fs.path.join(a, &.{ dir, f }), &hex);
        try sums.writer.print("{s}  {s}\n", .{ &hex, f });
    }
    try tmp.dir.writeFile(io, .{ .sub_path = try j(a, sub, "SHA256SUMS"), .data = sums.written() });
    return dir;
}

test "the plan: the head's base and every member checked against the head - each refusal named, the rest joined, at most four tips" {
    const io = testing.io;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try makeConsole(a, &tmp, "head-bins/main-0d3ce3b39", "0d3ce3b39", "crane of main V8 15.7.112.43");
    const root = try tmp.dir.realPathFileAlloc(io, ".", a);
    // Six lanes' mirrors, all with one instrument but `odd`'s.
    const owners = [_][]const u8{ "head", "lane2", "lane3", "odd", "lane5", "lane6", "lane7" };
    var text: std.ArrayList(u8) = .empty;
    for (owners, 0..) |o, i| {
        const commit = try std.fmt.allocPrint(a, "{d}{d}{d}{d}{d}{d}{d}aa", .{ i, i, i, i, i, i, i });
        const tip = try makeConsole(a, &tmp, try std.fmt.allocPrint(a, "{s}-bins/tip", .{o}), commit, try std.fmt.allocPrint(a, "crane of {s} V8 15.7.112.43", .{o}));
        try tmp.dir.createDirPath(io, try std.fmt.allocPrint(a, "{s}/tests/perf", .{o}));
        try tmp.dir.writeFile(io, .{ .sub_path = try std.fmt.allocPrint(a, "{s}/tests/perf/suite.json", .{o}), .data = if (std.mem.eql(u8, o, "odd")) "{\"odd\":1}" else "{}" });
        try tmp.dir.writeFile(io, .{ .sub_path = try std.fmt.allocPrint(a, "{s}/tree.head", .{o}), .data = if (std.mem.eql(u8, o, "lane3")) "0123456789\n" else try std.fmt.allocPrint(a, "{s}\n", .{commit}) });
        const mirror = try std.fs.path.join(a, &.{ root, o });
        const out = try std.fmt.allocPrint(a, "{s}/{s}-bins/costpair", .{ root, o });
        try text.print(a, "{s}\t{s}\t{s}/perf_bench window --tip={s} --tip-commit={s} --base={s}/{s}-bins/main --base-commit=0d3ce3b39 --out={s} --tree-head=tree.head\n", .{ o, mirror, tip, tip, commit, root, o, out });
    }
    // lane5's out is there already.
    try tmp.dir.createDirPath(io, "lane5-bins/costpair");
    // The head's command names its own base console.
    const head_text = try std.mem.replaceOwned(u8, a, text.items, try std.fmt.allocPrint(a, "--base={s}/head-bins/main ", .{root}), try std.fmt.allocPrint(a, "--base={s} ", .{base}));
    const lines = try parseGroupFile(a, head_text);
    try testing.expectEqual(@as(usize, 7), lines.len);
    var joined: std.ArrayList(Joined) = .empty;
    const p = try planGroup(a, io, lines, &joined);
    var out: Io.Writer.Allocating = .init(a);
    try writePlan(&out.writer, p);
    const t = out.written();
    try testing.expect(std.mem.indexOf(u8, t, "join head\n") != null);
    try testing.expect(std.mem.indexOf(u8, t, "join lane2\n") != null);
    try testing.expect(std.mem.indexOf(u8, t, "no lane3: the mirror's tree is 0123456789") != null);
    try testing.expect(std.mem.indexOf(u8, t, "no odd: its mirror's tests/perf or tools/perf_bench differ from the head's") != null);
    try testing.expect(std.mem.indexOf(u8, t, "no lane5: ") != null and std.mem.indexOf(u8, t, "exists") != null);
    try testing.expect(std.mem.indexOf(u8, t, "join lane6\n") != null);
    try testing.expect(std.mem.indexOf(u8, t, "join lane7\n") != null);
    try testing.expectEqual(@as(usize, 4), joined.items.len);
    try testing.expectEqualStrings("lane7", joined.items[3].member.owner);
    try testing.expectEqualStrings(try std.fs.path.join(a, &.{ root, "lane2", "tree.head" }), joined.items[1].tree_head.?);

    // A fifth tip that would join waits for the next window.
    const extra = try std.fmt.allocPrint(a, "{s}lane8\t{s}/lane2\t{s}/lane2-bins/tip/perf_bench window --tip={s}/lane2-bins/tip --tip-commit=1111111aa --base=/x --base-commit=0d3ce3b39 --out={s}/lane8-out\n", .{ head_text, root, root, root, root });
    var joined2: std.ArrayList(Joined) = .empty;
    const p2 = try planGroup(a, io, try parseGroupFile(a, extra), &joined2);
    try testing.expect(std.mem.indexOf(u8, p2[p2.len - 1].problem.?, "the group is full (4 tips)") != null);

    // A head that cannot run: every line `no`, nobody joined.
    const bad_head = try std.mem.replaceOwned(u8, a, head_text, base, try std.fs.path.join(a, &.{ root, "nowhere" }));
    var joined3: std.ArrayList(Joined) = .empty;
    const p3 = try planGroup(a, io, try parseGroupFile(a, bad_head), &joined3);
    try testing.expectEqual(@as(usize, 0), joined3.items.len);
    for (p3) |e| try testing.expect(e.problem != null);
}

test "a member's WINDOW: the lines merge_gate reads (the tip's and the base's commit after the last space, only=) and the group it ran in" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base: Console = .{ .dir = "/w/head-bins/main-0d3ce3b39", .commit = "0d3ce3b39", .binary_sha256 = "", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "" };
    const tip: Console = .{ .dir = "/w/nt-bins/tip-b14b57373", .commit = "b14b57373", .binary_sha256 = "", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "" };
    const j: Joined = .{ .member = .{ .owner = "netthread1-c", .mirror = "/w/netthread1-c", .opts = .{ .tip = tip.dir, .tip_commit = tip.commit, .base = "/w/nt-bins/main", .base_commit = "0d3ce3b39", .out = "/w/nt-bins/costpair-b14b57373" } }, .tip = tip, .tree_head = "/w/netthread1-c/.nt/tree.head", .stop_files = &.{} };
    const text = try memberWindowText(a, j, base, "D M C", "/w/head-bins/costgroup-1", 2, 1, "chat", &.{ "dom.build-tree", "load.news" });
    var tip_commit: []const u8 = "";
    var base_commit: []const u8 = "";
    var only: ?[]const u8 = null;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |l| {
        const eq = std.mem.indexOfScalar(u8, l, '=') orelse continue;
        const v = l[eq + 1 ..];
        const commit = if (std.mem.lastIndexOfScalar(u8, v, ' ')) |sp| v[sp + 1 ..] else "";
        if (std.mem.eql(u8, l[0..eq], "tip")) tip_commit = commit;
        if (std.mem.eql(u8, l[0..eq], "base")) base_commit = commit;
        if (std.mem.eql(u8, l[0..eq], "only")) only = v;
    }
    try testing.expectEqualStrings("b14b57373", tip_commit);
    try testing.expectEqualStrings("0d3ce3b39", base_commit);
    try testing.expectEqualStrings("", only.?);
    try testing.expect(std.mem.indexOf(u8, text, "base=/w/head-bins/main-0d3ce3b39 0d3ce3b39\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "shared=/w/head-bins/costgroup-1\nmembers=2\nmember=2 netthread1-c\n") != null);
    // Lane costfast1: the launches, the workloads measured and the OS.
    try testing.expect(std.mem.indexOf(u8, text, "launches=adaptive 3\nworkloads=dom.build-tree,load.news\nos=macos\nsecond_read=near-bar, full launches\n") != null);
}

test "the rows a cost report leaves over the bar, and the group's exit" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const text =
        \\GEOMETRIC MEANS (tip / base, over the headline's workloads)
        \\TIME AND INSTRUCTIONS OVER THE BAR (default pass; over = above the bar with the two sides' launches apart)
        \\  dom.setter-loop  instructions: 1.036 (tip 10 M | base 9 M)
        \\    launches, M    tip: 1 2 3
        \\MEMORY ABOVE THE BAR ON STEADY OR PEAK (the memory pass: the medians of all its launches), AND THE RULE'S VERDICT
        \\  page.observers  memory pass, peak: 1.112 (tip 20 MB | base 18 MB)
        \\      VERDICT: CLEARED (b) - the collected launches form two modes
        \\  page.timers  memory pass, steady: 1.062 (tip 20 MB | base 18 MB)
        \\      VERDICT: OVER THE BAR - (a) the sides share no level
        \\MEMORY ABOVE THE BAR ON THE DEFAULT PASS (the ring on: FOR INFORMATION, never part of the verdict)
        \\  load.app  default pass, steady: 1.2
        \\VERDICT: OVER THE BAR
        \\
    ;
    const rows = try overRows(a, text);
    try testing.expectEqual(@as(usize, 2), rows.len);
    try testing.expectEqualStrings("dom.setter-loop instructions", rows[0]);
    try testing.expectEqualStrings("page.timers steady", rows[1]);
    try testing.expectEqual(@as(usize, 0), (try overRows(a, "TIME AND INSTRUCTIONS OVER THE BAR (default pass)\n  none\nVERDICT: within the bar\n")).len);

    try testing.expectEqual(Exit.within, groupExit(&.{ .within, .within }));
    try testing.expectEqual(Exit.over, groupExit(&.{ .within, .over }));
    try testing.expectEqual(Exit.incomplete, groupExit(&.{ .over, .incomplete, .within }));
    try testing.expectEqual(Exit.stopped, groupExit(&.{ .stopped, .over }));
    try testing.expectEqual(Exit.within, groupExit(&.{}));
}

test "a shared pass's records counted per console: two tips of one engine, each found by its binary" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const pins = [_]engines.Pin{ testPin(.crane_base, "/b/crane"), testPin(.crane, "/t1/crane"), testPin(.crane, "/t2/crane") };
    const workloads = [_][]const u8{"dom.build-tree"};
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..2) |run_index| for (pins) |p| {
        var r = countRecord(p.name, workloads[0], @intCast(run_index), .ok);
        r.engine.binary = p.binary;
        try records.append(a, r);
    };
    try testing.expect((try countRecords(a, records.items, &workloads, 2, &pins)).complete());
    // The second tip's run 1 missing: named by its label.
    const short = try countRecords(a, records.items[0..5], &workloads, 2, &pins);
    try testing.expectEqual(@as(u32, 1), short.missing);
    try testing.expectEqualStrings("crane-2 dom.build-tree run 1", short.first_missing);
    // A tip the window did not pin: another window's.
    var stray = records.items[1];
    stray.engine.binary = "/t3/crane";
    try records.append(a, stray);
    try testing.expectEqual(@as(u32, 1), (try countRecords(a, records.items, &workloads, 2, &pins)).foreign);
}

test "the timing hosts: macos-1.local and macos-2.local (the user, 2026-12-02, lane chat3cal1; renamed 2026-12-15)" {
    // Pinned: a host joins the list only with an A/A of its own (docs/performance.md, "The rules").
    try testing.expectEqual(@as(usize, 2), timing_hosts.len);
    try testing.expectEqualStrings("macos-1", timing_hosts[0]);
    try testing.expectEqualStrings("macos-2", timing_hosts[1]);
    try testing.expect(isTimingHost(&timing_hosts, "macos-1"));
    try testing.expect(isTimingHost(&timing_hosts, "macos-2"));
    // Their names before the rename are the same machines (a Mac not yet renamed reports chat3).
    try testing.expect(isTimingHost(&timing_hosts, "chat"));
    try testing.expect(isTimingHost(&timing_hosts, "chat3"));
    // macos-3, linux-1, a host the network named, a full name and nothing are not.
    for ([_][]const u8{ "macos-3", "chat2", "linux-1", "server1", "Mac", "macos-2.local", "chat3.local", "macos-3x", "chat3x", "" }) |h| try testing.expect(!isTimingHost(&timing_hosts, h));
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const said = try timingHostsText(arena.allocator(), &timing_hosts);
    try testing.expectEqualStrings("macos-1.local or macos-2.local", said);
}

test "the window's host: the Mac's LocalHostName, else hostname -s" {
    // chat3 (macos-2) on 2026-12-01: LocalHostName chat3, `hostname -s` Mac (HostName unset: the network's name).
    try testing.expectEqualStrings("macos-2", hostNameFrom("macos-2\n", "Mac\n"));
    // Linux has no scutil: hostname -s.
    try testing.expectEqualStrings("linux-1", hostNameFrom(null, "linux-1\n"));
    try testing.expectEqualStrings("linux-1", hostNameFrom("  \n", "linux-1"));
}

test "BUILD_INFO's host, and a console timed only on the host that built it" {
    try testing.expectEqualStrings("macos-2", hostOf("host=macos-2 built 2026-12-01 19:19:55 UTC zig=0.17.1-dev+77c319a0f0 v8=15.7.112.43 tree=main-d186db350 commit=d186db350").?);
    try testing.expectEqual(@as(?[]const u8, null), hostOf("tree=base-d186db350 commit=d186db350 v8=15.7.112.43"));
    try testing.expectEqual(@as(?[]const u8, null), hostOf("host= v8=15.7.112.43"));
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c: Console = .{ .dir = "/b/main-1", .commit = "1111111aa", .binary_sha256 = "", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=macos-2 built 2026-12-01 v8=15.7.112.43 commit=1111111aa" };
    try testing.expect((try consoleHostProblem(a, c, "macos-2")) == null);
    try testing.expect(std.mem.indexOf(u8, (try consoleHostProblem(a, c, "macos-1")).?, "built on macos-2, timed on macos-1") != null);
    // A console frozen before the 2026-12-15 rename names the old name: the same machine.
    c.build_info = "host=chat3 built 2026-12-01 v8=15.7.112.43 commit=1111111aa";
    try testing.expect((try consoleHostProblem(a, c, "macos-2")) == null);
    try testing.expect((try consoleHostProblem(a, c, "macos-1")) != null);
    c.build_info = "tree=main-1 commit=1111111aa v8=15.7.112.43";
    try testing.expect(std.mem.indexOf(u8, (try consoleHostProblem(a, c, "macos-1")).?, "names no host=") != null);
}

test "a pair's two consoles are built on one host" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base: Console = .{ .dir = "/b/main-1", .commit = "1111111aa", .binary_sha256 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=macos-2 v8=15.7.112.43 commit=1111111aa" };
    var tip: Console = .{ .dir = "/b/tip-2", .commit = "2222222bb", .binary_sha256 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=macos-2 v8=15.7.112.43 commit=2222222bb" };
    try testing.expect((try pairProblem(a, tip, base, false)) == null);
    // The tip frozen before the 2026-12-15 rename, under the same machine's old name: one host.
    tip.build_info = "host=chat3 v8=15.7.112.43 commit=2222222bb";
    try testing.expect((try pairProblem(a, tip, base, false)) == null);
    tip.build_info = "host=macos-3 v8=15.7.112.43 commit=2222222bb";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, base, false)).?, "two hosts") != null);
    // A base-vs-base pair too: two builds of one commit on two hosts are two layouts.
    var rebuilt = base;
    rebuilt.build_info = "host=macos-1 v8=15.7.112.43 commit=1111111aa";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, rebuilt, base, true)).?, "two hosts") != null);
    // A console that names no host is the timing host's question (consoleHostProblem), not the pair's.
    tip.build_info = "tree=tip-2 v8=15.7.112.43 commit=2222222bb";
    try testing.expect((try pairProblem(a, tip, base, false)) == null);
}

// ---------------------------------------------------------------------------
// Lane build435 (GH #435, [rulings build435-1..3]): a console is built once
// per machine type and timed as a byte copy on a sibling with the same
// toolchain.

test "a byte copy is timed on the host it was copied to: BUILD_INFO names copied_to=<that host> and the build's toolchain=" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var c: Console = .{ .dir = "/b/tip-1", .commit = "1111111aa", .binary_sha256 = "", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=macos-2 built_on=macos-2 toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa\ncopied_to=macos-1 from=macos-2 copied_at=2026-12-14T02:10:00Z" };
    // Timed where it was built, and where it was copied to.
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblem(a, c, "macos-2"));
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblem(a, c, "macos-1"));
    // Not on a host it was never copied to; copied_to names a host by its whole name (macos-1 is not macos-2).
    try testing.expect(std.mem.indexOf(u8, (try consoleHostProblem(a, c, "macos-3")).?, "built on macos-2, timed on macos-3") != null);
    c.build_info = "host=macos-1 built_on=macos-1 toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa\ncopied_to=macos-2 from=macos-1";
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblem(a, c, "macos-2"));
    c.build_info = "host=macos-2 toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa\ncopied_to=macos-33 from=macos-2";
    try testing.expect((try consoleHostProblem(a, c, "macos-1")) != null);
    try testing.expect((try consoleHostProblem(a, c, "macos-2")) == null);
    // A copy made before the 2026-12-15 rename names the old names: the same machines.
    c.build_info = "host=chat3 built_on=chat3 toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa\ncopied_to=chat from=chat3 copied_at=2026-12-14T02:10:00Z";
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblem(a, c, "macos-1"));
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblem(a, c, "macos-2"));
    try testing.expect((try consoleHostProblem(a, c, "macos-3")) != null);
    // A copy with no toolchain= is refused: a freeze from before GH #435 cannot say what built it (main, 12-13).
    c.build_info = "host=macos-2 v8=15.7.112.43 commit=1111111aa\ncopied_to=macos-1 from=macos-2";
    try testing.expect(std.mem.indexOf(u8, (try consoleHostProblem(a, c, "macos-1")).?, "toolchain=") != null);
    // Not copied: the message names the way a copy is made.
    c.build_info = "host=macos-2 toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa";
    try testing.expect(std.mem.indexOf(u8, (try consoleHostProblem(a, c, "macos-1")).?, "crane-pool.sh copy") != null);
    // The group window's check is the same function; an instruction verdict is unchanged.
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblemFor(a, c, "macos-2", .full));
}

test "--same-console: a two-commit pair whose console bytes are one measures the harness; any console byte that differs is refused ([ruling build435-7])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const r = "1111111111111111111111111111111111111111111111111111111111111111";
    const m = "2222222222222222222222222222222222222222222222222222222222222222";
    const pb_tip = "3333333333333333333333333333333333333333333333333333333333333333";
    const pb_base = "4444444444444444444444444444444444444444444444444444444444444444";
    const snap = "5555555555555555555555555555555555555555555555555555555555555555";
    var tip: Console = .{ .dir = "/b/tip-2", .commit = "2222222bb", .binary_sha256 = r, .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=server2 commit=2222222bb", .os = .linux, .files = &.{ .{ .sha256 = r, .file = "crane" }, .{ .sha256 = m, .file = "crane.modes" }, .{ .sha256 = pb_tip, .file = "perf_bench" } } };
    const base: Console = .{ .dir = "/b/main-1", .commit = "1111111aa", .binary_sha256 = r, .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=server2 commit=1111111aa", .os = .linux, .files = &.{ .{ .sha256 = pb_base, .file = "perf_bench" }, .{ .sha256 = m, .file = "crane.modes" }, .{ .sha256 = r, .file = "crane" } } };
    // Without the option, one crane binary under two commits compares nothing.
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, tip, base, .{})).?, "one binary") != null);
    // With it: the console's bytes are one; the harness (perf_bench) may differ, which is what the pair measures.
    try testing.expectEqual(@as(?[]const u8, null), try pairCheck(a, tip, base, .{ .same_console = true }));
    // Any console byte that differs is refused: crane.modes ...
    var other_modes = base;
    other_modes.files = &.{ .{ .sha256 = r, .file = "crane" }, .{ .sha256 = pb_tip, .file = "crane.modes" } };
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, tip, other_modes, .{ .same_console = true })).?, "crane.modes") != null);
    // ... a snapshot one side has and the other has not, or two snapshots ...
    var with_snap = tip;
    with_snap.files = &.{ .{ .sha256 = r, .file = "crane" }, .{ .sha256 = m, .file = "crane.modes" }, .{ .sha256 = snap, .file = "whatwg_snapshot.bin" } };
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, with_snap, base, .{ .same_console = true })).?, "whatwg_snapshot.bin") != null);
    var with_snap2 = base;
    with_snap2.files = &.{ .{ .sha256 = r, .file = "crane" }, .{ .sha256 = m, .file = "crane.modes" }, .{ .sha256 = pb_tip, .file = "whatwg_snapshot.bin" } };
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, with_snap, with_snap2, .{ .same_console = true })).?, "whatwg_snapshot.bin") != null);
    // ... and the crane itself.
    var other_crane = base;
    other_crane.binary_sha256 = snap;
    other_crane.files = &.{ .{ .sha256 = snap, .file = "crane" }, .{ .sha256 = m, .file = "crane.modes" } };
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, tip, other_crane, .{ .same_console = true })).?, "crane") != null);
    // One commit is --same-commit's pair, not this one.
    tip.commit = "1111111aa";
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, tip, base, .{ .same_console = true })).?, "--same-commit") != null);
    // The host and toolchain rules hold as for any pair.
    tip.commit = "2222222bb";
    tip.build_info = "host=server1 commit=2222222bb";
    try testing.expect(std.mem.indexOf(u8, (try pairCheck(a, tip, base, .{ .same_console = true })).?, "two hosts") != null);
    // The option, its exclusion with --same-commit, and WINDOW's line.
    const words = [_][]const u8{ "--tip=/w/t", "--tip-commit=2222222bb", "--base=/w/b", "--base-commit=1111111aa", "--out=/w/o", "--same-console" };
    const o = (try parseOptions(a, &words, true)).ok;
    try testing.expect(o.same_console);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &(words ++ [_][]const u8{"--same-commit"}), true)).problem, "--same-console and --same-commit") != null);
    try testing.expect(std.mem.indexOf(u8, try windowTail(a, o, &.{"dom.a"}, .linux), "same_console=1\n") != null);
    var plain = o;
    plain.same_console = false;
    try testing.expect(std.mem.indexOf(u8, try windowTail(a, plain, &.{"dom.a"}, .linux), "same_console") == null);
    // A shared window takes a member only with the head's choice.
    try testing.expect((try optionsProblem(a, plain, o)) != null);
}

test "the pair-kind line: two binaries, a base-vs-base pair, and nothing more for --same-console, whose own line said it (lane build443)" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const tip: Console = .{ .dir = "/b/tip-2", .commit = "2222222bb", .binary_sha256 = "r", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "" };
    var base = tip;
    base.dir = "/b/main-1";
    base.commit = "1111111aa";
    try testing.expectEqualStrings("check: two different crane binaries", (try pairKindNote(a, tip, base, false, false)).?);
    try testing.expect(std.mem.indexOf(u8, (try pairKindNote(a, tip, tip, true, false)).?, "BASE-VS-BASE pair, 2222222bb against itself (one crane binary)") != null);
    // Two retired consoles say what they are.
    var old_tip = tip;
    old_tip.binary = "repl";
    var old_base = base;
    old_base.binary = "repl";
    try testing.expectEqualStrings("check: two different repl binaries", (try pairKindNote(a, old_tip, old_base, false, false)).?);
    // build435's pair (2026-12-14): the --same-console line, then "two different repl binaries" - which was false.
    try testing.expectEqual(@as(?[]const u8, null), try pairKindNote(a, tip, base, false, true));
}

test "a pair's consoles from two hosts are one build environment when both name the same toolchain=; a missing or another toolchain is two" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const base: Console = .{ .dir = "/b/main-1", .commit = "1111111aa", .binary_sha256 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=chat3 toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa" };
    var tip: Console = .{ .dir = "/b/tip-2", .commit = "2222222bb", .binary_sha256 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", .optimize = "", .target_cpu = "", .v8 = "", .build_info = "host=chat toolchain=0123456789abcdef v8=15.7.112.43 commit=2222222bb\ncopied_to=chat3 from=chat" };
    // chat and chat3 with one toolchain: one build environment.
    try testing.expectEqual(@as(?[]const u8, null), try pairProblem(a, tip, base, false));
    // Another toolchain (chat2's SDK 27.0, 2026-12-13): two.
    tip.build_info = "host=chat2 toolchain=fedcba9876543210 v8=15.7.112.43 commit=2222222bb";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, base, false)).?, "two toolchains") != null);
    // Either side without toolchain=, across hosts: refused as before.
    tip.build_info = "host=chat v8=15.7.112.43 commit=2222222bb";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, base, false)).?, "two hosts") != null);
    var old_base = base;
    old_base.build_info = "host=chat3 v8=15.7.112.43 commit=1111111aa";
    tip.build_info = "host=chat toolchain=0123456789abcdef v8=15.7.112.43 commit=2222222bb";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, old_base, false)).?, "two hosts") != null);
    // One host, two toolchains (a toolchain update between the base's freeze and the tip's): two build environments.
    tip.build_info = "host=chat3 toolchain=fedcba9876543210 v8=15.7.112.43 commit=2222222bb";
    try testing.expect(std.mem.indexOf(u8, (try pairProblem(a, tip, base, false)).?, "two toolchains") != null);
    // One host, one side from before GH #435: as before.
    tip.build_info = "host=chat3 v8=15.7.112.43 commit=2222222bb";
    try testing.expectEqual(@as(?[]const u8, null), try pairProblem(a, tip, base, false));
    // A base-vs-base pair of one commit built on two hosts with one toolchain.
    var rebuilt = base;
    rebuilt.build_info = "host=chat toolchain=0123456789abcdef v8=15.7.112.43 commit=1111111aa";
    try testing.expectEqual(@as(?[]const u8, null), try pairProblem(a, rebuilt, base, true));
}

// ---------------------------------------------------------------------------
// Lane costfast1: adaptive launches, Linux cost pairs, the WINDOW lines.

test "a console's modes: apple_m1 for macOS, x86_64 (Linux's -Dcpu=baseline) for Linux, never native, never another model" {
    const safe = "optimize=root ReleaseSafe, Crane modules ReleaseSafe, C libraries ReleaseSafe, sanitize_c trap, libc malloc";
    try testing.expectEqual(@as(?[]const u8, null), modesProblem(safe ++ "\ntarget_cpu=x86_64\n"));
    try testing.expectEqual(@as(?[]const u8, null), modesProblem(safe ++ "\ntarget_cpu=x86_64+sse4_2\n"));
    try testing.expect(modesProblem(safe ++ "\ntarget_cpu=znver5 (native)\n") != null);
    try testing.expect(modesProblem(safe ++ "\ntarget_cpu=x86_64 (native)\n") != null);
    try testing.expect(modesProblem(safe ++ "\ntarget_cpu=x86_64_v3\n") != null);
    try testing.expectEqual(@as(?TimingOs, .linux), targetOs("x86_64"));
    try testing.expectEqual(@as(?TimingOs, .macos), targetOs("apple_m1-fuse_aes"));
    try testing.expectEqual(@as(?TimingOs, null), targetOs("apple_m4-fuse_aes"));
    try testing.expectEqualStrings("-Dcpu=baseline", TimingOs.linux.cpuFlag());
}

test "the memory pass's allocator settings: macOS's ring off and one magazine; glibc's thresholds fixed on Linux" {
    const mac = TimingOs.macos.memoryEnv();
    try testing.expectEqual(@as(usize, 2), mac.len);
    try testing.expectEqualStrings("MallocLargeCache", mac[0][0]);
    try testing.expectEqualStrings("0", mac[0][1]);
    try testing.expectEqualStrings("MallocMaxMagazines", mac[1][0]);
    const linux = TimingOs.linux.memoryEnv();
    try testing.expectEqual(@as(usize, 1), linux.len);
    try testing.expectEqualStrings("GLIBC_TUNABLES", linux[0][0]);
    try testing.expectEqualStrings("glibc.malloc.mmap_threshold=131072:glibc.malloc.trim_threshold=131072", linux[0][1]);
}

test "an adaptive pass's extension counted over its own runs: runs 3 to 6, and a record of run 1 is another part's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const workloads = [_][]const u8{ "dom.build-tree", "dom.clone-node" };
    const names = [_]engines.Name{ .crane, .crane_base };
    const sides = [_]engines.Pin{ testPin(.crane, "/b/crane"), testPin(.crane_base, "/b/crane") };
    var records: std.ArrayList(journal.Record) = .empty;
    for (3..7) |r| for (names) |n| for (workloads) |w| try records.append(a, countRecord(n, w, @intCast(r), .ok));
    const c = try countRecordsFrom(a, records.items, &workloads, 3, 7, &sides);
    try testing.expect(c.complete());
    try testing.expectEqual(@as(u32, 16), c.expected);
    try records.append(a, countRecord(.crane, "dom.build-tree", 1, .ok));
    const c2 = try countRecordsFrom(a, records.items, &workloads, 3, 7, &sides);
    try testing.expectEqual(@as(u32, 1), c2.foreign);
    try testing.expect(!c2.complete());
    _ = records.pop();
    _ = records.orderedRemove(0);
    const c3 = try countRecordsFrom(a, records.items, &workloads, 3, 7, &sides);
    try testing.expectEqual(@as(u32, 1), c3.missing);
    try testing.expect(std.mem.indexOf(u8, c3.first_missing, "run 3") != null);
}

test "--launches: adaptive by default, full on request, nothing else; a member shares only with the head's" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const words = [_][]const u8{ "--tip=/w/t", "--tip-commit=aa3c9ffd5", "--base=/w/b", "--base-commit=0d3ce3b39", "--out=/w/o" };
    try testing.expect((try parseOptions(a, &words, true)).ok.adaptive);
    try testing.expect(!(try parseOptions(a, &(words ++ [_][]const u8{"--launches=full"}), true)).ok.adaptive);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &(words ++ [_][]const u8{"--launches=some"}), true)).problem, "--launches=some") != null);
    const head = (try parseOptions(a, &words, true)).ok;
    var m = head;
    m.tip_commit = "b14b57373";
    m.adaptive = false;
    try testing.expect(std.mem.indexOf(u8, (try optionsProblem(a, head, m)).?, "--launches") != null);
}

test "the WINDOW lines merge_gate reads since lane costfast1: launches, workloads, os" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var o: Options = .{ .tip = "/w/t", .tip_commit = "a", .out = "/w/o" };
    try testing.expectEqualStrings("launches=adaptive 3\nworkloads=fetch.loopback-small,load.news\nos=linux\nsecond_read=near-bar, full launches\n", try windowTail(a, o, &.{ "fetch.loopback-small", "load.news" }, .linux));
    o.adaptive = false;
    try testing.expectEqualStrings("launches=full\nworkloads=\nos=macos\nsecond_read=near-bar, full launches\n", try windowTail(a, o, &.{}, .macos));
}

test "the near-bar second read: the window's plan is the rows cost reads again, its pages once each, and its cost command names the pass" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    // One page: blob.slice 1.062 over (launches apart), another row within.
    var records: std.ArrayList(journal.Record) = .empty;
    for (0..7) |i| {
        for ([_]struct { engines.Name, f64 }{ .{ .crane, 10.62 }, .{ .crane_base, 10 } }) |side| {
            var r = countRecord(side[0], "blob.slice", @intCast(i), .ok);
            r.wall_ms = try a.dupe(f64, &.{side[1] + @as(f64, @floatFromInt(i)) * 0.001});
            r.page = "workloads/blob.html";
            try records.append(a, r);
            var q = countRecord(side[0], "blob.read", @intCast(i), .ok);
            q.wall_ms = try a.dupe(f64, &.{10});
            q.page = "workloads/blob.html";
            try records.append(a, q);
        }
    }
    const plan = try nearBarPlan(a, records.items);
    try testing.expectEqual(@as(usize, 1), plan.rows.len);
    try testing.expectEqualStrings("blob.slice", plan.rows[0].workload);
    try testing.expectEqual(@as(usize, 1), plan.pages.len);
    try testing.expectEqualStrings("workloads/blob.html", plan.pages[0]);
    // No pair, no plan (the window says why elsewhere).
    try testing.expectEqual(@as(usize, 0), (try nearBarPlan(a, &.{})).rows.len);
    // The cost command: --second only with a default pass and a second read.
    const with = (try costArgsWith(a, "/o", true, true, false, true)).?;
    try testing.expectEqualStrings("--second=/o/second", with[with.len - 1]);
    const without = (try costArgsWith(a, "/o", true, true, false, false)).?;
    try testing.expectEqual(with.len - 1, without.len);
    const memory_only = (try costArgsWith(a, "/o", false, true, false, true)).?;
    try testing.expectEqual(@as(usize, 2), memory_only.len);
    try testing.expectEqualDeep(try costArgs(a, "/o", true, true, true), try costArgsWith(a, "/o", true, true, true, false));
}

// ---------------------------------------------------------------------------
// The instruction verdict (lane linperf1).

test "--verdict=instructions: an instruction verdict at the full seven launches unless --launches says otherwise; another word is refused" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const words = [_][]const u8{ "--tip=/w/t", "--tip-commit=aa3c9ffd5", "--base=/w/b", "--base-commit=0d3ce3b39", "--out=/w/o" };
    try testing.expectEqual(Verdict.full, (try parseOptions(a, &words, true)).ok.verdict);
    const instr = (try parseOptions(a, &(words ++ [_][]const u8{"--verdict=instructions"}), true)).ok;
    try testing.expectEqual(Verdict.instructions, instr.verdict);
    try testing.expect(!instr.adaptive);
    try testing.expect((try parseOptions(a, &(words ++ [_][]const u8{ "--verdict=instructions", "--launches=adaptive" }), true)).ok.adaptive);
    try testing.expect(std.mem.indexOf(u8, (try parseOptions(a, &(words ++ [_][]const u8{"--verdict=time"}), true)).problem, "--verdict=time") != null);
    // A shared window's members share the head's verdict.
    var m = (try parseOptions(a, &words, true)).ok;
    m.tip_commit = "b14b57373";
    m.verdict = .instructions;
    try testing.expect(std.mem.indexOf(u8, (try optionsProblem(a, (try parseOptions(a, &words, true)).ok, m)).?, "--verdict") != null);
}

test "where a verdict is timed: a full one on the Mac timing hosts; an instruction one on a Linux server, never a Mac" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqual(@as(?[]const u8, null), try hostProblem(a, .instructions, &timing_hosts, "linux-1", .linux));
    try testing.expectEqual(@as(?[]const u8, null), try hostProblem(a, .instructions, &timing_hosts, "linux-2", .linux));
    // A server not yet renamed (2026-12-15) is the same machine.
    try testing.expectEqual(@as(?[]const u8, null), try hostProblem(a, .instructions, &timing_hosts, "server1", .linux));
    try testing.expectEqual(@as(?[]const u8, null), try hostProblem(a, .instructions, &timing_hosts, "server2", .linux));
    try testing.expect(std.mem.indexOf(u8, (try hostProblem(a, .instructions, &timing_hosts, "macos-2", .macos)).?, "linux-1 or linux-2") != null);
    try testing.expect(std.mem.indexOf(u8, (try hostProblem(a, .instructions, &timing_hosts, "linux-3", .linux)).?, "linux-1 or linux-2") != null);
    try testing.expectEqual(@as(?[]const u8, null), try hostProblem(a, .full, &timing_hosts, "macos-2", .macos));
    try testing.expectEqual(@as(?[]const u8, null), try hostProblem(a, .full, &timing_hosts, "chat3", .macos));
    try testing.expect(std.mem.indexOf(u8, (try hostProblem(a, .full, &timing_hosts, "linux-1", .linux)).?, "macos-1.local or macos-2.local") != null);
}

test "an instruction verdict takes a console built on either Linux server and timed on the other; a full verdict, only the timing host's own build" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const built_s2: Console = .{ .dir = "/w/tip", .commit = "aaaaaaaaaa", .binary_sha256 = "x", .optimize = "o", .target_cpu = "x86_64", .v8 = "15", .build_info = "host=linux-2 v8=15 commit=aaaaaaaaaa", .os = .linux };
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblemFor(a, built_s2, "linux-1", .instructions));
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblemFor(a, built_s2, "linux-2", .instructions));
    try testing.expect((try consoleHostProblemFor(a, built_s2, "linux-1", .full)) != null);
    // Built before the 2026-12-15 rename: server2 is linux-2.
    var built_old = built_s2;
    built_old.build_info = "host=server2 v8=15 commit=aaaaaaaaaa";
    try testing.expectEqual(@as(?[]const u8, null), try consoleHostProblemFor(a, built_old, "linux-1", .instructions));
    var built_mac = built_s2;
    built_mac.build_info = "host=macos-2 v8=15 commit=aaaaaaaaaa";
    try testing.expect(std.mem.indexOf(u8, (try consoleHostProblemFor(a, built_mac, "linux-1", .instructions)).?, "linux-1 or linux-2") != null);
    var nameless = built_s2;
    nameless.build_info = "v8=15 commit=aaaaaaaaaa";
    try testing.expect((try consoleHostProblemFor(a, nameless, "linux-1", .instructions)) != null);
}

test "an instruction verdict: the default pass and the verdict, no memory pass, no quiet gate, and cost judging instructions" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqual(@as(?[]const u8, null), stepsProblem(.instructions, &.{ .D, .C }));
    try testing.expect(std.mem.indexOf(u8, stepsProblem(.instructions, &.{ .D, .M, .C }).?, "memory") != null);
    try testing.expect(stepsProblem(.instructions, &.{ .D, .P, .C }) != null);
    try testing.expectEqual(@as(?[]const u8, null), stepsProblem(.full, &.{ .D, .M, .C }));
    try testing.expect(!quietGateFor(.instructions));
    try testing.expect(quietGateFor(.full));
    const args = (try costArgsFor(a, "/o", true, false, false, true, .instructions)).?;
    try testing.expectEqualStrings("--judge=instructions", args[args.len - 1]);
    const full = (try costArgsFor(a, "/o", true, false, false, true, .full)).?;
    for (full) |arg| try testing.expect(!std.mem.startsWith(u8, arg, "--judge"));
    var o: Options = .{ .tip = "/w/t", .tip_commit = "a", .out = "/w/o", .verdict = .instructions, .adaptive = false };
    try testing.expectEqualStrings("launches=full\nworkloads=dom.a\nos=linux\nsecond_read=near-bar, full launches\nverdict=instructions\n", try windowTail(a, o, &.{"dom.a"}, .linux));
    o.verdict = .full;
    try testing.expect(std.mem.indexOf(u8, try windowTail(a, o, &.{"dom.a"}, .linux), "verdict=") == null);
}

test "--tip-args: the tip's console run with more flags - its pin's args, a WINDOW line and a note on every line about it; in a shared window from a copy of the console (lane conc1 B6a-1, [ruling conc1-49])" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const words = [_][]const u8{ "--tip=/w/t", "--tip-commit=aa3c9ffd5", "--base=/w/b", "--base-commit=0d3ce3b39", "--out=/w/o" };
    // None given: no args.
    const plain = (try parseOptions(a, &words, true)).ok;
    try testing.expect(plain.tip_args == null);
    const profile = (try parseOptions(a, &(words ++ [_][]const u8{"--tip-args=--renderer-process-limit=2"}), true)).ok;
    try testing.expectEqualStrings("--renderer-process-limit=2", profile.tip_args.?);
    // It is no option a shared window must agree on: the plain tip and the
    // Profile run join one window.
    try testing.expect((try optionsProblem(a, plain, profile)) == null);
    // One console dir is one tip, whatever its args; a copy is another.
    try testing.expect(sameTipConsole("/w/t", "/w/t"));
    try testing.expect(!sameTipConsole("/w/t", "/w/t-profile"));
    // Its rows are labelled another configuration's, never the tip's change.
    try testing.expectEqualStrings("", try argsNote(a, null));
    try testing.expect(std.mem.indexOf(u8, try argsNote(a, "--renderer-process-limit=2"), "RUN WITH --renderer-process-limit=2: another configuration of the tip") != null);
    try testing.expectEqualStrings("", try tipArgsLine(a, null));
    try testing.expect(std.mem.startsWith(u8, try tipArgsLine(a, "--renderer-process-limit=2"), "tip_args=--renderer-process-limit=2\nconfiguration="));
}
