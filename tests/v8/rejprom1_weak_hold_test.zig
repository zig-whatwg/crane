//! engine.WeakHold on V8 (lane rejprom1, ruling rejprom1-1): an owner's hold
//! of a value that never keeps it alive - HTML's "outstanding rejected
//! promises weak set", which "must not create strong references to any of
//! its members" (8.1.4.7). Blink's RejectedPromises::Message makes its
//! promise and exception handles weak (MakePromiseWeak, rejected_promises.cc,
//! chromium/src 6262b2534c82); WebKit keeps a JSC::WeakGCMap
//! (RejectedPromiseTracker.h, WebKit 3975f44b9b66).
//!
//! V8: a v8::Global made weak with NO callback (a phantom handle: V8 resets
//! it in the collection that finds its value dead), so nothing of Crane's
//! runs inside a collection; the hold is read when its owner needs it. Pins:
//! - a value nothing else holds is collected through the hold, which then
//!   reads empty, and its release after that is safe;
//! - a value script holds is read back, as a strong Owned, and identified;
//! - a promise's reason held weakly lives exactly as long as its promise
//!   (the promise's [[PromiseResult]] keeps it), which the rejection
//!   tracker relies on to fire rejectionhandled with its reason;
//! - a primitive is held by value;
//! - identityHash: one object, one hash, across collections;
//! - the agent's live weak holds come back to where they started.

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

    fn run(self: Page, source: []const u8) !void {
        (try self.evaluate(source)).release();
    }

    fn fullGC(self: Page) void {
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate());
        ffi.v8_Isolate_RequestGarbageCollection(self.isolate());
        self.queue.drainAll();
    }

    fn liveWeakHolds(self: Page) i64 {
        return ffi.v8_Debug_LiveWeakHolds(self.isolate());
    }
};

test "a weak hold of an object nothing else holds reads empty once it is collected, and its release then is safe" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const start = page.liveWeakHolds();

    const object = try page.evaluate("({ big: new Array(64).fill(7) })");
    const hold = try engine.keepValueWeak(page.realm, object.value);
    try testing.expectEqual(start + 1, page.liveWeakHolds());
    try testing.expect(!engine.weakHoldIsEmpty(hold));
    try testing.expect(engine.weakHoldIs(page.realm, hold, object.value));
    // The evaluation's own hold goes: only the weak one is left.
    object.release();
    page.fullGC();

    try testing.expect(engine.weakHoldIsEmpty(hold));
    try testing.expect(try engine.weakHoldValue(page.realm, hold) == null);
    engine.releaseWeakHold(hold);
    try testing.expectEqual(start, page.liveWeakHolds());
}

test "a weak hold of an object script holds reads it back, strong, and identifies it alone" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const start = page.liveWeakHolds();

    const object = try page.evaluate("globalThis.kept = { n: 1 }; kept");
    const hold = try engine.keepValueWeak(page.realm, object.value);
    object.release();
    page.fullGC();

    try testing.expect(!engine.weakHoldIsEmpty(hold));
    const kept = try page.evaluate("kept");
    defer kept.release();
    const other = try page.evaluate("({ n: 1 })");
    defer other.release();
    try testing.expect(engine.weakHoldIs(page.realm, hold, kept.value));
    try testing.expect(!engine.weakHoldIs(page.realm, hold, other.value));
    const read = (try engine.weakHoldValue(page.realm, hold)) orelse return error.TestUnexpectedResult;
    defer read.release();
    try testing.expect(engine.sameValue(page.realm, read.value, kept.value));

    // What it read is a strong hold of its own: script lets go, the read
    // keeps it, and the weak hold reads it still.
    try page.run("globalThis.kept = null; 0");
    page.fullGC();
    try testing.expect(!engine.weakHoldIsEmpty(hold));
    engine.releaseWeakHold(hold);
    try testing.expectEqual(start, page.liveWeakHolds());
}

test "a promise's reason held weakly lives exactly as long as its promise" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const start = page.liveWeakHolds();

    const reason = try page.evaluate("(() => { const r = { why: 'kept by its promise' }; globalThis.p = Promise.reject(r); p.catch(() => {}); return r; })()");
    const promise = try page.evaluate("p");
    const reason_hold = try engine.keepValueWeak(page.realm, reason.value);
    const promise_hold = try engine.keepValueWeak(page.realm, promise.value);
    reason.release();
    promise.release();
    page.fullGC();
    // Script holds the promise; the promise holds its [[PromiseResult]].
    try testing.expect(!engine.weakHoldIsEmpty(promise_hold));
    try testing.expect(!engine.weakHoldIsEmpty(reason_hold));

    try page.run("globalThis.p = null; 0");
    page.fullGC();
    try testing.expect(engine.weakHoldIsEmpty(promise_hold));
    try testing.expect(engine.weakHoldIsEmpty(reason_hold));
    engine.releaseWeakHold(promise_hold);
    engine.releaseWeakHold(reason_hold);
    try testing.expectEqual(start, page.liveWeakHolds());
}

test "a primitive is held by value and never reads empty" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const start = page.liveWeakHolds();

    const number = try engine.keepValueWeak(page.realm, .{ .number = 42 });
    const engine_number = try page.evaluate("6 * 7");
    defer engine_number.release();
    const from_engine = try engine.keepValueWeak(page.realm, engine_number.value);
    page.fullGC();
    try testing.expect(!engine.weakHoldIsEmpty(number));
    try testing.expect(!engine.weakHoldIsEmpty(from_engine));
    try testing.expect(engine.weakHoldIs(page.realm, number, .{ .number = 42 }));
    try testing.expect(engine.weakHoldIs(page.realm, from_engine, .{ .number = 42 }));
    const read = (try engine.weakHoldValue(page.realm, number)) orelse return error.TestUnexpectedResult;
    defer read.release();
    try testing.expect(engine.sameValue(page.realm, read.value, .{ .number = 42 }));
    engine.releaseWeakHold(number);
    engine.releaseWeakHold(from_engine);
    try testing.expectEqual(start, page.liveWeakHolds());
}

test "identityHash: one object, one hash, across collections; a value that is not an object is a TypeError" {
    var queue: DeferredTeardown = .init(std.heap.c_allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();

    const object = try page.evaluate("globalThis.o = Promise.resolve(1); o");
    defer object.release();
    const first = try engine.identityHash(page.realm, object.value);
    // Moved by a collection or not, the same object answers the same hash.
    page.fullGC();
    const again = try page.evaluate("o");
    defer again.release();
    try testing.expectEqual(first, try engine.identityHash(page.realm, again.value));
    try testing.expectError(error.TypeError, engine.identityHash(page.realm, .{ .number = 1 }));
}
