//! A wrapper borrowed from its droppable reference is read before the next V8-heap allocation (lane crashfx1's
//! audit, after crane/fx1-responsive-create-amplified-cost.html's production crash in the Image factory).
//!
//! `conversions.instanceToV8` answers a platform object's wrapper BORROWED: a node's wrapper slot, or a
//! wrapper cache record - each a DROPPABLE TracedReference (v8_NodeWrapper_Attach, v8_WrapperCell_Attach).
//! When nothing else reaches the wrapper (a node kept only by its tree, an object script let go of), a
//! young-generation collection that starts before the borrowed handle is read again reclaims the wrapper, and
//! NodeWrapperRootsHandler::ResetRoot empties that very handle: the next `handle->Get()` reads null - the C
//! sanitizer's type-mismatch trap in the production build
//! (docs/lessons/architecture-a-weakly-held-wrapper-dies-at-the-next-allocation.md).
//!
//! Two converters did that:
//! - a dictionary's (and a [Default] toJSON result's) members: each member converted, THEN its key string
//!   made (conversions.defineMember), THEN CreateDataProperty read the member;
//! - a settled promise (engine.createResolvedPromise / createRejectedPromise, value_construction.settledPromise):
//!   the value converted, THEN the resolver made, THEN Resolve read the value.
//!
//! Each test converts a span kept only by its parent - its wrapper reached by nothing - over and over, until
//! the canary has counted enough scavenges: a scavenge that lands on the key or the resolver allocation
//! empties the handle on main. The file shares tests/v8's process and makes its own agent per test.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const engine = @import("engine");
const interfaces = @import("interfaces");

const DeferredTeardown = runtime.gc.DeferredTeardown;

/// Scavenges each test sees before it may stop. On main the first that lands in the window ends the process:
/// for a promise every round's one young allocation is in it, for a dictionary its key's share of the round
/// (well over a third), so 24 leave main's code no real chance to pass.
const scavenges_wanted = 24;
/// A bound on the rounds, should the young generation never fill (the canary then fails the test).
const max_rounds = 20_000_000;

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

    fn open(queue: *DeferredTeardown) !Page {
        test_process.start();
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
            .create_global_object = WindowHost.createGlobalObject,
        });
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
    }

    fn isolate(self: Page) *ffi.Isolate {
        return @ptrCast(@alignCast(self.agent));
    }

    fn context(self: Page) *ffi.Context {
        return @ptrCast(@alignCast(self.realm.engine_ctx.?));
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
        const held = try engine.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
    }

    fn instance(self: Page, source: []const u8) !*runtime.Instance {
        var reports: Reports = .{};
        const held = try engine.evaluateClassicScript(self.realm, .{ .utf8 = source }, "", null, reports.reporter());
        defer held.release();
        try testing.expectEqual(@as(usize, 0), reports.count);
        return engine.convertToPlatformObject(self.realm, held.value) orelse error.NotAPlatformObject;
    }

    /// `root.firstChild`, a span only its parent keeps: script holds `root`, and nothing reaches the span's
    /// wrapper once the evaluation's result is released.
    fn keptSpan(self: Page) !*runtime.Instance {
        try self.run("globalThis.d = new Document(); globalThis.root = d.createElement('section');");
        return self.instance("root.appendChild(d.createElement('span'))");
    }

    fn scavenges(self: Page) u64 {
        return ffi.v8_Debug_MinorGCCount(self.isolate());
    }
};

/// A dictionary with one interface-typed member, as codegen emits one (InkPresenterParam's shape).
const Holder = struct {
    pub const webidl_dictionary = true;
    element: ?*runtime.Instance = null,
};

/// A [Default] toJSON result with one interface-typed attribute (PerformanceEventTiming's `target`).
const HolderToJSON = struct {
    element: ?*runtime.Instance,
    pub const default_to_json = true;
};

/// Converts `T{ element = span }` until the canary has seen `scavenges_wanted` scavenges, then once more
/// to check the member is the span's wrapper.
fn convertUntilScavenged(comptime T: type, page: Page, span: *runtime.Instance) !void {
    const entered = page.enter();
    defer page.leave(entered);
    const before = page.scavenges();
    var rounds: usize = 0;
    while (page.scavenges() - before < scavenges_wanted and rounds < max_rounds) : (rounds += 1) {
        const object = try v8.conversions.toV8Value(T, page.isolate(), page.context(), .{ .element = span });
        ffi.v8_Value_Dispose(object);
    }
    if (page.scavenges() - before < scavenges_wanted) {
        std.debug.print("{d} scavenges in {d} rounds: the test proves nothing\n", .{ page.scavenges() - before, rounds });
        return error.TooFewScavenges;
    }

    const object = try v8.conversions.toV8Value(T, page.isolate(), page.context(), .{ .element = span });
    defer ffi.v8_Value_Dispose(object);
    const key = ffi.v8_String_NewFromUtf8(page.isolate(), "element", 7) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(key);
    const member = ffi.v8_Object_Get(@ptrCast(object), page.context(), @ptrCast(key)) orelse return error.NoMember;
    defer ffi.v8_Value_Dispose(member);
    try testing.expectEqual(span, engine.convertToPlatformObject(page.realm, runtime.JSValue.fromHandle(@ptrCast(member))) orelse return error.NotTheSpan);
}

test "a dictionary member whose wrapper nothing reaches is read before its key is made" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const span = try page.keptSpan();
    try convertUntilScavenged(Holder, page, span);
}

test "a [Default] toJSON member whose wrapper nothing reaches is read before its key is made" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const span = try page.keptSpan();
    try convertUntilScavenged(HolderToJSON, page, span);
}

/// engine.createResolvedPromise with the span, until the canary has seen `scavenges_wanted` scavenges.
/// (createRejectedPromise is the same settledPromise; a rejection nobody handles would be tracked per round.)
fn resolveUntilScavenged(page: Page, span: *runtime.Instance) !void {
    const before = page.scavenges();
    var rounds: usize = 0;
    while (page.scavenges() - before < scavenges_wanted and rounds < max_rounds) : (rounds += 1) {
        const promise = try engine.createResolvedPromise(page.realm, .{ .instance = span });
        promise.release();
    }
    if (page.scavenges() - before < scavenges_wanted) {
        std.debug.print("{d} scavenges in {d} rounds: the test proves nothing\n", .{ page.scavenges() - before, rounds });
        return error.TooFewScavenges;
    }
}

test "a promise resolved with an object whose wrapper nothing reaches reads it before the resolver is made" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    const span = try page.keptSpan();
    try resolveUntilScavenged(page, span);
    try page.run("if (root.firstChild.localName !== 'span') throw new Error('the span is gone');");
}
