//! The wrapper cache's map after a burst of wrappers, and inside a make-and-drop loop (lane retain1,
//! queue 87; wrapper_cache.zig `shrinkMapIfSparse`).
//!
//! The realm's cache keeps one slot (17 bytes) per live non-node wrapper. A page that once held 26,214
//! of them at once - the perf suite's dom.event-ctor row does, between two young collections - grew
//! its map to 65,536 slots, and the map never came below them: 1.1 MB, every page of it written (lane
//! retain1, 2026-12-01: mincore 1,104 KiB resident of the 1,114,136-byte block on chat2 and server1,
//! the same under libc's malloc), 6-7% of the attributes page's steady footprint. Blink keeps no map
//! for the main world at all (the wrapper is a field of the ScriptWrappable), and WTF::HashTable and
//! V8's ObjectHashTable shrink down to 8 and 16 slots. A floor of 256 slots cost 2.1% instructions on
//! dom.event-ctor: a make-and-drop loop's map emptied at each young collection and was rebuilt, then
//! regrown. So the map comes down once a whole collection epoch held no burst, and a loop - every
//! epoch of which holds one - never rebuilds it.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");
const ffi = @import("v8").ffi;
const WrapperCache = @import("v8").WrapperCache;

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
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &test_process.no_hooks, .host = null, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://retain1.test",
            .global_this = .new_window_proxy,
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    fn isolate(self: Page) *ffi.Isolate {
        // The adapter's Agent is the isolate (protocol.zig isolateOf).
        return @ptrCast(@alignCast(self.agent));
    }

    fn enter(self: Page) bool {
        const entered = ffi.v8_Isolate_GetCurrent() != self.isolate();
        if (entered) ffi.v8_Isolate_Enter(self.isolate());
        return entered;
    }

    fn leave(self: Page, entered: bool) void {
        if (entered) ffi.v8_Isolate_Exit(self.isolate());
    }

    fn run(self: Page, source: []const u8) !void {
        var reports: Reports = .{};
        const got = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        got.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
    }

    /// Two requested full collections; a forced collection's return runs the finalizers it queued.
    fn fullGC(self: Page) void {
        const entered = self.enter();
        defer self.leave(entered);
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate());
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate());
    }

    fn minorCollections(self: Page) u64 {
        const entered = self.enter();
        defer self.leave(entered);
        return ffi.v8_Debug_MinorGCCount(self.isolate());
    }

    fn cache(self: Page) !*WrapperCache {
        return @ptrCast(@alignCast(self.realm.getV8WrapperCacheStorage() orelse return error.NoCache));
    }
};

test "the map comes down after a burst of wrappers once the page goes on, below the 65,536 slots it once kept" {
    const page = try Page.open();
    defer page.close();
    const cache = try page.cache();
    // 30,000 Events alive at once: past 32,768 slots' load, so the map takes 65,536.
    try page.run("globalThis.keep = []; for (let i = 0; i < 30000; i++) keep.push(new Event('x')); 0");
    const peak = cache.cache.capacity();
    try testing.expect(cache.cache.count() >= 30000 and peak >= 65536);
    // The burst is dropped and collected: the epoch that ends held it, so nothing is rebuilt yet.
    try page.run("globalThis.keep = null; 0");
    page.fullGC();
    // The page goes on - a few wrappers made and dropped, a collection - with no burst in sight.
    try page.run("for (let i = 0; i < 16; i++) void new Event('y'); 0");
    page.fullGC();
    const after = cache.cache.capacity();
    std.debug.print("the map: {d} slots with the burst alive, {d} after it ({d} entries)\n", .{ peak, after, cache.cache.count() });
    try testing.expect(cache.cache.count() < 64);
    try testing.expect(after <= 1024);
    // The wrappers the realm still has are found by their records.
    try page.run("if (!(new Event('z') instanceof Event)) throw new Error('no Event'); 0");
}

test "a make-and-drop loop does not rebuild its map at each young collection" {
    const page = try Page.open();
    defer page.close();
    const cache = try page.cache();
    // Warm: whatever the realm makes once, and the map grown to the loop's burst.
    try page.run("for (let i = 0; i < 60000; i++) void new Event('x'); 0");
    const shrinks_before = cache.map_shrinks;
    const minor_before = page.minorCollections();
    // One task making and dropping Events: every young collection inside it takes the burst made since
    // the one before, and the records go back at the binding's return into script (the agent's safe
    // point), where the map is asked whether to shrink.
    try page.run("for (let i = 0; i < 400000; i++) void new Event('x'); 0");
    const minors = page.minorCollections() - minor_before;
    const shrinks = cache.map_shrinks - shrinks_before;
    std.debug.print("the loop: {d} young collections, {d} map rebuilds, {d} slots\n", .{ minors, shrinks, cache.cache.capacity() });
    try testing.expect(minors >= 4);
    try testing.expectEqual(@as(u32, 0), shrinks);
}
