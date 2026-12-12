//! A Browser's thread holds two caches once its Browser shares a Profile
//! (GH #413, lane conc1, [ruling conc1-58]): its window agent's, of its own
//! heap, and one of its Profile's heap, through which the Profile's state it
//! works on is allocated and freed with no lock. The window agent's
//! quarantine (allocator-hardening design 3.5) belongs to its own engine
//! (Engine.holds: the quarantine's thread, per engine), so an objects free
//! through the Profile's cache during a task neither enters the Browser
//! engine's quarantine nor moves its window cache, and the Browser engine's
//! quarantined blocks stay where they were.
//!
//! The general pools need the full rung; a smaller one (a sanitizer's
//! address map) keeps general memory on the host allocator and skips.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const BrowserScope = runtime.BrowserScope;
const heap = runtime.heap;

/// A heap as the bug-finding run's Browser has it (its quarantine on:
/// tests/runtime/hardfix2_bug_finding_quarantine_test.zig), with general
/// pools.
fn generalEngine(scope: *BrowserScope) !*heap.Engine {
    scope.arena.poison_freed = true;
    scope.arena.quarantine_freed = true;
    const engine = try scope.heapEngine();
    if (!engine.heap.general_pools) return error.SkipZigTest;
    return engine;
}

test "an objects free through a Profile engine's cache, on a thread whose Browser engine's quarantine holds blocks, moves neither engine's accounting for the other" {
    var browser_scope = BrowserScope.init(testing.allocator);
    defer browser_scope.deinit();
    var profile_scope = BrowserScope.init(testing.allocator);
    defer profile_scope.deinit();
    const browser_engine = try generalEngine(&browser_scope);
    const profile_engine = try generalEngine(&profile_scope);
    try testing.expect(browser_engine != profile_engine);

    // The Browser's window cache, then its Profile cache, on this one thread
    // (Browser.init's order).
    const window = try browser_engine.attachAgent();
    defer browser_engine.detachAgent(window);
    const profile_cache = try profile_engine.attachAgent();
    defer profile_engine.detachAgent(profile_cache);
    const class = heap.GeneralClasses.of(128);

    // A task of the Browser's window agent, its quarantine holding a block.
    browser_engine.beginTask();
    defer browser_engine.endTask();
    const quarantined = try window.allocator().alloc(usize, 16); // 128 B: a cached class
    window.allocator().free(quarantined);
    try testing.expect(browser_engine.isQuarantined(quarantined.ptr));
    const browser_quarantine = browser_engine.quarantine.count;
    const window_held = window.heldBlocks(0);
    const window_stacked = window.counts[0][class];

    // A Profile block made and freed through the Profile's cache.
    const memory = profile_cache.allocator();
    const block = try memory.alloc(usize, 16);
    const stacked_after_alloc = profile_cache.counts[0][class];
    memory.free(block);
    // The Profile engine: the block is back on its cache's stack, lock-free,
    // and in no quarantine - the Profile engine holds no task.
    try testing.expect(!profile_engine.isQuarantined(block.ptr));
    try testing.expectEqual(stacked_after_alloc + 1, profile_cache.counts[0][class]);
    // No quarantine entry is the Profile cache's (its held blocks are its
    // stacks alone, `heldBlocks`), and the Profile engine's is empty.
    try testing.expect(profile_engine.quarantine.window_cache.load(.monotonic) != profile_cache);
    try testing.expectEqual(@as(usize, 0), profile_engine.quarantine.count);
    // The Browser engine: its quarantine and its window cache as they were.
    try testing.expect(browser_engine.isQuarantined(quarantined.ptr));
    try testing.expectEqual(browser_quarantine, browser_engine.quarantine.count);
    try testing.expectEqual(window_held, window.heldBlocks(0));
    try testing.expectEqual(window_stacked, window.counts[0][class]);
}
