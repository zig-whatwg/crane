//! tools/release/nightly_hold.zig: the nightly holds its place (lane infra1,
//! queue 238, [ruling infra1-1]). On 2026-12-05 the 2:00 AM ET nightly
//! waited 3.8 h for build slots behind lane windows - its slot waiter held no
//! place in the window queue - and systemd's TimeoutStartSec killed it with
//! nothing published and nobody told. Now it holds the window queue of each
//! host it builds on (`crane-wq.sh hold nightly <minutes> <reason>`: no new
//! window drains or starts there) from its start to its last build there,
//! and its unit's ExecStopPost releases the holds and writes ONE line to the
//! window queue's events, which the relay copies into held-files.md: a note
//! when it published, an ALERT for every other end.

const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const nightly_hold = @import("release_nightly_hold");
const remote = @import("release_remote");
const fixtures = @import("release_fixtures");

test "a dry run's hold and done note name its dry-run tag, so nobody reads tonight's nightly into them" {
    // 12-08: a dry run's hold on linux-1 and macos-1.local read "nightly-2026-12-08:
    // the nightly builds here" for its 13 h lease.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const dry = try nightly_hold.holdArgs(a, "nightly-2026-12-08", true);
    try testing.expectEqualStrings("dryrun/nightly-2026-12-08: a dry run builds here (nothing is published)", dry[3]);
    try testing.expectEqualStrings("dryrun/nightly-2026-12-08: done with this host", try nightly_hold.doneNote(a, "nightly-2026-12-08", true));
    // The nightly's own are as they were.
    try testing.expectEqualStrings("nightly-2026-12-08: the nightly builds here", (try nightly_hold.holdArgs(a, "nightly-2026-12-08", false))[3]);
    try testing.expectEqualStrings("nightly-2026-12-08: done with this host", try nightly_hold.doneNote(a, "nightly-2026-12-08", false));
}

test "a dry run holds under its own name with a 4 h lease, and each one's unhold names only its own hold" {
    // [ruling infra2-8]: a dry run runs outside the unit, so no ExecStopPost
    // releases its holds if it dies; under the nightly's name and lease they
    // stood 13 h and either run's unhold cleared the other's. A dry run past
    // its 4 h lease is not renewed: its hold lapses and the keeper ALERTs.
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const dry = try nightly_hold.holdArgs(a, "nightly-2026-12-08", true);
    const real = try nightly_hold.holdArgs(a, "nightly-2026-12-08", false);
    try testing.expectEqualStrings("nightly-dryrun", dry[1]);
    try testing.expectEqualStrings("nightly", real[1]);
    try testing.expectEqual(@as(u32, 240), nightly_hold.dry_run_lease_minutes);
    try testing.expectEqualStrings("240", dry[2]);
    try testing.expectEqualStrings(try std.fmt.allocPrint(a, "{d}", .{nightly_hold.lease_minutes}), real[2]);
    // The keeper keys a hold by its name (crane-wq.sh holds/<who>): each
    // unhold names its own run's hold and never the other's.
    try testing.expectEqualStrings(dry[1], nightly_hold.unholdArgs("x", true)[1]);
    try testing.expectEqualStrings(real[1], nightly_hold.unholdArgs("x", false)[1]);
    try testing.expect(!std.mem.eql(u8, nightly_hold.unholdArgs("x", false)[1], dry[1]));
    try testing.expect(!std.mem.eql(u8, nightly_hold.unholdArgs("x", true)[1], real[1]));
}

test "the hold outlasts the unit's timeout, so a live nightly never loses it" {
    try testing.expectEqualStrings("nightly", nightly_hold.who);
    try testing.expect(nightly_hold.lease_minutes > nightly_hold.unit_timeout_hours * 60);
    try testing.expect(nightly_hold.lease_minutes <= (nightly_hold.unit_timeout_hours + 1) * 60);
}

test "the keeper's commands: hold, unhold, alert and note, as crane-wq.sh reads them" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const hold = try nightly_hold.holdArgs(a, "nightly-2026-12-07", false);
    try testing.expectEqual(@as(usize, 4), hold.len);
    try testing.expectEqualStrings("hold", hold[0]);
    try testing.expectEqualStrings("nightly", hold[1]);
    try testing.expectEqualStrings(try std.fmt.allocPrint(a, "{d}", .{nightly_hold.lease_minutes}), hold[2]);
    try testing.expectEqualStrings("nightly-2026-12-07: the nightly builds here", hold[3]);
    const unhold = nightly_hold.unholdArgs("nightly-2026-12-07: done with this host", false);
    try testing.expectEqualStrings("unhold", unhold[0]);
    try testing.expectEqualStrings("nightly", unhold[1]);
    try testing.expectEqualStrings("nightly-2026-12-07: done with this host", unhold[2]);
    const alert = nightly_hold.alertArgs("x did not publish");
    try testing.expectEqualStrings("alert", alert[0]);
    try testing.expectEqualStrings("nightly", alert[1]);
    try testing.expectEqualStrings("x did not publish", alert[2]);
    const note = nightly_hold.noteArgs("the nightly x published");
    try testing.expectEqualStrings("note", note[0]);
    try testing.expectEqualStrings("the nightly x published", note[1]);
}

/// A home whose ~/crane-wq.sh records each call's arguments, one per line.
const FakeHome = struct {
    tmp: testing.TmpDir,
    arena: std.heap.ArenaAllocator,
    home: []const u8,

    fn init() !FakeHome {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        var arena: std.heap.ArenaAllocator = .init(testing.allocator);
        errdefer arena.deinit();
        const home = try tmp.dir.realPathFileAlloc(testing.io, ".", arena.allocator());
        try tmp.dir.writeFile(testing.io, .{ .sub_path = "crane-wq.sh", .data = "for a in \"$@\"; do printf '%s\\n' \"$a\"; done >> \"$HOME/calls\"\nprintf 'held fake for nightly\\n'\n" });
        return .{ .tmp = tmp, .arena = arena, .home = home };
    }

    fn deinit(f: *FakeHome) void {
        f.arena.deinit();
        f.tmp.cleanup();
    }

    fn run(f: *FakeHome, argv: []const []const u8) ![]const u8 {
        var env: std.process.Environ.Map = .init(testing.allocator);
        defer env.deinit();
        try env.put("HOME", f.home);
        try env.put("PATH", "/usr/bin:/bin:/usr/local/bin");
        const result = try std.process.run(f.arena.allocator(), testing.io, .{ .argv = argv, .environ_map = &env });
        try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, result.term);
        return result.stdout;
    }

    fn calls(f: *FakeHome) ![]const u8 {
        return f.tmp.dir.readFileAlloc(testing.io, "calls", f.arena.allocator(), .limited(1 << 16));
    }
};

test "on this host: bash runs ~/crane-wq.sh with the arguments as they are" {
    var f: FakeHome = try .init();
    defer f.deinit();
    const a = f.arena.allocator();
    const argv = try nightly_hold.keeperArgv(a, f.home, .here, try nightly_hold.holdArgs(a, "nightly-2026-12-07", false), remote.shellQuote);
    try testing.expectEqualStrings("bash", argv[0]);
    try testing.expectEqualStrings(try std.fs.path.join(a, &.{ f.home, "crane-wq.sh" }), argv[1]);
    _ = try f.run(argv);
    const want = try std.fmt.allocPrint(a, "hold\nnightly\n{d}\nnightly-2026-12-07: the nightly builds here\n", .{nightly_hold.lease_minutes});
    try testing.expectEqualStrings(want, try f.calls());
}

test "on the macOS host: ssh in batch mode, and its login shell hands bash the arguments unchanged" {
    var f: FakeHome = try .init();
    defer f.deinit();
    const a = f.arena.allocator();
    const text = "nightly-2026-12-07 did not publish: systemd result timeout (killed TERM); last: 'it's $HOME * stuck'";
    const argv = try nightly_hold.keeperArgv(a, f.home, .{ .host = "macos-1.local" }, &nightly_hold.alertArgs(text), remote.shellQuote);
    try testing.expectEqualStrings("ssh", argv[0]);
    var batch = false;
    var timeout = false;
    for (argv) |w| {
        if (std.mem.eql(u8, w, "BatchMode=yes")) batch = true;
        if (std.mem.startsWith(u8, w, "ConnectTimeout=")) timeout = true;
    }
    try testing.expect(batch and timeout);
    try testing.expectEqualStrings("macos-1.local", argv[argv.len - 2]);
    // What ssh hands the remote login shell, run by each POSIX shell this
    // pool's hosts have, with HOME the fake home.
    for ([_][]const u8{ "/bin/sh", "/bin/bash", "/bin/zsh" }) |shell| {
        Io.Dir.cwd().access(testing.io, shell, .{}) catch continue;
        f.tmp.dir.deleteFile(testing.io, "calls") catch {};
        _ = try f.run(&.{ shell, "-c", argv[argv.len - 1] });
        try testing.expectEqualStrings(try std.fmt.allocPrint(a, "alert\nnightly\n{s}\n", .{text}), try f.calls());
    }
}

const log_published =
    \\[2:00 AM ET] === Crane nightly nightly-2026-12-07 (publishing) ===
    \\[2:01 AM ET] main is 5fccfeaaf (5fccfeaaf0000)
    \\[3:05 AM ET] assets in /home/x/crane-release-assets/builds/nightly-2026-12-07
    \\[3:06 AM ET] === DONE nightly-2026-12-07 ===
    \\
;

const log_failed =
    \\[2:00 AM ET] === Crane nightly nightly-2026-12-07 (publishing) ===
    \\[3:00 AM ET] linux-arm64: FAILED: CommandFailed
    \\[3:40 AM ET] === 1 failed (of 4 targets and the package check): nothing is published; the assets that built are in /x/staging ===
    \\
;

const log_killed =
    \\[2:00 AM ET] === Crane nightly nightly-2026-12-07 (publishing) ===
    \\[7:59 AM ET] pool slot: release-linux-arm64 holds build slot 2 (pid 4), waited 12 s
    \\[8:00 AM ET] $ zig build crane-lib-release -j2
    \\
;

test "a log's tag and its last summary line" {
    try testing.expectEqualStrings("nightly-2026-12-07", nightly_hold.tagOf(log_published).?);
    try testing.expectEqualStrings("DONE nightly-2026-12-07", nightly_hold.lastSummary(log_published).?);
    try testing.expectEqualStrings("1 failed (of 4 targets and the package check): nothing is published; the assets that built are in /x/staging", nightly_hold.lastSummary(log_failed).?);
    // No summary line after the header: the last line, its time stamp off.
    try testing.expectEqualStrings("$ zig build crane-lib-release -j2", nightly_hold.lastSummary(log_killed).?);
    try testing.expect(nightly_hold.tagOf("") == null);
    try testing.expect(nightly_hold.lastSummary("") == null);
}

test "systemd's ending, read from the variables it gives ExecStopPost" {
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("SERVICE_RESULT", "timeout");
    try env.put("EXIT_CODE", "killed");
    try env.put("EXIT_STATUS", "TERM");
    const e = nightly_hold.Ending.fromEnv(&env);
    try testing.expectEqualStrings("timeout", e.service_result.?);
    try testing.expectEqualStrings("killed", e.exit_code.?);
    try testing.expectEqualStrings("TERM", e.exit_status.?);
    var empty: std.process.Environ.Map = .init(testing.allocator);
    defer empty.deinit();
    try testing.expect(nightly_hold.Ending.fromEnv(&empty).service_result == null);
}

test "the outcome: a note when it published, an ALERT for every other end" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const log_path = "crane-release-assets/logs/nightly-2026-12-07-20261207T070000Z.log";

    const ok = try nightly_hold.outcome(a, .{ .service_result = "success", .exit_code = "exited", .exit_status = "0" }, .{ .text = log_published, .path_from_home = log_path });
    try testing.expect(!ok.alert);
    try testing.expectEqualStrings("the nightly nightly-2026-12-07 published (DONE nightly-2026-12-07); its window-queue holds are released. Log ~/crane-release-assets/logs/nightly-2026-12-07-20261207T070000Z.log", ok.text);

    const failed = try nightly_hold.outcome(a, .{ .service_result = "exit-code", .exit_code = "exited", .exit_status = "1" }, .{ .text = log_failed, .path_from_home = log_path });
    try testing.expect(failed.alert);
    try testing.expectEqualStrings("nightly-2026-12-07 did not publish: systemd result exit-code (exited 1); last: '1 failed (of 4 targets and the package check): nothing is published; the assets that built are in /x/staging'. Log ~/crane-release-assets/logs/nightly-2026-12-07-20261207T070000Z.log", failed.text);

    const timeout = try nightly_hold.outcome(a, .{ .service_result = "timeout", .exit_code = "killed", .exit_status = "TERM" }, .{ .text = log_killed, .path_from_home = log_path });
    try testing.expect(timeout.alert);
    try testing.expect(std.mem.startsWith(u8, timeout.text, "nightly-2026-12-07 did not publish: systemd result timeout (killed TERM): it ran past the unit's TimeoutStartSec; last: '$ zig build crane-lib-release -j2'."));

    // It ended before `crane_release nightly` wrote a log (git fetch, the
    // tool's own build): the journal has it.
    const early = try nightly_hold.outcome(a, .{ .service_result = "exit-code", .exit_code = "exited", .exit_status = "1" }, null);
    try testing.expect(early.alert);
    try testing.expectEqualStrings("the nightly did not publish: systemd result exit-code (exited 1), before `crane_release nightly` wrote a log: journalctl --user -u crane-nightly.service says why", early.text);

    // Run by hand, with no systemd variables: whatever the log says.
    const by_hand = try nightly_hold.outcome(a, .{}, .{ .text = log_published, .path_from_home = log_path });
    try testing.expect(by_hand.alert);
    try testing.expect(std.mem.startsWith(u8, by_hand.text, "nightly-2026-12-07 did not publish: systemd result unknown"));
}

test "the unit holds the queues before anything waits, and releases and reports them after every end" {
    const unit = try Io.Dir.cwd().readFileAlloc(testing.io, fixtures.nightly_unit, testing.allocator, .limited(1 << 16));
    defer testing.allocator.free(unit);
    var hold_at: ?usize = null;
    var tool_build_at: ?usize = null;
    var fetch_at: ?usize = null;
    var stop_post = false;
    var timeout_hours: ?u64 = null;
    var lines = std.mem.splitScalar(u8, unit, '\n');
    var n: usize = 0;
    while (lines.next()) |line| : (n += 1) {
        if (std.mem.startsWith(u8, line, "#")) continue;
        if (std.mem.startsWith(u8, line, "ExecStartPre=")) {
            if (std.mem.indexOf(u8, line, "crane_release nightly-hold") != null) {
                // `-`: a failure to hold (no queue there) never stops the nightly.
                try testing.expect(std.mem.startsWith(u8, line, "ExecStartPre=-"));
                hold_at = hold_at orelse n;
            }
            if (std.mem.indexOf(u8, line, "fetch") != null) fetch_at = fetch_at orelse n;
            if (std.mem.indexOf(u8, line, "build release-tool") != null) tool_build_at = tool_build_at orelse n;
        }
        if (std.mem.startsWith(u8, line, "ExecStopPost=-") and std.mem.indexOf(u8, line, "crane_release nightly-end") != null) stop_post = true;
        if (std.mem.startsWith(u8, line, "TimeoutStartSec=")) {
            const v = line["TimeoutStartSec=".len..];
            try testing.expect(std.mem.endsWith(u8, v, "h"));
            timeout_hours = try std.fmt.parseInt(u64, v[0 .. v.len - 1], 10);
        }
    }
    try testing.expect(hold_at != null and tool_build_at != null and fetch_at != null);
    // The 12-05 wait began at the tool's own build: the hold comes first.
    try testing.expect(hold_at.? < fetch_at.? and hold_at.? < tool_build_at.?);
    try testing.expect(stop_post);
    try testing.expectEqual(@as(?u64, nightly_hold.unit_timeout_hours), timeout_hours);
}

// ---- A dry run's macOS host (lane drain1, [ruling drain1-5]) ----

test "a dry run's macOS hosts: CRANE_MAC_HOSTS split on spaces and commas, each once, in order" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try testing.expectEqualStrings("CRANE_MAC_HOSTS", nightly_hold.mac_hosts_env);
    const hosts = try nightly_hold.macCandidates(a, " macos-2.local, macos-1.local  macos-2.local,,macos-3.local\n");
    try testing.expectEqual(@as(usize, 3), hosts.len);
    try testing.expectEqualStrings("macos-2.local", hosts[0]);
    try testing.expectEqualStrings("macos-1.local", hosts[1]);
    try testing.expectEqualStrings("macos-3.local", hosts[2]);
    try testing.expectEqual(@as(usize, 0), (try nightly_hold.macCandidates(a, " , ")).len);
}

test "a Mac's probe line: ready, the minutes its running window has left, its holds, and why not" {
    const ready = nightly_hold.parseMacProbe("macos-2.local", "Welcome\nready=1 run_left=42 queued_min=90 queued=1 holds=- why=-\n");
    try testing.expect(ready.ready);
    try testing.expectEqual(@as(u32, 42), ready.run_left);
    try testing.expectEqualStrings("-", ready.holds);
    try testing.expect(!ready.heldByRelease());
    const held = nightly_hold.parseMacProbe("macos-1.local", "ready=1 run_left=0 queued_min=0 queued=0 holds=nightly,bshold why=-");
    try testing.expect(held.ready and held.heldByRelease());
    try testing.expect(nightly_hold.parseMacProbe("m", "ready=1 run_left=0 holds=nightly-dryrun why=-").heldByRelease());
    try testing.expect(!nightly_hold.parseMacProbe("m", "ready=1 run_left=0 holds=bshold,nightly-x why=-").heldByRelease());
    const not = nightly_hold.parseMacProbe("macos-2.local", "ready=0 run_left=0 holds=- why=no writable /opt/crane; no ~/crane-release-assets/sentry-dsn;");
    try testing.expect(!not.ready);
    try testing.expectEqualStrings("no writable /opt/crane; no ~/crane-release-assets/sentry-dsn;", not.why);
    // No answer (ssh failed, a login banner only): not ready.
    const silent = nightly_hold.parseMacProbe("macos-2.local", "ssh: connect to host macos-2.local port 22: Host is down\n");
    try testing.expect(!silent.ready);
    try testing.expectEqualStrings("no answer", silent.why);
}

test "a dry run takes the ready Mac whose running window ends first, never one a nightly or another dry run holds" {
    const P = nightly_hold.MacProbe;
    // 12-09: snap1's dry run waited about 5 h for macos-1.local; macos-2 was free.
    const probes = [_]P{
        .{ .host = "macos-1.local", .ready = true, .run_left = 80, .holds = "-", .why = "-" },
        .{ .host = "macos-2.local", .ready = true, .run_left = 0, .holds = "-", .why = "-" },
    };
    try testing.expectEqualStrings("macos-2.local", nightly_hold.chooseMac(&probes, "macos-1.local").?);
    // Not ready, or held by a release: never taken, however free.
    const skip = [_]P{
        .{ .host = "macos-3.local", .ready = false, .run_left = 0, .holds = "-", .why = "no writable /opt/crane;" },
        .{ .host = "macos-2.local", .ready = true, .run_left = 0, .holds = "nightly-dryrun", .why = "-" },
        .{ .host = "macos-1.local", .ready = true, .run_left = 120, .holds = "-", .why = "-" },
    };
    try testing.expectEqualStrings("macos-1.local", nightly_hold.chooseMac(&skip, "macos-1.local").?);
    // A tie goes to the host that is not the nightly's own, whatever the order.
    const tie = [_]P{
        .{ .host = "macos-1.local", .ready = true, .run_left = 0, .holds = "-", .why = "-" },
        .{ .host = "macos-2.local", .ready = true, .run_left = 0, .holds = "-", .why = "-" },
    };
    try testing.expectEqualStrings("macos-2.local", nightly_hold.chooseMac(&tie, "macos-1.local").?);
    // None can take it: null, and the summary names each host's reason.
    const none = [_]P{
        .{ .host = "macos-1.local", .ready = true, .run_left = 0, .holds = "nightly", .why = "-" },
        .{ .host = "macos-2.local", .ready = false, .run_left = 0, .holds = "-", .why = "no answer" },
    };
    try testing.expectEqual(@as(?[]const u8, null), nightly_hold.chooseMac(&none, "macos-1.local"));
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    try testing.expectEqualStrings("macos-1.local: held by nightly; macos-2.local: not ready (no answer)", try nightly_hold.macSummary(arena.allocator(), &none));
    try testing.expectEqualStrings("macos-1.local: ready, its running window has 80 min left; macos-2.local: ready, its running window has 0 min left", try nightly_hold.macSummary(arena.allocator(), &probes));
}

test "the Mac probe, run under bash on a fake host: ready with everything, and says what is missing" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const home = try tmp.dir.realPathFileAlloc(testing.io, ".", a);
    try tmp.dir.createDirPath(testing.io, "opt-crane");
    try tmp.dir.createDirPath(testing.io, "crane-toolchains/zig/bin");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "crane-toolchains/zig/bin/zig", .data = "#!/bin/sh\n", .flags = .{ .permissions = .executable_file } });
    try tmp.dir.createDirPath(testing.io, "crane-release-assets/v8/15.7.112.43/macos-arm64-static");
    try tmp.dir.createDirPath(testing.io, "crane-release-assets/v8/15.7.112.43/macos-x86_64-static");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "crane-release-assets/sentry-dsn", .data = "https://key@example.invalid/1\n" });
    // The window queue answers `waits` as crane-wq.sh does.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "crane-wq.sh", .data = "[ \"$1\" = waits ] && echo 'run_left=17 queued_min=60 queued=1 holds=-'\n" });
    // A C compiler on PATH, as the library consumer check needs.
    try tmp.dir.createDirPath(testing.io, "bin");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "bin/cc", .data = "#!/bin/sh\n", .flags = .{ .permissions = .executable_file } });
    // Rosetta 2: `arch -x86_64 /usr/bin/true` runs (GitHub #494).
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "bin/arch", .data = rosetta_arch, .flags = .{ .permissions = .executable_file } });
    const root_dir = try std.fs.path.join(a, &.{ home, "opt-crane" });
    const script = try nightly_hold.macProbeScript(a, root_dir, "$HOME/crane-toolchains/zig/bin/zig", "15.7.112.43");
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("HOME", home);
    try env.put("PATH", try std.fmt.allocPrint(a, "{s}/bin:/usr/bin:/bin", .{home}));
    const run = struct {
        fn probe(ar: std.mem.Allocator, e: *const std.process.Environ.Map, command: []const u8) !nightly_hold.MacProbe {
            const r = try std.process.run(ar, testing.io, .{ .argv = &.{ "/bin/sh", "-c", command }, .environ_map = e });
            try testing.expectEqual(std.process.Child.Term{ .exited = 0 }, r.term);
            return nightly_hold.parseMacProbe("fake", r.stdout);
        }
    };
    // ssh hands the script to the remote login shell as `bash -c '<script>'`.
    const command = try remote.bashCommand(a, script);
    const ready = try run.probe(a, &env, command);
    try testing.expect(ready.ready);
    try testing.expectEqual(@as(u32, 17), ready.run_left);
    try testing.expectEqualStrings("-", ready.why);
    // Without the DSN and the x86_64 archive it is not ready, and says why.
    try tmp.dir.deleteFile(testing.io, "crane-release-assets/sentry-dsn");
    try tmp.dir.deleteDir(testing.io, "crane-release-assets/v8/15.7.112.43/macos-x86_64-static");
    const not = try run.probe(a, &env, command);
    try testing.expect(!not.ready);
    try testing.expect(std.mem.indexOf(u8, not.why, "sentry-dsn") != null);
    try testing.expect(std.mem.indexOf(u8, not.why, "macos-x86_64-static") != null);
    try testing.expect(std.mem.indexOf(u8, not.why, "macos-arm64-static") == null);
    try testing.expect(std.mem.indexOf(u8, not.why, "Rosetta") == null);
    // GitHub #494: without Rosetta 2 a Mac cannot build macos-x86_64 (its
    // snapshot generator is an x86_64 program): the 0.1 release dry run,
    // 2026-12-15, failed that target after several minutes with InvalidExe.
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "crane-release-assets/sentry-dsn", .data = "https://key@example.invalid/1\n" });
    try tmp.dir.createDirPath(testing.io, "crane-release-assets/v8/15.7.112.43/macos-x86_64-static");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "bin/arch", .data = no_rosetta_arch, .flags = .{ .permissions = .executable_file } });
    const no_rosetta = try run.probe(a, &env, command);
    try testing.expect(!no_rosetta.ready);
    try testing.expectEqualStrings("no Rosetta 2 (arch -x86_64 /usr/bin/true fails: the macos-x86_64 target runs its snapshot generator under it; softwareupdate --install-rosetta --agree-to-license);", no_rosetta.why);
}

/// `arch` on a Mac with Rosetta 2: an x86_64 program runs.
const rosetta_arch = "#!/bin/sh\n[ \"$1\" = -x86_64 ] && [ \"$2\" = /usr/bin/true ] && exit 0\nexit 2\n";
/// `arch` on an Apple silicon Mac without it, as macos-2 answered on 2026-12-15.
const no_rosetta_arch = "#!/bin/sh\necho \"arch: posix_spawnp: $2: Bad CPU type in executable\" >&2\nexit 1\n";

test "a release's signing host: not ready, or a nightly or dry run building there, refuses it; ready and free passes" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const ready = nightly_hold.parseMacProbe("macos-2.local", "ready=1 run_left=30 queued_min=0 queued=0 holds=bshold why=-");
    try testing.expectEqual(@as(?[]const u8, null), try nightly_hold.releaseMacProblem(a, ready));
    const not = nightly_hold.parseMacProbe("macos-2.local", "ready=0 run_left=0 holds=- why=no Rosetta 2 (arch -x86_64 /usr/bin/true fails);");
    try testing.expectEqualStrings("macos-2.local cannot build the macOS targets: no Rosetta 2 (arch -x86_64 /usr/bin/true fails);", (try nightly_hold.releaseMacProblem(a, not)).?);
    const silent = nightly_hold.parseMacProbe("macos-2.local", "");
    try testing.expectEqualStrings("macos-2.local cannot build the macOS targets: no answer", (try nightly_hold.releaseMacProblem(a, silent)).?);
    // A nightly or a dry run builds in the same release root's checkout:
    // a release started beside it would build and sign whatever commit
    // that checkout holds when its build starts.
    const held = nightly_hold.parseMacProbe("macos-2.local", "ready=1 run_left=0 holds=nightly-dryrun why=-");
    try testing.expectEqualStrings("macos-2.local is held by nightly-dryrun: a nightly or a dry run builds in its release root now; wait for it to end (or, if it died, `bash ~/crane-wq.sh unhold nightly-dryrun <note>` there)", (try nightly_hold.releaseMacProblem(a, held)).?);
}
