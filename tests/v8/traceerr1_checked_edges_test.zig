//! The edge and keep operations that report their failure (lane traceerr1,
//! queue 90; rulings traceerr1-1, -2, -3): engine.traceChildChecked,
//! traceValueChecked and keepPlatformObjectAliveChecked.
//!
//! What can fail on these paths is Crane's own bookkeeping - the child's
//! wrapper cache record, the table a keep taken before a wrapper waits in -
//! and each operation reports it, with nothing changed: no edge drawn, no
//! keep taken, a child that had no wrapper still has none. The void forms
//! dropped it, and their owners went on as if kept: an eager child left
//! alive, a lazy one handed to script with no edge (flakes4's reds in
//! tests/v8/flakes4_traced_child_wrap_failure_test.zig), and a keep a later
//! release ended for nobody - or for another owner.
//!
//! The cache's inserts are made to fail as
//! tests/v8/flakes4_traced_child_wrap_failure_test.zig does them: every
//! allocation of the realm cache's allocator, its free records set aside.
//! The keep class's red through a real caller (a constructor's keep) is
//! tests/v8/traceerr1_constructor_keep_test.zig.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open() !Page {
        test_process.start();
        const no_hooks: protocol.HostHooks = .{};
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    fn eval(self: Page, source: []const u8) !void {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
    }

    /// The platform object `source` completes with (BORROWED), or null when
    /// it completes with something else.
    fn instance(self: Page, source: []const u8) !?*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(self.realm, held.value);
    }

    /// Two full collections, as the realm's script would ask for them.
    fn collect(self: Page) !void {
        const Collect = struct {
            fn steps(data: ?*anyopaque) void {
                protocol.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
            }
        };
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
        try protocol.runInRealm(self.realm, Collect.steps, self.agent);
    }

    fn cache(self: Page) *v8.wrapper_cache_mod.WrapperCache {
        return @ptrCast(@alignCast(self.realm.getV8WrapperCacheStorage().?));
    }
};

/// The realm cache's inserts fail until `restore`: its allocator fails every
/// allocation, and its free records are set aside so an insert must
/// allocate a chunk.
const FailingInserts = struct {
    cache: *v8.wrapper_cache_mod.WrapperCache,
    failing: std.testing.FailingAllocator,
    saved: std.mem.Allocator,
    spare: bool,

    fn start(self: *FailingInserts, page: Page) void {
        self.startAt(page, 0);
    }

    /// The cache's allocations before the `index`th succeed; that one and
    /// every later one fail.
    fn startAt(self: *FailingInserts, page: Page, index: usize) void {
        self.cache = page.cache();
        self.saved = self.cache.allocator;
        self.failing = std.testing.FailingAllocator.init(self.saved, .{ .fail_index = index });
        self.cache.allocator = self.failing.allocator();
        self.spare = self.cache.takeFreeRecordsForTest();
    }

    fn restore(self: *FailingInserts) void {
        self.cache.allocator = self.saved;
        self.cache.giveFreeRecordsForTest(self.spare);
    }
};

test "traceChildChecked reports a child whose wrap ran out of memory, and draws nothing" {
    const page = try Page.open();
    defer page.close();
    // An owner script holds (wrapped): its edges hang from its wrapper.
    const owner = (try page.instance("globalThis.owner = new Headers(); owner")).?;
    const child = try interfaces.Headers.init(testing.allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const failed = protocol.traceChildChecked(owner, child, .{ .name = "traceerr1-child" });
    inserts.restore();
    try testing.expectError(error.OutOfMemory, failed);
    // Nothing changed: the child is still unwrapped - its owner's to free -
    // and the slot holds no edge.
    try testing.expect(!protocol.hasWrapper(child));
    if (protocol.tracedValue(owner, .{ .name = "traceerr1-child" })) |drawn| {
        drawn.release();
        return error.TestUnexpectedResult;
    }

    // With memory, the same call draws the edge, and the child's wrapper is
    // the owner's to keep from here.
    try protocol.traceChildChecked(owner, child, .{ .name = "traceerr1-child" });
    try testing.expect(protocol.hasWrapper(child));
    const generation = runtime.SlabAllocator.generationOf(child);
    try page.collect();
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(child));
}

test "traceChildChecked for an owner script has not seen: whichever allocation fails, no child is wrapped for an edge that was not kept" {
    const page = try Page.open();
    defer page.close();
    const slot: protocol.TracedSlot = .{ .name = "traceerr1-deferred" };
    // Each allocation of the realm cache in turn fails, until the call has
    // made every allocation it needs: the child's wrap (its cache record)
    // and the edge that waits for the owner's wrapper (the cache's deferred
    // edges). One that fails after the wrap had made a wrapper for a child
    // whose edge was never kept - its owner, told the edge failed, frees a
    // child that is not its own to free any more.
    var index: usize = 0;
    while (index < 32) : (index += 1) {
        const owner = try interfaces.Headers.init(testing.allocator, page.realm);
        const child = try interfaces.Headers.init(testing.allocator, page.realm);
        var inserts: FailingInserts = undefined;
        inserts.startAt(page, index);
        const traced = protocol.traceChildChecked(owner, child, slot);
        inserts.restore();
        if (traced) |_| {
            // Kept: the child's wrapper waits for its owner's.
            try testing.expect(protocol.hasWrapper(child));
            protocol.forgetTracedChild(owner, slot);
            runtime.gc.releaseOwned(owner);
            return;
        } else |err| {
            try testing.expectEqual(error.OutOfMemory, err);
            if (protocol.hasWrapper(child))
                std.debug.print("allocation {d} failed after the child was wrapped: its edge was not kept, and it has a wrapper\n", .{index});
            try testing.expect(!protocol.hasWrapper(child));
            runtime.gc.releaseOwned(child);
            runtime.gc.releaseOwned(owner);
        }
    }
    return error.TestUnexpectedResult;
}

test "traceValueChecked reports a platform object value whose wrap ran out of memory, and the slot keeps what it kept" {
    const page = try Page.open();
    defer page.close();
    const owner = (try page.instance("globalThis.owner = new Headers(); owner")).?;
    const slot: protocol.TracedSlot = .{ .name = "traceerr1-value" };
    try protocol.traceValueChecked(owner, runtime.JSValue.fromNumber(7), slot);
    const value = try interfaces.Headers.init(testing.allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const failed = protocol.traceValueChecked(owner, .{ .instance = value }, slot);
    inserts.restore();
    try testing.expectError(error.OutOfMemory, failed);
    try testing.expect(!protocol.hasWrapper(value));
    const kept = protocol.tracedValue(owner, slot) orelse return error.TestUnexpectedResult;
    defer kept.release();
    try testing.expect(protocol.sameValue(page.realm, kept.value, runtime.JSValue.fromNumber(7)));
    runtime.gc.releaseOwned(value);
}

test "keepPlatformObjectAliveChecked reports a keep its realm could not record, and takes none" {
    const page = try Page.open();
    defer page.close();
    // Not wrapped yet: the keep waits in the realm's table for the wrapper.
    const headers = try interfaces.Headers.init(testing.allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    const failed = protocol.keepPlatformObjectAliveChecked(headers);
    inserts.restore();
    try testing.expectError(error.OutOfMemory, failed);

    // No keep was taken: once wrapped and let go, a collection takes it.
    const generation = runtime.SlabAllocator.generationOf(headers);
    const held = try protocol.retainValue(page.realm, .{ .instance = headers });
    held.release();
    try page.collect();
    try testing.expect(runtime.SlabAllocator.generationOf(headers) != generation);
}

test "keepPlatformObjectAliveChecked, with memory, keeps the wrapper the instance gets until its release" {
    const page = try Page.open();
    defer page.close();
    const headers = try interfaces.Headers.init(testing.allocator, page.realm);
    try protocol.keepPlatformObjectAliveChecked(headers);
    const generation = runtime.SlabAllocator.generationOf(headers);
    const held = try protocol.retainValue(page.realm, .{ .instance = headers });
    held.release();
    try page.collect();
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(headers));
    protocol.releasePlatformObject(headers);
    try page.collect();
    try testing.expect(runtime.SlabAllocator.generationOf(headers) != generation);
}
