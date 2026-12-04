//! A constructor's keep that its realm could not record (lane traceerr1,
//! queue 90): the keep class's red, through a real caller.
//!
//! BroadcastChannel keeps itself while it can hear a message, from its
//! constructor - before the binding wraps `this`, so the keep waits in its
//! realm's table for the wrapper (WrapperCache.pending_before_wrap). That
//! insert could fail, and the void keep dropped the failure: the channel was
//! wrapped with no keep, and the first collection after script let it go
//! freed it while it could still hear a message (and, in a Browser, while
//! the channel registry named it). With the checked keep the construction
//! fails instead.
//!
//! The keep is made to fail once (`FailOnce`): the realm cache's allocator
//! fails its next allocation and serves the rest, so the wrap of `this`
//! that follows the constructor still succeeds.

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

/// The realm cache's allocator fails its next allocation, once, and serves
/// every later one: one bookkeeping step fails, and the rest go through.
const FailOnce = struct {
    cache: *v8.wrapper_cache_mod.WrapperCache,
    saved: std.mem.Allocator,
    failed: bool = false,

    fn start(self: *FailOnce, page: Page) void {
        self.* = .{ .cache = page.cache(), .saved = page.cache().allocator };
        self.cache.allocator = .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = remap, .free = free } };
    }

    fn restore(self: *FailOnce) void {
        self.cache.allocator = self.saved;
    }

    fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ra: usize) ?[*]u8 {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        if (!self.failed) {
            self.failed = true;
            return null;
        }
        return self.saved.rawAlloc(len, alignment, ra);
    }

    fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) bool {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        return self.saved.rawResize(memory, alignment, new_len, ra);
    }

    fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ra: usize) ?[*]u8 {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        return self.saved.rawRemap(memory, alignment, new_len, ra);
    }

    fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ra: usize) void {
        const self: *FailOnce = @ptrCast(@alignCast(ctx));
        self.saved.rawFree(memory, alignment, ra);
    }
};

test "a constructor's keep that its realm could not record fails the construction, never leaves the object to a collection" {
    const page = try Page.open();
    defer page.close();
    // The interface object made first, so the one failure below is the
    // constructor's keep: BroadcastChannel keeps itself before the binding
    // wraps `this` (a keep with no wrapper yet waits in the realm's table).
    try page.eval("BroadcastChannel; 'ok'");

    var once: FailOnce = undefined;
    once.start(page);
    page.eval("try { globalThis.channel = new BroadcastChannel('traceerr1'); } catch (e) { globalThis.channel = null; } 'ok'") catch |err| {
        once.restore();
        return err;
    };
    once.restore();
    try testing.expect(once.failed);

    // Reported (the constructor threw), or kept: a channel made without its
    // keep was freed by the next collection while it could still hear a
    // message.
    const channel = (try page.instance("globalThis.channel")) orelse return;
    const generation = runtime.SlabAllocator.generationOf(channel);
    try page.eval("delete globalThis.channel; 'ok'");
    try page.collect();
    if (runtime.SlabAllocator.generationOf(channel) != generation)
        std.debug.print("the BroadcastChannel its constructor kept was freed by a collection: the keep was never recorded\n", .{});
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(channel));
}
