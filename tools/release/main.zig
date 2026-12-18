//! `crane_release`: Crane's nightly - and, when the user tags one, release -
//! builds, from linux-1 (the user, 2026-11-27: "after these 8 are built we
//! should change this to use server1 to build. I also want to have a
//! nightly task to build `main` on github and release a nightly tarball").
//! It replaces the host-only crane-release.sh (bash and inline Python) that
//! lived in ~/crane-release-assets/bin on linux-1 (tools/AGENTS.md, "Tools
//! are Zig").
//!
//!     crane_release nightly [--dry-run [--commit=<full sha>]] [--targets=<t>,...]
//!     crane_release changes <nightly tag> [--repo=<git dir>]
//!     crane_release nightly-hold
//!     crane_release nightly-end
//!     crane_release build-target <target> --tag=<tag> --sha=<short> --out=<dir> [--repo=<dir>]
//!     crane_release prune [--dry-run]
//!     crane_release symbols-upload <nightly tag>
//!     crane_release panic-sites [--dry-run] <nightly tag> <target> <module offset>
//!     crane_release install-units [--dry-run]
//!     crane_release package-check --source=<crane source tarball> --engine=<engine archive dir> [--repo=<dir>]
//!     crane_release install-runner [--dry-run]
//!     crane_release slot-exec --name=<holder> -- <command...>
//!     crane_release ci-hook started|completed
//!     crane_release scan <asset.tar.gz>... [--home=<dir>] [--user=<name>]
//!     crane_release mac-check
//!
//! Every build this tool runs on a pool host - a target, the package check
//! - holds a pool build slot on that host first, the way a crane-remote.sh
//! job does, so it waits out a timed window (an overnight sweep, a cost
//! pair) and a window's drain waits for it (main's ruling, 2026-11-28;
//! tools/release/pool_slot.zig). A build already inside a slot (a
//! crane-remote job, the CI job, `slot-exec`) or a window takes none.
//! `slot-exec` holds one around another command: the systemd unit and the
//! macOS host's script build this tool itself under the previous build of
//! it. `ci-hook` is the CI runner's job hook: every job on the runner holds
//! a slot, whatever its workflow defines (a re-run of an old definition
//! included).
//!
//! `nightly` (linux-1, from the systemd timer in tools/release/systemd/):
//! fetches main into the release root's checkout (/opt/crane/src:
//! targets.Root - a root that names no machine, so the binaries' debug
//! information does not either), builds each target where it is
//! built (tools/release/targets.zig: the Linux ones here, the macOS ones on
//! the macOS host over ssh, with this tool built there from the same
//! commit; a dry run takes whichever macOS host of CRANE_MAC_HOSTS is free,
//! tools/release/nightly_hold.zig `chooseMac`), checks and runs each binary there (`build-target`), gathers the
//! assets and their SHA256SUMS in ~/crane-release-assets/builds/<tag>/,
//! publishes the GitHub pre-release with notes that say how each asset was
//! checked and never which machine built it (tools/release/notes.zig), and prunes (tools/release/retention.zig:
//! tonight's and the two nights before; a per-target Zig cache over its cap
//! is deleted whole; the macOS host's dist/ is emptied after each copy).
//!
//! The nightly holds its place (lane infra1, queue 238, [ruling infra1-1];
//! tools/release/nightly_hold.zig). A held window queue starts no lane
//! window: a drain in progress goes back to the head of its queue, and
//! builds run as usual. The unit's first step, `nightly-hold`, holds this
//! host's queue; `nightly` builds the Mac targets beside the Linux ones
//! (tools/release/phases.zig, queue 261: the 12-06 dry run held the macOS
//! host 157 min for 80 min of Mac builds) and holds the macOS host's queue
//! from the Mac phase's start; each queue goes back when the last build on
//! that host ends, and on every return. A slot wait past an hour raises an ALERT on its host's
//! window queue, naming why it waits. The unit's ExecStopPost,
//! `nightly-end`, runs after every end systemd sees: it releases the holds
//! and writes one line to linux-1's window-queue events, which the relay
//! copies into held-files.md - a note when the nightly published, an ALERT
//! for every other end (12-05's timeout was silent).
//!
//! `build-target`: one target, in the checkout `--repo` (default: the
//! current directory; the nightly's is the root's src/), with the root's
//! warm per-target Zig cache <root>/cache/<target>, its global cache and
//! its links to the toolchain's lib directory and to the V8 archives
//! (~/crane-release-assets/v8/<version>/<target>-static, reached as
//! <root>/v8/...): `zig build crane-release` and `crane-lib-release`, the
//! linkage check and floors (tools/release/linkage.zig), the smoke
//! (tools/release/smoke.zig) where the binary can run, then the asset and
//! its record in `--out`, and the scan of every file of the asset for this
//! machine's paths. The root is CRANE_RELEASE_ROOT, default /opt/crane.
//! The binary is built with the DSN its opt-in crash reports go to
//! (-Dcrash-report-dsn, GitHub #129), which is never in the tree: from
//! CRANE_SENTRY_DSN, else the owner-only file ~/crane-release-assets/
//! sentry-dsn on the host that builds (each release build host keeps
//! one); with neither, the build never sends, and the log says so.
//!
//! `package-check`: crane-lib as a downstream project gets it - fetched by
//! URL and hash, not by path. The source tarball (what `git archive` of the
//! commit gives, which is what `zig fetch git+https://...#<ref>` unpacks:
//! no submodules) is fetched with `zig fetch file://...`, which keeps only
//! build.zig.zon's `.paths`; a copy of examples/zig-consumer names it by
//! that URL and hash and runs `zig build test`, which builds and runs the
//! Zig-module consumer and the C-ABI consumer (both print "ran 42"). The
//! example in the tree names crane by `.path = "../.."`, which sees the
//! whole checkout, so it never showed what a fetched package lacks.
//!
//! `install-runner` (linux-1, once): the self-hosted GitHub Actions runner
//! CI runs on (.github/workflows/test.yml; the user's CI decision,
//! 2026-11-27): GitHub's runner release for linux-x64, its SHA-256 checked
//! against the one its release notes publish, registered for this
//! repository with the labels `self-hosted, Linux, X64, crane-linux-2` (a
//! registration token from the gh authenticated here), and run by the user
//! unit tools/release/systemd/crane-ci-runner.service.
//!
//! `scan`: every file of each release asset read for the build machine's
//! paths (tools/release/scan.zig) - by default this host's home and user
//! name. `build-target` runs it on the asset it wrote and fails the target
//! on any finding, so a nightly that names its builder is never published
//! (the user, 2026-12-02: "strip them").
//!
//! `release <vX.Y.Z> --commit=<full sha>` ([ruling rel01-2] R4, 2026-12-15:
//! the release publishes the way the nightlies do): the nightly's run for
//! the tag main pushed - the same targets, checks, symbols upload and
//! notes - on the release channel: the program is `crane`, its version the
//! tag's, which must be build.zig.zon's; each macOS program is signed with
//! the Developer ID and notarized on the macOS release host, which holds
//! the signing keychain (CRANE_MAC_HOST; tools/release/signing.zig), and a
//! macOS asset that is not is refused; the GitHub releases are
//! `vX.Y.Z` ("Crane X.Y.Z", marked the latest) and `libcrane-vX.Y.Z`, never
//! pre-releases and never pruned. Before anything builds, it checks the
//! signing host (`checkSigningHost`, GitHub #494): what any macOS release
//! host needs (Rosetta 2 among it), the release keychain and its password
//! file, one valid Developer ID Application identity, the notarytool
//! profile answering, and no nightly or dry run building there; it refuses
//! with each thing missing. `mac-check` runs that check alone.
//! docs/releasing.md is the whole process.

const std = @import("std");
const Io = std.Io;
const Allocator = std.mem.Allocator;
const linkage = @import("release_linkage");
const notes_text = @import("release_notes");
const changes = @import("release_changes");
const phases = @import("release_phases");
const package = @import("release_package");
const pool_slot = @import("release_pool_slot");
const workflows = @import("release_workflows");
const remote_shell = @import("release_remote");
const retention = @import("release_retention");
const sentry = @import("release_sentry");
const scan = @import("release_scan");
const panic_sites = @import("release_panic_sites");
const smoke = @import("release_smoke");
const targets = @import("release_targets");
const window_common = @import("window_common");
const nightly_hold = @import("release_nightly_hold");
const signing = @import("release_signing");
const Channel = @import("crane_channel").Channel;

const repo_slug = notes_text.repo_slug;
const repo_url = "https://github.com/" ++ repo_slug ++ ".git";
const engine_version = "15.7.112.43";

const Paths = struct {
    home: []const u8,
    assets: []const u8,
    /// The neutral root the release is built under (targets.Root): its
    /// checkout is `repo`, its V8 link `engine_root`'s parent, its caches
    /// `caches`.
    root: targets.Root,
    root_dir: []const u8,
    repo: []const u8,
    engine_root: []const u8,
    caches: []const u8,
    builds: []const u8,
    logs: []const u8,
    dist: []const u8,
    tool_prefix: []const u8,

    fn init(a: Allocator, home: []const u8, root_dir: []const u8) !Paths {
        const assets = try std.fs.path.join(a, &.{ home, "crane-release-assets" });
        const root: targets.Root = try .init(a, root_dir, engine_version);
        return .{
            .home = home,
            .assets = assets,
            .root = root,
            .root_dir = root_dir,
            .repo = root.src,
            .engine_root = root.engine_root,
            .caches = root.caches,
            .builds = try std.fs.path.join(a, &.{ assets, "builds" }),
            .logs = try std.fs.path.join(a, &.{ assets, "logs" }),
            .dist = try std.fs.path.join(a, &.{ assets, "dist" }),
            .tool_prefix = try std.fs.path.join(a, &.{ assets, "tool" }),
        };
    }
};

/// What a run prints, to stdout (the journal under systemd) and to its log
/// file, each line stamped with the US Eastern time.
const Log = struct {
    io: Io,
    file: ?Io.File = null,
    /// The nightly's Mac phase writes from a thread of its own
    /// (tools/release/phases.zig): one line at a time.
    mutex: Io.Mutex = .init,

    pub fn line(log: *Log, comptime fmt: []const u8, args: anytype) void {
        var stamp_buffer: [40]u8 = undefined;
        const stamp = window_common.easternTime(&stamp_buffer, nowSeconds(log.io), false);
        var buffer: [4096]u8 = undefined;
        const text = std.fmt.bufPrint(&buffer, "[{s}] " ++ fmt ++ "\n", .{stamp} ++ args) catch return;
        log.mutex.lockUncancelable(log.io);
        defer log.mutex.unlock(log.io);
        Io.File.stdout().writeStreamingAll(log.io, text) catch {};
        if (log.file) |f| f.writeStreamingAll(log.io, text) catch {};
    }
};

fn nowSeconds(io: Io) i64 {
    return @intCast(@divFloor(Io.Clock.real.now(io).nanoseconds, std.time.ns_per_s));
}

const Context = struct {
    gpa: Allocator,
    arena: Allocator,
    io: Io,
    env: *const std.process.Environ.Map,
    paths: Paths,
    log: *Log,
    zig: []const u8,
    gh: []const u8,
    mac_host: []const u8,
    dry_run: bool = false,

    /// A pool build slot on this host for the build `name`, or the one this
    /// run already holds (tools/release/pool_slot.zig). A wait past an hour
    /// raises an ALERT on this host's window queue (`SlotLog`).
    fn slot(c: *Context, name: []const u8) !pool_slot.Held {
        var log: SlotLog = .{ .c = c };
        return pool_slot.claim(c.arena, c.io, .{ .home = c.paths.home }, c.env, name, &log);
    }

    /// `bash ~/crane-wq.sh <args...>` at `where`: this host's window queue,
    /// or another host's over ssh (tools/release/nightly_hold.zig). Its
    /// answer goes to the log; error.CommandFailed unless it exits 0.
    fn keeper(c: *Context, where: nightly_hold.Where, args: []const []const u8) !void {
        const argv = try nightly_hold.keeperArgv(c.arena, c.paths.home, where, args, remote_shell.shellQuote);
        const at: []const u8 = switch (where) {
            .here => "this host",
            .host => |h| h,
        };
        const result = std.process.run(c.arena, c.io, .{ .argv = argv }) catch |err| {
            c.log.line("window queue on {s}: {s}: {t}", .{ at, args[0], err });
            return err;
        };
        const out = std.mem.trim(u8, result.stdout, " \t\r\n");
        switch (result.term) {
            .exited => |code| if (code == 0) {
                c.log.line("window queue on {s}: {s}", .{ at, out });
                return;
            },
            else => {},
        }
        c.log.line("window queue on {s}: {s} failed ({any}): {s}{s}", .{ at, args[0], result.term, out, std.mem.trim(u8, result.stderr, " \t\r\n") });
        return error.CommandFailed;
    }

    /// An ALERT on this host's window queue, which the relay copies into
    /// held-files.md; the log keeps it too when the queue cannot.
    fn alert(c: *Context, text: []const u8) void {
        c.keeper(.here, &nightly_hold.alertArgs(text)) catch c.log.line("ALERT (not delivered to the window queue): {s}", .{text});
    }

    fn releaseSlot(c: *Context, held: pool_slot.Held) void {
        pool_slot.release(c.arena, c.io, .{ .home = c.paths.home }, held, c.log);
    }

    /// Run `argv` in `cwd`, its output to this run's stdout; error.CommandFailed
    /// unless it exits 0.
    fn exec(c: *Context, cwd: ?[]const u8, argv: []const []const u8) !void {
        c.log.line("$ {s}", .{try std.mem.join(c.arena, " ", argv)});
        var child = try std.process.spawn(c.io, .{
            .argv = argv,
            .cwd = if (cwd) |d| .{ .path = d } else .inherit,
            .stdin = .ignore,
        });
        const term = try child.wait(c.io);
        switch (term) {
            .exited => |code| if (code == 0) return else c.log.line("  exited {d}", .{code}),
            else => c.log.line("  ended: {any}", .{term}),
        }
        return error.CommandFailed;
    }

    /// Run `argv` and answer its stdout, trimmed; error.CommandFailed
    /// unless it exits 0.
    fn capture(c: *Context, cwd: ?[]const u8, argv: []const []const u8) ![]const u8 {
        const result = try std.process.run(c.arena, c.io, .{
            .argv = argv,
            .cwd = if (cwd) |d| .{ .path = d } else .inherit,
        });
        switch (result.term) {
            .exited => |code| if (code == 0) return std.mem.trim(u8, result.stdout, " \t\r\n"),
            else => {},
        }
        c.log.line("$ {s}: failed: {s}", .{ try std.mem.join(c.arena, " ", argv), std.mem.trim(u8, result.stderr, " \t\r\n") });
        return error.CommandFailed;
    }
};

/// The log a release build's slot claim writes to: `Log`'s lines, and the
/// wait alert (pool_slot.claim) as an ALERT on this host's window queue.
const SlotLog = struct {
    c: *Context,

    pub fn line(s: *SlotLog, comptime fmt: []const u8, args: anytype) void {
        s.c.log.line(fmt, args);
    }

    pub fn waitAlert(s: *SlotLog, text: []const u8) void {
        s.c.log.line("pool slot: ALERT: {s}", .{text});
        s.c.alert(text);
    }
};

const usage =
    \\usage: crane_release nightly [--dry-run [--commit=<full sha>]] [--targets=<target>,...]
    \\       crane_release release <vX.Y.Z> --commit=<full sha> [--dry-run] [--targets=<target>,...]
    \\       crane_release changes <nightly tag> [--repo=<git dir>]
    \\       crane_release nightly-hold
    \\       crane_release nightly-end
    \\       crane_release build-target <target> --tag=<tag> --sha=<short sha> --out=<dir> [--repo=<dir>]
    \\       crane_release prune [--dry-run]
    \\       crane_release symbols-upload <nightly tag>
    \\       crane_release panic-sites [--dry-run] <nightly tag> <target> <module offset>
    \\       crane_release install-units [--dry-run]
    \\       crane_release package-check --source=<crane source tarball> --engine=<engine archive dir> [--repo=<dir>]
    \\       crane_release install-runner [--dry-run]
    \\       crane_release slot-exec --name=<holder> -- <command...>
    \\       crane_release ci-hook started|completed
    \\       crane_release scan <asset.tar.gz>... [--home=<dir>] [--user=<name>]
    \\       crane_release mac-check
    \\targets: linux-x86_64, linux-arm64, macos-arm64, macos-x86_64
    \\
;

pub fn main(init: std.process.Init) !u8 {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    var log: Log = .{ .io = io };
    if (args.len < 2) {
        try Io.File.stderr().writeStreamingAll(io, usage);
        return 2;
    }
    const home = init.environ_map.get("HOME") orelse {
        log.line("crane_release: HOME is not set", .{});
        return 2;
    };
    var c: Context = .{
        .gpa = std.heap.c_allocator,
        .arena = arena,
        .io = io,
        .env = init.environ_map,
        .paths = paths: {
            var paths: Paths = try .init(arena, home, init.environ_map.get("CRANE_RELEASE_ROOT") orelse targets.default_root);
            // A run outside the nightly (a lane's checkout, CI) keeps its own
            // Zig caches: a cache's manifests record some inputs by absolute
            // path, so two checkouts must not share one.
            if (init.environ_map.get("CRANE_RELEASE_CACHES")) |dir| paths.caches = dir;
            break :paths paths;
        },
        .log = &log,
        .zig = init.environ_map.get("CRANE_RELEASE_ZIG") orelse "zig",
        .gh = init.environ_map.get("CRANE_RELEASE_GH") orelse try std.fs.path.join(arena, &.{ home, ".local", "bin", "gh" }),
        .mac_host = init.environ_map.get("CRANE_MAC_HOST") orelse targets.default_mac_host,
    };
    const command = args[1];
    if (std.mem.eql(u8, command, "slot-exec")) return slotExec(&c, args[2..]);
    if (std.mem.eql(u8, command, "ci-hook")) return ciHook(&c, if (args.len > 2) args[2] else "");
    if (std.mem.eql(u8, command, "scan")) return scanCommand(&c, args[2..]);
    // Its own arguments: three positional ones, which the shared loop below
    // refuses ([ruling infra2-9]).
    if (std.mem.eql(u8, command, "panic-sites")) {
        const parsed = panic_sites.parseArgs(args[2..]) catch |err| {
            log.line("crane_release panic-sites: {s}", .{if (err == error.Offset) "the module offset is hex (0x optional)" else "usage: crane_release panic-sites [--dry-run] <nightly tag> <target> <module offset>"});
            return 2;
        };
        return panicSites(&c, parsed.tag, parsed.target, parsed.offset, parsed.dry_run) catch |err| {
            log.line("panic-sites: FAILED: {t}", .{err});
            return 1;
        };
    }
    if (std.mem.eql(u8, command, "changes")) return changesCommand(&c, args[2..]) catch |err| {
        log.line("changes: FAILED: {t}", .{err});
        return 1;
    };
    if (std.mem.eql(u8, command, "mac-check")) {
        checkSigningHost(&c) catch return 1;
        return 0;
    }
    if (std.mem.eql(u8, command, "nightly-hold")) return nightlyHold(&c);
    if (std.mem.eql(u8, command, "nightly-end")) return nightlyEnd(&c);
    var target_list: ?[]const u8 = null;
    var tag: ?[]const u8 = null;
    var sha: ?[]const u8 = null;
    var out: ?[]const u8 = null;
    var repo: ?[]const u8 = null;
    var positional: ?[]const u8 = null;
    var source: ?[]const u8 = null;
    var engine: ?[]const u8 = null;
    var commit: ?[]const u8 = null;
    for (args[2..]) |arg| {
        if (std.mem.eql(u8, arg, "--dry-run")) {
            c.dry_run = true;
        } else if (std.mem.startsWith(u8, arg, "--targets=")) {
            target_list = arg["--targets=".len..];
        } else if (std.mem.startsWith(u8, arg, "--tag=")) {
            tag = arg["--tag=".len..];
        } else if (std.mem.startsWith(u8, arg, "--sha=")) {
            sha = arg["--sha=".len..];
        } else if (std.mem.startsWith(u8, arg, "--out=")) {
            out = arg["--out=".len..];
        } else if (std.mem.startsWith(u8, arg, "--repo=")) {
            repo = arg["--repo=".len..];
        } else if (std.mem.startsWith(u8, arg, "--source=")) {
            source = arg["--source=".len..];
        } else if (std.mem.startsWith(u8, arg, "--engine=")) {
            engine = arg["--engine=".len..];
        } else if (std.mem.startsWith(u8, arg, "--commit=")) {
            commit = arg["--commit=".len..];
        } else if (positional == null and !std.mem.startsWith(u8, arg, "-")) {
            positional = arg;
        } else {
            log.line("crane_release: {s}: unknown argument", .{arg});
            try Io.File.stderr().writeStreamingAll(io, usage);
            return 2;
        }
    }
    if (std.mem.eql(u8, command, "nightly")) {
        const ref = phases.sourceRef(c.dry_run, commit) catch |err| {
            log.line("crane_release: --commit=<full sha> builds that commit in a dry run only ({t})", .{err});
            return 2;
        };
        return publishRun(&c, .nightly, target_list, ref);
    }
    if (std.mem.eql(u8, command, "release")) {
        const release_tag = positional orelse "";
        if (targets.channelOf(release_tag) != .release) {
            log.line("crane_release release: {s}: a release's tag is v<major>.<minor>.<patch> (build.zig.zon's .version)", .{release_tag});
            return 2;
        }
        const full = commit orelse "";
        if (!isFullSha(full)) {
            log.line("crane_release release {s}: --commit=<the full 40-digit commit the tag names> is required", .{release_tag});
            return 2;
        }
        return publishRun(&c, .{ .release = release_tag }, target_list, full);
    }
    if (std.mem.eql(u8, command, "build-target")) {
        const t = targets.byName(positional orelse "") orelse {
            log.line("crane_release: build-target needs one of the targets", .{});
            return 2;
        };
        if (tag == null or sha == null or out == null) {
            log.line("crane_release: build-target needs --tag, --sha and --out", .{});
            return 2;
        }
        buildTarget(&c, t, repo orelse ".", tag.?, sha.?, out.?) catch |err| {
            log.line("{s}: FAILED: {t}", .{ t.name, err });
            return 1;
        };
        return 0;
    }
    if (std.mem.eql(u8, command, "symbols-upload")) {
        if (args.len < 3) {
            log.line("usage: crane_release symbols-upload <nightly tag>", .{});
            return 2;
        }
        return symbolsUpload(&c, args[2]) catch |err| {
            log.line("symbols-upload: FAILED: {t}", .{err});
            return 1;
        };
    }
    if (std.mem.eql(u8, command, "prune")) {
        prune(&c) catch |err| {
            log.line("prune: FAILED: {t}", .{err});
            return 1;
        };
        return 0;
    }
    if (std.mem.eql(u8, command, "package-check")) {
        if (source == null or engine == null) {
            log.line("crane_release: package-check needs --source and --engine", .{});
            return 2;
        }
        packageCheck(&c, repo orelse ".", source.?, engine.?, null) catch |err| {
            log.line("package-check: FAILED: {t}", .{err});
            return 1;
        };
        return 0;
    }
    if (std.mem.eql(u8, command, "install-runner")) {
        installRunner(&c, repo orelse c.paths.repo) catch |err| {
            log.line("install-runner: FAILED: {t}", .{err});
            return 1;
        };
        return 0;
    }
    if (std.mem.eql(u8, command, "install-units")) {
        installUnits(&c) catch |err| {
            log.line("install-units: FAILED: {t}", .{err});
            return 1;
        };
        return 0;
    }
    try Io.File.stderr().writeStreamingAll(io, usage);
    return 2;
}

/// What a run publishes: tonight's nightly, or the release a tag names
/// ([ruling rel01-2] R4: the same pipeline - its builds, checks, symbols,
/// notes and GitHub release - for both channels).
const Run = union(enum) {
    nightly,
    release: []const u8,

    fn channel(r: Run) Channel {
        return switch (r) {
            .nightly => .nightly,
            .release => .release,
        };
    }
};

/// The nightly, or a release: see the file's comment.
fn publishRun(c: *Context, what: Run, target_list: ?[]const u8, ref: []const u8) !u8 {
    const io = c.io;
    try Io.Dir.cwd().createDirPath(io, c.paths.logs);
    try Io.Dir.cwd().createDirPath(io, c.paths.builds);

    // One run at a time (the timer's, a run by hand).
    const lock_path = try std.fs.path.join(c.arena, &.{ c.paths.assets, "release.lock" });
    var lock = try Io.Dir.cwd().createFile(io, lock_path, .{ .truncate = false });
    defer lock.close(io);
    if (!try lock.tryLock(io, .exclusive)) {
        c.log.line("crane_release: another run holds {s}", .{lock_path});
        return 1;
    }

    const now = nowSeconds(io);
    const tag = switch (what) {
        .nightly => try tonightTag(c),
        .release => |t| t,
    };
    const channel = what.channel();

    var stamp_buffer: [24]u8 = undefined;
    const log_path = try std.fmt.allocPrint(c.arena, "{s}/{s}-{s}.log", .{ c.paths.logs, tag, window_common.utcStamp(&stamp_buffer, now) });
    c.log.file = try Io.Dir.cwd().createFile(io, log_path, .{ .truncate = true });
    defer if (c.log.file) |f| f.close(io);
    c.log.line("=== Crane {t} {s} ({s}) ===", .{ channel, tag, if (c.dry_run) "dry run: nothing is published or pruned on GitHub" else "publishing" });

    var chosen: std.ArrayList(targets.Target) = .empty;
    if (target_list) |list| {
        var it = std.mem.splitScalar(u8, list, ',');
        while (it.next()) |name| try chosen.append(c.arena, targets.byName(name) orelse {
            c.log.line("crane_release: {s}: not a target", .{name});
            return 2;
        });
    } else try chosen.appendSlice(c.arena, &targets.all);

    // The window queues of the hosts it builds on: this host's from the
    // start (the unit's nightly-hold took it already), the macOS host's from
    // the Mac phase's start (tools/release/phases.zig, queue 261); each
    // given back after its last build there, and here on every return.
    var holds: Holds = .{};
    const ended_note = try std.fmt.allocPrint(c.arena, "{s}: the run ended", .{tag});
    defer releaseQueues(c, &holds, ended_note);

    // main, fetched into the neutral root's checkout.
    try prepareRoot(c);
    if (Io.Dir.cwd().access(io, try std.fs.path.join(c.arena, &.{ c.paths.repo, ".git" }), .{})) |_| {} else |_| {
        try c.exec(null, &.{ "git", "clone", "--depth", "1", repo_url, c.paths.repo });
    }
    try c.exec(c.paths.repo, &.{ "git", "fetch", "--depth", "1", "origin", ref });
    try c.exec(c.paths.repo, &.{ "git", "reset", "--hard", "FETCH_HEAD" });
    const full_sha = try c.capture(c.paths.repo, &.{ "git", "rev-parse", "HEAD" });
    if (!std.mem.eql(u8, ref, "main") and !std.mem.eql(u8, ref, full_sha)) {
        c.log.line("crane_release: fetched {s}, not --commit={s}", .{ full_sha, ref });
        return 1;
    }
    const short_sha = try c.capture(c.paths.repo, &.{ "git", "rev-parse", "--short=9", "HEAD" });
    c.log.line("{s} is {s} ({s})", .{ if (std.mem.eql(u8, ref, "main")) "main" else "--commit", short_sha, full_sha });
    // A release publishes only the tree that says it is that version
    // (build.zig.zon, the one version string) at the commit its pushed tag
    // names: main tags first, then runs the release.
    if (what == .release) {
        const zon = try Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(c.arena, &.{ c.paths.repo, "build.zig.zon" }), c.arena, .limited(1 << 20));
        const version = targets.releaseVersion(tag, zon) catch |err| {
            c.log.line("crane_release release {s}: build.zig.zon at {s} does not say this version ({t}): bump .version there first", .{ tag, short_sha, err });
            return 1;
        };
        const listed = try c.capture(c.paths.repo, &.{ "git", "ls-remote", "--tags", "origin" });
        if (targets.tagCommit(listed, tag)) |tagged| {
            if (!std.mem.eql(u8, tagged, full_sha)) {
                c.log.line("crane_release release {s}: the pushed tag names {s}, not --commit={s}", .{ tag, tagged, full_sha });
                return 1;
            }
        } else if (!c.dry_run) {
            c.log.line("crane_release release {s}: no such tag on origin: push the tag (docs/releasing.md) before publishing", .{tag});
            return 1;
        }
        c.log.line("release {s}: version {s}, build.zig.zon's, at the tag's commit", .{ tag, version });
    }

    const staging = try std.fmt.allocPrint(c.arena, "{s}/{s}.staging", .{ c.paths.builds, tag });
    Io.Dir.cwd().deleteTree(io, staging) catch {};
    try Io.Dir.cwd().createDirPath(io, staging);

    // A dry run's macOS host (lane drain1, [ruling drain1-5]): of the hosts
    // CRANE_MAC_HOSTS names, the ready one that no nightly or other dry run
    // holds and whose running window ends first. The nightly keeps its own.
    // A release's macOS targets build on CRANE_MAC_HOST, the signing host,
    // dry run or not: no other Mac holds the release keychain.
    for (chosen.items) |t| if (t.builder == .macos) {
        if (what == .release) {
            c.log.line("release: the macOS targets build and are signed on {s} (CRANE_MAC_HOST)", .{c.mac_host});
            checkSigningHost(c) catch |err| {
                c.log.line("=== the signing host {s} cannot build and sign this release ({t}): nothing was built ===", .{ c.mac_host, err });
                return 1;
            };
            break;
        }
        if (c.env.get(nightly_hold.mac_hosts_env)) |list| {
            if (!c.dry_run) {
                c.log.line("{s} is read by a dry run only; the nightly builds the macOS targets on {s}", .{ nightly_hold.mac_hosts_env, c.mac_host });
            } else {
                c.mac_host = chooseDryRunMac(c, list) catch |err| {
                    c.log.line("=== no macOS host can take the dry run's macOS targets ({t}): nothing was built ===", .{err});
                    return 1;
                };
            }
        }
        break;
    };

    // The Mac phase runs on a thread of its own with its own arena; the log
    // is shared (one line at a time).
    var mac_arena: std.heap.ArenaAllocator = .init(c.gpa);
    defer mac_arena.deinit();
    var mac_c = c.*;
    mac_c.arena = mac_arena.allocator();
    var builders: std.ArrayList(phases.Builder) = .empty;
    for (chosen.items) |t| try builders.append(c.arena, switch (t.builder) {
        .linux => .linux,
        .macos => .macos,
    });
    var nr: NightlyRunner = .{
        .c = c,
        .mac_c = &mac_c,
        .holds = &holds,
        .tag = tag,
        .full_sha = full_sha,
        .short_sha = short_sha,
        .staging = staging,
        .chosen = chosen.items,
        .done_note = try nightly_hold.doneNote(c.arena, tag, c.dry_run),
    };
    const failed = phases.run(nr.runner(), builders.items);
    if (failed != 0) {
        c.log.line("=== {d} failed (of {d} targets and the package check): nothing is published; the assets that built are in {s} ===", .{ failed, chosen.items.len, staging });
        return 1;
    }

    std.mem.sort(targets.Target, chosen.items, {}, struct {
        fn lessThan(_: void, a: targets.Target, b: targets.Target) bool {
            return std.mem.order(u8, a.name, b.name) == .lt;
        }
    }.lessThan);

    // Two releases (queue 268): the CLI's (the program and its symbols) and
    // the library's own series. Each its SHA256SUMS.txt, in name order as
    // sha256sum -c reads it, and its NOTES.md.
    var lib_tag_buffer: [64]u8 = undefined;
    const lib_tag = try c.arena.dupe(u8, try retention.seriesTag(&lib_tag_buffer, .lib, tag));
    const lib_staging = try std.fmt.allocPrint(c.arena, "{s}/{s}.staging", .{ c.paths.builds, lib_tag });
    Io.Dir.cwd().deleteTree(io, lib_staging) catch {};
    try Io.Dir.cwd().createDirPath(io, lib_staging);
    var sums: std.ArrayList(u8) = .empty;
    var lib_sums: std.ArrayList(u8) = .empty;
    var entries: std.ArrayList(notes_text.Entry) = .empty;
    var lib_entries: std.ArrayList(notes_text.Entry) = .empty;
    for (chosen.items) |t| {
        const record = Io.Dir.cwd().readFileAlloc(io, try std.fmt.allocPrint(c.arena, "{s}/crane-{s}-{s}.info", .{ staging, tag, t.name }), c.arena, .limited(64 << 10)) catch "";
        const summary = field(record, "summary") orelse "(no build record)";
        for ([_]package.Asset{ .cli, .symbols }) |kind| {
            const asset = try std.fmt.allocPrint(c.arena, "{s}.tar.gz", .{try package.assetName(c.arena, kind, tag, t.name)});
            var hex: [64]u8 = undefined;
            try window_common.sha256File(io, try std.fs.path.join(c.arena, &.{ staging, asset }), &hex);
            try sums.print(c.arena, "{s}  {s}\n", .{ &hex, asset });
            try entries.append(c.arena, .{ .asset = asset, .summary = switch (kind) {
                .cli => summary,
                else => notes_text.symbolsSummary(tag, if (t.builder == .macos) .dsym else .debuglink),
            } });
        }
        const lib_asset = try std.fmt.allocPrint(c.arena, "{s}.tar.gz", .{try package.assetName(c.arena, .lib, tag, t.name)});
        try Io.Dir.cwd().rename(try std.fs.path.join(c.arena, &.{ staging, lib_asset }), Io.Dir.cwd(), try std.fs.path.join(c.arena, &.{ lib_staging, lib_asset }), io);
        var hex: [64]u8 = undefined;
        try window_common.sha256File(io, try std.fs.path.join(c.arena, &.{ lib_staging, lib_asset }), &hex);
        try lib_sums.print(c.arena, "{s}  {s}\n", .{ &hex, lib_asset });
        try lib_entries.append(c.arena, .{ .asset = lib_asset, .summary = summary });
        // A release's macOS program: Apple's notarization log, published
        // beside it ([ruling rel01-4]); build-target wrote it.
        if (signing.required(channel, t.builder == .macos)) {
            const log_name = try notaryLogName(c.arena, tag, t.name);
            Io.Dir.cwd().access(io, try std.fs.path.join(c.arena, &.{ staging, log_name }), .{}) catch {
                c.log.line("{s}: no notarization log {s}: a release's macOS program is notarized, or nothing is published", .{ t.name, log_name });
                return 1;
            };
        }
    }
    var built_buffer: [40]u8 = undefined;
    const built_at = window_common.easternTime(&built_buffer, nowSeconds(io), true);
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(c.arena, &.{ staging, "SHA256SUMS.txt" }), .data = sums.items });
    // The "Changes since" facts and their written summary; without them
    // (no earlier nightly, GitHub or git failing) the notes are as before.
    // A release's window is from the release before it; the first release
    // points at its CHANGELOG.md section instead.
    const since = changesFor(c, channel, tag, full_sha, null);
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(c.arena, &.{ staging, "NOTES.md" }), .data = try notes_text.releaseNotesWith(c.arena, tag, short_sha, full_sha, entries.items, built_at, if (since) |s| s.section else null) });
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(c.arena, &.{ lib_staging, "SHA256SUMS.txt" }), .data = lib_sums.items });
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(c.arena, &.{ lib_staging, "NOTES.md" }), .data = try notes_text.libraryNotesWith(c.arena, lib_tag, short_sha, full_sha, lib_entries.items, built_at, if (since) |s| s.pointer else null) });

    // The debug information goes to Sentry (a dry run uploads too: debug
    // files are keyed by their IDs) and to linux-1's 90-day archive before
    // anything is published; a failed upload publishes nothing (queue 268a).
    // A dry run's assets never replace a nightly's (package.localDirs).
    const dirs = try package.localDirs(c.arena, c.paths.assets, tag, lib_tag, c.dry_run);
    for (dirs.replaced) |d| {
        Io.Dir.cwd().deleteTree(io, d) catch {};
        try Io.Dir.cwd().createDirPath(io, d);
    }
    try uploadSymbols(c, staging, tag, chosen.items);
    try archiveSymbols(c, staging, tag, chosen.items, dirs.symbols);

    const final = dirs.cli;
    const lib_final = dirs.lib;
    for ([_][2][]const u8{ .{ staging, final }, .{ lib_staging, lib_final } }) |pair| {
        Io.Dir.cwd().deleteTree(io, pair[1]) catch {};
        try Io.Dir.cwd().rename(pair[0], Io.Dir.cwd(), pair[1], io);
        c.log.line("assets in {s}", .{pair[1]});
    }

    if (c.dry_run) {
        c.log.line("=== DRY RUN done: nothing published; GitHub not pruned ===", .{});
        try pruneLocal(c);
        return 0;
    }
    try publish(c, channel, .cli, tag, full_sha, final, chosen.items);
    try publish(c, channel, .lib, lib_tag, full_sha, lib_final, chosen.items);
    // A release is never pruned (retention.zig: only nightly-* tags are);
    // the nightlies' prune runs with the nightly.
    if (what == .nightly) try prune(c);
    c.log.line("=== DONE {s} ===", .{tag});
    return 0;
}

/// A release's macOS target's notarization log, an asset of its release.
fn notaryLogName(a: Allocator, tag: []const u8, target: []const u8) ![]const u8 {
    return std.fmt.allocPrint(a, "crane-{s}-{s}.notary.json", .{ tag, target });
}

/// The pinned sentry-cli (tools/release/sentry.zig) in
/// ~/crane-release-assets/tools/, downloaded once and checked against its
/// SHA-256 before every use.
fn sentryCli(c: *Context) ![]const u8 {
    const a = c.arena;
    const io = c.io;
    const dir = try std.fs.path.join(a, &.{ c.paths.assets, "tools" });
    try Io.Dir.cwd().createDirPath(io, dir);
    const path = try std.fs.path.join(a, &.{ dir, "sentry-cli-" ++ sentry.cli_version });
    const have = Io.Dir.cwd().readFileAlloc(io, path, a, .limited(256 << 20)) catch null;
    if (have == null or !sentry.isPinned(have.?)) {
        const part = try std.fmt.allocPrint(a, "{s}.part", .{path});
        try c.exec(null, &.{ "curl", "-fsSL", "-o", part, try sentry.downloadUrl(a) });
        const got = try Io.Dir.cwd().readFileAlloc(io, part, a, .limited(256 << 20));
        if (!sentry.isPinned(got)) {
            Io.Dir.cwd().deleteFile(io, part) catch {};
            c.log.line("symbols: the downloaded sentry-cli {s} is not the pinned one (SHA-256 {s}): refused", .{ sentry.cli_version, sentry.cli_sha256 });
            return error.SentryCliNotPinned;
        }
        try c.exec(null, &.{ "chmod", "755", part });
        try Io.Dir.cwd().rename(part, Io.Dir.cwd(), path, io);
    }
    return path;
}

/// Every target's debug information (the symbols assets in `dir`) to
/// Sentry: each file checked (`debug-files check`), then one `debug-files
/// upload --wait`. The token reaches sentry-cli only through its
/// environment: never a command line, never the log.
fn uploadSymbols(c: *Context, dir: []const u8, tag: []const u8, chosen: []const targets.Target) !void {
    const a = c.arena;
    const io = c.io;
    const token_path = try std.fs.path.join(a, &.{ c.paths.assets, "sentry-auth-token" });
    const project_path = try std.fs.path.join(a, &.{ c.paths.assets, "sentry-project" });
    const token_text = Io.Dir.cwd().readFileAlloc(io, token_path, a, .limited(64 << 10)) catch |err| {
        c.log.line("symbols: cannot read {s} ({t}): nothing is published", .{ token_path, err });
        return error.SentryToken;
    };
    const token = sentry.token(token_text) orelse {
        c.log.line("symbols: {s} is empty: nothing is published", .{token_path});
        return error.SentryToken;
    };
    const project_text = Io.Dir.cwd().readFileAlloc(io, project_path, a, .limited(64 << 10)) catch "";
    const project = sentry.parseProject(project_text) orelse {
        c.log.line("symbols: {s} does not hold <org>/<project>: nothing is published", .{project_path});
        return error.SentryProject;
    };
    const cli = try sentryCli(c);

    const unpacked = try std.fs.path.join(a, &.{ dir, "symbols.unpacked" });
    Io.Dir.cwd().deleteTree(io, unpacked) catch {};
    try Io.Dir.cwd().createDirPath(io, unpacked);
    defer Io.Dir.cwd().deleteTree(io, unpacked) catch {};
    var files: std.ArrayList([]const u8) = .empty;
    for (chosen) |t| {
        const asset = try std.fmt.allocPrint(a, "{s}/{s}.tar.gz", .{ dir, try package.assetName(a, .symbols, tag, t.name) });
        try c.exec(null, &.{ "tar", "-xzf", asset, "-C", unpacked });
        // The tag's channel names the program (a release's is `crane`).
        const tag_channel: Channel = targets.channelOf(tag) orelse .nightly;
        const name = tag_channel.binaryName();
        // The debug file itself: sentry-cli's `check` reads a file, not a
        // bundle (12-07 dry run #3: the .dSYM directory failed the check),
        // and `upload` takes the file as well.
        const top = try package.topDirectory(a, .symbols, tag, t.name);
        const file = switch (t.builder) {
            .macos => try std.fmt.allocPrint(a, "{s}/{s}/bin/{s}.dSYM/Contents/Resources/DWARF/{s}", .{ unpacked, top, name, name }),
            .linux => try std.fmt.allocPrint(a, "{s}/{s}/bin/{s}.debug", .{ unpacked, top, name }),
        };
        const report = try c.capture(null, try sentry.checkArgv(a, cli, file));
        c.log.line("symbols: {s}: {s}", .{ t.name, report[0..@min(report.len, 400)] });
        try files.append(a, file);
    }
    var env = try c.env.clone(a);
    try env.put(sentry.token_variable, token);
    const argv = try sentry.uploadArgv(a, cli, project, files.items);
    c.log.line("$ {s} (the token in its environment)", .{try std.mem.join(a, " ", argv)});
    const result = try std.process.run(a, io, .{ .argv = argv, .environ_map = &env });
    var lines = std.mem.splitScalar(u8, std.mem.trim(u8, result.stdout, " \t\r\n"), '\n');
    while (lines.next()) |l| if (l.len > 0) c.log.line("  {s}", .{l});
    if (!result.term.success()) {
        c.log.line("symbols: upload FAILED ({any}): {s}", .{ result.term, std.mem.trim(u8, result.stderr, " \t\r\n") });
        return error.SentryUpload;
    }
    c.log.line("symbols: {d} debug files on Sentry ({s}/{s})", .{ files.items.len, project.org, project.project });
}

/// The symbols assets to linux-1's archive, ~/crane-release-assets/symbols/
/// <tag>/, kept 90 days (`retention.symbols_keep_days`) - for a crash report
/// Sentry can no longer symbolize: `crane_release symbols-upload <tag>`.
fn archiveSymbols(c: *Context, dir: []const u8, tag: []const u8, chosen: []const targets.Target, into: []const u8) !void {
    const a = c.arena;
    const io = c.io;
    const root = try std.fs.path.join(a, &.{ c.paths.assets, "symbols" });
    try Io.Dir.cwd().createDirPath(io, into);
    for (chosen) |t| {
        const asset = try std.fmt.allocPrint(a, "{s}.tar.gz", .{try package.assetName(a, .symbols, tag, t.name)});
        try Io.Dir.cwd().copyFile(try std.fs.path.join(a, &.{ dir, asset }), Io.Dir.cwd(), try std.fs.path.join(a, &.{ into, asset }), io, .{});
    }
    c.log.line("symbols: archived in {s}", .{into});
    var archive = Io.Dir.cwd().openDir(io, root, .{ .iterate = true }) catch return;
    defer archive.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = archive.iterate();
    while (try it.next(io)) |e| if (e.kind == .directory) try names.append(a, try a.dupe(u8, e.name));
    const now = nowSeconds(io);
    const today = @divFloor(now + window_common.easternOffsetHours(now) * 3600, std.time.s_per_day);
    for (try retention.symbolsToPrune(a, names.items, today, retention.symbols_keep_days)) |old| {
        c.log.line("symbols: deleting {s}/{s} (over {d} days)", .{ root, old, retention.symbols_keep_days });
        try archive.deleteTree(io, old);
    }
}

/// `symbols-upload <tag>`: the archived debug information of `tag` to
/// Sentry again (Sentry drops a debug file no event used for 90 days).
fn symbolsUpload(c: *Context, tag: []const u8) !u8 {
    const dir = try std.fs.path.join(c.arena, &.{ c.paths.assets, "symbols", tag });
    var chosen: std.ArrayList(targets.Target) = .empty;
    for (targets.all) |t| {
        const asset = try std.fmt.allocPrint(c.arena, "{s}/{s}.tar.gz", .{ dir, try package.assetName(c.arena, .symbols, tag, t.name) });
        if (Io.Dir.cwd().access(c.io, asset, .{})) |_| try chosen.append(c.arena, t) else |_| {}
    }
    if (chosen.items.len == 0) {
        c.log.line("symbols-upload: {s} holds no symbols asset of {s}", .{ dir, tag });
        return 1;
    }
    try uploadSymbols(c, dir, tag, chosen.items);
    return 0;
}

/// `panic-sites <tag> <target> <offset>` (queue 270, tools/release/
/// panic_sites.zig): the checks a crash frame's merged panic call stands
/// for. The program and its debug file are unpacked from the nightly's
/// assets kept here (builds/<tag>/ and symbols/<tag>/) into a scratch
/// directory, deleted after; the frame's module offset becomes an address
/// at the program's load address; llvm-dwarfdump finds its function,
/// llvm-objdump its block and every branch into it, llvm-symbolizer each
/// branch's inline chain. Zig cannot keep such calls apart:
/// codeberg.org/ziglang/zig/issues/37915.
fn panicSites(c: *Context, tag: []const u8, target_name: []const u8, offset: u64, dry_run: bool) !u8 {
    const t = targets.byName(target_name) orelse {
        c.log.line("panic-sites: no target {s} (linux-x86_64, linux-arm64, macos-arm64, macos-x86_64)", .{target_name});
        return 2;
    };
    const scratch = try std.fmt.allocPrint(c.arena, "{s}/tmp/panic-sites-{s}-{s}", .{ c.paths.assets, tag, t.name });
    Io.Dir.cwd().deleteTree(c.io, scratch) catch {};
    try Io.Dir.cwd().createDirPath(c.io, scratch);
    defer Io.Dir.cwd().deleteTree(c.io, scratch) catch {};
    // A dry run's assets are apart from the nightly's (package.localDirs).
    const dirs = try package.localDirs(c.arena, c.paths.assets, tag, tag, dry_run);
    const cli = try std.fmt.allocPrint(c.arena, "{s}/{s}.tar.gz", .{ dirs.cli, try package.assetName(c.arena, .cli, tag, t.name) });
    const symbols = try std.fmt.allocPrint(c.arena, "{s}/{s}.tar.gz", .{ dirs.symbols, try package.assetName(c.arena, .symbols, tag, t.name) });
    _ = try c.capture(null, &.{ "tar", "-xzf", cli, "-C", scratch });
    _ = try c.capture(null, &.{ "tar", "-xzf", symbols, "-C", scratch });
    const bin = try std.fmt.allocPrint(c.arena, "{s}/{s}/bin", .{ scratch, try package.topDirectory(c.arena, .cli, tag, t.name) });
    const tag_channel: Channel = targets.channelOf(tag) orelse .nightly;
    const name = tag_channel.binaryName();
    const program = try std.fmt.allocPrint(c.arena, "{s}/{s}", .{ bin, name });
    const debug = switch (t.builder) {
        .macos => try std.fmt.allocPrint(c.arena, "{s}/{s}.dSYM/Contents/Resources/DWARF/{s}", .{ bin, name, name }),
        .linux => try std.fmt.allocPrint(c.arena, "{s}/{s}.debug", .{ bin, name }),
    };
    const bytes = try Io.Dir.cwd().readFileAlloc(c.io, program, c.arena, .limited(2 << 30));
    const load = panic_sites.loadAddress(bytes) orelse {
        c.log.line("panic-sites: {s} has no load address I can read", .{program});
        return 1;
    };
    const address = load + offset;
    const at_text = try std.fmt.allocPrint(c.arena, "0x{x}", .{address});
    const lookup = try c.capture(null, &.{ "llvm-dwarfdump", try std.fmt.allocPrint(c.arena, "--lookup={s}", .{at_text}), debug });
    const function = panic_sites.parseLookup(lookup) orelse {
        c.log.line("panic-sites: {s} (offset 0x{x}) is in no function of {s}", .{ at_text, offset, debug });
        return 1;
    };
    const disassembly = try c.capture(null, &.{ "llvm-objdump", "-d", "--no-show-raw-insn", try std.fmt.allocPrint(c.arena, "--start-address=0x{x}", .{function.low}), try std.fmt.allocPrint(c.arena, "--stop-address=0x{x}", .{function.high}), program });
    const insns = try panic_sites.parseDisassembly(c.arena, disassembly);
    const at = panic_sites.indexAt(insns, address) orelse {
        c.log.line("panic-sites: no instruction at {s}", .{at_text});
        return 1;
    };
    const block = panic_sites.blockStart(insns, at);
    const sites = try panic_sites.sitesInto(c.arena, insns, block);
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(c.arena, &.{ "llvm-symbolizer", try std.fmt.allocPrint(c.arena, "--obj={s}", .{debug}), "--output-style=JSON", "--inlines", at_text });
    for (sites) |site| try argv.append(c.arena, try std.fmt.allocPrint(c.arena, "0x{x}", .{site.address}));
    const chains = try panic_sites.parseSymbolizer(c.arena, try c.capture(null, argv.items));

    var buffer: [4096]u8 = undefined;
    var out = Io.File.stdout().writerStreaming(c.io, &buffer);
    const w = &out.interface;
    try w.print("panic-sites: {s} {s}, module offset 0x{x} = 0x{x} (load address 0x{x}): {s} {s}\n", .{ tag, t.name, offset, address, load, insns[at].mnemonic, chainText(c.arena, if (chains.len > 0) chains[0] else &.{}) });
    try w.print("  its block starts at 0x{x} (offset 0x{x}) and is entered from {d} place(s):\n", .{ block, block - load, sites.len });
    for (sites, 0..) |site, i| {
        const chain = if (i + 1 < chains.len) chains[i + 1] else &.{};
        try w.print("  0x{x} (offset 0x{x}) {s}{s}: {s}\n", .{ site.address, site.address - load, site.mnemonic, if (site.fallthrough) " (falls through unless it never returns)" else "", chainText(c.arena, chain) });
    }
    try w.print("  (Zig merges a function's panic calls: {s})\n", .{panic_sites.zig_issue});
    try w.flush();
    return 0;
}

/// An inline chain as `function (file:line:column) <- caller (...)`.
fn chainText(a: std.mem.Allocator, chain: []const panic_sites.InlineFrame) []const u8 {
    if (chain.len == 0) return "?";
    var text: std.ArrayList(u8) = .empty;
    for (chain, 0..) |f, i| {
        text.print(a, "{s}{s} ({s}:{d}:{d})", .{ if (i == 0) "" else " <- ", f.function, f.file, f.line, f.column }) catch return "?";
    }
    return text.items;
}

/// The nightly's builds and holds, as tools/release/phases.zig runs them:
/// this host's work on `c`, the Mac phase's (its own thread) on `mac_c`,
/// each with its own arena. Each host's hold flag is touched only by the
/// phase that holds it.
const NightlyRunner = struct {
    c: *Context,
    mac_c: *Context,
    holds: *Holds,
    tag: []const u8,
    full_sha: []const u8,
    short_sha: []const u8,
    staging: []const u8,
    chosen: []const targets.Target,
    done_note: []const u8,

    fn runner(nr: *NightlyRunner) phases.Runner {
        return .{ .ctx = nr, .hold = hold, .release = release, .packageCheck = packageCheckStep, .build = build };
    }

    fn hold(ctx: *anyopaque, host: phases.Host) void {
        const nr: *NightlyRunner = @ptrCast(@alignCast(ctx));
        switch (host) {
            .here => holdQueue(nr.c, nr.tag, &nr.holds.here, .here),
            .mac => holdQueue(nr.mac_c, nr.tag, &nr.holds.mac, .{ .host = nr.mac_c.mac_host }),
        }
    }

    fn release(ctx: *anyopaque, host: phases.Host) void {
        const nr: *NightlyRunner = @ptrCast(@alignCast(ctx));
        switch (host) {
            .here => releaseQueue(nr.c, &nr.holds.here, .here, nr.done_note),
            .mac => releaseQueue(nr.mac_c, &nr.holds.mac, .{ .host = nr.mac_c.mac_host }, nr.done_note),
        }
    }

    fn packageCheckStep(ctx: *anyopaque) bool {
        const nr: *NightlyRunner = @ptrCast(@alignCast(ctx));
        nightlyPackageCheck(nr.c, nr.short_sha, nr.staging) catch |err| {
            nr.c.log.line("package-check: FAILED: {t}", .{err});
            return false;
        };
        return true;
    }

    fn build(ctx: *anyopaque, index: usize) bool {
        const nr: *NightlyRunner = @ptrCast(@alignCast(ctx));
        const t = nr.chosen[index];
        switch (t.builder) {
            .linux => buildTarget(nr.c, t, nr.c.paths.repo, nr.tag, nr.short_sha, nr.staging) catch |err| {
                nr.c.log.line("{s}: FAILED: {t}", .{ t.name, err });
                return false;
            },
            .macos => buildOnMac(nr.mac_c, t, nr.tag, nr.full_sha, nr.short_sha, nr.staging) catch |err| {
                nr.mac_c.log.line("{s}: FAILED on {s}: {t}", .{ t.name, nr.mac_c.mac_host, err });
                return false;
            },
        }
        return true;
    }
};

/// crane-lib as a dependent project fetches it (`package-check`), first: a
/// nightly whose package does not build for a consumer is not published.
fn nightlyPackageCheck(c: *Context, short_sha: []const u8, staging: []const u8) !void {
    const io = c.io;
    const t = targets.byName("linux-x86_64").?;
    var engine_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const engine_dir = try c.arena.dupe(u8, try targets.engineDir(&engine_buffer, c.paths.engine_root, t));
    const source = try std.fmt.allocPrint(c.arena, "{s}/crane-src-{s}.tar.gz", .{ staging, short_sha });
    _ = c.capture(c.paths.repo, &.{ "git", "archive", "--format=tar.gz", "--prefix=crane/", "-o", source, "HEAD" }) catch |err| {
        c.log.line("package-check: git archive: {t}", .{err});
        return err;
    };
    defer Io.Dir.cwd().deleteFile(io, source) catch {};
    try packageCheck(c, c.paths.repo, source, engine_dir, try std.fs.path.join(c.arena, &.{ c.paths.caches, "package-check" }));
}

/// Tonight's tag: the US Eastern date (retention.nightlyTag).
fn tonightTag(c: *Context) ![]const u8 {
    const now = nowSeconds(c.io);
    const local = now + window_common.easternOffsetHours(now) * 3600;
    const es: std.time.epoch.EpochSeconds = .{ .secs = @intCast(local) };
    const yd = es.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();
    var tag_buffer: [32]u8 = undefined;
    return c.arena.dupe(u8, try retention.nightlyTag(&tag_buffer, yd.year, md.month.numeric(), md.day_index + 1));
}

/// The notes' "Changes since" text for tonight's nightly (lane notes1): the
/// section for the program's release and the one-line pointer for the
/// library's.
const ChangesText = struct { section: []const u8, pointer: []const u8 };

/// `changesInner`, but a failure of any kind (GitHub, git, the writer) is
/// logged and answers null: the notes publish without the section, and the
/// release is never failed by it.
fn changesFor(c: *Context, channel: Channel, this_tag: []const u8, this_sha: []const u8, history: ?[]const u8) ?ChangesText {
    return changesInner(c, channel, this_tag, this_sha, history) catch |err| {
        c.log.line("changes: no \"Changes since\" section ({t}); the notes publish without it", .{err});
        return null;
    };
}

fn isFullSha(s: []const u8) bool {
    if (s.len != 40) return false;
    for (s) |ch| if (!std.ascii.isHex(ch)) return false;
    return true;
}

fn changesInner(c: *Context, channel: Channel, this_tag: []const u8, this_sha: []const u8, history: ?[]const u8) !?ChangesText {
    const a = c.arena;
    const listed = try c.capture(null, &.{ c.gh, "release", "list", "--repo", repo_slug, "--limit", "100", "--json", "tagName" });
    const Release = struct { tagName: []const u8 };
    const releases = try std.json.parseFromSliceLeaky([]const Release, a, listed, .{ .ignore_unknown_fields = true });
    var tags: std.ArrayList([]const u8) = .empty;
    for (releases) |r| try tags.append(a, r.tagName);
    const prev_tag = switch (channel) {
        .nightly => changes.previousNightly(tags.items, this_tag),
        .release => changes.previousRelease(tags.items, this_tag),
    } orelse {
        if (channel == .release) {
            c.log.line("changes: no release before {s}: its notes point at CHANGELOG.md", .{this_tag});
            return .{
                .section = try changes.firstRelease(a, repo_slug, this_tag),
                .pointer = try std.fmt.allocPrint(a, "**What Crane {s} delivers:** see the [program's release notes](https://github.com/{s}/releases/tag/{s}).\n\n", .{ this_tag[1..], repo_slug, this_tag }),
            };
        }
        c.log.line("changes: no nightly before {s}: the notes carry no \"Changes since\" section", .{this_tag});
        return null;
    };
    const info_json = try c.capture(null, &.{ c.gh, "release", "view", prev_tag, "--repo", repo_slug, "--json", "targetCommitish,createdAt,body" });
    const Info = struct { targetCommitish: []const u8, createdAt: []const u8, body: []const u8 = "" };
    const info = try std.json.parseFromSliceLeaky(Info, a, info_json, .{ .ignore_unknown_fields = true });
    if (!isFullSha(info.targetCommitish) or !isFullSha(this_sha)) return error.NotACommit;

    // The window's history: a bare, blob-less clone kept beside the assets,
    // as far back as the previous nightly's day (the nightly's own checkout
    // is one commit deep).
    const dir = history orelse dir: {
        const path = try std.fs.path.join(a, &.{ c.paths.assets, "changes-history" });
        if (Io.Dir.cwd().access(c.io, try std.fs.path.join(a, &.{ path, "HEAD" }), .{})) |_| {} else |_| {
            try c.exec(null, &.{ "git", "init", "--bare", "--quiet", path });
            try c.exec(path, &.{ "git", "remote", "add", "origin", repo_url });
        }
        const since = try changes.formatIso(a, try changes.parseIso(info.createdAt) - 3 * 86400);
        try c.exec(path, &.{ "git", "fetch", "--quiet", "--filter=blob:none", try std.fmt.allocPrint(a, "--shallow-since={s}", .{since}), "origin", this_sha });
        break :dir path;
    };
    const prev_time = try changes.parseIso(try c.capture(null, &.{ "git", "-C", dir, "log", "-1", "--format=%cI", info.targetCommitish }));
    const this_time = try changes.parseIso(try c.capture(null, &.{ "git", "-C", dir, "log", "-1", "--format=%cI", this_sha }));
    const range = try std.fmt.allocPrint(a, "{s}..{s}", .{ info.targetCommitish, this_sha });
    const raw_log = try c.capture(null, &.{ "git", "-C", dir, "log", "--first-parent", "--reverse", changes.log_format, range });
    const commits = try changes.parseLog(a, raw_log);
    const issues_json = try c.capture(null, &.{ c.gh, "issue", "list", "--repo", repo_slug, "--state", "all", "--limit", "5000", "--json", "number,closedAt,title" });
    const issues = try changes.parseIssues(a, issues_json);
    var facts: changes.Facts = .{
        .prev_tag = prev_tag,
        .prev_sha = info.targetCommitish,
        .this_sha = this_sha,
        .commits = commits,
        .issues_closed = try changes.issuesClosed(a, commits, issues, prev_time, this_time),
        .prs = try changes.prsReferenced(a, commits),
    };
    c.log.line("changes: {s} -> {s}: {d} first-parent commits, {d} issues closed", .{ prev_tag, this_tag, commits.len, facts.issues_closed.len });

    // The notes come from the merges' own trailers (changes.zig, #589). The
    // written summary stays only for a window with none, facts alone when
    // there is no key or any guard fails.
    if (try changes.anyTrailers(a, commits)) {
        c.log.line("changes: the notes are the merges' Release-note trailers; no written summary is asked for", .{});
    } else if (c.env.get("OPENROUTER_API_KEY")) |key| {
        var curl: CurlTransport = .{ .c = c, .key = key };
        switch (changes.prose.generate(a, .{ .ctx = &curl, .post = CurlTransport.post }, facts, issues, changes.previousProse(info.body))) {
            .prose => |text| {
                facts.prose = text;
                c.log.line("changes: written summary accepted ({s}, {d} bytes)", .{ changes.prose.model, text.len });
            },
            .dropped => |why| c.log.line("changes: no written summary ({s}); the section carries its facts alone", .{why}),
        }
    } else c.log.line("changes: no OPENROUTER_API_KEY: the section carries its facts alone", .{});
    const rendered = try changes.render(a, repo_slug, facts);
    // A merge with no usable trailer is named here, in the log of the nightly, never silently flat.
    for (rendered.warnings) |warning| c.log.line("{s}", .{warning});
    if (rendered.warnings.len == 0) c.log.line("changes: every merge of the window carries its release note", .{});
    return .{
        .section = rendered.text,
        .pointer = try changes.libraryPointer(a, repo_slug, prev_tag, this_tag),
    };
}

/// One OpenRouter call through curl (already a tool of this release's
/// pipeline). The key reaches curl only through a mode-600 config file that
/// is deleted straight after: never a command line, never the log.
const CurlTransport = struct {
    c: *Context,
    key: []const u8,

    fn post(ctx: *anyopaque, a: Allocator, body: []const u8) anyerror![]const u8 {
        const self: *CurlTransport = @ptrCast(@alignCast(ctx));
        const c = self.c;
        for (self.key) |ch| if (ch < 0x21 or ch > 0x7e or ch == '"' or ch == '\\') return error.BadKey;
        const cfg = try std.fs.path.join(a, &.{ c.paths.assets, "prose-curl.cfg" });
        const req = try std.fs.path.join(a, &.{ c.paths.assets, "prose-request.json" });
        defer Io.Dir.cwd().deleteFile(c.io, cfg) catch {};
        defer Io.Dir.cwd().deleteFile(c.io, req) catch {};
        try Io.Dir.cwd().writeFile(c.io, .{ .sub_path = cfg, .data = "" });
        try c.exec(null, &.{ "chmod", "600", cfg });
        const config = try std.fmt.allocPrint(a, "url = \"{s}\"\nheader = \"Authorization: Bearer {s}\"\nheader = \"Content-Type: application/json\"\n", .{ changes.prose.endpoint, self.key });
        try Io.Dir.cwd().writeFile(c.io, .{ .sub_path = cfg, .data = config });
        try Io.Dir.cwd().writeFile(c.io, .{ .sub_path = req, .data = body });
        const timeout = try std.fmt.allocPrint(a, "{d}", .{changes.prose.timeout_seconds});
        return c.capture(null, &.{ "curl", "-sS", "--fail", "--max-time", timeout, "--config", cfg, "--data-binary", try std.fmt.allocPrint(a, "@{s}", .{req}) });
    }
};

/// `crane_release changes <this nightly tag> [--repo=<git dir>]`: the
/// section the nightly would put in that release's notes, printed (the
/// dry run of the notes; nothing is published or edited). The window runs
/// from the nightly before it to that release's commit.
fn changesCommand(c: *Context, args: []const []const u8) !u8 {
    var tag: ?[]const u8 = null;
    var history: ?[]const u8 = null;
    for (args) |arg| {
        if (std.mem.startsWith(u8, arg, "--repo=")) history = arg["--repo=".len..] else if (!std.mem.startsWith(u8, arg, "-")) tag = arg else {
            c.log.line("crane_release: changes: {s}: unknown argument", .{arg});
            return 2;
        }
    }
    const this_tag = tag orelse {
        c.log.line("usage: crane_release changes <nightly tag> [--repo=<git dir>]", .{});
        return 2;
    };
    const sha = try c.capture(null, &.{ c.gh, "release", "view", this_tag, "--repo", repo_slug, "--json", "targetCommitish", "-q", ".targetCommitish" });
    const text = changesFor(c, targets.channelOf(this_tag) orelse .nightly, this_tag, sha, history) orelse return 1;
    try Io.File.stdout().writeStreamingAll(c.io, text.section);
    return 0;
}

/// Which window queues this run holds: this host's (linux-1, the Linux
/// targets and the package check) and the macOS host's.
const Holds = struct { here: bool = false, mac: bool = false };

/// Hold one host's window queue (tools/release/nightly_hold.zig). A queue
/// that cannot be held - no keeper there, the host unreachable - never stops
/// the nightly: an ALERT says a window may start in front of its builds
/// there.
fn holdQueue(c: *Context, tag: []const u8, held: *bool, where: nightly_hold.Where) void {
    const args = nightly_hold.holdArgs(c.arena, tag, c.dry_run) catch return;
    if (c.keeper(where, args)) |_| {
        held.* = true;
    } else |err| switch (where) {
        .here => c.alert(std.fmt.allocPrint(c.arena, "{s}: could not hold this host's window queue ({t}): a window may start in front of the nightly's builds here", .{ tag, err }) catch return),
        .host => |h| c.alert(std.fmt.allocPrint(c.arena, "{s}: could not hold {s}'s window queue ({t}): a window may start there in front of the macOS targets", .{ tag, h, err }) catch return),
    }
}

/// Give one window queue back, once (`held` is cleared either way: a
/// failed release lapses at the hold's lease, and the keeper says so).
fn releaseQueue(c: *Context, held: *bool, where: nightly_hold.Where, note: []const u8) void {
    if (!held.*) return;
    held.* = false;
    c.keeper(where, &nightly_hold.unholdArgs(note, c.dry_run)) catch {};
}

fn releaseQueues(c: *Context, holds: *Holds, note: []const u8) void {
    releaseQueue(c, &holds.here, .here, note);
    releaseQueue(c, &holds.mac, .{ .host = c.mac_host }, note);
}

/// `nightly-hold`: the unit's first step, before the fetch and the tool's
/// own build (12-05's first wait was that build's slot). It holds this
/// host's window queue - the macOS host's is held by the Mac phase from its
/// start (queue 261; `nightly_hold.hold_mac_at_start`); it always exits 0
/// (the unit runs it with `-`), an ALERT naming a queue it could not hold.
fn nightlyHold(c: *Context) !u8 {
    const tag = try tonightTag(c);
    c.log.line("nightly-hold: {s}: holding the window queue of this host{s} for {d} min at most", .{ tag, if (nightly_hold.hold_mac_at_start) " and the macOS host's" else "", nightly_hold.lease_minutes });
    var holds: Holds = .{};
    holdQueue(c, tag, &holds.here, .here);
    if (nightly_hold.hold_mac_at_start) holdQueue(c, tag, &holds.mac, .{ .host = c.mac_host });
    return 0;
}

/// This run's log: the newest file in the logs directory, unless it is
/// older than a hold's lease (then this run wrote none).
fn newestLog(c: *Context) ?nightly_hold.LogSeen {
    const io = c.io;
    var dir = Io.Dir.cwd().openDir(io, c.paths.logs, .{ .iterate = true }) catch return null;
    defer dir.close(io);
    var best: ?[]const u8 = null;
    var best_ns: i96 = 0;
    var it = dir.iterate();
    while (it.next(io) catch return null) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.name, ".log")) continue;
        const stat = dir.statFile(io, entry.name, .{}) catch continue;
        if (best == null or stat.mtime.nanoseconds > best_ns) {
            best = c.arena.dupe(u8, entry.name) catch return null;
            best_ns = stat.mtime.nanoseconds;
        }
    }
    const name = best orelse return null;
    const age_s = nowSeconds(io) - @as(i64, @intCast(@divFloor(best_ns, std.time.ns_per_s)));
    if (age_s > @as(i64, nightly_hold.lease_minutes) * 60) return null;
    const text = dir.readFileAlloc(io, name, c.arena, .limited(16 << 20)) catch return null;
    return .{ .text = text, .path_from_home = std.fmt.allocPrint(c.arena, "crane-release-assets/logs/{s}", .{name}) catch return null };
}

/// `nightly-end`: the unit's ExecStopPost, after every end systemd sees.
/// The one line first (a note when it published, an ALERT otherwise), then
/// both window queues back (idempotent: `nightly` gave them back already
/// unless it was killed).
fn nightlyEnd(c: *Context) !u8 {
    const ending = nightly_hold.Ending.fromEnv(c.env);
    const seen = newestLog(c);
    const line = try nightly_hold.outcome(c.arena, ending, seen);
    c.log.line("nightly-end: {s}{s}", .{ if (line.alert) "ALERT: " else "", line.text });
    if (line.alert) c.alert(line.text) else c.keeper(.here, &nightly_hold.noteArgs(line.text)) catch {};
    const tag = if (seen) |s| nightly_hold.tagOf(s.text) orelse "the nightly" else "the nightly";
    const note = try std.fmt.allocPrint(c.arena, "{s} ended: systemd result {s}", .{ tag, ending.service_result orelse "unknown" });
    var holds: Holds = .{ .here = true, .mac = true };
    releaseQueues(c, &holds, note);
    return 0;
}

/// `key=value` lines: the value of `key`.
fn field(record: []const u8, key: []const u8) ?[]const u8 {
    var lines = std.mem.splitScalar(u8, record, '\n');
    while (lines.next()) |line| {
        if (line.len > key.len and std.mem.startsWith(u8, line, key) and line[key.len] == '=') return line[key.len + 1 ..];
    }
    return null;
}

/// The pinned Zig on a macOS build host, as its shell names it.
const mac_zig = "$HOME/crane-toolchains/zig-0.17.1-dev+77c319a0f0/bin/zig";

/// A dry run's macOS host (nightly_hold.chooseMac): each host of `list`
/// probed over ssh (nightly_hold.macProbeScript), every answer logged, the
/// choice returned; error.NoMacHost when none can take the dry run.
fn chooseDryRunMac(c: *Context, list: []const u8) ![]const u8 {
    const hosts = try nightly_hold.macCandidates(c.arena, list);
    if (hosts.len == 0) return error.NoMacHost;
    const script = try nightly_hold.macProbeScript(c.arena, c.paths.root_dir, mac_zig, engine_version);
    const command = try remote_shell.bashCommand(c.arena, script);
    const probes = try c.arena.alloc(nightly_hold.MacProbe, hosts.len);
    for (hosts, probes) |h, *p| {
        const out: []const u8 = if (std.process.run(c.arena, c.io, .{ .argv = &.{ "ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", h, command } })) |r| r.stdout else |_| "";
        p.* = nightly_hold.parseMacProbe(h, out);
    }
    c.log.line("dry run: the macOS hosts ({s}): {s}", .{ nightly_hold.mac_hosts_env, try nightly_hold.macSummary(c.arena, probes) });
    const host = nightly_hold.chooseMac(probes, c.mac_host) orelse return error.NoMacHost;
    c.log.line("dry run: the macOS targets build on {s}; its window queue is held from the Mac phase's start, as the nightly's is", .{host});
    return host;
}

/// A release's signing host, CRANE_MAC_HOST, asked before anything builds
/// (GitHub #494: the 0.1 release dry run, 2026-12-15, failed its
/// macos-x86_64 target minutes in on a host with no Rosetta 2). One ssh
/// call runs the base probe every dry-run Mac answers
/// (nightly_hold.macProbeScript) and the signing checks
/// (signing.hostProbeScript); each problem is logged, and any refuses the
/// release (error.SigningHost). Only verdicts are logged: no identity, no
/// path of the host's beyond the release's own, nothing secret.
fn checkSigningHost(c: *Context) !void {
    const base = try nightly_hold.macProbeScript(c.arena, c.paths.root_dir, mac_zig, engine_version);
    const script = try std.mem.concat(c.arena, u8, &.{ base, try signing.hostProbeScript(c.arena) });
    const command = try remote_shell.bashCommand(c.arena, script);
    const out: []const u8 = if (std.process.run(c.arena, c.io, .{ .argv = &.{ "ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=15", c.mac_host, command } })) |r| r.stdout else |_| "";
    var problems: std.ArrayList([]const u8) = .empty;
    if (try nightly_hold.releaseMacProblem(c.arena, nightly_hold.parseMacProbe(c.mac_host, out))) |p| try problems.append(c.arena, p);
    try problems.appendSlice(c.arena, try signing.hostProblems(c.arena, try signing.parseHostProbe(c.arena, out)));
    if (problems.items.len == 0) {
        c.log.line("signing host {s}: ready - the release root, the pinned Zig, the DSN, both macOS V8 archives, a C compiler, Rosetta 2, the release keychain with one valid Developer ID Application identity, the notarytool profile answering", .{c.mac_host});
        return;
    }
    for (problems.items) |p| c.log.line("signing host {s}: {s}", .{ c.mac_host, p });
    return error.SigningHost;
}

/// The macOS targets are built on the macOS host, by this tool built there
/// from the same commit, and their assets copied back. There, too, each
/// build holds a pool build slot: the tool's own build under the previous
/// build of the tool (`slot-exec`, run from a copy so the build can replace
/// it), then `build-target`, which takes its own.
fn buildOnMac(c: *Context, t: targets.Target, tag: []const u8, full_sha: []const u8, short_sha: []const u8, staging: []const u8) !void {
    const zig = mac_zig;
    const remote = try std.fmt.allocPrint(c.arena,
        \\set -e
        \\export CRANE_RELEASE_ROOT={s}
        \\R="$CRANE_RELEASE_ROOT/src"
        \\test -d "$CRANE_RELEASE_ROOT" || {{ echo "no $CRANE_RELEASE_ROOT: create it once with sudo install -d -o $(id -un) $CRANE_RELEASE_ROOT" >&2; exit 1; }}
        \\[ -d "$R/.git" ] || git clone --depth 1 {s} "$R"
        \\git -C "$R" fetch --depth 1 origin {s}
        \\git -C "$R" reset --hard FETCH_HEAD
        \\test "$(git -C "$R" rev-parse HEAD)" = {s}
        \\mkdir -p "$HOME/crane-release-assets/dist" "$HOME/crane-release-assets/caches/release-tool"
        \\rm -f "$HOME/crane-release-assets/dist/"crane-* "$HOME/crane-release-assets/dist/"libcrane-*
        \\cd "$R"
        \\T="$HOME/crane-release-assets/tool/bin/crane_release"
        \\S="$HOME/crane-release-assets/crane_release-slot"
        \\trap 'rm -f "$S"' EXIT
        \\C="$HOME/crane-release-assets/caches/release-tool"; P="$HOME/crane-release-assets/tool"
        \\if [ -x "$T" ]; then cp "$T" "$S"; "$S" slot-exec --name=release-tool -- {s} build release-tool -j2 --cache-dir "$C" --prefix "$P"
        \\else {s} build release-tool -j2 --cache-dir "$C" --prefix "$P"; fi
        \\CRANE_RELEASE_ZIG={s} "$T" build-target {s} --tag={s} --sha={s} --out="$HOME/crane-release-assets/dist"
    , .{ c.paths.root_dir, repo_url, full_sha, full_sha, zig, zig, zig, t.name, tag, short_sha });
    c.log.line("--- {s}: on {s} ---", .{ t.name, c.mac_host });
    // Under bash, whatever the macOS host's login shell is: zsh's NOMATCH
    // stopped this script on an empty dist (tools/release/remote.zig).
    try c.exec(null, &.{ "ssh", "-o", "BatchMode=yes", "-o", "ServerAliveInterval=30", c.mac_host, try remote_shell.bashCommand(c.arena, remote) });
    inline for (.{ "crane-{s}-{s}.tar.gz", "crane-{s}-{s}-symbols.tar.gz", "libcrane-{s}-{s}.tar.gz", "crane-{s}-{s}.info" }) |pattern| {
        const name = try std.fmt.allocPrint(c.arena, pattern, .{ tag, t.name });
        try c.exec(null, &.{ "scp", "-q", "-o", "BatchMode=yes", try std.fmt.allocPrint(c.arena, "{s}:crane-release-assets/dist/{s}", .{ c.mac_host, name }), try std.fs.path.join(c.arena, &.{ staging, name }) });
    }
    // A release's notarization log, an asset of its release.
    if (signing.required(targets.channelOf(tag) orelse .nightly, true)) {
        const name = try notaryLogName(c.arena, tag, t.name);
        try c.exec(null, &.{ "scp", "-q", "-o", "BatchMode=yes", try std.fmt.allocPrint(c.arena, "{s}:crane-release-assets/dist/{s}", .{ c.mac_host, name }), try std.fs.path.join(c.arena, &.{ staging, name }) });
    }
    // The macOS host keeps no assets: they live on linux-1 (and GitHub).
    try c.exec(null, &.{ "ssh", "-o", "BatchMode=yes", c.mac_host, try remote_shell.bashCommand(c.arena, "rm -f \"$HOME/crane-release-assets/dist/\"crane-* \"$HOME/crane-release-assets/dist/\"libcrane-*") });
}

/// The DSN the published builds' opt-in crash reports go to (GitHub #129):
/// CRANE_SENTRY_DSN, else ~/crane-release-assets/sentry-dsn (its first line);
/// empty when neither is there.
fn crashReportDsn(c: *Context) ![]const u8 {
    if (c.env.get("CRANE_SENTRY_DSN")) |value| return std.mem.trim(u8, value, " \t\r\n");
    const path = try std.fs.path.join(c.arena, &.{ c.paths.assets, "sentry-dsn" });
    const bytes = Io.Dir.cwd().readFileAlloc(c.io, path, c.arena, .limited(4096)) catch |err| switch (err) {
        error.FileNotFound => return "",
        else => return err,
    };
    const line = bytes[0 .. std.mem.indexOfScalar(u8, bytes, '\n') orelse bytes.len];
    return std.mem.trim(u8, line, " \t\r");
}

/// The size of everything under `path`, in bytes (0 when it is absent).
fn treeSize(arena: Allocator, io: Io, path: []const u8) !u64 {
    var dir = Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return 0,
        else => return err,
    };
    defer dir.close(io);
    var walker = try dir.walk(arena);
    defer walker.deinit();
    var total: u64 = 0;
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const stat = entry.dir.statFile(io, entry.basename, .{}) catch continue;
        total += stat.size;
    }
    return total;
}

/// One target: see the file's comment.
/// `slot-exec --name=<holder> -- <command...>`: the command, holding a pool
/// build slot on this host (or the one this run inherits); the command sees
/// CRANE_POOL_SLOT, so a build inside it takes no second slot. Its exit
/// status is the command's.
fn slotExec(c: *Context, args: []const []const u8) !u8 {
    var name: ?[]const u8 = null;
    var i: usize = 0;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--")) break;
        if (std.mem.startsWith(u8, args[i], "--name=")) name = args[i]["--name=".len..] else {
            c.log.line("crane_release: slot-exec: {s}: unknown argument", .{args[i]});
            return 2;
        }
    }
    if (name == null or i + 1 >= args.len) {
        c.log.line("crane_release: slot-exec needs --name=<holder> -- <command...>", .{});
        return 2;
    }
    const argv = args[i + 1 ..];
    const held = try c.slot(name.?);
    defer c.releaseSlot(held);
    var env = try c.env.clone(c.arena);
    if (held.slot) |n| try env.put(pool_slot.env_slot, try std.fmt.allocPrint(c.arena, "{d}", .{n}));
    var child = try std.process.spawn(c.io, .{ .argv = argv, .environ_map = &env });
    const term = try child.wait(c.io);
    return switch (term) {
        .exited => |code| code,
        else => 1,
    };
}

/// `ci-hook started|completed`: the GitHub Actions runner's job hooks
/// (ACTIONS_RUNNER_HOOK_JOB_STARTED / _COMPLETED in ~/actions-runner/.env,
/// written by install-runner). Every job on the runner holds a pool build
/// slot for its whole length - the reserved CI slot, ~/crane-slots/ci
/// (pool_slot.zig, queue 282) - whatever its workflow defines: GitHub runs a
/// workflow as the run's commit defines it, so a re-run of a run queued
/// before the workflow took a slot would otherwise run unslotted (main's
/// ruling, 2026-11-28). The holder is the job's Runner.Worker, which lives
/// exactly as long as the job: a killed runner leaves a dead holder, which
/// the next claim reclaims. The job's steps find the slot by its holder's
/// name, `ci-<GITHUB_RUN_ID>` (pool_slot.inherited, and the workflow's own
/// claim step), and CRANE_POOL_SLOT goes into GITHUB_ENV where the runner
/// gives the hook one.
fn ciHook(c: *Context, phase: []const u8) !u8 {
    const run_id = c.env.get(pool_slot.env_run) orelse {
        c.log.line("ci-hook: GITHUB_RUN_ID is not set: not a job's hook", .{});
        return 2;
    };
    const name = try pool_slot.ciName(c.arena, run_id);
    const host: pool_slot.Host = .{ .home = c.paths.home };
    const worker = try pool_slot.runnerWorkerPid(c.arena, c.io, pool_slot.ownPid()) orelse {
        c.log.line("ci-hook: no Runner.Worker among this process's ancestors: not run by the runner", .{});
        return 1;
    };
    if (std.mem.eql(u8, phase, "started")) {
        // Run as the job's first step after the hook: the hook's slot is
        // this job's already; a second would nest (main, 12:43 PM ET).
        const slot = if (try pool_slot.liveSlotNamed(c.arena, c.io, host, name)) |n| held: {
            c.log.line("ci-hook: the runner's job hook holds build slot {s} for {s} already: taking none", .{ try pool_slot.slotName(c.arena, n), name });
            break :held n;
        } else (try pool_slot.claimAs(c.arena, c.io, host, c.env, name, worker, c.log)).slot orelse return 0;
        // The reserved CI slot is `ci` (queue 282): CRANE_POOL_SLOT=ci.
        const slot_name = try pool_slot.slotName(c.arena, slot);
        for ([_][]const u8{ "GITHUB_ENV", "GITHUB_OUTPUT" }) |file| if (c.env.get(file)) |path| {
            const line = if (std.mem.eql(u8, file, "GITHUB_ENV")) try std.fmt.allocPrint(c.arena, "{s}={s}\n", .{ pool_slot.env_slot, slot_name }) else try std.fmt.allocPrint(c.arena, "slot={s}\n", .{slot_name});
            appendFile(c.io, path, line) catch |err| c.log.line("ci-hook: {s}: {t}; the job finds its slot by the holder's name", .{ file, err });
        };
        return 0;
    }
    if (std.mem.eql(u8, phase, "completed")) {
        const held = try pool_slot.heldBy(c.arena, c.io, host, name, worker) orelse {
            c.log.line("ci-hook: {s} holds no build slot here", .{name});
            return 0;
        };
        pool_slot.release(c.arena, c.io, host, held, c.log);
        return 0;
    }
    c.log.line("crane_release: ci-hook started|completed", .{});
    return 2;
}

fn appendFile(io: Io, path: []const u8, text: []const u8) !void {
    var file = try Io.Dir.cwd().createFile(io, path, .{ .truncate = false });
    defer file.close(io);
    try file.writePositionalAll(io, text, try file.length(io));
}

/// The job hooks: this tool's own copy beside them (a later build of the
/// tool replacing ~/crane-release-assets/tool never changes a hook
/// mid-job), the two scripts the runner runs, and their names in the
/// runner's .env (read when run.sh starts).
fn installHooks(c: *Context, dir: []const u8) !void {
    const io = c.io;
    const a = c.arena;
    const hooks = try std.fs.path.join(a, &.{ dir, "hooks" });
    const tool = try std.fs.path.join(a, &.{ hooks, "crane_release" });
    const started = try std.fs.path.join(a, &.{ hooks, "job-started.sh" });
    const completed = try std.fs.path.join(a, &.{ hooks, "job-completed.sh" });
    c.log.line("install-runner: job hooks {s} and {s}, running {s}", .{ started, completed, tool });
    if (c.dry_run) return;
    try Io.Dir.cwd().createDirPath(io, hooks);
    const self = try std.process.executablePathAlloc(io, a);
    try Io.Dir.cwd().copyFile(self, Io.Dir.cwd(), tool, io, .{});
    for ([_][2][]const u8{ .{ started, "started" }, .{ completed, "completed" } }) |hook| {
        try Io.Dir.cwd().writeFile(io, .{ .sub_path = hook[0], .data = try std.fmt.allocPrint(a,
            \\#!/bin/bash
            \\# The runner's job-{s} hook, written by crane_release install-runner
            \\# (tools/release/main.zig, ci-hook): every job holds a pool build slot.
            \\exec "{s}" ci-hook {s}
            \\
        , .{ hook[1], tool, hook[1] }) });
    }
    try c.exec(null, &.{ "chmod", "755", tool, started, completed });
    // The runner's .env: our two names, the rest as config.sh wrote it.
    const env_path = try std.fs.path.join(a, &.{ dir, ".env" });
    const old = Io.Dir.cwd().readFileAlloc(io, env_path, a, .limited(1 << 20)) catch "";
    var text: std.ArrayList(u8) = .empty;
    var lines = std.mem.splitScalar(u8, old, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or std.mem.startsWith(u8, line, "ACTIONS_RUNNER_HOOK_JOB_")) continue;
        try text.print(a, "{s}\n", .{line});
    }
    try text.print(a, "ACTIONS_RUNNER_HOOK_JOB_STARTED={s}\nACTIONS_RUNNER_HOOK_JOB_COMPLETED={s}\n", .{ started, completed });
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = env_path, .data = text.items });
}

fn buildTarget(c: *Context, t: targets.Target, repo: []const u8, tag: []const u8, short_sha: []const u8, out: []const u8) !void {
    const io = c.io;
    const a = c.arena;
    c.log.line("--- {s}: building in {s} ---", .{ t.name, repo });
    try prepareRoot(c);
    const held = try c.slot(try std.fmt.allocPrint(a, "release-{s}", .{t.name}));
    defer c.releaseSlot(held);
    const cache = try std.fs.path.join(a, &.{ c.paths.caches, t.name });
    const size = try treeSize(a, io, cache);
    if (retention.cacheOverCap(size, retention.cache_cap_bytes)) {
        c.log.line("{s}: its Zig cache is {d} MB, over the {d} MB cap: deleted whole (the build fills it again)", .{ t.name, size >> 20, retention.cache_cap_bytes >> 20 });
        try Io.Dir.cwd().deleteTree(io, cache);
    } else c.log.line("{s}: Zig cache {s}, {d} MB", .{ t.name, cache, size >> 20 });
    var engine_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const engine_dir = try a.dupe(u8, try targets.engineDir(&engine_buffer, c.paths.engine_root, t));
    const zig_out = try std.fs.path.join(a, &.{ repo, "zig-out" });
    Io.Dir.cwd().deleteTree(io, zig_out) catch {};
    try Io.Dir.cwd().createDirPath(io, out);

    // The tag says the channel: a nightly's binary is crane-nightly
    // (tools/crane_channel.zig), a release's crane. A release builds only the
    // tree whose build.zig.zon names its version. The build is told the
    // full commit (CDP's Browser.getVersion revision states it; the version
    // line shows nine digits).
    const channel = targets.channelOf(tag) orelse {
        c.log.line("{s}: {s} is neither a release's tag (vX.Y.Z) nor a nightly's", .{ t.name, tag });
        return error.NotAReleaseTag;
    };
    const full_sha = try c.capture(repo, &.{ "git", "rev-parse", "HEAD" });
    const version = switch (channel) {
        .nightly => targets.versionOf(.nightly, tag),
        .release => targets.releaseVersion(tag, try Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(a, &.{ repo, "build.zig.zon" }), a, .limited(1 << 20))) catch |err| {
            c.log.line("{s}: build.zig.zon does not say {s} ({t})", .{ t.name, tag, err });
            return err;
        },
    };
    const zig_args = try targets.zigArgs(a, t, engine_dir, channel, version, full_sha);
    const dsn = try crashReportDsn(c);
    if (dsn.len == 0) c.log.line("{s}: no crash-report DSN (CRANE_SENTRY_DSN or {s}/sentry-dsn): this build never sends crash reports", .{ t.name, c.paths.assets });
    for ([_][]const u8{ "crane-release", "crane-lib-release" }) |step| {
        var argv: std.ArrayList([]const u8) = .empty;
        // Under qemu-user the target's C library comes from QEMU_LD_PREFIX:
        // with qemu registered in binfmt_misc the kernel starts a foreign
        // program itself, and the build runner's own `qemu -L` (-fqemu
        // --libc-runtimes) is never used ("qemu-aarch64: Could not open
        // '/lib/ld-linux-aarch64.so.1'", linux-1 2026-11-27).
        // Every zig it runs uses the root's lib directory and global cache
        // (targets.Root), through the pool's zig shim (-j budget, QoS).
        try argv.appendSlice(a, try c.paths.root.zigEnv(a));
        if (t.run == .qemu) try argv.append(a, try std.fmt.allocPrint(a, "QEMU_LD_PREFIX={s}", .{try t.qemuLdPrefix(a)}));
        try argv.appendSlice(a, &.{ c.zig, "build", step, "-j2", "--cache-dir", cache });
        try argv.appendSlice(a, zig_args);
        if (dsn.len != 0) try argv.append(a, try std.fmt.allocPrint(a, "-Dcrash-report-dsn={s}", .{dsn}));
        try c.exec(repo, argv.items);
    }

    // The shipped program carries no debug information (queue 268,
    // [ruling infra1-6] Q3): it goes to the symbols asset, and to Sentry.
    try stripBinary(c, t, zig_out, channel);

    // What the binary loads, and its floors.
    const binary = try std.fs.path.join(a, &.{ zig_out, "bin", channel.binaryName() });
    const bytes = try Io.Dir.cwd().readFileAlloc(io, binary, a, .limited(4 << 30));
    const linked = try linkage.read(a, bytes);
    var summary_text: Io.Writer.Allocating = .init(a);
    try linkage.summary(linked, &summary_text.writer);
    c.log.line("{s}: {s}", .{ t.name, std.mem.trim(u8, summary_text.written(), "\n") });
    var problems_text: Io.Writer.Allocating = .init(a);
    const floors: linkage.Floors = .{
        .glibc = if (t.glibcFloor()) |f| linkage.parseVersion(f) else null,
        .macos = if (t.macosFloor()) |f| linkage.parseVersion(f) else null,
    };
    if (try linkage.check(linked, floors, &problems_text.writer) != 0) {
        c.log.line("{s}: {s}", .{ t.name, problems_text.written() });
        return error.Linkage;
    }

    // Run it, as the user would: here, under Rosetta, or under qemu-user.
    const log_path = try std.fmt.allocPrint(a, "{s}/crane-{s}-{s}.smoke.log", .{ out, tag, t.name });
    var ran: notes_text.Smoke = .not_run;
    // A release's macOS program is signed and notarized after its smoke,
    // then smoke-run again as signed ([ruling rel01-3], rel01-4).
    var signed = false;
    switch (t.run) {
        .native, .rosetta => {
            const result = try smoke.run(c.gpa, io, &.{}, binary, log_path);
            defer c.gpa.free(result.banner);
            c.log.line("{s}: smoke: {s}, {s}; exit status after SIGINT: {?d}; banner: {s}", .{ t.name, if (result.ran) "ran 42" else "NO ran 42", snapshotWords(result), result.exit_status, result.banner });
            if (!result.passed()) return error.Smoke;
            ran = if (t.run == .native) .native else .rosetta;
            if (signing.required(channel, t.builder == .macos)) {
                try signAndNotarize(c, t, repo, binary, try std.fs.path.join(a, &.{ out, try notaryLogName(a, tag, t.name) }));
                const again = try smoke.run(c.gpa, io, &.{}, binary, try std.fmt.allocPrint(a, "{s}/crane-{s}-{s}.signed-smoke.log", .{ out, tag, t.name }));
                defer c.gpa.free(again.banner);
                c.log.line("{s}: smoke of the signed program: {s}, {s}; exit status after SIGINT: {?d}", .{ t.name, if (again.ran) "ran 42" else "NO ran 42", snapshotWords(again), again.exit_status });
                if (!again.passed()) return error.Smoke;
                signed = true;
            }
        },
        .qemu => {
            const libc = try t.qemuLdPrefix(a);
            if (Io.Dir.cwd().access(io, libc, .{})) |_| {
                const result = try smoke.run(c.gpa, io, &.{ "qemu-aarch64", "-L", libc }, binary, log_path);
                defer c.gpa.free(result.banner);
                c.log.line("{s}: smoke under qemu-aarch64: {s}, {s}; exit status after SIGINT: {?d}", .{ t.name, if (result.ran) "ran 42" else "NO ran 42", snapshotWords(result), result.exit_status });
                if (!result.passed()) return error.Smoke;
                ran = .qemu;
            } else |_| {
                c.log.line("{s}: NOT RUN: no {s} (Ubuntu's libc6-arm64-cross) for qemu-aarch64", .{ t.name, libc });
                ran = .not_run;
            }
        },
    }

    // The asset.
    const name = try std.fmt.allocPrint(a, "crane-{s}-{s}", .{ tag, t.name });
    const zig_version = c.capture(null, &.{ c.zig, "version" }) catch "?";
    const provenance = Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(a, &.{ engine_dir, "PROVENANCE" }), a, .limited(64 << 10)) catch "";
    // Only "V8 <tag> (<commit>)": the first line also names the host that built V8.
    const engine_line = notes_text.v8Line(provenance);
    var floor_text: []const u8 = "";
    if (t.glibcFloor()) |f| floor_text = try std.fmt.allocPrint(a, "glibc {s}+", .{f});
    if (t.macosFloor()) |f| floor_text = try std.fmt.allocPrint(a, "macOS {s}+", .{f});
    // A release refuses a macOS program that is not signed and notarized.
    signing.gate(channel, t.builder == .macos, signed) catch |err| {
        c.log.line("{s}: a release's macOS program must be signed and notarized, and this one is not: nothing is packaged", .{t.name});
        return err;
    };
    // Run under an emulator: the builder is another architecture.
    const cross = t.run != .native;
    const summary_line = if (signed)
        try std.fmt.allocPrint(a, "{s}; signed (Developer ID) and notarized", .{try notes_text.summaryLine(a, cross, floor_text, ran)})
    else
        try notes_text.summaryLine(a, cross, floor_text, ran);
    const build_info = try notes_text.buildInfo(a, .{
        .target = t.name,
        .tag = tag,
        .commit = short_sha,
        .zig = zig_version,
        .v8 = engine_line,
        .floor = floor_text,
        .linkage = std.mem.trim(u8, summary_text.written(), "\n"),
        .smoke = ran,
        .summary = summary_line,
    });
    const info_path = try std.fmt.allocPrint(a, "{s}/{s}.info", .{ out, name });
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = info_path, .data = build_info });

    // The three assets (queue 268): the program, its symbols, the library.
    // No file of any may name this machine: its home, its user, its
    // toolchain, caches or the pool's mirrors (tools/release/scan.zig).
    const layout: package.Layout = .{
        .zig_out = zig_out,
        .repo = repo,
        .info_path = info_path,
        .debug = if (t.builder == .macos) .dsym else .debuglink,
    };
    try Io.Dir.cwd().createDirPath(io, out);
    for ([_]package.Asset{ .cli, .symbols, .lib }) |kind| {
        const asset = try std.fmt.allocPrint(a, "{s}/{s}.tar.gz", .{ out, try package.assetName(a, kind, tag, t.name) });
        const files = try package.write(c.gpa, io, asset, try package.topDirectory(a, kind, tag, t.name), try package.assetEntries(a, kind, channel, layout));
        const stat = try Io.Dir.cwd().statFile(io, asset, .{});
        c.log.line("{s}: {s} ({d} files, {d} MB)", .{ t.name, asset, files, stat.size >> 20 });
        if (try scanAsset(c, asset, c.paths.home, builderUser(c)) != 0) {
            Io.Dir.cwd().deleteFile(io, asset) catch {};
            return error.BuilderPaths;
        }
    }
    // GitHub #116: a C program links the library asset alone and runs.
    try libraryConsumerCheck(c, t, repo, out, tag);
}

/// A release's macOS program, signed with the Developer ID and notarized
/// (tools/release/signing.zig, steps 1-4): on the macOS release host, from
/// its release keychain. Nothing secret reaches a command line or the log:
/// the keychain's password goes to `security -i` on its standard input,
/// the identity and the notary credentials are named, never read. The
/// notary's log is written to `notary_log` whatever the answer.
fn signAndNotarize(c: *Context, t: targets.Target, repo: []const u8, binary: []const u8, notary_log: []const u8) !void {
    const a = c.arena;
    const io = c.io;
    const keychain = try std.fs.path.join(a, &.{ c.paths.home, signing.keychain_in_home });
    const password_path = try std.fs.path.join(a, &.{ c.paths.home, signing.password_in_home });
    Io.Dir.cwd().access(io, keychain, .{}) catch {
        c.log.line("{s}: no release keychain ({s}) on this host: a release's macOS targets build on the host that holds it (docs/releasing.md, \"Signing\")", .{ t.name, keychain });
        return error.Unsigned;
    };
    // 1. Unlock the keychain for this session.
    {
        const pass = Io.Dir.cwd().readFileAlloc(io, password_path, a, .limited(4096)) catch |err| {
            c.log.line("{s}: cannot read the release keychain's password file {s} ({t})", .{ t.name, password_path, err });
            return error.Unsigned;
        };
        const command = signing.unlockCommand(a, keychain, pass) catch |err| switch (err) {
            error.UnsafePassword => {
                c.log.line("{s}: the release keychain's password, or its path, holds white space, a quote or a control character, which security -i cannot take: set one without", .{t.name});
                return error.Unsigned;
            },
            else => |e| return e,
        };
        @memset(pass, 0);
        c.log.line("$ security -i (unlock-keychain {s}; the password on its standard input)", .{keychain});
        var child = try std.process.spawn(io, .{ .argv = &.{ "security", "-i" }, .stdin = .pipe, .stdout = .ignore, .stderr = .ignore });
        child.stdin.?.writeStreamingAll(io, command) catch {};
        @memset(command, 0);
        child.stdin.?.close(io);
        child.stdin = null;
        const term = try child.wait(io);
        switch (term) {
            .exited => |code| if (code != 0) {
                c.log.line("{s}: security -i exited {d}: the release keychain did not unlock", .{ t.name, code });
                return error.Unsigned;
            },
            else => return error.Unsigned,
        }
    }
    // 2. Sign: the Developer ID, the hardened runtime, a secure timestamp,
    // V8's JIT entitlement.
    const entitlements = try std.fs.path.join(a, &.{ repo, signing.entitlements_in_repo });
    const named = Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(a, &.{ c.paths.home, signing.identity_in_home }), a, .limited(4096)) catch "";
    const sign_as = if (std.mem.trim(u8, named, " \t\r\n").len > 0) std.mem.trim(u8, named, " \t\r\n") else signing.identity;
    try c.exec(null, try signing.codesignArgv(a, keychain, entitlements, sign_as, binary));
    // 3. Notarize: Apple's answer, and its log whatever it is.
    const zip = try std.fmt.allocPrint(a, "{s}.notarize.zip", .{binary});
    defer Io.Dir.cwd().deleteFile(io, zip) catch {};
    try c.exec(null, try signing.zipArgv(a, binary, zip));
    const submitted = try std.process.run(a, io, .{ .argv = try signing.notarySubmitArgv(a, zip, keychain) });
    const answer = signing.parseNotary(a, submitted.stdout) catch {
        c.log.line("{s}: notarytool gave no answer ({any}): {s}", .{ t.name, submitted.term, std.mem.trim(u8, submitted.stderr, " \t\r\n") });
        return error.Notarization;
    };
    c.exec(null, try signing.notaryLogArgv(a, answer.id, keychain, notary_log)) catch c.log.line("{s}: the notary's log of {s} could not be fetched", .{ t.name, answer.id });
    if (!answer.accepted()) {
        c.log.line("{s}: notarization {s}: {s} (its log: {s})", .{ t.name, answer.id, answer.status, notary_log });
        return error.Notarization;
    }
    c.log.line("{s}: notarized ({s}: Accepted)", .{ t.name, answer.id });
    // 4. Check what was signed, as a user's Mac will.
    try c.exec(null, &.{ "codesign", "--verify", "--strict", "--verbose=2", binary });
    const shown = try std.process.run(a, io, .{ .argv = &.{ "codesign", "-dvv", binary } });
    signing.check(signing.parseDisplay(shown.stderr)) catch |err| {
        c.log.line("{s}: codesign -dvv: {t}", .{ t.name, err });
        return error.Unsigned;
    };
    const assessed = try std.process.run(a, io, .{ .argv = try signing.spctlArgv(a, binary) });
    if (!signing.spctlAccepted(assessed.stderr) and !signing.spctlAccepted(assessed.stdout)) {
        c.log.line("{s}: spctl does not accept it as a notarized Developer ID program: {s}", .{ t.name, std.mem.trim(u8, assessed.stderr, " \t\r\n") });
        return error.Unsigned;
    }
    c.log.line("{s}: signed (Developer ID, hardened runtime, timestamp) and notarized; spctl accepts it", .{t.name});
}

/// The shipped program without its debug information (queue 268,
/// [ruling infra1-6] Q3, as the 12-07 dry run revised it), which stays beside
/// it for the symbols asset.
///
/// Linux: llvm-objcopy - `--only-keep-debug` writes <program>.debug (the
/// DWARF and the symbol table), then `--strip-all --add-gnu-debuglink` leaves
/// the program its dynamic symbols, its build ID and a link to that file.
/// The pinned toolchain's `zig objcopy --strip-all --extract-to` answers
/// "error: unimplemented" for these binaries, and the Linux host's GNU
/// objcopy cannot read aarch64 ELF; llvm-objcopy reads both targets (the
/// 12-07 dry run: linux-arm64 356 MB -> 94 MB + a 262 MB .debug).
///
/// macOS: nothing is stripped. The program holds no DWARF - dsymutil wrote
/// it to the dSYM at build time, which is the symbols asset - and Apple's
/// strip refuses a Zig-linked Mach-O ("symbols referenced by indirect symbol
/// table entries that can't be stripped": -S, -x and none alike, 12-07), so
/// the program keeps its symbol table and its linker's ad-hoc signature.
fn stripBinary(c: *Context, t: targets.Target, zig_out: []const u8, channel: Channel) !void {
    const a = c.arena;
    const io = c.io;
    const name = channel.binaryName();
    const binary = try std.fs.path.join(a, &.{ zig_out, "bin", name });
    const before = (try Io.Dir.cwd().statFile(io, binary, .{})).size;
    switch (t.builder) {
        .macos => {
            c.log.line("{s}: {s} kept as linked ({d} MB): its DWARF is in the dSYM; Apple's strip refuses a Zig-linked Mach-O", .{ t.name, name, before >> 20 });
            return;
        },
        .linux => {
            const version = c.capture(null, &.{ "llvm-objcopy", "--version" }) catch {
                c.log.line("{s}: no llvm-objcopy on this host (a Linux release host prerequisite, docs/releasing.md): the program cannot be stripped", .{t.name});
                return error.NoObjcopy;
            };
            const major = targets.llvmMajor(version) orelse 0;
            if (major != targets.llvm_objcopy_major) {
                c.log.line("{s}: llvm-objcopy is LLVM {d}, not {d} (tools/release/targets.zig llvm_objcopy_major): change it there to move on", .{ t.name, major, targets.llvm_objcopy_major });
                return error.ObjcopyVersion;
            }
            c.log.line("{s}: llvm-objcopy, LLVM {d}", .{ t.name, major });
            const debug = try std.fmt.allocPrint(a, "{s}.debug", .{binary});
            const stripped = try std.fmt.allocPrint(a, "{s}.stripped", .{binary});
            Io.Dir.cwd().deleteFile(io, debug) catch {};
            Io.Dir.cwd().deleteFile(io, stripped) catch {};
            try c.exec(null, &.{ "llvm-objcopy", "--only-keep-debug", binary, debug });
            try c.exec(null, &.{ "llvm-objcopy", "--strip-all", try std.fmt.allocPrint(a, "--add-gnu-debuglink={s}", .{debug}), binary, stripped });
            try c.exec(null, &.{ "chmod", "755", stripped });
            try Io.Dir.cwd().rename(stripped, Io.Dir.cwd(), binary, io);
        },
    }
    const after = (try Io.Dir.cwd().statFile(io, binary, .{})).size;
    c.log.line("{s}: stripped {s}: {d} MB -> {d} MB", .{ t.name, name, before >> 20, after >> 20 });
}

/// GitHub #116: the library asset links into a C program by itself. The
/// asset is unpacked; examples/c-consumer/main.c is compiled against ONLY the
/// unpacked include/ and lib/libcrane.a plus lib/crane-link.txt's system
/// libraries, then run here, under Rosetta or under qemu-user as the
/// program's smoke is, and must print "ran 42". The compiler is the one a C
/// user of that target has: on macOS the system's `cc` (Apple clang and
/// ld64, the SDK found as Xcode finds it), `-arch` and the macOS floor; on
/// Linux the pinned toolchain's `zig cc` for the target and its glibc floor
/// (the arm64 asset is linked on the x86_64 host). `zig cc` with an explicit
/// macOS target finds no SDK frameworks (12-07 dry run: "unable to find
/// system framework", --sysroot and -F alike).
fn libraryConsumerCheck(c: *Context, t: targets.Target, repo: []const u8, out: []const u8, tag: []const u8) !void {
    const a = c.arena;
    const io = c.io;
    const asset = try std.fmt.allocPrint(a, "{s}/{s}.tar.gz", .{ out, try package.assetName(a, .lib, tag, t.name) });
    const dir = try std.fmt.allocPrint(a, "{s}.consumer", .{asset});
    Io.Dir.cwd().deleteTree(io, dir) catch {};
    try Io.Dir.cwd().createDirPath(io, dir);
    defer Io.Dir.cwd().deleteTree(io, dir) catch {};
    try c.exec(null, &.{ "tar", "-xzf", asset, "-C", dir });
    const root = try std.fs.path.join(a, &.{ dir, try package.topDirectory(a, .lib, tag, t.name) });
    const link_text = try Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(a, &.{ root, "lib", "crane-link.txt" }), a, .limited(64 << 10));
    const exe = try std.fs.path.join(a, &.{ root, "c-consumer" });
    var argv: std.ArrayList([]const u8) = .empty;
    var linker: []const u8 = "cc";
    switch (t.builder) {
        .macos => {
            const arch = if (std.mem.startsWith(u8, t.zig_target, "aarch64")) "arm64" else "x86_64";
            try argv.appendSlice(a, &.{ "cc", "-arch", arch, try std.fmt.allocPrint(a, "-mmacosx-version-min={s}", .{targets.macos_floor}) });
        },
        // The host's own C compiler, as a user links it (GitHub #225: zig cc
        // adds libm by itself, so the check passed while gcc/GNU ld failed
        // the published line). A target this host's cc does not build for
        // (linux-arm64 here: no aarch64 C toolchain, only the runtime
        // libraries qemu needs) is linked with zig cc, and the log says so.
        .linux => if (t.run == .native) {
            try argv.append(a, "cc");
        } else {
            c.log.line("{s}: library consumer linked with zig cc: no {s} C toolchain on this host (the link line is the native target's code)", .{ t.name, t.zig_target });
            linker = "zig cc";
            try argv.appendSlice(a, try c.paths.root.zigEnv(a));
            try argv.appendSlice(a, &.{ c.zig, "cc", "-target", t.zig_target, try std.fmt.allocPrint(a, "-mcpu={s}", .{t.cpu}) });
        },
    }
    try argv.appendSlice(a, &.{
        try std.fs.path.join(a, &.{ repo, "examples", "c-consumer", "main.c" }),
        "-I",
        try std.fs.path.join(a, &.{ root, "include" }),
        try std.fs.path.join(a, &.{ root, "lib", "libcrane.a" }),
    });
    var words = std.mem.tokenizeAny(u8, link_text, " \t\r\n");
    while (words.next()) |w| try argv.append(a, w);
    try argv.appendSlice(a, &.{ "-o", exe });
    try c.exec(null, argv.items);
    var run: std.ArrayList([]const u8) = .empty;
    switch (t.run) {
        .native, .rosetta => {},
        .qemu => {
            const libc = try t.qemuLdPrefix(a);
            Io.Dir.cwd().access(io, libc, .{}) catch {
                c.log.line("{s}: library consumer NOT RUN: no {s} for qemu-aarch64 (it linked)", .{ t.name, libc });
                return;
            };
            try run.appendSlice(a, &.{ "qemu-aarch64", "-L", libc });
        },
    }
    try run.append(a, exe);
    // Its stdout's answer, and its stderr, where the process says it started
    // without a snapshot: the consumer passes no snapshot_path, so it starts
    // from the one built into lib/libcrane.a (GitHub #211), or fails here.
    const ran = try std.process.run(a, io, .{ .argv = run.items });
    const answer = std.mem.trim(u8, ran.stdout, " \t\r\n");
    const exited_ok = switch (ran.term) {
        .exited => |code| code == 0,
        else => false,
    };
    if (!exited_ok or std.mem.indexOf(u8, answer, "ran 42") == null) {
        c.log.line("{s}: library consumer printed {s}, not ran 42 ({any}): {s}", .{ t.name, answer, ran.term, std.mem.trim(u8, ran.stderr, " \t\r\n") });
        return error.LibraryConsumer;
    }
    if (smoke.startedWithoutSnapshot(ran.stderr)) {
        c.log.line("{s}: library consumer started without the snapshot built into lib/libcrane.a: {s}", .{ t.name, std.mem.trim(u8, ran.stderr, " \t\r\n") });
        return error.LibraryConsumer;
    }
    c.log.line("{s}: library consumer: linked lib/libcrane.a + crane-link.txt ({s}) alone with {s}, ran 42 from its built-in snapshot", .{ t.name, std.mem.trim(u8, link_text, " \t\r\n"), linker });
}

/// How a smoke's program started: from the snapshot built into it, or not
/// (smoke.Result.snapshot; GitHub #211).
fn snapshotWords(result: smoke.Result) []const u8 {
    return if (result.snapshot) "from its built-in snapshot" else "WITHOUT its snapshot";
}

/// One of the night's pre-releases on GitHub (`series`: the CLI's, with its
/// symbols assets, or the library's), created or (a second run the same
/// night) updated.
fn publish(c: *Context, channel: Channel, series: retention.Series, tag: []const u8, full_sha: []const u8, dir: []const u8, published: []const targets.Target) !void {
    const night = if (series == .lib) tag["libcrane-".len..] else tag;
    var assets: std.ArrayList([]const u8) = .empty;
    for (published) |t| {
        const kinds: []const package.Asset = if (series == .lib) &.{.lib} else &.{ .cli, .symbols };
        for (kinds) |kind| try assets.append(c.arena, try std.fmt.allocPrint(c.arena, "{s}/{s}.tar.gz", .{ dir, try package.assetName(c.arena, kind, night, t.name) }));
        // A release's macOS program's notarization log ([ruling rel01-4]).
        if (series == .cli and signing.required(channel, t.builder == .macos)) try assets.append(c.arena, try std.fs.path.join(c.arena, &.{ dir, try notaryLogName(c.arena, night, t.name) }));
    }
    try assets.append(c.arena, try std.fs.path.join(c.arena, &.{ dir, "SHA256SUMS.txt" }));
    const notes = try std.fs.path.join(c.arena, &.{ dir, "NOTES.md" });
    const exists = if (c.capture(null, &.{ c.gh, "release", "view", tag, "--repo", repo_slug, "--json", "tagName" })) |_| true else |_| false;
    var argv: std.ArrayList([]const u8) = .empty;
    if (exists) {
        try argv.appendSlice(c.arena, &.{ c.gh, "release", "upload", tag });
        try argv.appendSlice(c.arena, assets.items);
        try argv.appendSlice(c.arena, &.{ "--repo", repo_slug, "--clobber" });
        try c.exec(null, argv.items);
        try c.exec(null, &.{ c.gh, "release", "edit", tag, "--repo", repo_slug, "--notes-file", notes });
    } else {
        try argv.appendSlice(c.arena, &.{ c.gh, "release", "create", tag });
        try argv.appendSlice(c.arena, assets.items);
        switch (channel) {
            .nightly => {
                const date = night["nightly-".len..];
                const title = if (series == .lib) try std.fmt.allocPrint(c.arena, "libcrane Nightly ({s})", .{date}) else try std.fmt.allocPrint(c.arena, "Crane Nightly ({s})", .{date});
                try argv.appendSlice(c.arena, &.{ "--repo", repo_slug, "--target", full_sha, "--prerelease", "--title", title, "--notes-file", notes });
            },
            // A release: "Crane X.Y.Z" on the tag main pushed (`publishRun`
            // checked it names full_sha), marked the latest release, which
            // the installer's default reads; and "libcrane X.Y.Z", whose
            // tag GitHub makes at the same commit, never the latest.
            .release => {
                const version = night[1..];
                switch (series) {
                    .cli => try argv.appendSlice(c.arena, &.{ "--repo", repo_slug, "--verify-tag", "--latest", "--title", try std.fmt.allocPrint(c.arena, "Crane {s}", .{version}), "--notes-file", notes }),
                    .lib => try argv.appendSlice(c.arena, &.{ "--repo", repo_slug, "--target", full_sha, "--latest=false", "--title", try std.fmt.allocPrint(c.arena, "libcrane {s}", .{version}), "--notes-file", notes }),
                }
            },
        }
        try c.exec(null, argv.items);
    }
    c.log.line("published https://github.com/{s}/releases/tag/{s}", .{ repo_slug, tag });
}

/// GitHub's nightlies beyond the kept ones, with their tags, then the local
/// archives the same way.
fn prune(c: *Context) !void {
    const listed = try c.capture(null, &.{ c.gh, "release", "list", "--repo", repo_slug, "--limit", "200", "--json", "tagName" });
    const Release = struct { tagName: []const u8 };
    const releases = try std.json.parseFromSliceLeaky([]const Release, c.arena, listed, .{ .ignore_unknown_fields = true });
    var tags: std.ArrayList([]const u8) = .empty;
    for (releases) |r| try tags.append(c.arena, r.tagName);
    for ([_]retention.Series{ .cli, .lib }) |series| for (try retention.seriesToPrune(c.arena, tags.items, series, retention.keep_nightlies)) |tag| {
        if (c.dry_run) {
            c.log.line("prune (dry run): would delete the GitHub release and tag {s}", .{tag});
            continue;
        }
        c.log.line("prune: deleting the GitHub release and tag {s}", .{tag});
        try c.exec(null, &.{ c.gh, "release", "delete", tag, "--repo", repo_slug, "--yes", "--cleanup-tag" });
    };
    try pruneLocal(c);
}

/// ~/crane-release-assets/builds/: the kept nightlies only.
fn pruneLocal(c: *Context) !void {
    const io = c.io;
    var dir = Io.Dir.cwd().openDir(io, c.paths.builds, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer dir.close(io);
    var names: std.ArrayList([]const u8) = .empty;
    var it = dir.iterate();
    while (try it.next(io)) |entry| if (entry.kind == .directory) try names.append(c.arena, try c.arena.dupe(u8, entry.name));
    var old: std.ArrayList([]const u8) = .empty;
    for ([_]retention.Series{ .cli, .lib }) |series| try old.appendSlice(c.arena, try retention.seriesToPrune(c.arena, names.items, series, retention.keep_nightlies));
    for (old.items) |name| {
        if (c.dry_run) {
            c.log.line("prune (dry run): would delete {s}/{s}", .{ c.paths.builds, name });
            continue;
        }
        c.log.line("prune: deleting {s}/{s}", .{ c.paths.builds, name });
        try dir.deleteTree(io, name);
    }
}

/// The units in tools/release/systemd/, into the user's systemd directory,
/// and the timer enabled.
fn installUnits(c: *Context) !void {
    const io = c.io;
    const dest = try std.fs.path.join(c.arena, &.{ c.paths.home, ".config", "systemd", "user" });
    try Io.Dir.cwd().createDirPath(io, dest);
    for ([_][]const u8{ "crane-nightly.service", "crane-nightly.timer" }) |unit| {
        const from = try std.fs.path.join(c.arena, &.{ c.paths.repo, "tools", "release", "systemd", unit });
        const to = try std.fs.path.join(c.arena, &.{ dest, unit });
        if (c.dry_run) {
            c.log.line("install-units (dry run): would copy {s} to {s}", .{ from, to });
            continue;
        }
        try Io.Dir.cwd().copyFile(from, Io.Dir.cwd(), to, io, .{});
        c.log.line("install-units: {s}", .{to});
    }
    if (c.dry_run) return;
    try c.exec(null, &.{ "systemctl", "--user", "daemon-reload" });
    try c.exec(null, &.{ "systemctl", "--user", "enable", "--now", "crane-nightly.timer" });
    try c.exec(null, &.{ "systemctl", "--user", "list-timers", "crane-nightly.timer" });
}

/// crane-lib fetched as a dependency by URL and hash: see the file's comment.
fn packageCheck(c: *Context, repo: []const u8, source: []const u8, engine_dir: []const u8, cache: ?[]const u8) !void {
    const io = c.io;
    const a = c.arena;
    const held = try c.slot("release-package-check");
    defer c.releaseSlot(held);
    const cwd = try Io.Dir.cwd().realPathFileAlloc(io, ".", a);
    const abs_source = if (std.fs.path.isAbsolute(source)) source else try std.fs.path.join(a, &.{ cwd, source });
    const abs_repo = if (std.fs.path.isAbsolute(repo)) repo else try std.fs.path.join(a, &.{ cwd, repo });
    const work = try std.fs.path.join(a, &.{ abs_repo, "tmp", "package-check" });
    Io.Dir.cwd().deleteTree(io, work) catch {};
    const consumer = try std.fs.path.join(a, &.{ work, "consumer" });
    try Io.Dir.cwd().createDirPath(io, try std.fs.path.join(a, &.{ consumer, "src" }));
    const example = try std.fs.path.join(a, &.{ abs_repo, "examples", "zig-consumer" });
    for ([_][]const u8{ "build.zig", "src/main.zig", "src/capi_main.zig" }) |file| {
        try Io.Dir.cwd().copyFile(try std.fs.path.join(a, &.{ example, file }), Io.Dir.cwd(), try std.fs.path.join(a, &.{ consumer, file }), io, .{});
    }
    const url = try std.fmt.allocPrint(a, "file://{s}", .{abs_source});
    // The hash from a throwaway global cache: Zig 0.17's `zig fetch` reports
    // the hash of the package with its tarball's one top-level directory
    // stripped, but stores the unstripped tree in the cache's p/, where the
    // consumer's build then finds it, unpacks it with the extra directory
    // and fails on a hash mismatch (lane rel2, 2026-11-27, with sqlite.org's
    // tarball). The consumer's build fetches the URL itself, and stores it
    // right.
    const fetch_cache = try std.fs.path.join(a, &.{ work, "fetch-cache" });
    const fetched = try c.capture(consumer, &.{ "env", try std.fmt.allocPrint(a, "ZIG_GLOBAL_CACHE_DIR={s}", .{fetch_cache}), c.zig, "fetch", url });
    const hash = std.mem.trim(u8, fetched[(std.mem.lastIndexOfScalar(u8, fetched, '\n') orelse 0)..], " \n");
    c.log.line("package-check: {s} is {s}", .{ url, hash });
    // The example's build.zig.zon, with crane named by URL and hash.
    const zon = try Io.Dir.cwd().readFileAlloc(io, try std.fs.path.join(a, &.{ example, "build.zig.zon" }), a, .limited(64 << 10));
    const by_path = ".path = \"../..\",";
    const at = std.mem.indexOf(u8, zon, by_path) orelse return error.ExampleNamesCraneOtherwise;
    const by_hash = try std.fmt.allocPrint(a, ".url = \"{s}\",\n            .hash = \"{s}\",", .{ url, hash });
    const rewritten = try std.mem.concat(a, u8, &.{ zon[0..at], by_hash, zon[at + by_path.len ..] });
    try Io.Dir.cwd().writeFile(io, .{ .sub_path = try std.fs.path.join(a, &.{ consumer, "build.zig.zon" }), .data = rewritten });
    var argv: std.ArrayList([]const u8) = .empty;
    try argv.appendSlice(a, &.{ c.zig, "build", "test", "-j2", try std.fmt.allocPrint(a, "-Dv8-dir={s}", .{engine_dir}) });
    if (cache) |dir| try argv.appendSlice(a, &.{ "--cache-dir", dir });
    try c.exec(consumer, argv.items);
    c.log.line("package-check: OK - crane fetched by URL and hash built both consumers, and both ran", .{});
    Io.Dir.cwd().deleteTree(io, work) catch {};
}

/// The runner's label and name, the ones tools/release/workflows.zig holds
/// the workflows to.
const runner_label = workflows.runner_label;
const runner_name = workflows.runner_name;

/// The self-hosted runner: see the file's comment.
fn installRunner(c: *Context, repo: []const u8) !void {
    const io = c.io;
    const a = c.arena;
    const dir = try std.fs.path.join(a, &.{ c.paths.home, "actions-runner" });
    const configured = if (Io.Dir.cwd().access(io, try std.fs.path.join(a, &.{ dir, ".runner" }), .{})) |_| true else |_| false;
    if (!configured) {
        // GitHub's runner release: its tag and the SHA-256 its notes give for
        // the linux-x64 tarball (`<!-- BEGIN SHA linux-x64 -->...<!-- END SHA
        // linux-x64 -->`).
        const release_json = try c.capture(null, &.{ c.gh, "api", "repos/actions/runner/releases/latest" });
        const Release = struct { tag_name: []const u8, body: []const u8 };
        const release = try std.json.parseFromSliceLeaky(Release, a, release_json, .{ .ignore_unknown_fields = true });
        const version = if (std.mem.startsWith(u8, release.tag_name, "v")) release.tag_name[1..] else release.tag_name;
        const begin = "<!-- BEGIN SHA linux-x64 -->";
        const at = std.mem.indexOf(u8, release.body, begin) orelse return error.NoPublishedSha;
        const sha = release.body[at + begin.len ..][0..64];
        const tarball = try std.fmt.allocPrint(a, "actions-runner-linux-x64-{s}.tar.gz", .{version});
        const url = try std.fmt.allocPrint(a, "https://github.com/actions/runner/releases/download/v{s}/{s}", .{ version, tarball });
        c.log.line("install-runner: {s} (published SHA-256 {s})", .{ url, sha });
        if (!c.dry_run) try downloadAndConfigure(c, dir, tarball, url, sha);
    } else c.log.line("install-runner: {s} is configured already", .{dir});
    // The runner takes jobs once run.sh starts (the unit below): first, the
    // job hooks that give every job a pool slot, and no queued run whose
    // definition would run here without one.
    try installHooks(c, dir);
    try cancelUnsafeRuns(c);
    if (c.dry_run) return;
    const dest = try std.fs.path.join(a, &.{ c.paths.home, ".config", "systemd", "user" });
    try Io.Dir.cwd().createDirPath(io, dest);
    const unit = "crane-ci-runner.service";
    try Io.Dir.cwd().copyFile(try std.fs.path.join(a, &.{ repo, "tools", "release", "systemd", unit }), Io.Dir.cwd(), try std.fs.path.join(a, &.{ dest, unit }), io, .{});
    try c.exec(null, &.{ "systemctl", "--user", "daemon-reload" });
    try c.exec(null, &.{ "systemctl", "--user", "enable", "--now", unit });
    try c.exec(null, &.{ "systemctl", "--user", "--no-pager", "status", unit });
    // A job hook is an always() step, and the runner never cancels one
    // (actions/runner src/Runner.Worker/StepsRunner.cs re-tests a running
    // step's condition on a cancel; docs/adrs/1751-runner-job-hooks.md:
    // hooks "always() execute"), so `gh run cancel` leaves a job waiting
    // in its hook for a window to end; force-cancel bypasses always()
    // (main's ruling, 6:19 PM ET 2026-11-28).
    c.log.line("install-runner: to cancel a job waiting in its hook: gh api -X POST repos/" ++ repo_slug ++ "/actions/runs/<id>/force-cancel", .{});
}

/// The runner's release tarball into `dir`, checked against its published
/// SHA-256, and the runner registered with a token from the gh here.
fn downloadAndConfigure(c: *Context, dir: []const u8, tarball: []const u8, url: []const u8, sha: []const u8) !void {
    const io = c.io;
    const a = c.arena;
    try Io.Dir.cwd().createDirPath(io, dir);
    const path = try std.fs.path.join(a, &.{ dir, tarball });
    try c.exec(null, &.{ "curl", "-fsSL", "-o", path, url });
    var hex: [64]u8 = undefined;
    try window_common.sha256File(io, path, &hex);
    if (!std.mem.eql(u8, &hex, sha)) {
        c.log.line("install-runner: {s} has SHA-256 {s}, not the published {s}", .{ tarball, &hex, sha });
        return error.ShaMismatch;
    }
    try c.exec(dir, &.{ "tar", "-xzf", tarball });
    try Io.Dir.cwd().deleteFile(io, path);
    const token = try c.capture(null, &.{ c.gh, "api", "-X", "POST", "repos/" ++ repo_slug ++ "/actions/runners/registration-token", "--jq", ".token" });
    try c.exec(dir, &.{ "./config.sh", "--unattended", "--url", "https://github.com/" ++ repo_slug, "--token", token, "--name", runner_name, "--labels", runner_label, "--work", "_work", "--replace" });
}

/// Cancel each queued run whose workflow, as its own commit defines it,
/// would run on this runner without a pool build slot
/// (workflows.unsafeOnRunner): GitHub runs a workflow as its triggering
/// commit defines it, so a run queued before the slot claim landed runs
/// unslotted (run 46161194646, queued at a17f3145e, lane rel2, 2026-11-28).
/// A definition that cannot be read stops the install: the runner does not
/// come online beside a run nobody checked. A dry run only lists them.
fn cancelUnsafeRuns(c: *Context) !void {
    const a = c.arena;
    var checked: usize = 0;
    var unsafe: usize = 0;
    for ([_][]const u8{ "queued", "pending", "waiting", "requested" }) |status| {
        const json = try c.capture(null, &.{ c.gh, "api", try std.fmt.allocPrint(a, "repos/" ++ repo_slug ++ "/actions/runs?status={s}&per_page=100", .{status}) });
        for (try workflows.parseRuns(a, json)) |run| {
            if (!std.mem.startsWith(u8, run.path, ".github/workflows/")) continue;
            checked += 1;
            const definition = c.capture(null, &.{ c.gh, "api", "-H", "Accept: application/vnd.github.raw", try std.fmt.allocPrint(a, "repos/" ++ repo_slug ++ "/contents/{s}?ref={s}", .{ run.path, run.head_sha }) }) catch |err| {
                c.log.line("install-runner: run {d} ({s}): {s} at {s} cannot be read; not starting the runner beside it", .{ run.id, run.name, run.path, run.head_sha[0..@min(run.head_sha.len, 9)] });
                return err;
            };
            if (!workflows.unsafeOnRunner(try workflows.read(a, definition))) continue;
            unsafe += 1;
            c.log.line("install-runner: run {d} ({s}, {s}) is defined by {s} at {s}, whose job on this runner takes no pool build slot: {s}", .{ run.id, run.name, run.status, run.path, run.head_sha[0..@min(run.head_sha.len, 9)], if (c.dry_run) "it would be cancelled" else "cancelling it" });
            if (c.dry_run) continue;
            try c.exec(null, &.{ c.gh, "run", "cancel", try std.fmt.allocPrint(a, "{d}", .{run.id}), "--repo", repo_slug });
        }
    }
    c.log.line("install-runner: {d} queued run{s} checked, {d} unsafe on this runner", .{ checked, if (checked == 1) "" else "s", unsafe });
}

/// The builder's user name: USER, else LOGNAME, else the home's last
/// component (scan.forbidden).
fn builderUser(c: *Context) ?[]const u8 {
    return c.env.get("USER") orelse c.env.get("LOGNAME");
}

/// Every file of `asset` scanned for the paths of the builder whose home is
/// `home` (tools/release/scan.zig), each finding logged with the string it
/// was seen in. Answers the number of findings.
fn scanAsset(c: *Context, asset: []const u8, home: []const u8, user: ?[]const u8) !usize {
    const patterns = try scan.forbidden(c.arena, home, user);
    var files: usize = 0;
    const findings = try scan.scanTarball(c.arena, c.gpa, c.io, asset, patterns, &files);
    if (findings.len == 0) {
        c.log.line("scan: {s}: {d} files, none names this build machine ({d} strings looked for)", .{ asset, files, patterns.len });
        return 0;
    }
    var text: Io.Writer.Allocating = .init(c.arena);
    try scan.report(findings, &text.writer);
    c.log.line("scan: {s}: {d} files; BUILDER PATHS ({d} findings):\n{s}", .{ asset, files, findings.len, std.mem.trimEnd(u8, text.written(), "\n") });
    return findings.len;
}

/// `scan <asset>... [--home=<dir>] [--user=<name>]`: see the file's comment.
/// Exit status 1 when any asset names the builder.
fn scanCommand(c: *Context, args: []const []const u8) !u8 {
    var home = c.paths.home;
    var user = builderUser(c);
    var assets: std.ArrayList([]const u8) = .empty;
    for (args) |arg| {
        if (std.mem.startsWith(u8, arg, "--home=")) {
            home = arg["--home=".len..];
        } else if (std.mem.startsWith(u8, arg, "--user=")) {
            user = arg["--user=".len..];
        } else if (!std.mem.startsWith(u8, arg, "-")) {
            try assets.append(c.arena, arg);
        } else {
            c.log.line("crane_release: scan: {s}: unknown argument", .{arg});
            return 2;
        }
    }
    if (assets.items.len == 0) {
        c.log.line("crane_release: scan needs at least one asset", .{});
        return 2;
    }
    var found: usize = 0;
    for (assets.items) |asset| found += scanAsset(c, asset, home, user) catch |err| {
        c.log.line("scan: {s}: {t}", .{ asset, err });
        return 1;
    };
    return if (found == 0) 0 else 1;
}

/// The neutral root (targets.Root), ready for a build: it exists - root
/// made it once, owned by this user - and holds the release's caches and
/// its two links, `zig-lib` to the lib directory of the zig this run uses
/// (`zig env`) and `v8` to the V8 archives (~/crane-release-assets/v8, or
/// CRANE_RELEASE_V8). A link already right is kept.
fn prepareRoot(c: *Context) !void {
    const io = c.io;
    const r = c.paths.root;
    Io.Dir.cwd().access(io, c.paths.root_dir, .{}) catch {
        c.log.line("crane_release: the release root {s} does not exist; root makes it once: sudo install -d -o $USER {s}", .{ c.paths.root_dir, c.paths.root_dir });
        return error.NoReleaseRoot;
    };
    // The toolchain's own lib directory, not one ZIG_LIB_DIR already names.
    const zig_env = try c.capture(null, &.{ "env", "-u", "ZIG_LIB_DIR", c.zig, "env" });
    const printed_lib_dir = targets.libDirFromZigEnv(zig_env) orelse {
        c.log.line("crane_release: `{s} env` names no lib_dir", .{c.zig});
        return error.NoZigLibDir;
    };
    // Relative when the toolchain is under this run's working directory
    // (targets.absoluteLibDir): `zig env` ran here, so it resolves against it.
    const cwd = try std.process.currentPathAlloc(c.io, c.arena);
    const lib_dir = try targets.absoluteLibDir(c.arena, cwd, printed_lib_dir);
    // CRANE_RELEASE_V8: another directory of <version>/<target>-static
    // archives (a proof build on a host that is not a release host).
    const engine_dir = c.env.get("CRANE_RELEASE_V8") orelse try std.fs.path.join(c.arena, &.{ c.paths.assets, "v8" });
    try targets.prepareRoot(io, r, lib_dir, engine_dir, c.log);
}
