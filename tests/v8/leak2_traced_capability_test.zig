//! A pending promise capability and an iterator record kept TRACED by their
//! owner (lane leak2, queue 34 batch 2, ruling leak2-2):
//! engine.keepPromiseCapabilityTraced / tracePromiseCapability /
//! keepPromiseCapabilityStrong and keepIteratorRecordTraced /
//! traceIteratorRecord, read through engine.capabilityPromise (ruling
//! leak2-3). Blink keeps a pending promise's resolver as a traced member of
//! its owner (ScriptPromiseResolverBase::Trace visits resolver_), so a
//! promise whose reactions reach the owner goes with it - never a root.
//!
//! These pin the two halves the streams owners rely on:
//! - a traced hold is a root for NOTHING in a full collection: one no owner
//!   traced reads empty afterwards - even while script holds the promise -
//!   and settling it then does nothing (so a Deferred that leaves its
//!   owner's traced set before it settles must be made strong first: the
//!   window keepPromiseCapabilityStrong closes);
//! - made strong again, the capability survives the same collection and its
//!   settle reaches script;
//! and an iterator record no owner traced is emptied the same way, its
//! operations failing rather than reading freed handles.
//! The owner here is an AbortController, which traces neither - a hook that
//! does is the streams owners' (tests/html/leak2_streams_value_cycles_test.zig
//! pins that they keep what they trace).

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const engine = @import("engine");
const interfaces = @import("interfaces");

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

const Page = struct {
    agent: *engine.Agent,
    realm: runtime.Context,
    queue: *DeferredTeardown,

    fn open(queue: *DeferredTeardown) !Page {
        test_process.start();
        const agent = try engine.createAgent(.{
            .can_block = false,
            .from_snapshot = false,
            .hooks = &test_process.no_hooks,
            .host = null,
            .deferred_teardown = queue,
            .allocator = std.heap.c_allocator,
        });
        errdefer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm, .queue = queue };
    }

    fn close(self: Page) void {
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
    }

    fn isolate(self: Page) *ffi.Isolate {
        return @ptrCast(@alignCast(self.agent));
    }

    /// `source`'s completion, OWNED.
    fn evaluate(self: Page, source: []const u8) !engine.Owned {
        var reports: Reports = .{};
        const value = try engine.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        try testing.expectEqual(@as(usize, 0), reports.count);
        return value;
    }

    fn expect(self: Page, source: []const u8, expected: bool) !void {
        const value = try self.evaluate(source);
        defer value.release();
        try testing.expectEqual(expected, engine.toBoolean(self.realm, value.value));
    }

    fn fullGC(self: Page) void {
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate());
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate());
        self.queue.drainAll();
    }

    fn microtasks(self: Page) !void {
        for (0..4) |_| try engine.performMicrotaskCheckpoint(self.agent);
    }

    /// An owner with a wrapper whose trace keeps no capability: an
    /// AbortController, its wrapper held by `kept` (OWNED).
    fn owner(self: Page) !struct { instance: *runtime.Instance, kept: engine.Owned } {
        const instance = try interfaces.AbortController.call_constructor(self.realm);
        const kept = try engine.retainValue(self.realm, .{ .instance = instance });
        return .{ .instance = instance, .kept = kept };
    }
};

/// A capability whose promise script holds (`globalThis.p`, with a reaction
/// that records its settle).
fn scriptHeldCapability(page: Page) !engine.PromiseCapability {
    var capability = try engine.createPromise(page.realm);
    errdefer engine.releasePromiseCapability(&capability);
    const global = try page.evaluate("globalThis");
    defer global.release();
    try engine.setProperty(page.realm, global.value, "p", capability.promiseValue().?);
    const reacted = try page.evaluate("globalThis.settled = false; p.then(() => { globalThis.settled = true; }); 0");
    reacted.release();
    return capability;
}

test "a capability kept traced that no owner traces is emptied by a full collection, though script holds its promise, and its settle does nothing" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const kept_by = try page.owner();
    defer kept_by.kept.release();
    var capability = try scriptHeldCapability(page);
    defer engine.releasePromiseCapability(&capability);

    try engine.keepPromiseCapabilityTraced(kept_by.instance, &capability);
    try testing.expect(capability.promiseValue() != null);
    page.fullGC();
    // The window keepPromiseCapabilityStrong closes: no trace stamped the
    // hold, so the collection emptied it - script's `p` is still there.
    try testing.expect(capability.promiseValue() == null);
    try page.expect("p instanceof Promise", true);
    try engine.resolvePromise(&capability, .undefined);
    try page.microtasks();
    try page.expect("settled", false);
}

test "a capability made strong again before the collection survives it, and its settle reaches script" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const kept_by = try page.owner();
    defer kept_by.kept.release();
    var capability = try scriptHeldCapability(page);
    defer engine.releasePromiseCapability(&capability);

    try engine.keepPromiseCapabilityTraced(kept_by.instance, &capability);
    try engine.keepPromiseCapabilityStrong(&capability);
    page.fullGC();
    try testing.expect(capability.promiseValue() != null);
    try engine.resolvePromise(&capability, .undefined);
    try page.microtasks();
    try page.expect("settled", true);
}

test "a capability never kept traced is strong: it survives collections and settles" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    var capability = try scriptHeldCapability(page);
    defer engine.releasePromiseCapability(&capability);
    page.fullGC();
    try testing.expect(capability.promiseValue() != null);
    try engine.resolvePromise(&capability, .undefined);
    try page.microtasks();
    try page.expect("settled", true);
}

test "an iterator record kept traced that no owner traces is emptied by a full collection, and its operations fail" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const kept_by = try page.owner();
    defer kept_by.kept.release();
    const iterable = try page.evaluate("globalThis.iterable = { [Symbol.asyncIterator]() { return { next() { return { value: 1, done: false }; } }; } }; iterable");
    defer iterable.release();

    const strong = try engine.getIterator(page.realm, iterable.value, .async);
    defer engine.releaseIteratorRecord(strong);
    const traced = try engine.getIterator(page.realm, iterable.value, .async);
    defer engine.releaseIteratorRecord(traced);
    try engine.keepIteratorRecordTraced(kept_by.instance, traced);
    page.fullGC();
    // The strong record still steps; the traced one nothing traced fails.
    const next = try engine.iteratorNext(page.realm, strong);
    next.release();
    try testing.expectError(error.OperationFailed, engine.iteratorNext(page.realm, traced));
    try testing.expectError(error.OperationFailed, engine.iteratorReturn(page.realm, traced, .undefined));
}
