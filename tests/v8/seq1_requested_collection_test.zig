//! A collection asked for while a DOM algorithm is on the agent's stack
//! finalizes nothing there: what it found dead is owed to the outermost
//! binding exit, as what every other collection finds dead already is
//! (GitHub #505, lane seq1, [rulings seq1-3, seq1-4]).
//!
//! The agent runs a collected wrapper's finalizer only at its safe points -
//! the binding exit back into script at DOM-algorithm depth zero, the pump
//! between tasks, a fresh object's at a callback's own binding exit
//! (finalizer_safe_point.zig) - because a frame below may still hold the
//! object. engine.requestGarbageCollection (TestUtils.gc()) and a critical
//! memory-pressure notice drained every finalizer before returning, whatever
//! the depth: a getter that ran one inside a binding call tore down an object
//! that call had already converted. Now, inside a DOM algorithm, both collect
//! and owe: the outermost binding exit finalizes everything they found dead,
//! before script resumes; at depth zero they still finalize before they
//! return.
//!
//! The objects armed here are plain objects of the test agent's own context
//! with a finalizer of the test's (v8_Global_SetWeakFinalizer, as the wrapper
//! cache arms a wrapper): never fresh, so only depth zero may run them.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");
const interfaces = @import("interfaces");

const DeferredTeardown = runtime.gc.DeferredTeardown;

/// The test's own agent, ended with the test (test_process.TestAgent).
var test_agent: test_process.TestAgent = .{};

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const Ignored = struct {
    fn report(_: ?*anyopaque, _: *const protocol.ErrorInfo) void {}
    const reporter: protocol.Reporter = .{ .report = report, .host = null };
};

/// The armed objects and what their finalizers saw.
const Probe = struct {
    const max = 8;
    queue: *DeferredTeardown,
    handles: [max]?*ffi.Object = @splat(null),
    armed: usize = 0,
    finalizes: usize = 0,
    /// The DOM-algorithm depth each finalizer ran at.
    depths: [max]u32 = @splat(0xffff),

    fn finalized(data: ?*anyopaque, _: usize) callconv(.c) void {
        const slot: *?*ffi.Object = @ptrCast(@alignCast(data.?));
        const self = &probe.?;
        if (self.finalizes < max) self.depths[self.finalizes] = self.queue.algorithm_depth;
        self.finalizes += 1;
        if (slot.*) |handle| ffi.v8_Object_Dispose(handle);
        slot.* = null;
    }

    fn unlinked(_: ?*anyopaque, _: usize) callconv(.c) void {}

    /// `count` objects nothing reaches, each with the test's finalizer: the
    /// next full collection finds them dead and queues their finalizers.
    fn arm(self: *Probe, isolate: *ffi.Isolate, count: usize) !void {
        for (0..count) |_| {
            const slot = &self.handles[self.armed];
            self.armed += 1;
            const scope = ffi.v8_HandleScope_New(isolate);
            const object = ffi.v8_Object_New(isolate) orelse return error.ObjectCreationFailed;
            if (scope) |s| ffi.v8_HandleScope_Dispose(s);
            slot.* = object;
            ffi.v8_Global_SetWeakFinalizer(@ptrCast(object), @ptrCast(slot), unlinked, finalized);
        }
    }

    fn expectAllAtDepthZero(self: *const Probe) !void {
        for (self.depths[0..self.finalizes]) |depth| try testing.expectEqual(@as(u32, 0), depth);
    }
};
var probe: ?Probe = null;

/// Script's builtins: `collect()` is what TestUtils.gc() runs, `pressure()`
/// a critical memory-pressure notice, `finalized()` the finalizers run so far.
const Builtins = struct {
    fn collect(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        protocol.requestGarbageCollection(test_agent.agent());
        return runtime.JSValue.jsUndefined;
    }

    fn pressure(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        protocol.notifyMemoryPressure(test_agent.agent(), .critical);
        return runtime.JSValue.jsUndefined;
    }

    fn finalized(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        return runtime.JSValue.fromNumber(@floatFromInt(probe.?.finalizes));
    }
};

const Page = struct {
    isolate: *ffi.Isolate,
    realm: runtime.Context,
    queue: *DeferredTeardown,
    builtins: [3]protocol.BuiltinFunction,

    /// `page` is BORROWED by the realm (its builtins) until the agent ends.
    fn open(page: *Page) !void {
        const isolate = try test_agent.open(.{});
        const realm = try test_agent.windowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = test_agent.agent(),
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        const queue = protocol.deferredTeardownOf(test_agent.agent()) orelse return error.NoQueue;
        page.* = .{
            .isolate = isolate,
            .realm = realm,
            .queue = queue,
            .builtins = .{
                .{ .steps = Builtins.collect, .data = null },
                .{ .steps = Builtins.pressure, .data = null },
                .{ .steps = Builtins.finalized, .data = null },
            },
        };
        try protocol.defineBuiltinFunction(realm, "collect", 0, &page.builtins[0]);
        try protocol.defineBuiltinFunction(realm, "pressure", 0, &page.builtins[1]);
        try protocol.defineBuiltinFunction(realm, "finalized", 0, &page.builtins[2]);
        // Nothing of the realm's creation is under way or queued.
        protocol.requestGarbageCollection(test_agent.agent());
        while (ffi.v8_Platform_PumpMessageLoop(isolate)) {}
        probe = .{ .queue = queue };
    }

    fn run(self: *const Page, source: []const u8) !void {
        try protocol.runClassicScript(self.realm, .{ .utf8 = source }, "", null, Ignored.reporter);
    }

    fn expectEval(self: *const Page, source: []const u8, expected: []const u8) !void {
        const got = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, Ignored.reporter);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    fn arm(self: *const Page, count: usize) !void {
        try probe.?.arm(self.isolate, count);
    }
};

// MouseEventInit's screenX getter runs inside the constructor's binding
// call: the collection it asks for finds the three dead, and the constructor's
// exit - the outermost, back into script - finalizes them.
test "a collection asked for inside a binding call finalizes nothing there, and the outermost binding exit finalizes all it found dead" {
    defer probe = null;
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.arm(3);
    try page.expectEval(
        \\let inside = -1;
        \\new MouseEvent('x', { get screenX() { collect(); inside = finalized(); return 0; } });
        \\inside + ':' + finalized();
    , "0:3");
    try probe.?.expectAllAtDepthZero();
}

// At depth zero nothing below can hold what it found dead: it finalizes
// before it returns, from the host and from script alike.
test "a collection asked for at depth zero finalizes what it found dead before it returns" {
    defer probe = null;
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.arm(2);
    protocol.requestGarbageCollection(test_agent.agent());
    try testing.expectEqual(@as(usize, 2), probe.?.finalizes);
    try page.arm(2);
    try page.expectEval("collect(); String(finalized());", "4");
    try probe.?.expectAllAtDepthZero();
}

// The outermost exit returns an exception: its finalizers would clear it
// (finalizer_safe_point.zig), so they stay owed, and the next binding exit
// that returns normally runs them.
test "a collection asked for inside a binding call that throws stays owed past the throwing exit, to the next one" {
    defer probe = null;
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.arm(3);
    try page.expectEval(
        \\try { new MouseEvent('x', { get screenX() { collect(); throw new Error('later member'); } }); } catch (e) {}
        \\String(finalized());
    , "0");
    try page.expectEval("void new Event('next').type; String(finalized());", "3");
    try probe.?.expectAllAtDepthZero();
}

// A callback a native algorithm invokes runs with that algorithm below it:
// nothing old is finalized inside it, and the next binding exit at depth
// zero finalizes what its collection found dead.
test "a collection asked for inside a callback leaves what it found dead to depth zero" {
    defer probe = null;
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.run("globalThis.seen = -1; globalThis.callback = function () { collect(); seen = finalized(); };");
    try page.arm(3);
    const function = try protocol.evaluateClassicScript(page.realm, .{ .utf8 = "globalThis.callback" }, "", null, Ignored.reporter);
    defer function.release();
    const callback: protocol.CallbackFunction = .{ .function = .{ .value = function.value }, .context = page.realm };
    const completion = try protocol.invokeCallbackFunction(page.realm, "", &callback, .undefined, &.{}, .rethrow);
    switch (completion) {
        .normal => |value| value.release(),
        .throw => |value| {
            value.release();
            return error.CallbackThrew;
        },
    }
    try page.expectEval("String(seen);", "0");
    try page.expectEval("void new Event('next').type; String(finalized());", "3");
    try probe.?.expectAllAtDepthZero();
}

// A critical memory-pressure notice is the same collection: inside a binding
// call it finalizes nothing and runs no microtask checkpoint there (HTML runs
// one only with an empty JavaScript execution context stack); the outermost
// exit finalizes what it found dead.
test "a critical memory-pressure notice inside a binding call finalizes nothing and checkpoints nothing there" {
    defer probe = null;
    defer test_agent.close();
    var page: Page = undefined;
    try page.open();
    try page.arm(3);
    try page.expectEval(
        \\let inside = -1, microtasks = -1;
        \\const log = [];
        \\new MouseEvent('x', { get screenX() { Promise.resolve().then(() => log.push('ran')); pressure(); inside = finalized(); microtasks = log.length; return 0; } });
        \\inside + ':' + microtasks + ':' + finalized();
    , "0:0:3");
    try probe.?.expectAllAtDepthZero();
}
