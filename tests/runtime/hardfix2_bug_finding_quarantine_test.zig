//! The bug-finding run's heap runs production's quarantine paths (lane
//! hardfix2; audit report-B M3, the integrator's [ruling hardfix2-1]).
//!
//! The bug-finding WPT runner exists to find a use after free and a read of
//! poison in the engine production ships (lesson architecture-a-test-runner-
//! that-builds-its-own-engine-measures-an-engine-nobody-ships.md): its heap
//! may ADD detection - poison, an 8 MiB quarantine, allocation sites, an
//! emptied span made inaccessible - but every path a freed block takes in
//! production must be the path it takes there too. Until this lane the
//! bug-finding configuration (`heap.Config.bug_finding`, retire_freed_spans)
//! turned two of them off:
//!
//! - R1: a window-thread free of a general objects block during a task took
//!   the span-owned, locked quarantine instead of production's lock-free one
//!   (M8-1: the block held by the window agent's cache, recycled into its
//!   stack on the purge or an eviction, verified when the cache issues it).
//! - R2: a released State block went straight back to its span instead of
//!   its bucket's magazine (production's release past the quarantine, and the
//!   magazine's verified reissue).
//!
//! R3 pins what retire_freed_spans keeps detecting with both paths live: a
//! span that empties above its bucket's current span is made inaccessible,
//! after the quarantine and the caches have let its blocks go.
//!
//! Each needs a rung with general pools (the full one); a smaller rung (a
//! sanitizer's address map) keeps general memory on the host allocator, and
//! the general cases skip there.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const BrowserScope = runtime.BrowserScope;
const heap = runtime.heap;

/// An Event's State: no node, 112 bytes (tests/runtime/hard1_state_heap_test.zig).
const EventState = struct { words: [14]u64 = @splat(0) };

/// The largest State class: one block per span.
const BigState = struct { words: [2048]u64 = @splat(0) };

/// A heap as the bug-finding WPT runner's Browser has it
/// (BrowserConfig.poison_freed_state: Browser.init sets these two before the
/// heap starts).
fn bugFindingEngine(scope: *BrowserScope) !*heap.Engine {
    scope.arena.poison_freed = true;
    scope.arena.quarantine_freed = true;
    const engine = try scope.heapEngine();
    try testing.expect(std.meta.eql(heap.Config.bug_finding, engine.config));
    return engine;
}

fn bugFindingGeneralEngine(scope: *BrowserScope) !*heap.Engine {
    const engine = try bugFindingEngine(scope);
    if (!engine.heap.general_pools) return error.SkipZigTest;
    return engine;
}

test "R1: in the bug-finding heap a window-thread objects free in a task takes production's lock-free quarantine, and the purge recycles it into the window cache" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try bugFindingGeneralEngine(&scope);
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    const class = heap.GeneralClasses.of(128);

    engine.beginTask();
    const block = try allocator.alloc(usize, 16); // 128 B: a cached class
    const held_before = cache.held[0].load(.monotonic);
    const stacked_before = cache.counts[0][class];
    allocator.free(block);
    try testing.expect(engine.isQuarantined(block.ptr));
    // Production's M8-1 branch: the window agent's cache holds the block
    // (one more held, its stack unchanged) - not the span-owned, locked
    // branch, which leaves the cache's count alone.
    try testing.expectEqual(held_before + 1, cache.held[0].load(.monotonic));
    try testing.expectEqual(stacked_before, cache.counts[0][class]);
    // The bug-finding fill: poison to the end of the block's class.
    const bytes: [*]const u8 = @ptrCast(block.ptr);
    for (bytes[0..128]) |byte| try testing.expectEqual(heap.poison_byte, byte);

    // The purge recycles it into the cache's stack (`recycleCachedQuarantined`),
    // not back to its span.
    engine.endTask();
    try testing.expect(!engine.isQuarantined(block.ptr));
    try testing.expectEqual(stacked_before + 1, cache.counts[0][class]);
    const top = @as(usize, cache.slots[0][class][cache.counts[0][class] - 1]) * 16;
    try testing.expectEqual(@intFromPtr(block.ptr), cache.window_base + top);

    // The cache's reissue checks the poison: a write after the free is caught.
    const stale: [*]u8 = @ptrCast(block.ptr);
    stale[7] = 0x55;
    engine.checks = .report;
    const reused = try allocator.alloc(usize, 16);
    try testing.expectEqual(@as(?heap.Violation, .write_after_free), engine.takeViolation());
    engine.checks = .panic;
    allocator.free(reused);
}

test "R1: an eviction past the bug-finding cap recycles into the window cache too" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try bugFindingGeneralEngine(&scope);
    const cache = try engine.attachAgent();
    defer engine.detachAgent(cache);
    const allocator = cache.allocator();
    const class = heap.GeneralClasses.of(2048);

    engine.beginTask();
    defer engine.endTask();
    // 2 KiB blocks past the 8 MiB cap: the quarantine evicts at random, and
    // each victim goes to the cache's stack (spilling half to its span when
    // the stack is full), as production's does.
    const over = heap.Config.bug_finding_quarantine_cap / 2048 + 64;
    for (0..over) |_| {
        const blk = try allocator.alloc(usize, 256);
        allocator.free(blk);
    }
    const stats = engine.stats();
    try testing.expect(stats.quarantine_bytes <= heap.Config.bug_finding_quarantine_cap);
    try testing.expect(stats.quarantine_total_evicted > 0);
    // Every block the quarantine holds is the window cache's (M8-1): what
    // the cache holds is its stacks plus those, and nothing else.
    var stacked: usize = 0;
    for (cache.counts[0]) |n| stacked += n;
    try testing.expectEqual(stats.quarantine_blocks, cache.held[0].load(.monotonic) - stacked);
    try testing.expect(cache.counts[0][class] > 0);
}

test "R2: in the bug-finding heap a released State block goes to its bucket's magazine, as in production" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try bugFindingEngine(&scope);

    // Outside a task: released at once, into the magazine.
    const low = try scope.arena.create(EventState);
    const high = try scope.arena.create(EventState);
    scope.arena.destroy(EventState, low);
    try testing.expect(engine.inMagazine(low));

    // Inside a task: held, then the purge releases it into the magazine.
    engine.beginTask();
    scope.arena.destroy(EventState, high);
    try testing.expect(engine.isQuarantined(high));
    try testing.expect(!engine.inMagazine(high));
    engine.endTask();
    try testing.expect(engine.inMagazine(high));

    // The magazine's reissue checks the poison: last in is first out, and a
    // write after its free is caught.
    const stale: [*]u8 = @ptrCast(high);
    stale[3] = 0x55;
    engine.checks = .report;
    const again = try scope.arena.create(EventState);
    try testing.expectEqual(@intFromPtr(high), @intFromPtr(again));
    try testing.expectEqual(@as(?heap.Violation, .write_after_free), engine.takeViolation());
    engine.checks = .panic;
    const other = try scope.arena.create(EventState);
    try testing.expectEqual(@intFromPtr(low), @intFromPtr(other));
    scope.arena.destroy(EventState, other);
    scope.arena.destroy(EventState, again);
}

test "R3: with the magazine live, a State span that empties above its bucket's current span is still made inaccessible" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try bugFindingEngine(&scope);

    // One block per span: 48 full spans, lowest address first.
    var blocks: [48]*BigState = undefined;
    for (&blocks) |*b| b.* = try scope.arena.create(BigState);
    const retired_before = engine.stats().objects.spans_retired;
    // The first `magazine_depth` releases fill the magazine; the next makes
    // its span the bucket's current; every one after it empties a span above
    // that and retires it.
    for (blocks) |b| scope.arena.destroy(BigState, b);
    const retired = engine.stats().objects.spans_retired - retired_before;
    try testing.expectEqual(blocks.len - heap.magazine_depth - 1, retired);
}

test "R3: general objects blocks that leave the quarantine through the window cache still let their spans retire" {
    var scope = BrowserScope.init(testing.allocator);
    defer scope.deinit();
    const engine = try bugFindingGeneralEngine(&scope);
    const cache = try engine.attachAgent();
    const allocator = cache.allocator();

    // 2 KiB blocks: 8 to a span, 16 spans.
    var blocks: [128][]usize = undefined;
    for (&blocks) |*b| b.* = try allocator.alloc(usize, 256);
    const retired_before = engine.stats().objects.spans_retired;
    engine.beginTask();
    for (blocks) |b| allocator.free(b);
    engine.endTask();
    // The agent's end flushes its cache: every block is back in its span.
    engine.detachAgent(cache);
    const s = engine.stats();
    try testing.expectEqual(@as(usize, 0), s.general_objects.live_blocks);
    try testing.expect(s.objects.spans_retired > retired_before);
}
