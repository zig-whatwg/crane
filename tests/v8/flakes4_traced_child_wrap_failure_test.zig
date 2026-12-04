//! A wrap whose wrapper cache insert ran out of memory, and the traced
//! child it was made for (lanes flakes4 and traceerr1, queues 85 and 90).
//!
//! template_registry.wrapInstanceAsV8Object marks the instance wrapped
//! (instance_lifecycle.markWrapped) before its cache insert can fail. When
//! the insert failed, it severed and disposed the wrapper it had made and
//! returned the error, but left the mark: the instance read "reachable from
//! script" for good with no engine object behind it, so no owner that frees
//! an unwrapped child (gc.releaseOwned, releaseFailedConstruction, a node's
//! teardown) could ever free it. The discard now marks the binding gone
//! when it was the instance's last engine object (WrapperCache.discardedBind;
//! lane flakes4).
//!
//! engine.traceChild keeps an owner's child alive by an edge from the owner's
//! wrapper to the child's, and makes the child's wrapper to draw it - and it
//! swallowed that wrap's failure. Two outcomes, both seen from one cause:
//!
//! - an EAGER child, one no script reads before its owner ends (a Window's
//!   CustomElementRegistry from Window.setDocument, its Performance from the
//!   settings hook), was left alive with nothing to free it: the gate
//!   failures of tests/html/navigable_failed_commit_oom_test.zig ("the
//!   wrapper of a CustomElementRegistry / Performance was not cached:
//!   OutOfMemory", then one of each alive at the Browser's end);
//! - a LAZY child, which its getter hands to script (Window.barProp's
//!   BarProps), was wrapped again by the getter's own conversion, with no
//!   edge from its owner, so a collection freed it while the owner still
//!   pointed at it.
//!
//! engine.traceChildChecked reports the failure, with nothing bound, and the
//! owner frees the child it made and fails its step (lane traceerr1).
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

    /// The platform object `source` completes with (BORROWED: the
    /// completion's handle is released here).
    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return protocol.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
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

/// The standalone scope's live platform object slots.
fn liveSlots() usize {
    return runtime.BrowserScope.standalone().?.slab.stats().currently_allocated;
}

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

/// The owner keeps `child` through traceChildChecked while the realm cache's
/// inserts fail (`fail`), or with memory; then the page ends. An owner whose
/// edge failed frees the child it made, as every converted owner does (lane
/// traceerr1: engine.traceChildChecked's contract - on error nothing changed,
/// and the child is still unwrapped and unmarked). The live slots left over
/// from before the page opened.
fn eagerChildLeftOver(fail: bool) !isize {
    // The standalone scope whose slots are counted is the process start's.
    test_process.start();
    const before = liveSlots();
    {
        const page = try Page.open();
        defer page.close();
        // An owner script holds (wrapped): its edges hang from its wrapper.
        const owner = try page.instance("globalThis.owner = new Headers(); owner");
        // A child its owner made and keeps, which script has not seen.
        const child = try interfaces.Headers.init(testing.allocator, page.realm);
        var inserts: FailingInserts = undefined;
        if (fail) inserts.start(page);
        const traced = protocol.traceChildChecked(owner, child, .{ .name = "flakes4-child" });
        if (fail) inserts.restore();
        if (traced) |_| {
            try testing.expect(!fail);
        } else |err| {
            // Reported, and nothing bound: the owner frees what it made.
            try testing.expectEqual(error.OutOfMemory, err);
            try testing.expect(fail);
            try testing.expect(!protocol.hasWrapper(child));
            runtime.gc.releaseOwned(child);
        }
        try page.eval("delete globalThis.owner; 'ok'");
        try page.collect();
    }
    return @as(isize, @intCast(liveSlots())) - @as(isize, @intCast(before));
}

test "an eager traced child whose wrap ran out of memory is not left alive when its owner's page ends" {
    // The control: with memory, the owner, its child and the page all go.
    try testing.expectEqual(@as(isize, 0), try eagerChildLeftOver(false));
    // The insert fails: nothing may be left alive that nothing can free.
    try testing.expectEqual(@as(isize, 0), try eagerChildLeftOver(true));
}

test "a lazy traced child (a Window's BarProp) whose first wrap ran out of memory stays its Window's through a collection" {
    const page = try Page.open();
    defer page.close();

    // The first read makes the BarProp and traces it from the Window
    // (Window.barProp -> engine.traceChild); every insert fails, so the
    // getter throws.
    var inserts: FailingInserts = undefined;
    inserts.start(page);
    page.eval("globalThis.firstRead = 'none'; try { locationbar; firstRead = 'returned'; } catch (e) { firstRead = 'threw'; } 'ok'") catch |err| {
        inserts.restore();
        return err;
    };
    inserts.restore();

    // With memory, the Window answers its BarProp ([SameObject]).
    const bar = try page.instance("locationbar");
    const generation = runtime.SlabAllocator.generationOf(bar);
    try testing.expect(generation != runtime.SlabAllocator.dead_generation);

    // Script holds no reference to it now. The Window keeps it for its own
    // life (HTML 7.2.2.2: the same BarProp object every time; Blink's
    // LocalDOMWindow::Trace visits each BarProp member), so a collection
    // must not free it.
    try page.collect();
    if (runtime.SlabAllocator.generationOf(bar) != generation)
        std.debug.print("the Window's BarProp was freed by a collection while the Window still holds it\n", .{});
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(bar));
    const again = try page.instance("locationbar");
    try testing.expect(again == bar);
}
