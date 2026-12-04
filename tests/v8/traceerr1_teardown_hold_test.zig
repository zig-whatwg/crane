//! A collected object's teardown waits for the hold a native walk took,
//! even when the hold's list has no memory to list it (lane traceerr1, queue
//! 90's keep-side class).
//!
//! engine.holdTeardowns keeps every collected platform object of the agent
//! whole until the hold ends, so a walk over pointers to objects nothing
//! keeps alive (a document's live ranges) cannot find one freed under it.
//! The wrapper cache's finalizer lists a collected record on the agent's
//! holds (WrapperCache.TeardownHolds.wait) - an append that can fail - and on
//! failure it tore the object down at once, INSIDE the hold: the walk's next
//! step read freed memory. A record the list cannot take must wait some
//! other way: for its cache's end, which finalizes every record still
//! collected (WrapperCache.finalizePending) - a leak bounded by the realm,
//! never a free under the walk.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const v8 = @import("v8");
const ffi = v8.ffi;

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(r.allocator, r) catch null;
    }
};

const no_hooks: engine.HostHooks = .{};

/// An agent, a Window realm of it entered, and its wrapper cache.
const Page = struct {
    own: test_process.OwnRuntime,
    agent: *engine.Agent,
    realm: runtime.Context,
    isolate: *ffi.Isolate,
    cache: *v8.WrapperCache,

    fn open() !Page {
        test_process.start();
        const own = test_process.OwnRuntime.begin(testing.allocator);
        errdefer own.end();
        const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        errdefer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = testing.allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
        const storage = realm.getV8WrapperCacheStorage() orelse return error.NoWrapperCache;
        ffi.v8_Isolate_Enter(isolate);
        ffi.v8_Context_Enter(@ptrCast(realm.engine_ctx.?));
        return .{ .own = own, .agent = agent, .realm = realm, .isolate = isolate, .cache = @ptrCast(@alignCast(storage)) };
    }

    fn close(self: *Page) void {
        ffi.v8_Context_Exit(@ptrCast(self.realm.engine_ctx.?));
        ffi.v8_Isolate_Exit(self.isolate);
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
        self.own.end();
    }

    /// Give `instance` a wrapper the cache owns, as the binding leaves an
    /// object script has seen; nothing else holds it.
    fn wrap(self: *Page, instance: *runtime.Instance) !void {
        const wrapper = ffi.v8_Object_New(self.isolate) orelse return error.ObjectFailed;
        _ = try self.cache.set(instance, @ptrCast(wrapper), self.isolate);
    }

    /// A full collection: every first pass runs before it returns (and
    /// every second pass, unless a hold makes it wait).
    fn collect(self: *Page) void {
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate);
    }

    fn holds(self: *Page) *v8.wrapper_cache_mod.TeardownHolds {
        return v8.protocol_agents.teardownHoldsOf(self.isolate).?;
    }
};

test "a collected object whose record the hold's list could not take is not torn down inside the hold" {
    var page = try Page.open();
    defer page.close();

    const headers = try interfaces.Headers.init(testing.allocator, page.realm);
    try page.wrap(headers);
    const generation = runtime.SlabAllocator.generationOf(headers);

    {
        const hold = engine.holdTeardowns(page.realm);
        defer hold.release();
        // The list must allocate to take the record (the agent's first
        // hold: no capacity yet), and every allocation fails.
        const holds = page.holds();
        try testing.expectEqual(@as(usize, 0), holds.deferred.capacity);
        const saved = holds.allocator;
        var failing = std.testing.FailingAllocator.init(saved, .{ .fail_index = 0 });
        holds.allocator = failing.allocator();
        defer holds.allocator = saved;

        page.collect();
        page.collect();
        // Collected - out of the cache - and, the hold's promise, torn down
        // not yet: a walk still stepping through it reads a live object.
        try testing.expect(page.cache.get(headers) == null);
        if (runtime.SlabAllocator.generationOf(headers) != generation)
            std.debug.print("a collected object was torn down inside a teardown hold: its record could not be listed\n", .{});
        try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(headers));
    }
    // The hold over, the record still waits for its cache's end (it was on
    // no list): the realm's end below frees it, leak-free.
}
