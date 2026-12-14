//! A Profile's heap writes only the buckets a Profile uses (GH #413, lane
//! conc1 #413-4, [rulings conc1-77, conc1-78, conc1-79]).
//!
//! A heap's engine state is the bucket arrays of its four partitions, about
//! 2,600 buckets. A Browser's heap uses them all. A Profile's state goes
//! through the general allocator alone - the objects partition's general
//! buckets and the bytes partition's - until the Profile hosts a worker,
//! whose realm needs the objects partition's State and Instance buckets; it
//! never makes a node. Committing a page costs nothing until it is written,
//! so a Profile's heap ("a general heap", BrowserScope.general_heap) leaves
//! the pages that lie wholly inside its node, satellite and State bucket
//! arrays uncommitted - a read of one faults, never takes zeroed memory for
//! a live bucket - and writes its State and Instance buckets at one cold
//! point, when it first hosts a worker realm (`Engine.hostRealms`, from the
//! worker's start).

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const BrowserScope = runtime.BrowserScope;
const heap = runtime.heap;

fn engineOf(scope: *BrowserScope) !*heap.Engine {
    const engine = try scope.heapEngine();
    if (!engine.heap.general_pools) return error.SkipZigTest;
    return engine;
}

fn countLine(count: *usize, _: heap.LeakLine) void {
    count.* += 1;
}

fn countClass(count: *usize, _: heap.ClassStats) void {
    count.* += 1;
}

test "a Profile's heap commits none of the pages a Profile never uses: a Browser heap's committed bytes less its node, satellite and State buckets' pages" {
    var browser = BrowserScope.init(testing.allocator);
    defer browser.deinit();
    const browser_engine = try engineOf(&browser);
    var profile = BrowserScope.init(testing.allocator);
    defer profile.deinit();
    profile.general_heap = true;
    const profile_engine = try engineOf(&profile);

    // The pages wholly inside the arrays a Profile does not use - on a
    // 16 KiB page as on a 4 KiB one, well over 128 KiB of the state.
    const unused = heap.Engine.generalHeapUnusedBytes(browser_engine.page);
    try testing.expect(unused >= 128 * 1024);
    try testing.expectEqual(browser_engine.heap.committed_bytes - unused, profile_engine.heap.committed_bytes);
    try testing.expect(!profile_engine.realmsHosted());
    try testing.expect(browser_engine.realmsHosted());

    // Its general blocks are a Browser heap's.
    const text = try profile_engine.allocGeneral(.bytes, 200, 1, @returnAddress());
    defer profile_engine.freeGeneral(text, 200, 1);
    const record = try profile_engine.allocGeneral(.objects, 48, 8, @returnAddress());
    defer profile_engine.freeGeneral(record, 48, 8);
    try testing.expectEqual(heap.PartitionId.objects, profile_engine.partitionOf(record).?);

    // Every pass over the partitions reads none of the uncommitted pages
    // (a read would fault): idle decommit, pressure, the purge, the
    // figures, the leak report and the iterators.
    profile_engine.purge();
    _ = profile_engine.decommitAged(0, 0, std.math.maxInt(usize));
    _ = profile_engine.relievePressure();
    _ = profile_engine.stats();
    var lines: usize = 0;
    _ = profile_engine.leakReport(&lines, countLine);
    try testing.expect(lines >= 1);
    var classes: usize = 0;
    inline for (.{ heap.PartitionId.node, heap.PartitionId.satellite, heap.PartitionId.objects, heap.PartitionId.bytes }) |pid| profile_engine.classStats(pid, &classes, countClass);
    var slots = profile_engine.instanceSlots();
    try testing.expect(slots.next() == null);
    var spans = profile_engine.nodeSpans();
    try testing.expect(spans.next() == null);
}

test "a Profile's heap writes its State and Instance buckets at the cold point, once: a worker realm's Instance and State blocks then come from it" {
    var profile = BrowserScope.init(testing.allocator);
    defer profile.deinit();
    profile.general_heap = true;
    const engine = try engineOf(&profile);
    const before = engine.heap.committed_bytes;

    try engine.hostRealms();
    try testing.expect(engine.realmsHosted());
    const after = engine.heap.committed_bytes;
    try testing.expect(after > before);
    // Once: a second worker's start writes nothing more.
    try engine.hostRealms();
    try testing.expectEqual(after, engine.heap.committed_bytes);

    const blocks = try engine.allocInstanceWith(.objects, 96, 8, null, @returnAddress());
    engine.freeInstanceWith(blocks.slot, blocks.state, 96, 8);
    const state = try engine.alloc(.objects, 200, 8, null, @returnAddress());
    engine.free(state, 200, 8);
    var slots = engine.instanceSlots();
    _ = slots.next();
}

test "a Browser's heap hosts realms from its start: the cold point is one load there" {
    var browser = BrowserScope.init(testing.allocator);
    defer browser.deinit();
    const engine = try engineOf(&browser);
    const committed = engine.heap.committed_bytes;
    try engine.hostRealms();
    try testing.expectEqual(committed, engine.heap.committed_bytes);
}

/// A test's failure at the cold point (Engine.realm_hook): fails the next
/// call, once.
const FailOnce = struct {
    failed: bool = false,

    fn call(context: *anyopaque) bool {
        const self: *FailOnce = @ptrCast(@alignCast(context));
        if (self.failed) return true;
        self.failed = true;
        return false;
    }
};

test "the cold point out of memory changes nothing: the State buckets stay unwritten and uncommitted, and the next call writes them" {
    var profile = BrowserScope.init(testing.allocator);
    defer profile.deinit();
    profile.general_heap = true;
    const engine = try engineOf(&profile);
    const before = engine.heap.committed_bytes;
    var fail: FailOnce = .{};
    engine.realm_hook = .{ .context = &fail, .call = FailOnce.call };
    try testing.expectError(error.OutOfMemory, engine.hostRealms());
    try testing.expect(!engine.realmsHosted());
    try testing.expectEqual(before, engine.heap.committed_bytes);
    try engine.hostRealms();
    try testing.expect(engine.realmsHosted());
    engine.realm_hook = null;
}
