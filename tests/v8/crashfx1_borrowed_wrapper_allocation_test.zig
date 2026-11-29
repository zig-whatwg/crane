//! A wrapper borrowed from its droppable reference is read before the next V8-heap allocation (lane crashfx1's
//! audit, after crane/fx1-responsive-create-amplified-cost.html's production crash in the Image factory).
//!
//! `conversions.instanceToV8` answers a platform object's wrapper BORROWED: a node's wrapper slot, or a
//! wrapper cache record - each a DROPPABLE TracedReference (v8_NodeWrapper_Attach, v8_WrapperCell_Attach).
//! When nothing else reaches the wrapper (a node kept only by its tree, an object script let go of), a
//! young-generation collection that starts before the borrowed handle is read again reclaims the wrapper, and
//! NodeWrapperRootsHandler::ResetRoot empties that very handle
//! (docs/lessons/architecture-a-borrowed-wrapper-is-droppable-read-it-before-the-next-allocation.md).
//!
//! Two converters did that:
//! - a dictionary's (and a [Default] toJSON result's) members: each member converted, THEN its key string
//!   made (conversions.defineMember), THEN CreateDataProperty read the member;
//! - a settled promise (engine.createResolvedPromise / createRejectedPromise, value_construction.settledPromise):
//!   the value converted, THEN the resolver made, THEN Resolve read the value.
//!
//! What an emptied handle does depends on the build: the production runner traps on it (the C sanitizer's
//! null-reference check in `handle->Get()`); this Debug test build reads it as an empty Local, which V8 takes
//! as a wrong value - the member or the resolution is not the span. So every round checks the VALUE: the
//! member, or the promise's result, must be the span's wrapper, an object. (The first form of this test
//! checked only that nothing crashed, and passed on main.)
//!
//! Each round converts a span kept only by its parent: script holds the parent, never the span, so after each
//! round nothing reaches the span's wrapper and it is never promoted - every scavenge may drop it. The
//! dictionary's member has a long name, so its key (made inside the window on main) is most of a round's young
//! allocation; the promise is all of it. Canaries: enough scavenges, and V8 did drop node wrappers in them.
//! The file shares tests/v8's process and makes its own agent per test.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const engine = @import("engine");
const interfaces = @import("interfaces");

const DeferredTeardown = runtime.gc.DeferredTeardown;

/// Scavenges each test sees before it may stop. On main nearly every scavenge lands in the window - the long
/// key or the promise is nearly all of a round's young allocation - and the first that drops the span's
/// wrapper there fails the round's check; 16 leave main's code no real chance to pass.
const scavenges_wanted = 16;
/// A bound on the rounds, should the young generation never fill (the canary then fails the test).
const max_rounds = 4_000_000;

/// The member's name: long, so that its key String is most of a round's young allocation.
const long_name = "a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_";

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

    /// Node wrappers V8 dropped in this agent's young-generation collections so far.
    fn dropped(self: Page) u64 {
        return ffi.v8_test_NodeWrappers_Dropped(self.isolate());
    }

    /// Run the agent's posted platform tasks, then the deferred teardown: what the dropped wrappers' spans
    /// owe is paid there.
    fn settle(self: Page, queue: *DeferredTeardown) void {
        const entered = self.enter();
        defer self.leave(entered);
        while (ffi.v8_Platform_PumpMessageLoop(self.isolate())) {}
        queue.drainAll();
    }

    fn scavenges(self: Page) u64 {
        return ffi.v8_Debug_MinorGCCount(self.isolate());
    }
};

/// A dictionary with one interface-typed member, as codegen emits one (InkPresenterParam's shape), under
/// `long_name`.
const Holder = struct {
    pub const webidl_dictionary = true;
    a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_: ?*runtime.Instance = null,
};

/// A [Default] toJSON result with one interface-typed attribute (PerformanceEventTiming's `target`), under
/// `long_name`.
const HolderToJSON = struct {
    a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_a_member_with_a_long_name_: ?*runtime.Instance,
    pub const default_to_json = true;
};

comptime {
    std.debug.assert(@hasField(Holder, long_name));
    std.debug.assert(@hasField(HolderToJSON, long_name));
}

/// `T` with its one member the span.
fn holding(comptime T: type, span: *runtime.Instance) T {
    var value: T = undefined;
    @field(value, long_name) = span;
    return value;
}

/// The canaries: enough scavenges, and V8 did drop node wrappers in them (the window was there to be hit).
fn expectCollected(page: Page, scavenges_before: u64, dropped_before: u64, rounds: usize) !void {
    const scavenges = page.scavenges() - scavenges_before;
    const dropped = page.dropped() - dropped_before;
    std.debug.print("crashfx1 fact: {d} rounds, {d} scavenges, {d} node wrappers dropped\n", .{ rounds, scavenges, dropped });
    if (scavenges < scavenges_wanted or dropped == 0) return error.TooFewCollections;
}

/// Converts `T` holding the span until the canaries are satisfied, each round checking that the object's
/// member is an object - the span's wrapper.
fn convertUntilScavenged(comptime T: type, page: Page, queue: *DeferredTeardown) !void {
    const span = try page.keptSpan();
    const entered = page.enter();
    defer page.leave(entered);
    const key = ffi.v8_String_NewFromUtf8(page.isolate(), long_name.ptr, long_name.len) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(key);
    const scavenges_before = page.scavenges();
    const dropped_before = page.dropped();
    var rounds: usize = 0;
    while (page.scavenges() - scavenges_before < scavenges_wanted and rounds < max_rounds) : (rounds += 1) {
        const object = try v8.conversions.toV8Value(T, page.isolate(), page.context(), holding(T, span));
        defer ffi.v8_Value_Dispose(object);
        const member = ffi.v8_Object_Get(@ptrCast(object), page.context(), @ptrCast(key)) orelse return error.NoMember;
        defer ffi.v8_Value_Dispose(member);
        if (!ffi.v8_Value_IsObject(member)) {
            std.debug.print("round {d}: the member is not the span's wrapper (an emptied handle was read)\n", .{rounds});
            return error.MemberLost;
        }
    }
    try expectCollected(page, scavenges_before, dropped_before, rounds);
    page.settle(queue);
}

test "a dictionary member whose wrapper nothing reaches is read before its key is made" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    try convertUntilScavenged(Holder, page, &queue);
}

test "a [Default] toJSON member whose wrapper nothing reaches is read before its key is made" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    try convertUntilScavenged(HolderToJSON, page, &queue);
}

/// engine.createResolvedPromise with the span until the canaries are satisfied, each round checking that the
/// promise's result is an object - the span's wrapper. (createRejectedPromise is the same settledPromise; a
/// rejection nobody handles would be tracked per round.)
fn resolveUntilScavenged(page: Page, queue: *DeferredTeardown) !void {
    const span = try page.keptSpan();
    const scavenges_before = page.scavenges();
    const dropped_before = page.dropped();
    var rounds: usize = 0;
    while (page.scavenges() - scavenges_before < scavenges_wanted and rounds < max_rounds) : (rounds += 1) {
        const promise = try engine.createResolvedPromise(page.realm, .{ .instance = span });
        defer promise.release();
        const entered = page.enter();
        defer page.leave(entered);
        const result = ffi.v8_Promise_Result(@ptrCast(@alignCast(promise.value.handle.ptr))) orelse return error.NoResult;
        defer ffi.v8_Value_Dispose(result);
        if (!ffi.v8_Value_IsObject(result)) {
            std.debug.print("round {d}: the promise's result is not the span's wrapper (an emptied handle was read)\n", .{rounds});
            return error.ResolutionLost;
        }
    }
    try expectCollected(page, scavenges_before, dropped_before, rounds);
    page.settle(queue);
}

test "a promise resolved with an object whose wrapper nothing reaches reads it before the resolver is made" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const page = try Page.open(&queue);
    defer page.close();
    try resolveUntilScavenged(page, &queue);
}
