//! A Browser's heap on this machine (lane h1, phase H1): runtime.BrowserScope
//! .reserveHeap through the real platform (docs/platform-protocol.md 6.11).
//! The fake-platform tests of the layout and the ladder are
//! tests/runtime/h1_browser_heap_test.zig; the platform's own,
//! tests/platform/h1_address_space_test.zig; a whole Browser's,
//! tests/browser/h1_browser_heap_test.zig.
//!
//! No test here starts the engine: a Browser heap needs none, and the
//! RLIMIT_AS test needs a process that does not hold V8's terabyte of
//! reservations. The process start still makes V8's platform and its worker
//! threads (the Crane test runner's startEngineOnce), so the RLIMIT_AS test
//! lowers the limit only in a forked child of its own (queue 91).

const std = @import("std");
const builtin = @import("builtin");
const runtime = @import("runtime");
const platform = @import("platform");

const testing = std.testing;
const BrowserScope = runtime.BrowserScope;
const Heap = BrowserScope.Heap;

const MiB: usize = 1024 * 1024;
const GiB: usize = 1024 * MiB;

const fault_exit = 42;

fn onFault(_: std.posix.SIG) callconv(.c) void {
    std.c._exit(fault_exit);
}

/// Whether reading a byte at `address` faults in a forked child (which
/// catches the fault, so no crash report is written).
fn faultsReading(address: usize) !bool {
    const pid = std.c.fork();
    if (pid < 0) return error.ForkFailed;
    if (pid == 0) {
        const act: std.posix.Sigaction = .{ .handler = .{ .handler = onFault }, .mask = std.posix.sigemptyset(), .flags = 0 };
        std.posix.sigaction(.SEGV, &act, null);
        std.posix.sigaction(.BUS, &act, null);
        const p: *const volatile u8 = @ptrFromInt(address);
        _ = p.*;
        std.c._exit(0);
    }
    var status: c_int = 0;
    if (std.c.waitpid(pid, &status, 0) != pid) return error.WaitFailed;
    const s: u32 = @bitCast(status);
    if (!std.c.W.IFEXITED(s)) return error.ChildDidNotExit;
    return switch (std.c.W.EXITSTATUS(s)) {
        0 => false,
        fault_exit => true,
        else => error.ChildFailed,
    };
}

/// Linux: the process's thread count (/proc/self/status "Threads:"), or
/// null when it cannot be read.
fn threadCount() ?usize {
    if (comptime builtin.os.tag != .linux) return null;
    var buf: [4096]u8 = undefined;
    const fd = std.c.open("/proc/self/status", .{ .ACCMODE = .RDONLY, .CLOEXEC = true });
    if (fd < 0) return null;
    defer _ = std.c.close(fd);
    const n = std.c.read(fd, &buf, buf.len);
    if (n <= 0) return null;
    const text = buf[0..@intCast(n)];
    const at = std.mem.indexOf(u8, text, "Threads:") orelse return null;
    var fields = std.mem.tokenizeAny(u8, text[at + "Threads:".len ..], " \t\n");
    return std.fmt.parseInt(usize, fields.next() orelse return null, 10) catch null;
}

fn darwinTag(address: usize) !u32 {
    if (comptime !builtin.os.tag.isDarwin()) unreachable;
    // VM_REGION_EXTENDED_INFO: every field 4 bytes, so its layout needs none
    // of the `#pragma pack(4)` the submap info's C declaration has.
    var region: std.c.mach_vm_address_t = address;
    var size: std.c.mach_vm_size_t = 0;
    var info: std.c.vm_region_extended_info = undefined;
    var count: std.c.mach_msg_type_number_t = std.c.VM.REGION.EXTENDED_INFO_COUNT;
    var object_name: std.c.mach_port_t = 0;
    if (std.c.mach_vm_region(std.c.mach_task_self(), &region, &size, std.c.VM.REGION.EXTENDED_INFO, @ptrCast(&info), &count, &object_name) != 0) return error.RegionQueryFailed;
    if (region > address) return error.NotMapped;
    return info.user_tag;
}

/// Linux: whether /proc/self/maps names the VMA holding `address` `name`;
/// null when the kernel names no anonymous VMA at all.
fn linuxNamed(address: usize, name: []const u8) !?bool {
    if (comptime builtin.os.tag != .linux) unreachable;
    const fd = std.c.open("/proc/self/maps", .{ .ACCMODE = .RDONLY, .CLOEXEC = true });
    if (fd < 0) return error.OpenFailed;
    defer _ = std.c.close(fd);
    var all: std.ArrayList(u8) = .empty;
    defer all.deinit(testing.allocator);
    var chunk: [65536]u8 = undefined;
    while (true) {
        const n = std.c.read(fd, &chunk, chunk.len);
        if (n <= 0) break;
        try all.appendSlice(testing.allocator, chunk[0..@intCast(n)]);
    }
    if (std.mem.indexOf(u8, all.items, "[anon:") == null) return null;
    var lines = std.mem.tokenizeScalar(u8, all.items, '\n');
    while (lines.next()) |line| {
        const dash = std.mem.indexOfScalar(u8, line, '-') orelse continue;
        const space = std.mem.indexOfScalarPos(u8, line, dash, ' ') orelse continue;
        const lo = std.fmt.parseInt(usize, line[0..dash], 16) catch continue;
        const hi = std.fmt.parseInt(usize, line[dash + 1 .. space], 16) catch continue;
        if (address >= lo and address < hi) return std.mem.endsWith(u8, line, name);
    }
    return error.NotMapped;
}

fn vmSize() ?usize {
    if (comptime builtin.os.tag != .linux) return null;
    var buf: [4096]u8 = undefined;
    const fd = std.c.open("/proc/self/status", .{ .ACCMODE = .RDONLY, .CLOEXEC = true });
    if (fd < 0) return null;
    defer _ = std.c.close(fd);
    const n = std.c.read(fd, &buf, buf.len);
    if (n <= 0) return null;
    const text = buf[0..@intCast(n)];
    const at = std.mem.indexOf(u8, text, "VmSize:") orelse return null;
    var fields = std.mem.tokenizeAny(u8, text[at + "VmSize:".len ..], " \t\n");
    const kb = std.fmt.parseInt(usize, fields.next() orelse return null, 10) catch return null;
    return kb * 1024;
}

test "a scope's heap on this machine: its window aligned to itself, labelled, its header committed, every link below the first node super page inaccessible" {
    defer Heap.releaseKeptReservations();
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    try scope.reserveHeap(platform, null);
    const heap = scope.heap.?;
    const l = Heap.layout;
    try testing.expectEqual(@as(usize, 0), heap.window_base % @as(usize, @intCast(l.window_bytes)));
    try testing.expectEqual(heap, Heap.heapOf(@ptrFromInt(heap.at(l.first_node_offset))));
    try testing.expectEqual(&scope, BrowserScope.ofHeap(heap));

    // R1's red test: every link value below the first node super page
    // decodes into the cage's first super page, which is never committed.
    const L = Heap.Link(u8);
    const holder: *const u8 = @ptrFromInt(heap.at(l.first_node_offset + 64));
    for ([_]u32{ 1, 0x1000, 0x10000, @intCast((l.first_node_offset >> Heap.geometry.cage_shift) - 1) }) |value| {
        const decoded = @intFromPtr((@as(L, @fromBackingInt(value))).get(holder).?);
        try testing.expect(try faultsReading(decoded));
    }
    // So is the cage's top guard, and the first span of the metadata's super
    // page (oss R19).
    try testing.expect(try faultsReading(heap.at(l.cage_top_guard.offset)));
    try testing.expect(try faultsReading(heap.at(l.metadata.offset)));
    try testing.expect(!try faultsReading(@intFromPtr(heap)));

    // What the OS's tools show.
    if (comptime builtin.os.tag.isDarwin()) {
        try testing.expectEqual(@as(u32, 240), try darwinTag(heap.at(l.first_node_offset)));
        try testing.expectEqual(@as(u32, 243), try darwinTag(heap.at(l.metadata.offset)));
        if (heap.rung == .full) {
            try testing.expectEqual(@as(u32, 241), try darwinTag(heap.at(l.objects.offset)));
            try testing.expectEqual(@as(u32, 242), try darwinTag(heap.at(l.bytes.offset)));
        }
    } else if (comptime builtin.os.tag == .linux) {
        if (try linuxNamed(heap.at(l.first_node_offset), "[anon:crane-node-cage]")) |named| {
            try testing.expect(named);
            try testing.expect((try linuxNamed(@intFromPtr(heap), "[anon:crane-heap]")).?);
            if (heap.rung == .full) {
                try testing.expect((try linuxNamed(heap.at(l.objects.offset), "[anon:crane-objects]")).?);
                try testing.expect((try linuxNamed(heap.at(l.bytes.offset), "[anon:crane-bytes]")).?);
            }
        }
    }
}

test "a released heap's window faults, as a stale pointer into the Browser would" {
    defer Heap.releaseKeptReservations();
    var scope = BrowserScope.init(testing.allocator);
    try scope.reserveHeap(platform, null);
    const header = @intFromPtr(scope.heap.?);
    try testing.expect(!try faultsReading(header));
    scope.deinit();
    try testing.expect(try faultsReading(header));
}

test "8 heaps at once on 8 threads are disjoint, and 2,200 in sequence each give their reservation back" {
    defer Heap.releaseKeptReservations();
    // Every worker holds its heap until all eight are reserved and their
    // bases compared. A released heap's reservation goes back to the OS
    // (from Debug's graveyard of 4), and a later reservation can be handed
    // the same address (lesson architecture-a-released-reservations-
    // address-goes-to-the-next-reservation.md): two heaps that never lived
    // at once, which is no overlap. The hold was a 1,000-iteration spin, so
    // the early workers ended before the late ones started (lane flakes7,
    // GitHub #95, server1: of 20,000 runs of the old part, 1 had all eight
    // live at once and most had 2; its 1 equal pair, and the 15 of 2,000
    // runs under ThreadSanitizer, which skips the random placement hints,
    // were all heaps that did not live at once).
    const Hold = struct {
        /// Workers that have reserved, or failed to.
        reserved: std.atomic.Value(u32) = .init(0),
        /// The bases are compared: the workers may release.
        compared: std.atomic.Value(bool) = .init(false),
    };
    const Worker = struct {
        fn run(hold: *Hold, base: *usize, failed: *bool) void {
            var scope = BrowserScope.init(std.heap.page_allocator);
            defer scope.deinit();
            if (scope.reserveHeap(platform, null)) |_| {
                base.* = scope.heap.?.window_base;
            } else |_| {
                failed.* = true;
            }
            _ = hold.reserved.fetchAdd(1, .release);
            while (!hold.compared.load(.acquire)) std.Thread.yield() catch {};
        }
    };
    {
        var hold: Hold = .{};
        var bases: [8]usize = @splat(0);
        var failed: [8]bool = @splat(false);
        var threads: [8]std.Thread = undefined;
        var started: usize = 0;
        defer {
            hold.compared.store(true, .release);
            for (threads[0..started]) |t| t.join();
        }
        while (started < threads.len) : (started += 1) {
            threads[started] = try std.Thread.spawn(.{}, Worker.run, .{ &hold, &bases[started], &failed[started] });
        }
        while (hold.reserved.load(.acquire) < threads.len) std.Thread.yield() catch {};
        // All eight are live now.
        for (failed) |f| try testing.expect(!f);
        for (bases, 0..) |a, i| for (bases[i + 1 ..]) |b| try testing.expect(a != b);
    }

    // 2,200 windows of 64 GiB are 137.5 TiB: more than a process's whole
    // address space on either OS (macOS 127.5 TiB, Linux 128 TiB, measured in
    // arch 4.3). If any one end kept its reservation, a later start would
    // find no room. The process's own VA total is not compared: it is every
    // Browser's in the process (lesson
    // testing-a-test-that-measures-a-process-wide-counter-assumes-it-is-alone.md).
    for (0..2200) |_| {
        var scope = BrowserScope.init(testing.allocator);
        defer scope.deinit();
        try scope.reserveHeap(platform, null);
        try testing.expectEqual(Heap.Rung.full, scope.heap.?.rung);
    }
}

test "Linux RLIMIT_AS: at 96 GiB a heap still reserves; at a few GiB a smaller cage; below that a clean OutOfMemory (oss R11)" {
    if (comptime builtin.os.tag != .linux) return error.SkipZigTest; // macOS does not enforce RLIMIT_AS on mmap
    if (Heap.profile != .full) return error.SkipZigTest;
    defer Heap.releaseKeptReservations();
    Heap.releaseKeptReservations();
    const in_use = vmSize() orelse return error.SkipZigTest;
    // A process holding an engine's or a sanitizer's terabytes cannot be
    // limited below them (the many-Browsers variant's busy Browser, TSan).
    if (in_use > 16 * GiB) return error.SkipZigTest;
    // RLIMIT_AS is the PROCESS's, and this test is not alone in its process:
    // the process start made V8's platform and its worker threads (Crane test
    // runner startEngineOnce -> libplatform's DefaultPlatform, whose
    // constructor starts the workers): 17 threads here on server1, 1 with
    // CRANE_TEST_ENGINE_EARLY=0. Any of them that maps memory while the limit
    // is lowered meets it, and V8's absl allocator aborts the process on that
    // ENOMEM ("[low_level_alloc.cc : 605] RAW: mmap error: 12": smallrt1's
    // loaded Linux gate, lane flakes4 queue 91; absl's LowLevelAlloc makes a
    // thread's identity the first time it waits on an absl mutex, and V8's
    // base::Mutex is absl's). So the limited steps run in a forked child,
    // which has this thread only: the limit is that process's alone,
    // and this one's is never lowered (tests/AGENTS.md: a test may assume
    // only what the process start makes, and leaves the process as it found
    // it). The child gives its verdict through its exit status - the number
    // of the step that failed - and _exits, running no deinit and no leak
    // check of a process that is a copy of this one.
    var before: std.c.rlimit = undefined;
    try testing.expectEqual(@as(c_int, 0), std.c.getrlimit(.AS, &before));
    // The child writes the step it is in to a page it shares with this
    // process, so a child that hangs is named by its step.
    const page = std.c.mmap(null, std.heap.page_size_min, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED, .ANONYMOUS = true }, -1, 0);
    if (page == std.c.MAP_FAILED) return error.MapFailed;
    defer _ = std.c.munmap(@alignCast(page), std.heap.page_size_min);
    const at: *volatile u8 = @ptrCast(page);
    at.* = @backingInt(LimitedStep.started);
    const pid = std.c.fork();
    if (pid < 0) return error.ForkFailed;
    if (pid == 0) std.c._exit(@backingInt(limitedSteps(in_use, at)));
    // Its wait is bounded: a child that deadlocks fails this test by name,
    // killed, and never holds its batch to the launcher's timeout.
    var status: c_int = 0;
    var waited_ms: usize = 0;
    while (true) : (waited_ms += 1) {
        const reaped = std.c.waitpid(pid, &status, std.c.W.NOHANG);
        if (reaped == pid) break;
        if (reaped < 0) return error.WaitFailed;
        if (waited_ms >= limited_child_ms) {
            std.debug.print("the limited child hung at: {s} - killed after {d} s\n", .{ stepName(@fromBackingInt(at.*)), limited_child_ms / 1000 });
            _ = std.c.kill(pid, .KILL);
            _ = std.c.waitpid(pid, &status, 0);
            return error.LimitedChildHung;
        }
        platform.sleepThread(std.time.ns_per_ms);
    }
    const s: u32 = @bitCast(status);
    if (std.c.W.IFSIGNALED(s)) {
        std.debug.print("the limited child died of signal {t} at: {s}\n", .{ std.c.W.TERMSIG(s), stepName(@fromBackingInt(at.*)) });
        return error.ChildDidNotExit;
    }
    if (!std.c.W.IFEXITED(s)) return error.ChildDidNotExit;
    const step: LimitedStep = @fromBackingInt(@intCast(std.c.W.EXITSTATUS(s)));
    if (step != .passed) {
        std.debug.print("the limited child failed at: {s}\n", .{stepName(step)});
        return error.LimitedStepFailed;
    }
    // This process's limit was never touched.
    var after: std.c.rlimit = undefined;
    try testing.expectEqual(@as(c_int, 0), std.c.getrlimit(.AS, &after));
    try testing.expectEqual(before.cur, after.cur);
}

/// How long the RLIMIT_AS test waits for its child: its steps are a few
/// reservations, milliseconds even starved.
const limited_child_ms: usize = 60_000;

/// The RLIMIT_AS test's steps, in the forked child: the one it is in is
/// written to the page it shares with the parent, and a failed one is its
/// exit status.
const LimitedStep = enum(u8) {
    passed = 0,
    getrlimit = 1,
    setrlimit_96_gib = 2,
    reserve_at_96_gib = 3,
    rung_at_96_gib = 4,
    setrlimit_smaller_cage = 5,
    reserve_smaller_cage = 6,
    rung_not_smaller_cage = 7,
    smaller_cage_too_low = 8,
    setrlimit_tight = 9,
    reserve_tight_succeeded = 10,
    reserve_tight_wrong_error = 11,
    heap_left_after_failure = 12,
    child_not_alone = 13,
    started = 14,
    _,
};

fn stepName(step: LimitedStep) []const u8 {
    return std.enums.tagName(LimitedStep, step) orelse "an unknown step";
}

/// In the forked child only: the limit's three steps. What they reach is
/// the Browser heap's own code and its platform table (browser_heap.Platform:
/// mmap, munmap, mprotect, prctl, getrandom) beside setrlimit: no JavaScript
/// engine (V8 and its absl live only in the parent's other threads), no
/// allocator that takes a lock (the page allocator maps), and no lock of the
/// parent's other threads - the heap's graveyard mutex is taken only by a
/// thread that makes or ends a BrowserScope, here the test's own, which
/// holds none at the fork. Nothing is freed or checked for leaks: the child
/// _exits with the result.
fn limitedSteps(in_use: usize, at: *volatile u8) LimitedStep {
    const allocator = std.heap.page_allocator;
    const Mark = struct {
        fn in(where: *volatile u8, step: LimitedStep) LimitedStep {
            where.* = @backingInt(step);
            return step;
        }
    };
    // The child is the test's thread alone: no other thread here can meet
    // the limit (the parent had the V8 platform's workers: 17 threads on
    // server1, 1 with CRANE_TEST_ENGINE_EARLY=0 - lane flakes4's diagnostic).
    if (threadCount() != 1) return Mark.in(at, .child_not_alone);
    var limit: std.c.rlimit = undefined;
    if (std.c.getrlimit(.AS, &limit) != 0) return Mark.in(at, .getrlimit);

    limit.cur = 96 * GiB;
    if (std.c.setrlimit(.AS, &limit) != 0) return Mark.in(at, .setrlimit_96_gib);
    {
        var scope = BrowserScope.init(allocator);
        defer scope.deinit();
        _ = Mark.in(at, .reserve_at_96_gib);
        scope.reserveHeap(platform, null) catch return .reserve_at_96_gib;
        const rung = scope.heap.?.rung;
        if (!(rung == .full or rung == .cage_alone)) return Mark.in(at, .rung_at_96_gib);
    }
    Heap.releaseKeptReservations();

    const l = Heap.layout;
    // Room for the half-size cage and its metadata, not for the whole cage.
    limit.cur = @intCast(in_use + @as(usize, @intCast(l.cage_alone_end - l.cage.bytes / 2)) + 256 * MiB);
    if (std.c.setrlimit(.AS, &limit) != 0) return Mark.in(at, .setrlimit_smaller_cage);
    {
        var scope = BrowserScope.init(allocator);
        defer scope.deinit();
        _ = Mark.in(at, .reserve_smaller_cage);
        scope.reserveHeap(platform, null) catch return .reserve_smaller_cage;
        if (scope.heap.?.rung != .smaller_cage) return Mark.in(at, .rung_not_smaller_cage);
        if (scope.heap.?.cage_lo < l.cage.bytes / 2) return Mark.in(at, .smaller_cage_too_low);
    }
    Heap.releaseKeptReservations();

    limit.cur = in_use + 64 * MiB;
    if (std.c.setrlimit(.AS, &limit) != 0) return Mark.in(at, .setrlimit_tight);
    {
        var scope = BrowserScope.init(allocator);
        defer scope.deinit();
        _ = Mark.in(at, .reserve_tight_succeeded);
        if (scope.reserveHeap(platform, null)) |_| {
            return .reserve_tight_succeeded;
        } else |err| if (err != error.OutOfMemory) return Mark.in(at, .reserve_tight_wrong_error);
        if (scope.heap != null) return Mark.in(at, .heap_left_after_failure);
    }
    return Mark.in(at, .passed);
}
