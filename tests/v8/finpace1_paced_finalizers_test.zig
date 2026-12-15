//! An agent's queued finalizers run in budgeted slices at its safe points,
//! as Blink finalizes dead wrappables - never as one batch inside running
//! script (lane finpace1, GitHub #90).
//!
//! Lane stalls1 measured the stalls of the blob, streams, fetch and timers
//! perf rows: after each V8 collection the agent ran EVERY finalizer its
//! first pass had queued at the first binding exit into script - 65,400 dead
//! Blobs in about 13 ms after a scavenge, 35-38 ms of blob.slice's 131 ms of
//! samples (docs/performance.md, "What the stalls and the instruction levels
//! are"). Chrome never runs a batch of destructors at a point inside running
//! script. Its C++ heap sweeps after a full collection, and its mutator runs
//! the destructors only:
//! - in slices of at most 500 us when an allocation needs memory (V8
//!   15.7.112.43 src/heap/cppgc-internal/object-allocator.cc:265);
//! - in posted, non-nestable tasks of at most 5 ms (sweeper.cc:1448,
//!   IncrementalSweepTask's kMaxSweepDuration);
//! - in full, but only for what is left when the next full collection starts
//!   marking (src/heap/heap.cc:1868-1874 and :2243-2245 -> CompleteSweepingFull
//!   -> CppHeap::FinishSweepingIfRunning, :7627).
//!
//! Crane's slices follow that (v8_wrapper.cpp "The finalizers' slices"):
//! - a binding's return into script runs at most 500 us of finalizers, then
//!   none until the pacing gap (0.25 ms; 0.5 ms until ruling finpile1-2) has
//!   passed;
//! - a pump between tasks runs at most 5 ms;
//! - a requested collection, a critical memory-pressure signal, a realm's
//!   end and the agent's end still run every one;
//! - the first safe point after a collection queues runs, unbudgeted, every
//!   record an EARLIER collection queued. That is the bound: at most one
//!   collection's dead objects wait past the next collection.
//!
//! The armed objects are plain objects of the test agent's own context, with
//! a finalizer of the test's that works for a fixed time, as an instance's
//! teardown does (v8_Global_SetWeakFinalizer, as the wrapper cache arms a
//! wrapper). The collections that queue them are V8's own
//! (v8_Debug_CollectHoldingFinalizers: no safe point after the collection).
//! A test that needs a slice of a known size sets the agent's slicing
//! (v8_test_SetFinalizerSlicing); the rest run on the defaults.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");
const interfaces = @import("interfaces");
const clock = @import("clock");
const builtin = @import("builtin");
const instruction_count = @import("instruction_count");

const DeferredTeardown = runtime.gc.DeferredTeardown;
const ExternalMemory = runtime.gc.ExternalMemory;

const ns_per_us = std.time.ns_per_us;
const ns_per_ms = std.time.ns_per_ms;
const ns_per_s = std.time.ns_per_s;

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

fn windowRealmOptions(agent: *protocol.Agent) protocol.WindowRealmOptions {
    return .{
        .agent_cluster_cross_origin_isolated = true,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
    };
}

/// Work for `ns`, as an instance's teardown does.
fn spin(ns: i128) void {
    const until = clock.monotonicNanos() + ns;
    while (clock.monotonicNanos() < until) std.atomic.spinLoopHint();
}

/// The test agent with a Window realm: scripts run in the realm, and their
/// binding calls return into them at DOM-algorithm depth zero.
const Page = struct {
    isolate: *ffi.Isolate,
    realm: runtime.Context,
    /// The agent's deferred teardown queue (its own: the test gives none),
    /// whose owed word the first pass sets bits of.
    queue: *DeferredTeardown,

    fn open() !Page {
        const isolate = try test_agent.open(.{});
        const realm = try test_agent.windowRealm(&windowRealmOptions(test_agent.agent()));
        const queue = protocol.deferredTeardownOf(test_agent.agent()) orelse return error.NoQueue;
        const page: Page = .{ .isolate = isolate, .realm = realm, .queue = queue };
        // Nothing of the realm's creation is under way or queued.
        ffi.v8_Isolate_RequestGarbageCollection(isolate);
        while (ffi.v8_Platform_PumpMessageLoop(isolate)) {}
        try page.callBinding();
        return page;
    }

    fn run(self: Page, source: []const u8) !void {
        try protocol.runClassicScript(self.realm, .{ .utf8 = source }, "", null, Ignored.reporter);
    }

    fn evalString(self: Page, source: []const u8) ![]u8 {
        return protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "", null, testing.allocator, Ignored.reporter);
    }

    /// A script that calls one binding - an attribute getter of an Event the
    /// page keeps - and returns: binding exits into script.
    fn callBinding(self: Page) !void {
        try self.run("void (globalThis.kept ??= new Event('kept')).type;");
    }

    /// `n` binding exits into script, in one script.
    fn exits(self: Page, n: usize) !void {
        var buffer: [96]u8 = undefined;
        try self.run(try std.fmt.bufPrint(&buffer, "for (let i = 0; i < {d}; i++) void kept.type;", .{n}));
    }

    fn queued(self: Page) usize {
        return ffi.v8_Debug_QueuedFinalizers(self.isolate);
    }

    /// What the queue owes, as its one byte.
    fn owed(self: Page) u8 {
        return @bitCast(self.queue.owed);
    }

    fn stats(self: Page) ffi.FinalizerSliceStats {
        var out: ffi.FinalizerSliceStats = undefined;
        ffi.v8_Debug_FinalizerSlices(self.isolate, &out);
        return out;
    }

    fn slicing(self: Page, s: ffi.FinalizerSlicing) void {
        ffi.v8_test_SetFinalizerSlicing(self.isolate, &s);
    }
};

/// Armed objects, each with a finalizer that works for `spin_ns`.
const Probe = struct {
    page: Page,
    /// Each armed object's handle, which its finalizer disposes as an owner
    /// does; null once it ran or was cancelled.
    handles: []?*ffi.Object,
    /// Each armed object's index: the finalizer's data (stable: the arrays
    /// are sized once).
    indexes: []u32,
    /// How many times each one's finalizer ran.
    runs: []u8,
    count: usize = 0,
    finalized: usize = 0,
    spin_ns: i128,

    fn init(page: Page, capacity: usize, spin_ns: i128) !Probe {
        const handles = try testing.allocator.alloc(?*ffi.Object, capacity);
        errdefer testing.allocator.free(handles);
        const indexes = try testing.allocator.alloc(u32, capacity);
        errdefer testing.allocator.free(indexes);
        const runs = try testing.allocator.alloc(u8, capacity);
        @memset(handles, null);
        @memset(runs, 0);
        for (indexes, 0..) |*index, i| index.* = @intCast(i);
        return .{ .page = page, .handles = handles, .indexes = indexes, .runs = runs, .spin_ns = spin_ns };
    }

    fn deinit(self: *Probe) void {
        testing.allocator.free(self.handles);
        testing.allocator.free(self.indexes);
        testing.allocator.free(self.runs);
    }

    fn arm(self: *Probe) !void {
        if (self.count == self.handles.len) return error.ProbeFull;
        const i = self.count;
        const scope = ffi.v8_HandleScope_New(self.page.isolate);
        const object = ffi.v8_Object_New(self.page.isolate) orelse return error.ObjectCreationFailed;
        if (scope) |s| ffi.v8_HandleScope_Dispose(s);
        self.handles[i] = object;
        self.count += 1;
        ffi.v8_Global_SetWeakFinalizer(@ptrCast(object), @ptrCast(&self.indexes[i]), null, finalizedCallback);
    }

    fn armMany(self: *Probe, n: usize) !void {
        for (0..n) |_| try self.arm();
    }

    /// `n` objects held strongly by their handles, armed only by `armHeld`:
    /// a collection an allocation starts meanwhile finds none of them dead.
    fn hold(self: *Probe, n: usize) !void {
        for (0..n) |_| {
            if (self.count == self.handles.len) return error.ProbeFull;
            const scope = ffi.v8_HandleScope_New(self.page.isolate);
            const object = ffi.v8_Object_New(self.page.isolate) orelse return error.ObjectCreationFailed;
            if (scope) |s| ffi.v8_HandleScope_Dispose(s);
            self.handles[self.count] = object;
            self.count += 1;
        }
    }

    /// Arm every held object at once: nothing is allocated between the
    /// first arm and the collection that follows, so one collection finds
    /// them all dead.
    fn armHeld(self: *Probe) void {
        for (self.handles[0..self.count], self.indexes[0..self.count]) |handle, *index| {
            ffi.v8_Global_SetWeakFinalizer(@ptrCast(handle.?), @ptrCast(index), null, finalizedCallback);
        }
    }

    /// A collection V8 runs by itself, with no safe point after it: what it
    /// found dead is queued on the agent.
    fn collect(self: *const Probe) void {
        ffi.v8_Debug_CollectHoldingFinalizers(self.page.isolate);
    }

    /// Dispose an armed object's handle while its finalizer waits: its
    /// owner's end, which cancels the finalizer.
    fn cancel(self: *Probe, i: usize) void {
        if (self.handles[i]) |handle| ffi.v8_Object_Dispose(handle);
        self.handles[i] = null;
    }

    /// The armed objects in `from..to` whose finalizer has run.
    fn ranIn(self: *const Probe, from: usize, to: usize) usize {
        var n: usize = 0;
        for (self.runs[from..to]) |r| n += r;
        return n;
    }

    fn finalizedCallback(data: ?*anyopaque, _: usize) callconv(.c) void {
        const index: *const u32 = @ptrCast(@alignCast(data.?));
        const self = &probe.?;
        if (self.spin_ns > 0) spin(self.spin_ns);
        self.runs[index.*] += 1;
        self.finalized += 1;
        if (self.handles[index.*]) |handle| ffi.v8_Object_Dispose(handle);
        self.handles[index.*] = null;
    }
};
var probe: ?Probe = null;

/// A page and `armed` objects of `spin_ns` each, dead and queued by one
/// collection of V8's own: nothing of Zig's has run. Room for `capacity`.
fn begin(armed: usize, capacity: usize, spin_ns: i128) !*Probe {
    const page = try Page.open();
    probe = try Probe.init(page, capacity, spin_ns);
    const self = &probe.?;
    try self.armMany(armed);
    if (armed != 0) {
        self.collect();
        try testing.expectEqual(armed, page.queued());
        try testing.expectEqual(@as(usize, 0), self.finalized);
    }
    return self;
}

/// The agent's end - its last forced collections run what still waits, the
/// probe alive - then the probe.
fn end() void {
    test_agent.close();
    if (probe) |*p| p.deinit();
    probe = null;
}

// ============================================================================
// Inside a task: the binding's return into script
// ============================================================================

// The shape of the stall: one collection queued many finalizers, and the
// script's next binding exit ran all of them. 400 finalizers of 20 us are
// 8 ms of work; the exit runs one slice of it (500 us, the clock read every
// 8 records) and the rest stay owed. Chrome's mutator finalizes at most
// 500 us at an allocation that needs memory
// (cppgc-internal/object-allocator.cc:265).
test "a binding's return into script runs the queued finalizers for one slice, and the rest wait owed" {
    const self = try begin(400, 400, 20 * ns_per_us);
    defer end();
    const page = self.page;

    const t0 = clock.monotonicNanos();
    try page.callBinding();
    const took = clock.monotonicNanos() - t0;
    const ran = self.finalized;
    const stats = page.stats();
    // In records, not wall time - a loaded host may deschedule the thread
    // inside the slice: 500 us is 25 records of 20 us, the clock is read
    // every 8, and the first exit's slice is the only one (the second exit
    // of the call is paced).
    if (ran == 0 or ran > 48)
        std.debug.print("400 queued finalizers of 20 us each: one binding call ran {d} of them in {d} us (longest in-script slice {d} us)\n", .{ ran, @divTrunc(took, ns_per_us), stats.longest_in_script_ns / ns_per_us });
    try testing.expect(ran >= 1);
    try testing.expect(ran <= 48);
    try testing.expectEqual(400 - ran, page.queued());
    try testing.expect(page.owed() & DeferredTeardown.Owed.finalizers_mask != 0);

    // The rest run where they are owed - here the pump, a slice at a time.
    while (ffi.v8_Platform_PumpMessageLoop(page.isolate)) {}
    try testing.expectEqual(@as(usize, 400), self.finalized);
    try testing.expectEqual(@as(usize, 400), self.ranIn(0, 400));
    try testing.expectEqual(@as(usize, 0), page.queued());
    try testing.expectEqual(@as(u8, 0), page.owed());
}

// After a slice that ran out of time, the script runs for the pacing gap
// before the next in-script slice: at most 2/3 of the task's time at the
// defaults (500 us of finalizers per 0.25 ms of script; ruling finpile1-2).
test "after a slice that ran out of time, the next in-script slice waits for the pacing gap" {
    const self = try begin(400, 400, 20 * ns_per_us);
    defer end();
    const page = self.page;
    // Every exit asks the clock, and the gap is long.
    page.slicing(.{ .gap_ns = 60 * ns_per_s, .skip_exits = 0 });

    try page.callBinding();
    const first = self.finalized;
    if (first == 0 or first >= 400) std.debug.print("the first binding call after the collection ran {d} of 400 finalizers\n", .{first});
    try testing.expect(first >= 1 and first < 400);
    try page.exits(100);
    try testing.expectEqual(first, self.finalized);

    // The gap is over: the next exit runs a slice.
    page.slicing(.{ .gap_ns = 0, .skip_exits = 0 });
    try page.exits(1);
    const second = self.finalized;
    try testing.expect(second > first);

    // The defaults: a slice once 0.25 ms of script has passed.
    page.slicing(.{});
    spin(3 * ns_per_ms);
    try page.exits(64);
    try testing.expect(self.finalized > second);
}

// Between tasks, the pump runs at most 5 ms of finalizers a call - Chrome's
// IncrementalSweepTask, a posted task of at most kMaxSweepDuration
// (cppgc-internal/sweeper.cc:1448) - and pumping on runs every one.
test "between tasks a pump runs at most a 5 ms slice, and pumping on runs every finalizer" {
    const self = try begin(1000, 1000, 20 * ns_per_us);
    defer end();
    const page = self.page;

    const t0 = clock.monotonicNanos();
    try testing.expect(ffi.v8_Platform_PumpMessageLoop(page.isolate));
    const took = clock.monotonicNanos() - t0;
    const ran = self.finalized;
    // In records (see the binding exit's test): 5 ms is 250 records of
    // 20 us, read every 8.
    if (ran == 0 or ran > 300)
        std.debug.print("1000 queued finalizers of 20 us each: one pump ran {d} of them in {d} us\n", .{ ran, @divTrunc(took, ns_per_us) });
    try testing.expect(ran >= 1 and ran <= 300);

    while (ffi.v8_Platform_PumpMessageLoop(page.isolate)) {}
    try testing.expectEqual(@as(usize, 1000), self.finalized);
    try testing.expectEqual(@as(usize, 0), page.queued());
    try testing.expectEqual(@as(u8, 0), page.owed());
}

// The full drains stay: what the operations built on a forced collection
// promise - what it found dead is finalized when they return - holds with a
// slice's remainder waiting too. V8 runs its own second pass synchronously
// at a forced collection (src/handles/global-handles.cc:879-889).
test "a requested collection and a critical memory-pressure signal still run every queued finalizer before they return" {
    const self = try begin(400, 700, 20 * ns_per_us);
    defer end();
    const page = self.page;

    try page.callBinding();
    try testing.expect(self.finalized < 400);
    protocol.requestGarbageCollection(test_agent.agent());
    try testing.expectEqual(@as(usize, 400), self.finalized);
    try testing.expectEqual(@as(usize, 0), page.queued());

    try self.armMany(300);
    self.collect();
    try page.callBinding();
    try testing.expect(self.finalized < 700);
    ffi.v8_Isolate_MemoryPressureNotification(page.isolate, .critical);
    try testing.expectEqual(@as(usize, 700), self.finalized);
    try testing.expectEqual(@as(usize, 0), page.queued());
    try testing.expectEqual(@as(u8, 0), page.owed());
}

// THE BOUND. Chrome finishes the previous sweep - destructors included -
// before the next full collection starts marking (heap.cc:1868-1874,
// :2243-2245). Crane cannot run a finalizer inside a collection, so the first
// safe point after a later collection queues runs every record an earlier
// one queued, whatever the slice's budget; only the newest batch is sliced.
// So at most one collection's dead objects wait past the next collection.
test "what an earlier collection queued all runs at the first safe point after a later collection queues, and only the newest batch is sliced" {
    const self = try begin(400, 410, 20 * ns_per_us);
    defer end();
    const page = self.page;

    try page.callBinding();
    const first = self.finalized;
    try testing.expect(first >= 1 and first < 400);

    try self.armMany(10);
    self.collect();
    try page.callBinding();
    const stats = page.stats();
    const earlier = self.ranIn(0, 400);
    const later = self.ranIn(400, 410);
    if (earlier != 400 or later >= 10)
        std.debug.print("after a later collection: {d} of the earlier 400 and {d} of the later 10 ran ({d} forced finishes, at most {d} records)\n", .{ earlier, later, stats.forced_finishes, stats.forced_records_max });
    try testing.expectEqual(@as(usize, 400), earlier);
    try testing.expect(later < 10);
    try testing.expect(stats.forced_finishes >= 1);
    try testing.expect(stats.forced_records_max >= 400 - first);

    while (ffi.v8_Platform_PumpMessageLoop(page.isolate)) {}
    try testing.expectEqual(@as(usize, 410), self.finalized);
}

// The long loop of lane v8up b6 (300,000 Events dropped in one script ended
// at 392 MB while every finalizer waited for the task's end, 168 MB with
// the binding exit as their safe point), at the slowest pacing: only a new
// collection's first exit runs a slice. The bound alone keeps the backlog
// to the newest collection's records.
test "300,000 Events dropped in one script at the slowest pacing: no record of an earlier collection outlives a later one's first safe point" {
    const self = try begin(0, 1, 0);
    defer end();
    const page = self.page;
    page.slicing(.{ .gap_ns = 600 * ns_per_s });
    const scope = test_agent.own_scope.?;
    const freed_before = scope.slab.stats().total_freed;
    const made_before = scope.slab.stats().total_allocated;

    try page.run("for (let i = 0; i < 300000; i++) new Event('x');");

    const made = scope.slab.stats().total_allocated - made_before;
    const freed = scope.slab.stats().total_freed - freed_before;
    const stats = page.stats();
    const waiting = page.queued();
    if (freed == 0 or stats.older_left_max != 0 or waiting > stats.latest_batch)
        std.debug.print("300,000 Events, slowest pacing: {d} made, {d} freed inside the script, {d} waiting at its end (latest batch {d}); an earlier collection's records left waiting by a slice: at most {d}; {d} forced finishes\n", .{ made, freed, waiting, stats.latest_batch, stats.older_left_max, stats.forced_finishes });
    try testing.expect(made >= 300_000);
    try testing.expect(freed != 0);
    try testing.expectEqual(@as(u64, 0), stats.older_left_max);
    try testing.expect(waiting <= stats.latest_batch);
}

// ============================================================================
// Inside a callback: the fresh finalizers, sliced too
// ============================================================================

const Builtins = struct {
    var page: ?Page = null;

    /// collect(): a collection of V8's own, both passes, no safe point after.
    fn collectSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        ffi.v8_Debug_CollectHoldingFinalizers(page.?.isolate);
        return .undefined;
    }

    /// queued(): the finalizers waiting now.
    fn queuedSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        return .{ .number = @floatFromInt(page.?.queued()) };
    }

    var collect_function: runtime.BuiltinFunction = .{ .steps = collectSteps, .data = null };
    var queued_function: runtime.BuiltinFunction = .{ .steps = queuedSteps, .data = null };

    fn define(p: Page) !void {
        page = p;
        try protocol.defineBuiltinFunction(p.realm, "collect", 0, &collect_function);
        try protocol.defineBuiltinFunction(p.realm, "queued", 0, &queued_function);
    }
};

/// Invoke `globalThis[name]` as a native algorithm invokes a callback
/// (engine.invokeCallbackFunction, which the adapter counts).
fn invoke(page: Page, name: []const u8) !void {
    var source_buffer: [64]u8 = undefined;
    const source = try std.fmt.bufPrint(&source_buffer, "globalThis.{s}", .{name});
    const function = try protocol.evaluateClassicScript(page.realm, .{ .utf8 = source }, "", null, Ignored.reporter);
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
}

/// Three counts a script joined with commas.
fn readCounts(page: Page, source: []const u8) ![3]u64 {
    const text = try page.evalString(source);
    defer testing.allocator.free(text);
    var out: [3]u64 = undefined;
    var it = std.mem.splitScalar(u8, text, ',');
    for (&out) |*n| n.* = try std.fmt.parseInt(u64, it.next() orelse return error.BadCounts, 10);
    return out;
}

// Inside a callback, a binding's return into the callback's own script runs
// the FRESH finalizers (finalizer_safe_point.zig): the same budget and pacing
// hold there. Two records a slice, no gap: one exit runs two.
test "inside a callback the fresh finalizers run in slices too" {
    const self = try begin(0, 1, 0);
    defer end();
    const page = self.page;
    defer Builtins.page = null;
    try Builtins.define(page);
    page.slicing(.{ .max_records = 2, .gap_ns = 0, .skip_exits = 0 });
    try page.run(
        \\globalThis.work = function () {
        \\  for (let i = 0; i < 40; i++) new Event('x');
        \\  collect();
        \\  const before = queued();
        \\  void kept.type;
        \\  const one = queued();
        \\  for (let i = 0; i < 400; i++) void kept.type;
        \\  globalThis.counts = [before, one, queued()].join();
        \\};
    );
    try invoke(page, "work");
    const counts = try readCounts(page, "globalThis.counts");
    const first_exit = @as(i64, @intCast(counts[0])) - @as(i64, @intCast(counts[1]));
    const all_exits = @as(i64, @intCast(counts[0])) - @as(i64, @intCast(counts[2]));
    if (first_exit != 2 or all_exits < 40)
        std.debug.print("inside the callback: {d} waiting after the collection, {d} after one exit, {d} after 400 more\n", .{ counts[0], counts[1], counts[2] });
    try testing.expectEqual(@as(i64, 2), first_exit);
    try testing.expect(all_exits >= 40);
    // Depth zero runs whatever waited for it.
    page.slicing(.{});
    while (ffi.v8_Platform_PumpMessageLoop(page.isolate)) {}
    try testing.expectEqual(@as(usize, 0), page.queued());
}

// A look inside a callback leaves what it has no time for where it is. Lane
// finpace1's measurement window found each look of streams.enqueue-read
// costing 4-5 ms with 550,000 records waiting: the look took the list whole
// and put the unlooked rest back, a pass over everything that waits. With
// 100,000 waiting that no callback may run (plain objects armed by the test
// are never fresh), one exit's look stays within its slice. They are all the
// newest collection's: a record of an EARLIER collection is looked at
// whatever the budget (the bound), so the page's script runs before the
// collection, and the objects are held strongly until all are armed at once
// (a scavenge while they are made would queue the first ones earlier).
test "inside a callback, a look's cost does not grow with the records that wait" {
    const self = try begin(0, 100_000, 0);
    defer end();
    const page = self.page;
    defer Builtins.page = null;
    try Builtins.define(page);
    try page.run("globalThis.look = function () { void kept.type; };");
    try self.hold(100_000);
    self.armHeld();
    self.collect();
    const before = page.stats();
    if (before.latest_batch != 100_000 or before.older_waiting != 0)
        std.debug.print("after the collection: {d} records of the newest collection wait, {d} of earlier ones\n", .{ before.latest_batch, before.older_waiting });
    try testing.expectEqual(@as(u64, 100_000), before.latest_batch);
    try testing.expectEqual(@as(u64, 0), before.older_waiting);

    // Five looks, each counted whole in retired instructions (every exit
    // looks: no pacing gap). The slice's time is 0, so each look ends at its
    // first look at the clock (after kSliceClockEvery = 8 records,
    // v8_wrapper.cpp v8_Isolate_RunFreshFinalizers) whatever the host's speed
    // or load: the work of a look is that of a fixed number of records. Putting the unlooked rest
    // back - a pass over all 100,000 - was 18 ms (Linux) and 36 ms (macOS) of
    // Debug work at EVERY look. Counted, not timed (tests/AGENTS.md, "Tests
    // come first"): a host that deschedules the thread inside a look
    // (finflake1: 36 ms on chat2 in 1 of 32 loaded launches) moves no count.
    page.slicing(.{ .in_script_ns = 0, .gap_ns = 0, .skip_exits = 0 });
    const looks = 5;
    var costliest: u64 = 0;
    for (0..looks) |_| {
        var counter = try instruction_count.Counter.start();
        defer counter.deinit();
        try invoke(page, "look");
        costliest = @max(costliest, counter.read());
    }
    const stats = page.stats();
    // Plain Debug, the pool (lane count1, 2026-12-14): a look 120,844
    // instructions on Linux x86-64, 163,782 on macOS arm64; a pass over the
    // 100,000 records is tens of millions. Every look is held to it: a count,
    // unlike a time, has no descheduled look to forgive.
    const limit = instruction_count.budget(if (builtin.os.tag == .macos) 1_600_000 else 1_200_000);
    std.debug.print("100,000 records waiting: {d} look(s) inside the callback, the costliest {d} instructions (bound {d}), {d} forced finishes\n", .{ stats.in_script_slices, costliest, limit, stats.forced_finishes });
    try testing.expect(costliest <= limit);
    try testing.expectEqual(@as(u64, looks), stats.in_script_slices);
    try testing.expectEqual(@as(u64, 0), stats.forced_finishes);
    // None of them was fresh: all wait, for depth zero.
    try testing.expectEqual(@as(usize, 0), self.finalized);
    try testing.expectEqual(@as(usize, 100_000), page.queued());
}

// ============================================================================
// Teardown order: records left waiting between slices
// ============================================================================

// A slice leaves records waiting across things that end their owners. Each
// must find them as before: a cancelled record is freed uncalled, a realm's
// end takes its own records off the queue (its cache finalizes them), and
// the agent's end runs the rest exactly once. The realm's freed state is
// poisoned (runtime.BrowserScope.poisonsFreedStateByDefault, MallocScribble
// for C++): a slice that touched a record its owner ended would read it.
test "records left waiting between slices meet a cancel, a realm's end and the agent's end, under the poisoning allocators" {
    const baseline = ffi.v8_Debug_LiveWeakCallbackData();
    const self = try begin(8, 32, 0);
    var ended = false;
    defer if (!ended) end();
    const page = self.page;
    // One record a slice, and only a new collection's first exit slices.
    const one_a_collection: ffi.FinalizerSlicing = .{ .max_records = 1, .gap_ns = 600 * ns_per_s, .skip_exits = 0 };
    const one_an_exit: ffi.FinalizerSlicing = .{ .max_records = 1, .gap_ns = 0, .skip_exits = 0 };

    // A cancel between slices.
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(@as(usize, 1), self.finalized);
    const cancelled: usize = if (self.runs[5] == 0) 5 else 6;
    self.cancel(cancelled);
    page.slicing(one_an_exit);
    try page.exits(32);
    try testing.expectEqual(@as(usize, 7), self.finalized);
    try testing.expectEqual(@as(u8, 0), self.runs[cancelled]);
    try testing.expectEqual(@as(usize, 0), page.queued());

    // A realm's end between slices.
    const other = try protocol.createWindowRealm(&windowRealmOptions(test_agent.agent()));
    var other_ended = false;
    defer if (!other_ended) protocol.destroyWindowRealm(other, .global_detached);
    try protocol.runClassicScript(other, .{ .utf8 = "{ const made = []; for (let i = 0; i < 50; i++) made.push(new Event('x')); }" }, "", null, Ignored.reporter);
    page.slicing(one_a_collection);
    self.collect();
    const waiting = page.queued();
    try testing.expect(waiting >= 50);
    try page.callBinding();
    try testing.expectEqual(waiting - 1, page.queued());
    protocol.destroyWindowRealm(other, .global_detached);
    other_ended = true;
    // Its cache took its own records off the queue (at most one of the 50
    // ran in the slice).
    try testing.expect(page.queued() + 50 <= waiting);
    page.slicing(one_an_exit);
    try page.exits(64);
    try testing.expectEqual(@as(usize, 0), page.queued());

    // The agent's end between slices.
    try self.armMany(8);
    self.collect();
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(@as(usize, 8), self.finalized);
    ended = true;
    test_agent.close();
    try testing.expectEqual(@as(usize, 15), self.finalized);
    for (self.runs[0..16], 0..) |r, i| try testing.expectEqual(@as(u8, if (i == cancelled) 0 else 1), r);
    for (self.handles[0..16]) |handle| try testing.expect(handle == null);
    self.deinit();
    probe = null;
    try testing.expectEqual(baseline, ffi.v8_Debug_LiveWeakCallbackData());
}

// ============================================================================
// What a full collection predicted dead settles after its holders' finalizers
// ============================================================================

/// An agent with its own queue, told the DOM-memory figure of the scope its
/// realm's nodes are made in (a standalone scope of the test's own, as a
/// Browser tells its agent its scope's): a full collection's end of marking
/// predicts which trees die with the node wrappers it found dead
/// (dom.dying_trees: only trees counted in that figure), and the agent's
/// drains settle the prediction.
const FigurePage = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,
    queue: *DeferredTeardown,
    memory: *ExternalMemory,

    fn open(queue: *DeferredTeardown, memory: *ExternalMemory) !FigurePage {
        test_process.start();
        const agent = try protocol.createAgent(.{
            .can_block = false,
            .from_snapshot = false,
            .hooks = &test_process.no_hooks,
            .host = null,
            .deferred_teardown = queue,
            .external_memory = memory,
            .allocator = std.heap.c_allocator,
        });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&windowRealmOptions(agent));
        return .{ .agent = agent, .realm = realm, .queue = queue, .memory = memory };
    }

    fn close(self: FigurePage) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    fn isolate(self: FigurePage) *ffi.Isolate {
        return @ptrCast(@alignCast(self.agent));
    }

    fn run(self: FigurePage, source: []const u8) !void {
        try protocol.runClassicScript(self.realm, .{ .utf8 = source }, "", null, Ignored.reporter);
    }

    fn enter(self: FigurePage) bool {
        const entered = ffi.v8_Isolate_GetCurrent() != self.isolate();
        if (entered) ffi.v8_Isolate_Enter(self.isolate());
        return entered;
    }

    fn leave(self: FigurePage, entered: bool) void {
        if (entered) ffi.v8_Isolate_Exit(self.isolate());
    }
};

// dom.dying_trees' rule: a tree whose root's wrapper died in a full
// collection, and whose only other reference is a holder that died in the
// same collection (a live HTMLCollection of its paragraphs), dies - its bytes
// leave the figure inside the collection, and each tree's queueing takes them
// from the predicted pool once the wrapper's reference AND the holder's are
// released. The holder's reference goes with its finalizer. Settling - what
// is left in the pool goes back, each tree still alive counted as a
// misprediction - must wait for the finalizers of that collection too, not
// only for the node wrappers' releases: with one record a slice, 49 of the
// 50 holders still hold their trees when the releases are done.
test "what a full collection predicted dead settles only after that collection's finalizers have run" {
    var queue = DeferredTeardown.init(testing.allocator);
    defer queue.deinit();
    const own = test_process.OwnRuntime.begin(std.heap.c_allocator);
    defer own.end();
    const memory = &runtime.BrowserScope.standalone().?.dom_memory;
    const page = try FigurePage.open(&queue, memory);
    defer page.close();
    try page.run(
        \\globalThis.kept = new Event('kept');
        \\globalThis.doc = new Document().implementation.createHTMLDocument('');
        \\globalThis.trees = [];
        \\for (let k = 0; k < 50; k++) {
        \\  const root = doc.createElement('div');
        \\  root.innerHTML = '<p><b>x</b></p>'.repeat(20);
        \\  const paragraphs = root.getElementsByTagName('p');
        \\  void paragraphs.length;
        \\  trees.push([root, paragraphs]);
        \\}
    );
    try page.run("void kept.type;");
    try page.run("trees = null;");
    const before = queue.books;

    // One full collection of V8's own, no safe point after it.
    {
        const entered = page.enter();
        defer page.leave(entered);
        ffi.v8_Debug_CollectHoldingFinalizers(page.isolate());
    }
    const held = queue.books;
    if (held.predicted - before.predicted < 50) std.debug.print("the collection predicted {d} trees dead\n", .{held.predicted - before.predicted});
    try testing.expect(held.predicted - before.predicted >= 50);

    // One record a slice, and no further slice in script: the node
    // wrappers' releases run, 49 holders' finalizers still wait.
    ffi.v8_test_SetFinalizerSlicing(page.isolate(), &.{ .max_records = 1, .gap_ns = 600 * ns_per_s, .skip_exits = 0 });
    try page.run("void kept.type;");
    const mid = queue.books;
    if (mid.mispredicted != held.mispredicted or mid.put_back_bytes != held.put_back_bytes)
        std.debug.print("settled with holders' finalizers waiting: {d} mispredicted, {d} B put back\n", .{ mid.mispredicted - held.mispredicted, mid.put_back_bytes - held.put_back_bytes });
    try testing.expectEqual(held.mispredicted, mid.mispredicted);
    try testing.expectEqual(held.put_back_bytes, mid.put_back_bytes);

    // The rest of the finalizers: every tree queued, nothing put back.
    ffi.v8_test_SetFinalizerSlicing(page.isolate(), &.{});
    {
        const entered = page.enter();
        defer page.leave(entered);
        while (ffi.v8_Platform_PumpMessageLoop(page.isolate())) {}
    }
    try page.run("void kept.type;");
    queue.drainAll();
    const after = queue.books;
    try testing.expectEqual(held.mispredicted, after.mispredicted);
    try testing.expectEqual(held.put_back_bytes, after.put_back_bytes);
    try testing.expect(after.queued - held.queued >= 50);
    try testing.expectEqual(@as(usize, 0), memory.predicted);
}
