//! A wrap whose wrapper cache insert ran out of memory (lane flakes4, queue
//! 85).
//!
//! template_registry.wrapInstanceAsV8Object marks the instance wrapped
//! (instance_lifecycle.markWrapped) before its cache insert can fail. When
//! the insert failed, it severed and disposed the wrapper it had made and
//! returned the error, but left the mark: the instance read "reachable from
//! script" for good with no engine object behind it, so no owner that frees
//! an unwrapped child (gc.releaseOwned, releaseFailedConstruction, a node's
//! teardown) could ever free it. The discard now marks the binding gone
//! when it was the instance's last engine object (WrapperCache.discardedBind).
//!
//! What that does not fix is queue 90 (traceerr1): engine.traceChild
//! swallows the failed wrap of the child it traces, so an eager child is
//! left owned by nothing (the CustomElementRegistry and Performance of
//! tests/html/navigable_failed_commit_oom_test.zig's gate failures) and a
//! lazy one - a Window's BarProp - is freed by a collection while its owner
//! still points at it. Its two red tests are on the branch
//! lane/flakes4-traceerr-red (this file at 58df25d66), which that lane
//! starts from; on main they would fail every gate.
//!
//! The insert is made to fail as tests/v8/wrap_cache_insert_failure_test.zig
//! does: the realm cache's allocator fails, and its free records are set
//! aside, so the insert must ask for a chunk.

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
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null });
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

    /// The platform object `source` completes with (BORROWED: the
    /// completion's handle is released here).
    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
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
        self.cache = page.cache();
        self.saved = self.cache.allocator;
        self.failing = std.testing.FailingAllocator.init(self.saved, .{ .fail_index = 0 });
        self.cache.allocator = self.failing.allocator();
        self.spare = self.cache.takeFreeRecordsForTest();
    }

    fn restore(self: *FailingInserts) void {
        self.cache.allocator = self.saved;
        self.cache.giveFreeRecordsForTest(self.spare);
    }
};

const Attempt = struct {
    instance: *runtime.Instance,
    realm: runtime.Context,
    result: ?anyerror = null,

    fn steps(data: ?*anyopaque) void {
        const self: *Attempt = @ptrCast(@alignCast(data.?));
        const isolate: *v8.ffi.Isolate = v8.ffi.v8_Isolate_GetCurrent().?;
        const context: *v8.ffi.Context = @ptrCast(@alignCast(self.realm.engine_ctx.?));
        if (v8.template_registry.wrapInstanceAsV8Object(self.instance, "Headers", isolate, context)) |_| {} else |err| self.result = err;
    }
};

test "a wrap whose cache insert fails leaves no mark that an engine object reaches its instance" {
    const page = try Page.open();
    defer page.close();
    const headers = try interfaces.Headers.init(testing.allocator, page.realm);

    var inserts: FailingInserts = undefined;
    inserts.start(page);
    var attempt: Attempt = .{ .instance = headers, .realm = page.realm };
    protocol.runInRealm(page.realm, Attempt.steps, &attempt) catch |err| {
        inserts.restore();
        return err;
    };
    inserts.restore();
    try testing.expectEqual(@as(?anyerror, error.OutOfMemory), attempt.result);
    try testing.expect(!protocol.hasWrapper(headers));
    // The wrapper made for it was severed and disposed: no engine object
    // reaches the instance, and the protocol's mark says so
    // (engine_protocol.zig `wrap_tracking`: an instance without a live mark
    // is unreachable from script; instance_lifecycle.provablyUnwrapped) - or
    // no owner may ever free it.
    try testing.expect(runtime.instance_lifecycle.provablyUnwrapped(true, headers));

    // With memory, it wraps, and its wrapper owns it from here (the realm's
    // end frees it).
    const held = try protocol.retainValue(page.realm, .{ .instance = headers });
    held.release();
    try testing.expect(protocol.hasWrapper(headers));
}

test "a discarded bind leaves the mark of an instance another wrapper still reaches" {
    const page = try Page.open();
    defer page.close();
    // Wrapped in this realm: its wrapper reaches it.
    const headers = try page.instance("globalThis.kept = new Headers(); kept");
    try testing.expect(!runtime.instance_lifecycle.provablyUnwrapped(true, headers));
    // A second wrap's object discarded (an insert that failed after another
    // wrap won) is not the instance's last: the mark stays.
    page.cache().discardedBind(headers);
    try testing.expect(!runtime.instance_lifecycle.provablyUnwrapped(true, headers));
}

test "a discarded bind never marks a realm's own Window gone" {
    const page = try Page.open();
    defer page.close();
    // The realm's global object is its Window's engine object for the
    // realm's whole life (realm_global.zig marks it); its realm's end frees
    // it, never a wrapper's.
    const window = try page.instance("window");
    try testing.expect(!runtime.instance_lifecycle.provablyUnwrapped(true, window));
    page.cache().discardedBind(window);
    try testing.expect(!runtime.instance_lifecycle.provablyUnwrapped(true, window));
}
