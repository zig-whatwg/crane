//! tools/release/pool_slot.zig: the release tool's builds hold a pool build
//! slot the way a crane-remote.sh job does - they wait while a timed window
//! holds the host, queue FIFO behind older waiters, reclaim a dead holder's
//! slot, give theirs back, and never take a second one inside a slot or a
//! window (main's ruling, 2026-11-28). Each test is a throwaway home.

const std = @import("std");
const testing = std.testing;
const Io = std.Io;
const pool_slot = @import("release_pool_slot");

const Home = struct {
    tmp: testing.TmpDir,
    arena: std.heap.ArenaAllocator,
    host: pool_slot.Host,

    fn init() !Home {
        var tmp = testing.tmpDir(.{});
        errdefer tmp.cleanup();
        var arena: std.heap.ArenaAllocator = .init(testing.allocator);
        errdefer arena.deinit();
        const home = try tmp.dir.realPathFileAlloc(testing.io, ".", arena.allocator());
        return .{ .tmp = tmp, .arena = arena, .host = .{ .home = home } };
    }

    fn deinit(h: *Home) void {
        h.arena.deinit();
        h.tmp.cleanup();
    }

    fn write(h: *Home, path: []const u8, data: []const u8) !void {
        if (std.fs.path.dirname(path)) |d| try h.tmp.dir.createDirPath(testing.io, d);
        try h.tmp.dir.writeFile(testing.io, .{ .sub_path = path, .data = data });
    }

    fn exists(h: *Home, path: []const u8) bool {
        h.tmp.dir.access(testing.io, path, .{}) catch return false;
        return true;
    }

    fn read(h: *Home, path: []const u8) ![]const u8 {
        return h.tmp.dir.readFileAlloc(testing.io, path, h.arena.allocator(), .limited(1 << 16));
    }

    fn attempt(h: *Home, name: []const u8, ticket: []const u8) !pool_slot.Attempt {
        return pool_slot.attempt(h.arena.allocator(), testing.io, h.host, name, ticket, pool_slot.ownPid(), 1_000);
    }
};

/// A pid no process has: kill(2) answers ESRCH.
const dead_pid = 999_999_999;

const Lines = struct {
    text: std.ArrayList(u8) = .empty,
    pub fn line(self: *Lines, comptime fmt: []const u8, args: anytype) void {
        self.text.print(testing.allocator, fmt ++ "\n", args) catch {};
    }
};

test "a host closed for a timed window makes a build wait; once it opens the build takes slot 1" {
    var h: Home = try .init();
    defer h.deinit();
    try h.write("crane-max-jobs", "2\n");
    try h.write("crane-pool-closed", "- 2:00 AM ET sweep (owner gen-l): timed window\n");
    const waiting = try h.attempt("nightly", "10.1");
    try testing.expect(waiting == .wait);
    try testing.expect(std.mem.indexOf(u8, waiting.wait, "closed for a timed window: - 2:00 AM ET sweep (owner gen-l)") != null);
    try testing.expect(!h.exists("crane-slots/1"));

    try h.tmp.dir.deleteFile(testing.io, "crane-pool-closed");
    const took = try h.attempt("nightly", "10.1");
    try testing.expectEqual(@as(u32, 1), took.took);
    const holder = try h.read("crane-slots/1/holder");
    const want = try std.fmt.allocPrint(h.arena.allocator(), "{d} nightly ", .{pool_slot.ownPid()});
    try testing.expect(std.mem.startsWith(u8, holder, want));
}

test "FIFO: a live older waiter goes first for the one free slot" {
    var h: Home = try .init();
    defer h.deinit();
    try h.write("crane-max-jobs", "1");
    const me = pool_slot.ownPid();
    const older = try std.fmt.allocPrint(h.arena.allocator(), "5.{d}", .{me});
    const mine = try std.fmt.allocPrint(h.arena.allocator(), "9.{d}", .{me});
    try h.write(try std.fmt.allocPrint(h.arena.allocator(), "crane-slotq/{s}", .{older}), "");
    try h.write(try std.fmt.allocPrint(h.arena.allocator(), "crane-slotq/{s}", .{mine}), "");
    const behind = try h.attempt("nightly", mine);
    try testing.expectEqualStrings("0 of 1 build slots busy, 1 waiting ahead", behind.wait);
    // The older waiter itself takes it.
    try testing.expectEqual(@as(u32, 1), (try h.attempt("crane-remote", older)).took);
}

test "a dead holder's slot and a dead waiter's ticket are reclaimed" {
    var h: Home = try .init();
    defer h.deinit();
    try h.write("crane-max-jobs", "1");
    try h.write("crane-slots/1/holder", std.fmt.comptimePrint("{d} gone-l Sat Nov 28 2026\n", .{dead_pid}));
    try h.write(std.fmt.comptimePrint("crane-slotq/1.{d}", .{dead_pid}), "");
    try h.write("crane-slotq/not-a-ticket", "");
    const mine = try std.fmt.allocPrint(h.arena.allocator(), "9.{d}", .{pool_slot.ownPid()});
    try testing.expectEqual(@as(u32, 1), (try h.attempt("nightly", mine)).took);
    try testing.expect(!h.exists(std.fmt.comptimePrint("crane-slotq/1.{d}", .{dead_pid})));
    try testing.expect(!h.exists("crane-slotq/not-a-ticket"));
}

test "a build inside a slot or a timed window takes none" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) == null);

    try env.put("CRANE_POOL_SLOT", "3");
    try testing.expectEqualStrings("CRANE_POOL_SLOT=3", (try pool_slot.inherited(a, testing.io, h.host, &env)).?);
    _ = env.swapRemove("CRANE_POOL_SLOT");

    try env.put("CRANE_WQ_JID", "20261128T082045-26170-3931");
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) != null);
    _ = env.swapRemove("CRANE_WQ_JID");

    // A crane-remote job: its mirror's cache names a slot a live process
    // holds (this test's own pid stands in for the job's shell).
    try env.put("ZIG_LOCAL_CACHE_DIR", "/home/x/crane-caches/rel2-l");
    try h.write("crane-slots/2/holder", try std.fmt.allocPrint(a, "{d} rel2-l Sat Nov 28 2026\n", .{pool_slot.ownPid()}));
    try testing.expectEqualStrings("crane-remote job rel2-l (slot 2)", (try pool_slot.inherited(a, testing.io, h.host, &env)).?);
    // ... and not once that holder is dead, nor for another mirror's slot.
    try h.write("crane-slots/2/holder", std.fmt.comptimePrint("{d} rel2-l Sat Nov 28 2026\n", .{dead_pid}));
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) == null);
    try h.write("crane-slots/2/holder", try std.fmt.allocPrint(a, "{d} other-l Sat Nov 28 2026\n", .{pool_slot.ownPid()}));
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) == null);
}

test "claim takes a slot and logs it; release gives it back only while it is still this process's" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    var lines: Lines = .{};
    defer lines.text.deinit(testing.allocator);
    const held = try pool_slot.claim(a, testing.io, h.host, &env, "nightly-linux-x86_64", &lines);
    try testing.expectEqual(@as(?u32, 1), held.slot);
    try testing.expect(h.exists("crane-slots/1/holder"));
    try testing.expect(std.mem.indexOf(u8, lines.text.items, "nightly-linux-x86_64 holds build slot 1") != null);
    // Its ticket is gone once it holds the slot.
    var q = try h.tmp.dir.openDir(testing.io, "crane-slotq", .{ .iterate = true });
    defer q.close(testing.io);
    var it = q.iterate();
    try testing.expect(try it.next(testing.io) == null);

    pool_slot.release(a, testing.io, h.host, held, &lines);
    try testing.expect(!h.exists("crane-slots/1"));
    const waits = try h.read("crane-waits.log");
    try testing.expect(std.mem.indexOf(u8, waits, "slot mirror=nightly-linux-x86_64 slot=1 waited=") != null);
    try testing.expect(std.mem.indexOf(u8, waits, "slot-release mirror=nightly-linux-x86_64 slot=1 held=") != null);

    // A slot another live process holds now (the parent stands in) stays.
    try h.write("crane-slots/1/holder", try std.fmt.allocPrint(a, "{d} someone-l x\n", .{std.posix.getppid()}));
    pool_slot.release(a, testing.io, h.host, held, &lines);
    try testing.expect(h.exists("crane-slots/1/holder"));
}

test "claim inside a slot takes none, so a window between the two cannot deadlock it" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("CRANE_POOL_SLOT", "4");
    // The host is closed: a claim that did not see its inherited slot would
    // wait here for good.
    try h.write("crane-pool-closed", "- 3:00 AM ET cost (owner x-c)\n");
    var lines: Lines = .{};
    defer lines.text.deinit(testing.allocator);
    const held = try pool_slot.claim(a, testing.io, h.host, &env, "nightly-package-check", &lines);
    try testing.expectEqual(@as(?u32, null), held.slot);
    try testing.expect(!h.exists("crane-slots"));
    pool_slot.release(a, testing.io, h.host, held, &lines);
}

// The CI runner's job hooks (crane_release ci-hook): every job on the
// runner holds a slot, whatever its workflow defines - a re-run of an old
// definition included (main's ruling, 2026-11-28). The holder is the job's
// Runner.Worker process, so a dead runner's slot is reclaimed like any dead
// holder's, and the job's own steps see it through the holder's name.

test "a claim on another process's behalf: its pid is the holder, and only a release for that pid gives the slot back" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    var lines: Lines = .{};
    defer lines.text.deinit(testing.allocator);
    const worker = std.posix.getppid(); // alive: stands in for Runner.Worker
    const held = try pool_slot.claimAs(a, testing.io, h.host, &env, "ci-46161194646", worker, &lines);
    // A CI job's slot is the reserved one (queue 282, GitHub #13).
    try testing.expectEqual(@as(?u32, pool_slot.ci_slot), held.slot);
    const holder = try h.read("crane-slots/ci/holder");
    try testing.expect(std.mem.startsWith(u8, holder, try std.fmt.allocPrint(a, "{d} ci-46161194646 ", .{worker})));
    try testing.expect(std.mem.indexOf(u8, lines.text.items, "ci-46161194646 holds build slot ci") != null);
    // Found again from its name and holder, as the completed hook finds it.
    const again = (try pool_slot.heldBy(a, testing.io, h.host, "ci-46161194646", worker)).?;
    try testing.expectEqual(@as(?u32, pool_slot.ci_slot), again.slot);
    try testing.expect(again.t1 > 0);
    try testing.expect(try pool_slot.heldBy(a, testing.io, h.host, "ci-46161194646", worker + 1) == null);
    pool_slot.release(a, testing.io, h.host, again, &lines);
    try testing.expect(!h.exists("crane-slots/ci"));
    const waits = try h.read("crane-waits.log");
    try testing.expect(std.mem.indexOf(u8, waits, "slot mirror=ci-46161194646 slot=ci waited=") != null);
    try testing.expect(std.mem.indexOf(u8, waits, "slot-release mirror=ci-46161194646 slot=ci held=") != null);
}

test "a job's steps inherit the slot its runner hook holds: a live holder named for the run" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try env.put("GITHUB_RUN_ID", "46170211407");
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) == null);
    try h.write("crane-slots/3/holder", try std.fmt.allocPrint(a, "{d} ci-46170211407 epoch=1\n", .{std.posix.getppid()}));
    try testing.expectEqualStrings("the CI runner's job hook (slot 3)", (try pool_slot.inherited(a, testing.io, h.host, &env)).?);
    // Not another run's, and not once its holder is dead.
    try env.put("GITHUB_RUN_ID", "1");
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) == null);
    try env.put("GITHUB_RUN_ID", "46170211407");
    try h.write("crane-slots/3/holder", std.fmt.comptimePrint("{d} ci-46170211407 epoch=1\n", .{dead_pid}));
    try testing.expect(try pool_slot.inherited(a, testing.io, h.host, &env) == null);
    // The reserved CI slot (queue 282), where the hook's claim goes now.
    try h.write("crane-slots/ci/holder", try std.fmt.allocPrint(a, "{d} ci-46170211407 epoch=1\n", .{std.posix.getppid()}));
    try testing.expectEqualStrings("the CI runner's job hook (slot ci)", (try pool_slot.inherited(a, testing.io, h.host, &env)).?);
    try testing.expectEqual(@as(?u32, pool_slot.ci_slot), try pool_slot.liveSlotNamed(a, testing.io, h.host, "ci-46170211407"));
}

// The reserved CI slot (queue 282, GitHub #13, [ruling infra1-10]): a CI
// job's claim (holder `ci-<run id>`) takes ~/crane-slots/ci, outside
// ~/crane-max-jobs, so the runner never takes one of the lanes' build slots
// nor waits behind their builds; it holds no FIFO ticket (a lane waiter
// never counts it as ahead); it still waits out a timed window, and a
// window's drain still waits for it (crane-wq.sh drain_holds reads every
// ~/crane-slots entry). Every other claim - the nightly's own among them -
// takes the numbered slots exactly as before.

test "a CI job's claim takes the reserved slot ci even while every numbered slot is busy" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try h.write("crane-max-jobs", "1");
    try h.write("crane-slots/1/holder", try std.fmt.allocPrint(a, "{d} lane-l epoch=1\n", .{std.posix.getppid()}));
    const took = try h.attempt("ci-48018512245", "10.1");
    try testing.expect(took == .took);
    try testing.expectEqual(pool_slot.ci_slot, took.took);
    const holder = try h.read("crane-slots/ci/holder");
    try testing.expect(std.mem.startsWith(u8, holder, try std.fmt.allocPrint(a, "{d} ci-48018512245 epoch=", .{pool_slot.ownPid()})));
    try testing.expect(std.mem.startsWith(u8, try h.read("crane-slots/1/holder"), try std.fmt.allocPrint(a, "{d} lane-l ", .{std.posix.getppid()})));
    // A second CI claim while a live one holds it waits, naming the holder.
    const second = try h.attempt("ci-1", "11.1");
    try testing.expect(second == .wait);
    try testing.expect(std.mem.indexOf(u8, second.wait, "the reserved CI slot is held by ci-48018512245") != null);
}

test "the nightly's own claim never takes the reserved CI slot: with every numbered slot busy it waits" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try h.write("crane-max-jobs", "1");
    try h.write("crane-slots/1/holder", try std.fmt.allocPrint(a, "{d} lane-l epoch=1\n", .{std.posix.getppid()}));
    const waits = try h.attempt("nightly-linux-x86_64", "10.1");
    try testing.expect(waits == .wait);
    try testing.expectEqualStrings("1 of 1 build slots busy, 0 waiting ahead", waits.wait);
    try testing.expect(!h.exists("crane-slots/ci"));
}

test "a CI job still waits out a timed window, and holds no FIFO ticket before or after" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try h.write("crane-max-jobs", "1");
    const mine = try std.fmt.allocPrint(a, "100.{d}", .{pool_slot.ownPid()});
    try h.write("crane-pool-closed", "x-l 2026-12-08 09:33 UTC QUEUE ab window\n");
    const closed = try pool_slot.waitStep(a, testing.io, h.host, "ci-48018512245", mine, pool_slot.ownPid(), 1_000);
    try testing.expect(closed == .wait);
    try testing.expect(std.mem.indexOf(u8, closed.wait, "closed for a timed window: x-l") != null);
    try testing.expect(!h.exists("crane-slots/ci"));
    try h.tmp.dir.deleteFile(testing.io, "crane-pool-closed");
    // Open, with a lane build waiting for the one numbered slot: the CI job
    // takes its own slot and no ticket, so the lane build is not behind it.
    const open = try pool_slot.waitStep(a, testing.io, h.host, "ci-48018512245", mine, pool_slot.ownPid(), 1_000);
    try testing.expect(open == .took);
    try testing.expectEqual(pool_slot.ci_slot, open.took);
    try testing.expect(!h.exists(try std.fmt.allocPrint(a, "crane-slotq/{s}", .{mine})));
    const lane = try std.fmt.allocPrint(a, "200.{d}", .{pool_slot.ownPid()});
    const lane_took = try h.attempt("lane-l", lane);
    try testing.expect(lane_took == .took);
    try testing.expectEqual(@as(u32, 1), lane_took.took);
}

test "a dead CI holder's reserved slot is reclaimed" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try h.write("crane-slots/ci/holder", std.fmt.comptimePrint("{d} ci-1 epoch=1\n", .{dead_pid}));
    const took = try h.attempt("ci-2", "10.1");
    try testing.expect(took == .took);
    try testing.expectEqual(pool_slot.ci_slot, took.took);
    try testing.expect(std.mem.startsWith(u8, try h.read("crane-slots/ci/holder"), try std.fmt.allocPrint(a, "{d} ci-2 ", .{pool_slot.ownPid()})));
}

test "a slot's name: ci for the reserved CI slot, else its number" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try testing.expectEqualStrings("ci", try pool_slot.slotName(a, pool_slot.ci_slot));
    try testing.expectEqualStrings("3", try pool_slot.slotName(a, 3));
    try testing.expect(pool_slot.isCiName("ci-48018512245"));
    try testing.expect(!pool_slot.isCiName("nightly-linux-x86_64"));
    try testing.expect(!pool_slot.isCiName("cil-l"));
}

test "/proc/<pid>/stat: the command name, parentheses and spaces in it included, and the parent pid" {
    const w = pool_slot.parseProcStat("2648579 (Runner.Worker) S 2648500 2648579 2648500 0 -1 4194560 21 0 0 0").?;
    try testing.expectEqualStrings("Runner.Worker", w.comm);
    try testing.expectEqual(@as(i64, 2648500), w.ppid);
    const odd = pool_slot.parseProcStat("77 (a b) (c)) R 5 77 5 0").?;
    try testing.expectEqualStrings("a b) (c)", odd.comm);
    try testing.expectEqual(@as(i64, 5), odd.ppid);
    try testing.expect(pool_slot.parseProcStat("garbage") == null);
    try testing.expect(pool_slot.parseProcStat("1 (x) S") == null);
}

test "the job hook reads /proc as it is: this process's own stat names its parent (Linux)" {
    // A /proc file reports size 0, so a reader that trusts the size reads
    // nothing: the job hook found no Runner.Worker on the first live run
    // (run 46161194646, attempt 2, 1:43 PM ET 2026-11-28).
    if (@import("builtin").os.tag != .linux) return error.SkipZigTest;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const stat = try pool_slot.procStat(arena.allocator(), testing.io, pool_slot.ownPid()) orelse return error.ProcStatUnread;
    try testing.expectEqual(@as(i64, std.posix.getppid()), stat.ppid);
    try testing.expect(stat.comm.len > 0);
    // ... and a known child's, as the hook reads its ancestors': its name
    // and this process as its parent.
    var child = try std.process.spawn(testing.io, .{ .argv = &.{ "sleep", "5" }, .stdin = .ignore });
    defer {
        std.posix.kill(child.id.?, .KILL) catch {};
        _ = child.wait(testing.io) catch {};
    }
    const sleeper = try pool_slot.procStat(arena.allocator(), testing.io, child.id.?) orelse return error.ProcStatUnread;
    try testing.expectEqualStrings("sleep", sleeper.comm);
    try testing.expectEqual(pool_slot.ownPid(), sleeper.ppid);
}

// The keeper's drain waits for every live ticket in ~/crane-slotq (a build
// about to run), and a ticket's waiter waits while the host is closed: a
// waiter that kept its ticket through a window's drain deadlocked server1
// for 1 h 53 min (the CI job hook of run 46191589666, 4:18-6:11 PM ET
// 2026-11-28). A waiter holds no place in the queue while a window holds
// the host, as a crane-remote job waits off the host, and takes the same
// place back when the host opens.

test "a waiter holds no ticket while a window holds the host, so the drain cannot wait for it" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try h.write("crane-max-jobs", "2");
    const mine = try std.fmt.allocPrint(a, "100.{d}", .{pool_slot.ownPid()});
    const path = try std.fmt.allocPrint(a, "crane-slotq/{s}", .{mine});
    try h.write(path, ""); // it was waiting when the drain began
    try h.write("crane-pool-closed", "wq-drain 2026-11-28 21:18 UTC drain for prescan2-l2\n");
    const closed = try pool_slot.waitStep(a, testing.io, h.host, "nightly-linux-x86_64", mine, pool_slot.ownPid(), 1_000);
    try testing.expect(closed == .wait);
    try testing.expect(std.mem.indexOf(u8, closed.wait, "closed for a timed window") != null);
    try testing.expect(!h.exists(path));
    // The window ends: the same place back, and the slot.
    try h.tmp.dir.deleteFile(testing.io, "crane-pool-closed");
    const open = try pool_slot.waitStep(a, testing.io, h.host, "nightly-linux-x86_64", mine, pool_slot.ownPid(), 1_000);
    try testing.expectEqual(@as(u32, 1), open.took);
}

test "a waiter that gave up its ticket for a window keeps its FIFO place when the host opens" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    try h.write("crane-max-jobs", "1");
    // An older live waiter (the parent stands in) and this one.
    const older = try std.fmt.allocPrint(a, "50.{d}", .{std.posix.getppid()});
    try h.write(try std.fmt.allocPrint(a, "crane-slotq/{s}", .{older}), "");
    const mine = try std.fmt.allocPrint(a, "100.{d}", .{pool_slot.ownPid()});
    const path = try std.fmt.allocPrint(a, "crane-slotq/{s}", .{mine});
    try h.write("crane-pool-closed", "x-l 2026-11-28 21:18 UTC QUEUE ab window\n");
    _ = try pool_slot.waitStep(a, testing.io, h.host, "nightly", mine, pool_slot.ownPid(), 1_000);
    try testing.expect(!h.exists(path));
    try h.tmp.dir.deleteFile(testing.io, "crane-pool-closed");
    const behind = try pool_slot.waitStep(a, testing.io, h.host, "nightly", mine, pool_slot.ownPid(), 1_000);
    try testing.expectEqualStrings("0 of 1 build slots busy, 1 waiting ahead", behind.wait);
    try testing.expect(h.exists(path)); // the same name: the same place
}

// A wait that lasts (lane infra1, queue 238, [ruling infra1-1]): on
// 2026-12-05 the nightly waited 3.8 h for slots behind lane windows and
// nobody heard until systemd killed it. A claim whose log can raise an
// ALERT (the release tool's: the host's window queue, which the relay copies
// into held-files.md) raises one once its wait passes an hour, and each hour
// after, naming why it waits.

test "the wait alert is due at its interval, then each interval after the last" {
    const every = pool_slot.wait_alert_every_s;
    try testing.expectEqual(@as(i64, 3600), every);
    try testing.expect(!pool_slot.alertDue(0, null, every));
    try testing.expect(!pool_slot.alertDue(3599, null, every));
    try testing.expect(pool_slot.alertDue(3600, null, every));
    try testing.expect(!pool_slot.alertDue(7199, 3600, every));
    try testing.expect(pool_slot.alertDue(7200, 3600, every));
    try testing.expect(pool_slot.alertDue(9000, 3610, every));
}

test "the wait alert's text names the build, the minutes and why it waits" {
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const text = try pool_slot.waitAlertText(arena.allocator(), "release-linux-x86_64", 3725, "the host is closed for a timed window: w6-l 2026-12-05 08:11 UTC QUEUE ab window, est 60 min");
    try testing.expectEqualStrings("release-linux-x86_64 has waited 62 min for a build slot here: the host is closed for a timed window: w6-l 2026-12-05 08:11 UTC QUEUE ab window, est 60 min", text);
}

/// A log that can raise the wait alert, at once (interval 0) and with no
/// pause between looks: its alert opens the host, so the next look takes
/// the slot.
const AlertingLog = struct {
    lines: Lines = .{},
    alerts: std.ArrayList([]const u8) = .empty,
    home: *Home,
    pub const wait_alert_every_s: i64 = 0;
    pub const poll_seconds: i64 = 0;
    pub fn line(self: *AlertingLog, comptime fmt: []const u8, args: anytype) void {
        self.lines.line(fmt, args);
    }
    pub fn waitAlert(self: *AlertingLog, text: []const u8) void {
        self.alerts.append(testing.allocator, testing.allocator.dupe(u8, text) catch return) catch {};
        self.home.tmp.dir.deleteFile(testing.io, "crane-pool-closed") catch {};
    }
    fn deinit(self: *AlertingLog) void {
        for (self.alerts.items) |t| testing.allocator.free(t);
        self.alerts.deinit(testing.allocator);
        self.lines.text.deinit(testing.allocator);
    }
};

test "a claim whose log can alert raises the wait alert while it waits, then takes its slot" {
    var h: Home = try .init();
    defer h.deinit();
    const a = h.arena.allocator();
    var env: std.process.Environ.Map = .init(testing.allocator);
    defer env.deinit();
    try h.write("crane-pool-closed", "w6-l 2026-12-05 08:11 UTC QUEUE ab window, est 60 min [wq 20261205T070714-85700-31275]\n");
    var log: AlertingLog = .{ .home = &h };
    defer log.deinit();
    const held = try pool_slot.claim(a, testing.io, h.host, &env, "release-package-check", &log);
    try testing.expectEqual(@as(?u32, 1), held.slot);
    try testing.expectEqual(@as(usize, 1), log.alerts.items.len);
    try testing.expect(std.mem.startsWith(u8, log.alerts.items[0], "release-package-check has waited 0 min for a build slot here: the host is closed for a timed window: w6-l 2026-12-05 08:11 UTC QUEUE ab window"));
    pool_slot.release(a, testing.io, h.host, held, &log);
}
