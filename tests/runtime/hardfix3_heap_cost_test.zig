//! Lane hardfix3: allocator hardening's cost, fixed first with every protection
//! kept ([ruling hard-2], the user, 2026-11-30; [ruling hardfix3-1]: designs
//! D1-D6).
//!
//! Two kinds of test, kept apart:
//!
//! - PROTECTIONS (P*): what the hardening promises still holds after the cost
//!   cuts - a freed block reads zero, a write after free is caught when the
//!   block is issued again, a double free is caught wherever the block waits
//!   (the window cache, the quarantine, its span), and a freed huge block
//!   faults. Each is proven to have teeth by a mutation run in a scratch
//!   mirror (the protection taken out turns it red: lesson testing-a-safety-
//!   test-proves-what-protects-only-when-removing-the-protection-turns-it-
//!   red.md); the runs are in the lane's handoff. P7 holds them when a
//!   thread that is not the window cache's owner allocates and frees through
//!   the window agent's allocator (lane netthread1's network thread).
//! - COSTS (C*): the behaviours the profile measured as cost (lane hardfix3
//!   step 1, wpt-results/lanes/hardfix3/profile/), each red on main a42968317:
//!   - C1-C3 (D1): an emptied span waits in a cache bounded by its dirty
//!     bytes, the oldest decommitted first - never a count per bucket that
//!     decommits and recommits inside a hot loop (madvise and mprotect were
//!     0.7-1.9 points of the main thread on six rows, 0 with libc);
//!   - C4 (D1, queue 80): every emptied span ages the same 200 ms before an
//!     idle turn decommits it;
//!   - C5 (D2): a freed huge bytes block is inaccessible at once, and its
//!     pages are discarded at idle, not on the free path;
//!   - C6 (D3): the window agent's cache holds a burst of a small class (the
//!     quarantine's evictions and the allocations it starves were 0.7-2.4
//!     points of refill and spill under the objects mutex).
//!
//! Each needs a rung with general pools (the full one); a smaller rung (a
//! sanitizer's address map) keeps general memory on the host allocator, and
//! these skip there.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const runtime = @import("runtime");
const BrowserScope = runtime.BrowserScope;
const heap = runtime.heap;

const KiB: usize = 1024;
const MiB: usize = 1024 * KiB;

fn generalEngine(scope: *BrowserScope) !*heap.Engine {
    const engine = try scope.heapEngine();
    if (!engine.heap.general_pools) return error.SkipZigTest;
    return engine;
}

/// A scope whose heap runs the production configuration (zero on free), in
/// this Debug binary (design 7: "production zeroes, bug-finding poisons" is
/// tested in one binary).
fn productionEngine(scope: *BrowserScope) !*heap.Engine {
    const engine = try generalEngine(scope);
    engine.configureForTest(heap.Config.production);
    return engine;
}

/// The exit status of a forked child whose read faulted.
const fault_exit = 42;

fn onFault(_: std.posix.SIG) callconv(.c) void {
    std.c._exit(fault_exit);
}

/// Whether reading one byte at `address` faults (SIGSEGV or SIGBUS), in a
/// forked child: the read a stale pointer would make, without risking this
/// process (tests/platform/h1_address_space_test.zig's probe).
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

fn allZero(bytes: []const u8) bool {
    for (bytes) |b| if (b != 0) return false;
    return true;
}

// ============================================================================
// Protections
// ============================================================================

test "P1: a general objects block freed through the window cache reads zero - cached, held by the quarantine, and after the purge" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();

    // Outside a task: into the cache.
    const cached = try allocator.alloc(usize, 12);
    @memset(cached, 0x4141_4141_4141_4141);
    allocator.free(cached);
    try testing.expect(allZero(std.mem.sliceAsBytes(cached)));

    // Inside a task: held by the quarantine, zero while held and after the
    // purge sends it on.
    engine.beginTask();
    const held = try allocator.alloc(usize, 12);
    @memset(held, 0x4242_4242_4242_4242);
    allocator.free(held);
    try testing.expect(engine.isQuarantined(held.ptr));
    try testing.expect(allZero(std.mem.sliceAsBytes(held)));
    engine.endTask();
    try testing.expect(allZero(std.mem.sliceAsBytes(held)));
}

test "P2: a write after free into a general objects block is caught when it is issued again - from the cache and from the quarantine's purge" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    engine.checks = .report;
    defer engine.checks = .panic;

    // From the cache: the block just freed is the next one issued (LIFO).
    const a = try allocator.alloc(usize, 12);
    const a_addr = @intFromPtr(a.ptr);
    allocator.free(a);
    a[5] = 0xdead_beef;
    const again = try allocator.alloc(usize, 12);
    try testing.expectEqual(a_addr, @intFromPtr(again.ptr));
    try testing.expectEqual(@as(?heap.Violation, .write_after_free), engine.takeViolation());
    allocator.free(again);

    // Through the quarantine: held in the task, written while held, sent to
    // the cache by the task's purge, issued next.
    engine.beginTask();
    const b = try allocator.alloc(usize, 12);
    const b_addr = @intFromPtr(b.ptr);
    allocator.free(b);
    b[0] = 0x1;
    engine.endTask();
    try testing.expectEqual(@as(?heap.Violation, null), engine.takeViolation());
    const reissued = try allocator.alloc(usize, 12);
    try testing.expectEqual(b_addr, @intFromPtr(reissued.ptr));
    try testing.expectEqual(@as(?heap.Violation, .write_after_free), engine.takeViolation());
    allocator.free(reissued);
}

test "P3: a double free of a general objects block is caught wherever it waits - the window cache, the quarantine, its span" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    engine.checks = .report;
    defer engine.checks = .panic;

    // In the cache.
    const a = try allocator.alloc(usize, 12);
    allocator.free(a);
    allocator.free(a);
    try testing.expectEqual(@as(?heap.Violation, .double_free), engine.takeViolation());

    // Held by the quarantine.
    engine.beginTask();
    const b = try allocator.alloc(usize, 12);
    allocator.free(b);
    allocator.free(b);
    try testing.expectEqual(@as(?heap.Violation, .double_free), engine.takeViolation());
    engine.endTask();

    // Back in its span: the shared path frees it there; the cache's free of
    // it again is a double free.
    const c = try engine.allocGeneral(.objects, 96, 8, @returnAddress());
    engine.freeGeneral(c, 96, 8);
    engine.freeGeneral(c, 96, 8);
    try testing.expectEqual(@as(?heap.Violation, .double_free), engine.takeViolation());
    const c_slice: [*]usize = @ptrCast(@alignCast(c));
    allocator.free(c_slice[0..12]);
    try testing.expectEqual(@as(?heap.Violation, .double_free), engine.takeViolation());

    // And no block got two owners: two allocations are two blocks.
    const one = try allocator.alloc(usize, 12);
    const two = try allocator.alloc(usize, 12);
    try testing.expect(one.ptr != two.ptr);
    allocator.free(one);
    allocator.free(two);
}

test "P4: a freed huge bytes block faults on a read at once, and still after its pages are discarded" {
    if (comptime builtin.os.tag != .macos and builtin.os.tag != .linux) return error.SkipZigTest;
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    const size = heap.huge_threshold_bytes + 64 * KiB;
    engine.setNow(1_000);
    const block = try engine.allocGeneral(.bytes, size, 1, @returnAddress());
    @memset(block[0..size], 0x5a);
    const address = @intFromPtr(block);
    try testing.expect(!try faultsReading(address));
    engine.freeGeneral(block, size, 1);
    // A pointer kept past the free reads nothing.
    try testing.expect(try faultsReading(address));
    try testing.expect(try faultsReading(address + size - 1));
    // Past every idle decommit too.
    _ = engine.decommitAged(10_000, 0, std.math.maxInt(usize));
    try testing.expect(try faultsReading(address));
    // A huge block made in its place is readable and reads zero... or the
    // bytes the page chose: a bytes block is pointer-free and std's allocator
    // fills it on issue. Only that it is mapped is asked.
    const again = try engine.allocGeneral(.bytes, size, 1, @returnAddress());
    try testing.expect(!try faultsReading(@intFromPtr(again)));
    engine.freeGeneral(again, size, 1);
}

test "P5: a general objects block past 1 KiB is issued zero over its whole request after its span was decommitted and committed again" {
    // Design 3.4 zeroes a general objects block's first 1 KiB on free and the
    // rest of the request when the block is issued again. A span decommitted
    // in between must not let the rest through: darwin's decommit keeps a
    // page's old bytes until the kernel takes the page (platform.decommitPages:
    // "either zero or the old bytes"; lesson architecture-a-decommitted-page-
    // on-macos-still-reads-its-old-bytes.md). Red on darwin at main a42968317:
    // the span committed again counted its slots as never issued.
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    const size: usize = 4096;
    const a = try engine.allocGeneral(.objects, size, 8, @returnAddress());
    @memset(a[0..size], 0xab);
    engine.freeGeneral(a, size, 8);
    _ = engine.decommitAged(100_000, 0, std.math.maxInt(usize));
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(a));
    const b = try engine.allocGeneral(.objects, size, 8, @returnAddress());
    try testing.expectEqual(@intFromPtr(a), @intFromPtr(b));
    try testing.expect(allZero(b[0..size]));
    engine.freeGeneral(b, size, 8);
}

test "P6: a write after free into a State block is caught at its reissue after its span was decommitted and committed again (D5 skips only never-issued slots)" {
    // D5 skips the verify of a slot never issued since its span opened. A
    // slot issued before a decommit is issued AGAIN after the recommit
    // (`reuseReleased` keeps `issued_hi`: P5), so a write through a pointer
    // kept past the free - which lands in the decommitted page and stays,
    // as a write to any page does - is still caught.
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.checks = .report;
    defer engine.checks = .panic;
    engine.setNow(1_000);
    const block_bytes: usize = 16 * 1024;
    const a = try engine.alloc(.objects, block_bytes, 8, null, @returnAddress());
    engine.free(a, block_bytes, 8);
    _ = engine.decommitAged(100_000, 0, std.math.maxInt(usize));
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(a));
    a[100] = 0x77;
    const b = try engine.alloc(.objects, block_bytes, 8, null, @returnAddress());
    try testing.expectEqual(@intFromPtr(a), @intFromPtr(b));
    try testing.expectEqual(@as(?heap.Violation, .write_after_free), engine.takeViolation());
    try testing.expect(allZero(b[0..block_bytes]));
    engine.free(b, block_bytes, 8);
}

/// P7's sizes: general objects classes up to and past the 1 KiB zero cap.
const p7_sizes = [_]usize{ 16, 48, 128, 640, 1500 };
/// The size of the blocks one side makes and the other frees.
const p7_handed: usize = 128;

/// One side of P7: rounds of a block of each `p7_sizes` size taken through
/// the window agent's allocator (objects: 8-byte aligned), each checked zero
/// over its request when issued - zero on free and the reissue verify, from
/// either side - then written to its end and freed; and a bytes block. Every
/// 8th round's `p7_handed` block is kept for the other side (`give`), and
/// one of the other side's (`take`) is freed here each round.
const P7Side = struct {
    allocator: std.mem.Allocator,
    mark: u8,
    rounds: usize,
    give: [][*]u8,
    given: usize = 0,
    take: []const [*]u8,
    not_zero: usize = 0,
    no_memory: bool = false,

    fn run(self: *P7Side) void {
        var taken: usize = 0;
        for (0..self.rounds) |round| {
            for (p7_sizes) |size| {
                const block = self.allocator.rawAlloc(size, .@"8", @returnAddress()) orelse {
                    self.no_memory = true;
                    return;
                };
                if (!allZero(block[0..size])) self.not_zero += 1;
                @memset(block[0..size], self.mark);
                if (size == p7_handed and round % 8 == 0 and self.given < self.give.len) {
                    self.give[self.given] = block;
                    self.given += 1;
                    continue;
                }
                self.allocator.rawFree(block[0..size], .@"8", @returnAddress());
            }
            const bytes = self.allocator.rawAlloc(200, .@"1", @returnAddress()) orelse {
                self.no_memory = true;
                return;
            };
            @memset(bytes[0..200], self.mark);
            self.allocator.rawFree(bytes[0..200], .@"1", @returnAddress());
            if (taken < self.take.len) {
                self.allocator.rawFree(self.take[taken][0..p7_handed], .@"8", @returnAddress());
                taken += 1;
            }
        }
        for (self.take[taken..]) |block| self.allocator.rawFree(block[0..p7_handed], .@"8", @returnAddress());
    }
};

test "P7: a thread that is not the window cache's owner allocates and frees through the window agent's allocator while the owner does, blocks freed both ways - every block is issued zero, nothing is reported, and every block is counted back (D6's held count is the owner's stacks alone)" {
    // Lane netthread1's network thread allocates and frees through the
    // window agent's allocator (Browser.useGeneralAllocator) on its own
    // thread: agentAlloc/agentFree's non-owner branch, the shared path under
    // the partition's lock. The cache's stacks and their counts (D6) are
    // the owner's alone; the quarantine holds only the owner's frees in a
    // task; a block either side frees is zeroed and checked again at reissue.
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.checks = .report;
    defer engine.checks = .panic;
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    const before = engine.stats();

    // The owner's blocks the other thread frees while both run.
    var owner_made: [32][*]u8 = undefined;
    for (&owner_made) |*slot| {
        slot.* = allocator.rawAlloc(p7_handed, .@"8", @returnAddress()) orelse return error.OutOfMemory;
        @memset(slot.*[0..p7_handed], 0x11);
    }
    var other_made: [32][*]u8 = undefined;
    var owner: P7Side = .{ .allocator = allocator, .mark = 0x11, .rounds = 600, .give = &.{}, .take = &.{} };
    var other: P7Side = .{ .allocator = allocator, .mark = 0x22, .rounds = 600, .give = &other_made, .take = &owner_made };

    // The owner runs a task: its objects frees take the quarantine.
    engine.beginTask();
    const thread = try std.Thread.spawn(.{}, P7Side.run, .{&other});
    owner.run();
    thread.join();
    // The other thread's blocks, freed by the owner in its task.
    for (other_made[0..other.given]) |block| allocator.rawFree(block[0..p7_handed], .@"8", @returnAddress());
    engine.endTask();

    try testing.expect(!owner.no_memory and !other.no_memory);
    try testing.expect(other.given > 0);
    try testing.expectEqual(@as(usize, 0), owner.not_zero);
    try testing.expectEqual(@as(usize, 0), other.not_zero);
    try testing.expectEqual(@as(?heap.Violation, null), engine.takeViolation());
    // Every block is back: the quarantine purged, and what the buckets count
    // live past the cache's stacks is what it was.
    const after = engine.stats();
    try testing.expectEqual(@as(usize, 0), after.quarantine_blocks);
    try testing.expectEqual(before.general_objects.live_blocks, after.general_objects.live_blocks);
    try testing.expectEqual(before.general_objects.live_bytes, after.general_objects.live_bytes);
    try testing.expectEqual(before.bytes.live_blocks, after.bytes.live_blocks);
    var stacked: usize = 0;
    for (cache.counts[0]) |n| stacked += n;
    try testing.expectEqual(stacked, cache.heldBlocks(0));
}

/// P7's other thread: one free of `block` through `allocator`.
fn p7FreeOnce(allocator: std.mem.Allocator, block: [*]u8, size: usize) void {
    allocator.rawFree(block[0..size], .@"8", @returnAddress());
}

test "P7: a free by another thread of a block waiting in the window cache's stack or in the quarantine is caught as a double free, and the owner's held count is unchanged" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.checks = .report;
    defer engine.checks = .panic;
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    const size: usize = 48;

    // In the owner's stack (outside a task: no quarantine).
    const cached = allocator.rawAlloc(size, .@"8", @returnAddress()) orelse return error.OutOfMemory;
    allocator.rawFree(cached[0..size], .@"8", @returnAddress());
    const held_cached = cache.heldBlocks(0);
    var thread = try std.Thread.spawn(.{}, p7FreeOnce, .{ allocator, cached, size });
    thread.join();
    try testing.expectEqual(@as(?heap.Violation, .double_free), engine.takeViolation());
    try testing.expectEqual(held_cached, cache.heldBlocks(0));

    // In the quarantine (the owner's free in a task).
    engine.beginTask();
    defer engine.endTask();
    const quarantined = allocator.rawAlloc(size, .@"8", @returnAddress()) orelse return error.OutOfMemory;
    allocator.rawFree(quarantined[0..size], .@"8", @returnAddress());
    try testing.expect(engine.isQuarantined(quarantined));
    const held_quarantined = cache.heldBlocks(0);
    thread = try std.Thread.spawn(.{}, p7FreeOnce, .{ allocator, quarantined, size });
    thread.join();
    try testing.expectEqual(@as(?heap.Violation, .double_free), engine.takeViolation());
    try testing.expectEqual(held_quarantined, cache.heldBlocks(0));
    try testing.expect(engine.isQuarantined(quarantined));
}

// ============================================================================
// Costs (red on main a42968317)
// ============================================================================

test "C1: an emptied span of a class past 2 KiB waits in the empty-span cache - emptying and refilling it decommits and recommits nothing" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    const block_bytes: usize = 4096;
    const per_span = heap.span_bytes / block_bytes;
    var blocks: [per_span * 4][*]u8 = undefined;
    for (&blocks) |*slot| slot.* = try engine.allocGeneral(.objects, block_bytes, 8, @returnAddress());
    const start = engine.stats().objects;
    for (0..3) |_| {
        for (blocks) |slot| engine.freeGeneral(slot, block_bytes, 8);
        const emptied = engine.stats().objects;
        try testing.expectEqual(start.spans_decommitted, emptied.spans_decommitted);
        for (&blocks) |*slot| slot.* = try engine.allocGeneral(.objects, block_bytes, 8, @returnAddress());
    }
    try testing.expectEqual(start.spans_decommitted, engine.stats().objects.spans_decommitted);
    for (blocks) |slot| engine.freeGeneral(slot, block_bytes, 8);
}

test "C2: objects large runs of six lengths emptied and taken again inside the budget stay committed" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    // 448 KiB of runs: past the 4-run / 256 KiB ring main keeps.
    const sizes = [_]usize{ 32 * KiB, 48 * KiB, 64 * KiB, 80 * KiB, 96 * KiB, 128 * KiB };
    var first: [sizes.len][*]u8 = undefined;
    for (sizes, 0..) |size, i| first[i] = try engine.allocGeneral(.objects, size, 8, @returnAddress());
    for (sizes, 0..) |size, i| engine.freeGeneral(first[i], size, 8);
    // Neither a recommit when they are taken again (the decommitted count
    // would fall) nor a decommit when they empty (it would rise).
    const start = engine.stats().objects;
    for (0..3) |_| {
        var blocks: [sizes.len][*]u8 = undefined;
        for (sizes, 0..) |size, i| blocks[i] = try engine.allocGeneral(.objects, size, 8, @returnAddress());
        try testing.expectEqual(start.spans_decommitted, engine.stats().objects.spans_decommitted);
        for (sizes, 0..) |size, i| engine.freeGeneral(blocks[i], size, 8);
        try testing.expectEqual(start.spans_decommitted, engine.stats().objects.spans_decommitted);
    }
}

test "C3: past the empty-span budget the OLDEST emptied span is decommitted first, and the newest waits" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    const budget = engine.emptySpanBudget(.objects);
    // Enough 64-byte blocks to fill spans past the budget by four spans.
    const block_bytes: usize = 64;
    const per_span = heap.span_bytes / block_bytes;
    const spans = budget / heap.span_bytes + 4;
    const blocks = try testing.allocator.alloc([*]u8, spans * per_span);
    defer testing.allocator.free(blocks);
    for (blocks) |*slot| slot.* = try engine.allocGeneral(.objects, block_bytes, 8, @returnAddress());
    // Empty them span by span, the lowest first: the first span emptied is the
    // oldest, the last the newest.
    for (blocks) |slot| engine.freeGeneral(slot, block_bytes, 8);
    const oldest = blocks[0];
    const newest = blocks[blocks.len - 1];
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(oldest));
    try testing.expectEqual(@as(?heap.SpanState, .active), engine.spanStateOf(newest));
    // What waits is within the budget.
    const s = engine.stats().objects;
    try testing.expect(s.spans_empty * heap.span_bytes <= budget);
}

test "C4: every emptied span - a node's, a State's, a general one - ages the same 200 ms before an idle turn decommits it (queue 80)" {
    try testing.expectEqual(@as(u32, 200), heap.decommit_age_ms);
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    // What the scope's start left empty goes first, so only this test's
    // spans are aged below.
    engine.setNow(1_000);
    _ = engine.decommitAged(1_000, 0, std.math.maxInt(usize));
    const state = try engine.alloc(.objects, 112, 8, null, @returnAddress());
    const node = try engine.alloc(.{ .node = .element }, 112, 8, null, @returnAddress());
    const general = try engine.allocGeneral(.objects, 96, 8, @returnAddress());
    engine.free(state, 112, 8);
    engine.free(node, 112, 8);
    engine.freeGeneral(general, 96, 8);
    try testing.expectEqual(@as(?heap.SpanState, .active), engine.spanStateOf(state));
    // 199 ms on: none is old enough.
    const early = engine.decommitAged(1_199, heap.decommit_age_ms, std.math.maxInt(usize));
    try testing.expectEqual(@as(usize, 0), early.decommitted);
    // 200 ms on: all three go.
    _ = engine.decommitAged(1_200, heap.decommit_age_ms, std.math.maxInt(usize));
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(state));
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(node));
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(general));
}

test "C5: a freed huge bytes block keeps its pages until an idle turn - taken again before then, it costs no discard and no fresh pages" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    const size = heap.huge_threshold_bytes + 32 * KiB;
    const block = try engine.allocGeneral(.bytes, size, 1, @returnAddress());
    engine.freeGeneral(block, size, 1);
    // Freed, inaccessible (P4), and its pages wait for an idle turn: the
    // empty-span cache counts them.
    try testing.expect(engine.emptySpanDirtyBytes(.bytes) >= size);
    const again = try engine.allocGeneral(.bytes, size, 1, @returnAddress());
    try testing.expectEqual(@intFromPtr(block), @intFromPtr(again));
    try testing.expectEqual(@as(usize, 0), engine.emptySpanDirtyBytes(.bytes));
    engine.freeGeneral(again, size, 1);
    // At idle, 200 ms on, they go back.
    _ = engine.decommitAged(1_200, heap.decommit_age_ms, std.math.maxInt(usize));
    try testing.expectEqual(@as(usize, 0), engine.emptySpanDirtyBytes(.bytes));
}

test "C6: the window agent's cache holds a burst of a small class - 64 freed 48-byte blocks wait in it, none goes back to its span" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    const class = heap.GeneralClasses.of(48);
    var blocks: [64][]usize = undefined;
    for (&blocks) |*slot| slot.* = try allocator.alloc(usize, 6);
    for (blocks) |slot| allocator.free(slot);
    try testing.expectEqual(@as(usize, 64), cache.counts[0][class]);
    engine.flushAllCaches();
}

// ============================================================================
// D1b ([ruling hardfix3-2]): the budget grows only while a partition thrashes
// ============================================================================

/// D1b's stimulus: `blocks.len` general objects blocks of `block_bytes`
/// made, then freed span by span, the lowest first - a collection's worth of
/// State going back at once.
fn burst(engine: *heap.Engine, blocks: [][*]u8, block_bytes: usize) !void {
    for (blocks) |*slot| slot.* = try engine.allocGeneral(.objects, block_bytes, 8, @returnAddress());
    for (blocks) |slot| engine.freeGeneral(slot, block_bytes, 8);
}

const d1b_block_bytes: usize = 2048;

/// Blocks enough to fill the objects partition's budget and `extra` spans
/// more: freeing them all sheds the oldest (C3).
fn pastTheBudget(engine: *heap.Engine, extra: usize) ![][*]u8 {
    const per_span = heap.span_bytes / d1b_block_bytes;
    const spans = engine.emptySpanBudget(.objects) / heap.span_bytes + extra;
    return testing.allocator.alloc([*]u8, spans * per_span);
}

/// Make the objects partition thrash: shed, then want every block again at
/// once, `now_ms` on (within the decommit age). Leaves every block allocated.
fn thrash(engine: *heap.Engine, blocks: [][*]u8, now_ms: u32) !void {
    try burst(engine, blocks, d1b_block_bytes);
    engine.setNow(now_ms);
    for (blocks) |*slot| slot.* = try engine.allocGeneral(.objects, d1b_block_bytes, 8, @returnAddress());
}

test "C7: each span the budget shed that a block wants again within the decommit age adds its bytes to the partition's boost - the shortfall, up to 8 MiB - and one wanted again at the age adds nothing (D1b)" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    _ = engine.decommitAged(1_000, 0, std.math.maxInt(usize));
    const floor = heap.empty_budget_floor[@backingInt(heap.PartitionId.objects)];
    // Past the budget by more than the cap: freeing them sheds over 8 MiB.
    const blocks = try pastTheBudget(engine, heap.empty_boost_max / heap.span_bytes + 64);
    defer testing.allocator.free(blocks);

    // Shed, then wanted again at the age: an idle turn could have taken it
    // - not thrash.
    try burst(engine, blocks, d1b_block_bytes);
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(blocks[0]));
    engine.setNow(1_000 + heap.decommit_age_ms);
    for (blocks) |*slot| slot.* = try engine.allocGeneral(.objects, d1b_block_bytes, 8, @returnAddress());
    try testing.expectEqual(@as(usize, 0), engine.emptySpanBoost(.objects));
    for (blocks) |slot| engine.freeGeneral(slot, d1b_block_bytes, 8);
    try testing.expectEqual(@as(?heap.SpanState, .decommitted), engine.spanStateOf(blocks[0]));

    // Wanted again 1 ms on: each shed span committed again adds its bytes,
    // the same for every span of the class, never past 8 MiB.
    engine.setNow(1_000 + heap.decommit_age_ms + 1);
    var step: usize = 0;
    var last: usize = 0;
    var steps: usize = 0;
    var even = true;
    for (blocks) |*slot| {
        slot.* = try engine.allocGeneral(.objects, d1b_block_bytes, 8, @returnAddress());
        const boost = engine.emptySpanBoost(.objects);
        if (boost == last) continue;
        if (step == 0) step = boost;
        if (boost < last or (boost != heap.empty_boost_max and boost - last != step)) even = false;
        steps += 1;
        last = boost;
    }
    try testing.expect(step > 0 and step % heap.span_bytes == 0);
    try testing.expect(even);
    try testing.expect(steps >= heap.empty_boost_max / step);
    try testing.expectEqual(@as(usize, 8 * MiB), heap.empty_boost_max);
    try testing.expectEqual(heap.empty_boost_max, engine.emptySpanBoost(.objects));
    // The budget is the base and the boost.
    const committed = engine.stats().objects.committed_span_bytes;
    try testing.expectEqual(@max(floor, committed >> heap.empty_budget_shift) + heap.empty_boost_max, engine.emptySpanBudget(.objects));
    for (blocks) |slot| engine.freeGeneral(slot, d1b_block_bytes, 8);
}

test "C7: an idle turn that decommits an aged span sets the boost back to 0; one that decommits nothing leaves it (D1b)" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    _ = engine.decommitAged(1_000, 0, std.math.maxInt(usize));
    const blocks = try pastTheBudget(engine, 8);
    defer testing.allocator.free(blocks);
    try thrash(engine, blocks, 1_001);
    try testing.expect(engine.emptySpanBoost(.objects) > 0);
    const boosted = engine.emptySpanBoost(.objects);
    for (blocks) |slot| engine.freeGeneral(slot, d1b_block_bytes, 8);
    // 199 ms on: nothing is old enough, nothing goes, the boost stays.
    const early = engine.decommitAged(1_001 + heap.decommit_age_ms - 1, heap.decommit_age_ms, std.math.maxInt(usize));
    try testing.expectEqual(@as(usize, 0), early.decommitted);
    try testing.expectEqual(boosted, engine.emptySpanBoost(.objects));
    // 200 ms on: the aged spans go, and so does the boost.
    const late = engine.decommitAged(1_001 + heap.decommit_age_ms, heap.decommit_age_ms, std.math.maxInt(usize));
    try testing.expect(late.decommitted > 0);
    try testing.expectEqual(@as(usize, 0), engine.emptySpanBoost(.objects));
}

test "C7: one burst of 6 MiB freed at once, then idle - what it leaves committed is within the floor's budget at once, and nothing at the idle turn (D1b's peak guard)" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try productionEngine(&scope);
    engine.setNow(1_000);
    _ = engine.decommitAged(1_000, 0, std.math.maxInt(usize));
    const base = engine.stats().objects.committed_span_bytes;
    const blocks = try testing.allocator.alloc([*]u8, 6 * MiB / d1b_block_bytes);
    defer testing.allocator.free(blocks);
    try burst(engine, blocks, d1b_block_bytes);
    // Nothing was wanted again: no boost, and what waits is the floor's
    // budget - 1 MiB or an eighth of what is committed - not 6 MiB.
    try testing.expectEqual(@as(usize, 0), engine.emptySpanBoost(.objects));
    const committed = engine.stats().objects.committed_span_bytes;
    try testing.expect(engine.emptySpanDirtyBytes(.objects) <= @max(1 * MiB, committed >> 3));
    try testing.expect(committed - base <= @max(1 * MiB, committed >> 3));
    // The idle turn gives the rest back.
    _ = engine.decommitAged(1_000 + heap.decommit_age_ms, heap.decommit_age_ms, std.math.maxInt(usize));
    try testing.expectEqual(@as(usize, 0), engine.emptySpanDirtyBytes(.objects));
    try testing.expect(engine.stats().objects.committed_span_bytes <= base);
}
