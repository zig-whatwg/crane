//! An owner that cannot be registered for its unwrapped traced values fails
//! the keep (lane rc10; rc9's leftover "OOM swallowed in
//! noteUnwrappedTracedOwner").
//!
//! engine.keepValueTracedFor keeps a value as a TracedHold its owner traces
//! and, while the owner has no wrapper, registers the owner in its realm's
//! wrapper cache so full collections trace it (lane rc9). The registration's
//! map insert swallowed an allocation failure: the keep reported success,
//! and the next full collection emptied the hold of a value its owner was
//! promised - a MessageEvent's data, say, read as undefined by its listener.
//! The failure now reaches the caller, and the hold it made is released.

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

    /// The completion of `source`, OWNED.
    fn evaluate(self: Page, source: []const u8) !protocol.Owned {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        try testing.expectEqual(@as(usize, 0), reports.count);
        return held;
    }

    fn cache(self: Page) *v8.wrapper_cache_mod.WrapperCache {
        return @ptrCast(@alignCast(self.realm.getV8WrapperCacheStorage().?));
    }
};

/// The agent's live traced holds (its hold slab's cells in use).
fn liveHolds() u64 {
    var live: u64 = 0;
    v8.ffi.v8_test_TracedHolds_Stats(v8.ffi.v8_Isolate_GetCurrent().?, &live, null, null);
    return live;
}

test "a keep whose unwrapped owner cannot be registered fails with OutOfMemory and keeps nothing" {
    const page = try Page.open();
    defer page.close();
    // An owner script has not seen: no wrapper, so the keep must register it.
    const headers = try interfaces.Headers.init(testing.allocator, page.realm);
    defer runtime.Instance.deinit(headers);
    try testing.expect(!protocol.hasWrapper(headers));
    const value = try page.evaluate("({ kept: true })");
    defer value.release();

    const before = liveHolds();
    const cache = page.cache();
    // The registration's map insert is the cache's first allocation here: on
    // an empty map it must allocate (the realm's own map, which may have room
    // already, is set aside for the attempt and put back after it).
    const map = cache.unwrapped_traced_owners;
    cache.unwrapped_traced_owners = .empty;
    var failing = std.testing.FailingAllocator.init(cache.allocator, .{ .fail_index = 0 });
    const saved = cache.allocator;
    cache.allocator = failing.allocator();
    const result = protocol.keepValueTracedFor(headers, page.realm, value.value);
    cache.allocator = saved;
    try testing.expectEqual(@as(usize, 0), cache.unwrapped_traced_owners.count());
    cache.unwrapped_traced_owners.deinit(cache.allocator);
    cache.unwrapped_traced_owners = map;

    if (result) |hold| {
        hold.release();
        std.debug.print("the keep succeeded although its owner could not be registered\n", .{});
        return error.TestUnexpectedResult;
    } else |err| try testing.expectEqual(error.OutOfMemory, err);
    // The hold made before the registration failed is released.
    try testing.expectEqual(before, liveHolds());

    // With memory the same keep registers its owner, and holds the value.
    const hold = try protocol.keepValueTracedFor(headers, page.realm, value.value);
    defer hold.release();
    try testing.expectEqual(before + 1, liveHolds());
    try testing.expect(!hold.isEmpty());
    protocol.forgetUnwrappedTracedOwner(headers);
}
