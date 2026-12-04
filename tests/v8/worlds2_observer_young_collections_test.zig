//! A MutationObserver script no longer names, kept only by the node it
//! observes, across young-generation collections (lane worlds2, queue 180,
//! GitHub #112).
//!
//! DOM 4.3: a node's registered observer list holds its observers - an
//! observer lives while a node it observes does. Blink: the node's
//! NodeMutationObserverData registry_ holds Member<MutationObserver
//! Registration>, whose Trace visits observer_; MutationObserver::Trace
//! visits its delegate_ - the callback (core/dom/node_rare_data.h,
//! mutation_observer_registration.cc, mutation_observer.cc; chromium
//! 58b238199b93, BSD-3: read for the design). No wrapper is on that path, so a
//! minor collection that drops an unmodified wrapper frees nothing.
//!
//! Crane traces the registration's observer from the walk where it visits
//! the node (dom.wrapper_tracing.traceNodeValues -> engine.traceWrapperOf),
//! which runs in a FULL collection's marking only. These tests run real
//! scavenges between observe() and the full collection, and probe which
//! link breaks before the full collection runs: the observer (its instance
//! still the one the registration names, by generation) and the node's
//! wrapper (its slot).

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const engine = @import("engine");
const interfaces = @import("interfaces");
const dom = @import("dom");

const DeferredTeardown = runtime.gc.DeferredTeardown;

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
        std.debug.print("reported: {s}\n", .{info.message});
    }

    fn reporter(self: *Reports) engine.Reporter {
        return .{ .report = report, .host = self };
    }
};

/// A page whose platform objects are made in a BrowserScope of the test's
/// own: a leak this file looks for stays in that scope, which counts its
/// heap blocks at its end (`heap_leak_count_out`).
const Page = struct {
    scope: *runtime.BrowserScope,
    agent: *engine.Agent,
    realm: runtime.Context,
    queue: *DeferredTeardown,

    fn open(queue: *DeferredTeardown, leaked_heap_blocks: *usize) !Page {
        test_process.start();
        const scope = try std.heap.c_allocator.create(runtime.BrowserScope);
        errdefer std.heap.c_allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(std.heap.c_allocator);
        scope.heap_leak_count_out = leaked_heap_blocks;
        errdefer scope.deinit();
        const agent = try engine.createAgent(.{
            .can_block = false,
            .from_snapshot = false,
            .hooks = &test_process.no_hooks,
            .host = null,
            .deferred_teardown = queue,
        });
        errdefer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .browser_scope = scope,
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .scope = scope, .agent = agent, .realm = realm, .queue = queue };
    }

    fn close(self: Page) void {
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
        self.scope.deinit();
        std.heap.c_allocator.destroy(self.scope);
    }

    fn isolate(self: Page) *ffi.Isolate {
        return @ptrCast(@alignCast(self.agent));
    }

    /// `source` evaluated, completing with `expected`.
    fn expect(self: Page, source: []const u8, expected: []const u8) !void {
        var reports: Reports = .{};
        const got = try engine.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, reports.reporter());
        defer testing.allocator.free(got);
        try testing.expectEqual(@as(usize, 0), reports.count);
        try testing.expectEqualStrings(expected, got);
    }

    /// The platform object `source` completes with (BORROWED).
    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try engine.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return engine.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
    }

    fn enter(self: Page) bool {
        const entered = ffi.v8_Isolate_GetCurrent() != self.isolate();
        if (entered) ffi.v8_Isolate_Enter(self.isolate());
        return entered;
    }

    fn leave(self: Page, entered: bool) void {
        if (entered) ffi.v8_Isolate_Exit(self.isolate());
    }

    /// `n` real scavenges (counted), then the teardowns they queued.
    fn minorGC(self: Page, n: u32) !void {
        const entered = self.enter();
        defer self.leave(entered);
        const before = ffi.v8_Debug_MinorGCCount(self.isolate());
        ffi.v8_test_Isolate_MinorGC(self.isolate(), n);
        try testing.expect(ffi.v8_Debug_MinorGCCount(self.isolate()) >= before + n);
        while (ffi.v8_Platform_PumpMessageLoop(self.isolate())) {}
        self.queue.drainAll();
    }

    /// Two full collections, then the teardowns they queued.
    fn fullGC(self: Page) !void {
        try engine.performMicrotaskCheckpoint(self.agent);
        const Collect = struct {
            fn steps(data: ?*anyopaque) void {
                engine.requestGarbageCollection(@ptrCast(@alignCast(data.?)));
            }
        };
        try engine.runInRealm(self.realm, Collect.steps, self.agent);
        try engine.runInRealm(self.realm, Collect.steps, self.agent);
        self.queue.drainAll();
    }
};

/// The observer `node`'s registered observer list names first, if it is
/// still that observer (its slot's generation is the registration's).
fn registeredObserverAlive(node: *runtime.Instance) bool {
    const base = dom.instance_bridge.getNodeBase(node) orelse return false;
    var observers = base.registeredObservers();
    const registered = observers.next() orelse return false;
    const opaque_observer = dom.handles.mutationObserverToAnyopaque(registered.observer) orelse return false;
    const observer: *runtime.Instance = @ptrCast(@alignCast(opaque_observer));
    if (runtime.SlabAllocator.generationOf(observer) != registered.observer_generation) return false;
    return !runtime.instance_lifecycle.isCleanupStarted(observer);
}

/// A document of the script's own, kept by `globalThis.d`, its element `e`
/// observed by a MutationObserver no script names (made and dropped inside
/// a function). `e` is connected: its root is `d`.
const observe_unreferenced =
    \\globalThis.seen = [];
    \\globalThis.d = new Document();
    \\d.appendChild(d.createElement('e'));
    \\(function () {
    \\  new MutationObserver((records) => { for (const r of records) seen.push(r.type + ':' + r.attributeName); })
    \\    .observe(d.documentElement, { attributes: true });
    \\})();
    \\'observing'
;

const mutate_and_read = "d.documentElement.setAttribute('a', '1'); 'mutated'";

test "a MutationObserver no script names, observing a connected element, still delivers its records after scavenges and a full collection" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&queue, &leaked_heap_blocks);
        defer page.close();
        try page.expect(observe_unreferenced, "observing");
        const element = try page.instance("d.documentElement");
        try testing.expect(registeredObserverAlive(element));
        try page.minorGC(4);
        // The probes, before any full collection.
        const observer_alive = registeredObserverAlive(element);
        const element_wrapped = engine.hasWrapper(element);
        if (!observer_alive or !element_wrapped) std.debug.print("worlds2 #112 probe after 4 scavenges: the registered observer {s}; the element's wrapper {s}\n", .{ if (observer_alive) "is alive" else "was FREED", if (element_wrapped) "is there" else "was DROPPED" });
        try page.fullGC();
        try page.expect(mutate_and_read, "mutated");
        try engine.performMicrotaskCheckpoint(page.agent);
        try page.expect("seen.join()", "attributes:a");
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "the same observer after a full collection alone still delivers its records (the case that never broke)" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&queue, &leaked_heap_blocks);
        defer page.close();
        try page.expect(observe_unreferenced, "observing");
        const element = try page.instance("d.documentElement");
        try page.fullGC();
        if (!registeredObserverAlive(element)) std.debug.print("worlds2 #112 probe after a full collection alone: the registered observer was FREED\n", .{});
        try page.expect(mutate_and_read, "mutated");
        try engine.performMicrotaskCheckpoint(page.agent);
        try page.expect("seen.join()", "attributes:a");
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "control: a MutationObserver script keeps delivers its records in this fixture, with no collection" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&queue, &leaked_heap_blocks);
        defer page.close();
        try page.expect(
            \\globalThis.seen = [];
            \\globalThis.d = new Document();
            \\d.appendChild(d.createElement('e'));
            \\globalThis.mo = new MutationObserver((records) => { for (const r of records) seen.push(r.type + ':' + r.attributeName); });
            \\mo.observe(d.documentElement, { attributes: true });
            \\'observing'
        , "observing");
        try page.expect(mutate_and_read, "mutated");
        try engine.performMicrotaskCheckpoint(page.agent);
        try page.expect("seen.join()", "attributes:a");
        try page.expect("mo.disconnect(); globalThis.mo = null; globalThis.d = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}

test "a disconnected MutationObserver no script names is freed by a full collection (no keep outlives its registrations)" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    var leaked_heap_blocks: usize = 0;
    {
        const page = try Page.open(&queue, &leaked_heap_blocks);
        defer page.close();
        try page.expect(
            \\globalThis.d = new Document();
            \\d.appendChild(d.createElement('e'));
            \\globalThis.mo = new MutationObserver(() => {});
            \\mo.observe(d.documentElement, { attributes: true });
            \\'observing'
        , "observing");
        const observer = try page.instance("mo");
        const generation = runtime.SlabAllocator.generationOf(observer);
        try page.minorGC(2);
        try page.expect("mo.disconnect(); globalThis.mo = null; 'dropped'", "dropped");
        try page.fullGC();
        try page.fullGC();
        try testing.expect(runtime.SlabAllocator.generationOf(observer) != generation or runtime.instance_lifecycle.isCleanupStarted(observer));
        try page.expect("globalThis.d = null; 'dropped'", "dropped");
    }
    try testing.expectEqual(@as(usize, 0), leaked_heap_blocks);
}
