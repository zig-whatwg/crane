//! A finalizer a collection queued before the agent last passed a
//! depth-zero safe point runs at a binding's return into a callback's
//! script, in the same slices as a fresh one (lane finpile1, GitHub #98).
//!
//! Lane finpile1's census of streams.enqueue-read (wpt-results/lanes/
//! finpile1/c1/, three launches): one mark-compact found about 570,000
//! wrappers dead - the ReadableStreams, controllers and readers the previous
//! workload made. The page's async loop returns into script at depth zero
//! about 46,000 times, and each such exit ran a slice of them. But about half
//! of the in-script budget went to the binding exits inside the underlying
//! source's pull() callback, where every record was judged "made before this
//! callback" and could not run: a native frame below the callback might hold
//! its object (finalizer_safe_point.zig, "Inside a callback"). About 200 ms
//! later a collection queued three new records, and the bound ran the
//! 315,000-368,000 still waiting at once: 74-87 ms.
//!
//! What lets such a record run inside a callback is the order of two events
//! on the agent, not how the object was made. Its wrapper was found dead by
//! collection E. When the agent has since reached a depth-zero safe point X
//! (a binding's return into script with no DOM algorithm on the stack, not
//! beneath a running finalizer), every frame that was on the stack at E and
//! could hold the object has returned, the frames still there hold nothing
//! the queue may not finalize (X may run any record), and every frame pushed
//! since began after E found the object unreachable. So the record may run
//! at any later safe point, as it could have at X (v8_wrapper.cpp
//! `IsolateData::cleared_epoch`). The default stays: a record no depth-zero
//! safe point has passed waits for depth zero.
//!
//! The armed objects are plain objects of the test agent's own context with
//! a finalizer of the test's (v8_Global_SetWeakFinalizer, as the wrapper
//! cache arms a wrapper), never fresh by construction; the collections that
//! queue them are V8's own (v8_Debug_CollectHoldingFinalizers: no safe point
//! after the collection). The realm's-end case uses Events, wrapper cache
//! records whose instances the realm's end frees under the poisoning
//! allocators.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");
const interfaces = @import("interfaces");
const clock = @import("clock");

const DeferredTeardown = runtime.gc.DeferredTeardown;

const ns_per_us = std.time.ns_per_us;
const ns_per_s = std.time.ns_per_s;

fn spin(ns: i128) void {
    const until = clock.monotonicNanos() + ns;
    while (clock.monotonicNanos() < until) std.atomic.spinLoopHint();
}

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

/// A slice's time budget no host's scheduler can spend: a test whose claim is
/// which records MAY run, or how many a RECORD bound lets through, takes the
/// wall clock out of the slice (lesson testing-a-wall-clock-upper-bound-fails-
/// under-pool-load-assert-on-the-record). The queue reads the clock every
/// eighth record and ends the slice at the deadline, so a 500 us slice that
/// is descheduled for a while runs 8, 16, ... records of the 10 or 200 a test
/// counts on (GitHub #102: 200 expected, 128-168 found, on a loaded host and
/// alone on a slow one).
const unbounded_ns: i64 = 3600 * ns_per_s;
/// Every queued record may run at the next safe point, in any context.
const unbounded: ffi.FinalizerSlicing = .{ .in_script_ns = unbounded_ns, .task_ns = unbounded_ns, .gap_ns = 0, .skip_exits = 0 };

/// `n` records at every exit, and nothing else ends a slice.
fn records(n: u32) ffi.FinalizerSlicing {
    return .{ .in_script_ns = unbounded_ns, .gap_ns = 0, .skip_exits = 0, .max_records = n };
}

/// One record a slice, and then no other until a collection queues more:
/// a depth-zero exit that passes the agent's safe point and runs one record.
const one_a_collection: ffi.FinalizerSlicing = .{ .max_records = 1, .gap_ns = 600 * ns_per_s, .skip_exits = 0 };
/// One record at every exit.
const one_an_exit: ffi.FinalizerSlicing = .{ .max_records = 1, .gap_ns = 0, .skip_exits = 0 };

const Page = struct {
    isolate: *ffi.Isolate,
    realm: runtime.Context,
    queue: *DeferredTeardown,

    fn open() !Page {
        const isolate = try test_agent.open(.{});
        const realm = try test_agent.windowRealm(&windowRealmOptions(test_agent.agent()));
        const queue = protocol.deferredTeardownOf(test_agent.agent()) orelse return error.NoQueue;
        const page: Page = .{ .isolate = isolate, .realm = realm, .queue = queue };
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

    /// One binding's return into script at depth zero (an Event's `type`
    /// getter): the agent's safe point.
    fn callBinding(self: Page) !void {
        try self.run("void (globalThis.kept ??= new Event('kept')).type;");
    }

    /// `n` such returns in one script.
    fn exits(self: Page, n: usize) !void {
        var buffer: [96]u8 = undefined;
        try self.run(try std.fmt.bufPrint(&buffer, "for (let i = 0; i < {d}; i++) void kept.type;", .{n}));
    }

    fn queued(self: Page) usize {
        return ffi.v8_Debug_QueuedFinalizers(self.isolate);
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

/// The armed objects and what their finalizers did.
const Probe = struct {
    page: Page,
    handles: []?*ffi.Object,
    indexes: []u32,
    runs: []u8,
    count: usize = 0,
    finalized: usize = 0,
    /// Each finalizer works this long, as an instance's teardown does.
    spin_ns: i128 = 0,
    /// The object `cancel()` cancelled from script (V8's first passes queue
    /// in no promised order, so the test does not name it in advance).
    cancelled: ?usize = null,
    /// Runs inside the finalizer of the object at `hook_index`, before it
    /// returns (the beneath-a-finalizer case).
    hook: ?*const fn (self: *Probe) void = null,
    hook_index: u32 = 0,

    fn init(page: Page, capacity: usize) !Probe {
        const handles = try testing.allocator.alloc(?*ffi.Object, capacity);
        errdefer testing.allocator.free(handles);
        const indexes = try testing.allocator.alloc(u32, capacity);
        errdefer testing.allocator.free(indexes);
        const runs = try testing.allocator.alloc(u8, capacity);
        @memset(handles, null);
        @memset(runs, 0);
        for (indexes, 0..) |*index, i| index.* = @intCast(i);
        return .{ .page = page, .handles = handles, .indexes = indexes, .runs = runs };
    }

    fn deinit(self: *Probe) void {
        testing.allocator.free(self.handles);
        testing.allocator.free(self.indexes);
        testing.allocator.free(self.runs);
    }

    /// `n` objects held strongly by their handles, not armed yet: a
    /// collection an allocation starts meanwhile finds none of them dead.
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

    /// Arm the held objects from `from` on, all at once: nothing is allocated
    /// between the first arm and the collection that follows, so one
    /// collection finds them all dead.
    fn armHeld(self: *Probe, from: usize) void {
        for (self.handles[from..self.count], self.indexes[from..self.count]) |handle, *index| {
            if (handle) |h| ffi.v8_Global_SetWeakFinalizer(@ptrCast(h), @ptrCast(index), null, finalizedCallback);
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

    fn finalizedCallback(data: ?*anyopaque, _: usize) callconv(.c) void {
        const index: *const u32 = @ptrCast(@alignCast(data.?));
        const self = &probe.?;
        if (self.spin_ns > 0) spin(self.spin_ns);
        self.runs[index.*] += 1;
        self.finalized += 1;
        if (self.handles[index.*]) |handle| ffi.v8_Object_Dispose(handle);
        self.handles[index.*] = null;
        if (self.hook) |hook| if (index.* == self.hook_index) hook(self);
    }
};
var probe: ?Probe = null;

/// A page and a probe with room for `capacity` objects.
fn begin(capacity: usize) !*Probe {
    const page = try Page.open();
    probe = try Probe.init(page, capacity);
    return &probe.?;
}

/// The agent's end - its last forced collections run what still waits, the
/// probe alive - then the probe.
fn end() void {
    test_agent.close();
    if (probe) |*p| p.deinit();
    probe = null;
}

/// Script's view of the queue: functions a callback's script calls with no
/// binding of the queue's own (builtins are not counted as DOM algorithms).
const Builtins = struct {
    /// collect(): a collection of V8's own, no safe point after.
    fn collectSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        probe.?.collect();
        return .undefined;
    }

    /// queued(): the finalizers waiting now.
    fn queuedSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        return .{ .number = @floatFromInt(probe.?.page.queued()) };
    }

    /// armAll(): arm every held object.
    fn armAllSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        probe.?.armHeld(0);
        return .undefined;
    }

    /// cancel(): the owner of the first armed object whose finalizer has
    /// not run ends while the finalizer waits.
    fn cancelSteps(_: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        const self = &probe.?;
        for (0..self.count) |i| {
            if (self.runs[i] != 0 or self.handles[i] == null) continue;
            self.cancel(i);
            self.cancelled = i;
            break;
        }
        return .undefined;
    }

    var collect_function: runtime.BuiltinFunction = .{ .steps = collectSteps, .data = null };
    var queued_function: runtime.BuiltinFunction = .{ .steps = queuedSteps, .data = null };
    var arm_all_function: runtime.BuiltinFunction = .{ .steps = armAllSteps, .data = null };
    var cancel_function: runtime.BuiltinFunction = .{ .steps = cancelSteps, .data = null };

    fn define(p: Page) !void {
        try protocol.defineBuiltinFunction(p.realm, "collect", 0, &collect_function);
        try protocol.defineBuiltinFunction(p.realm, "queued", 0, &queued_function);
        try protocol.defineBuiltinFunction(p.realm, "armAll", 0, &arm_all_function);
        try protocol.defineBuiltinFunction(p.realm, "cancel", 0, &cancel_function);
    }
};

/// Invoke `globalThis[name]` as a native algorithm invokes a callback
/// (engine.invokeCallbackFunction, which the adapter counts). Reading the
/// function makes no binding call: no safe point runs before the callback.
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

/// A callback that counts what waits at its start, after its first binding
/// exit, and after 400 more (`globalThis.counts`).
const look_source =
    \\globalThis.look = function () {
    \\  const before = queued();
    \\  void kept.type;
    \\  const one = queued();
    \\  for (let i = 0; i < 400; i++) void kept.type;
    \\  globalThis.counts = [before, one, queued()].join();
    \\};
;

// ============================================================================
// R1: cleared records run inside a callback, a slice at a time
// ============================================================================

// streams.enqueue-read's shape: a collection queues what earlier script
// dropped, the agent passes a depth-zero safe point (which has time for one
// record), and then script runs inside a callback. Every frame that was on the
// stack at the collection has returned by the depth-zero exit, so the
// callback's binding exits run the rest - ten a slice, as a slice there is
// configured - instead of leaving them all for the next depth-zero exit.
test "records a collection queued before the agent's last depth-zero safe point run at a callback's binding exits, a slice at a time" {
    const self = try begin(200);
    defer end();
    const page = self.page;
    try Builtins.define(page);
    try page.run(look_source);
    try self.hold(200);
    self.armHeld(0);
    self.collect();
    try testing.expectEqual(@as(usize, 200), page.queued());

    // The depth-zero safe point after the collection: one record.
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(@as(usize, 1), self.finalized);

    // Inside a callback: ten a slice, every exit (the record bound alone: a
    // time budget would end the slice at the eighth record on a loaded host).
    page.slicing(records(10));
    try invoke(page, "look");
    const counts = try readCounts(page, "globalThis.counts");
    const stats = page.stats();
    if (counts[0] - counts[1] != 10 or counts[2] != 0)
        std.debug.print("inside the callback: {d} waiting at its start, {d} after one exit, {d} after 400 more; {d} run as cleared\n", .{ counts[0], counts[1], counts[2], stats.cleared_in_callback });
    try testing.expectEqual(@as(u64, 199), counts[0]);
    try testing.expectEqual(@as(u64, 10), counts[0] - counts[1]);
    try testing.expectEqual(@as(u64, 0), counts[2]);
    try testing.expectEqual(@as(usize, 200), self.finalized);
    try testing.expectEqual(@as(u64, 199), stats.cleared_in_callback);
    for (self.runs[0..200]) |r| try testing.expectEqual(@as(u8, 1), r);
}

// ============================================================================
// R2: the default stays - nothing proven, nothing runs inside a callback
// ============================================================================

// No depth-zero safe point since the collection: a frame that was on the
// stack when the collection found the objects dead may still be, so inside
// the callback they wait, and the next depth-zero exit runs them.
test "with no depth-zero safe point since their collection, records wait inside a callback for depth zero" {
    const self = try begin(200);
    defer end();
    const page = self.page;
    try Builtins.define(page);
    try page.run(look_source);
    try self.hold(200);
    self.armHeld(0);
    self.collect();

    page.slicing(.{ .max_records = 10, .gap_ns = 0, .skip_exits = 0 });
    try invoke(page, "look");
    const counts = try readCounts(page, "globalThis.counts");
    try testing.expectEqual(@as(u64, 200), counts[0]);
    try testing.expectEqual(@as(u64, 200), counts[2]);
    try testing.expectEqual(@as(usize, 0), self.finalized);
    try testing.expectEqual(@as(u64, 0), page.stats().cleared_in_callback);

    // Depth zero runs them: the first exit's slice may take every record.
    page.slicing(unbounded);
    try page.exits(1);
    try testing.expectEqual(@as(usize, 200), self.finalized);
    try testing.expectEqual(@as(usize, 0), page.queued());
}

// A collection INSIDE the callback, of objects made before it began: the
// callback's invoker began before the collection, and nothing has returned
// to depth zero since, so the records are neither fresh nor cleared.
test "records a collection inside a callback queued, of objects made before it, wait for depth zero" {
    const self = try begin(200);
    defer end();
    const page = self.page;
    try Builtins.define(page);
    try page.run(
        \\globalThis.inside = function () {
        \\  armAll();
        \\  collect();
        \\  const before = queued();
        \\  for (let i = 0; i < 400; i++) void kept.type;
        \\  globalThis.counts = [before, queued(), 0].join();
        \\};
    );
    try self.hold(200);
    page.slicing(.{ .max_records = 10, .gap_ns = 0, .skip_exits = 0 });
    try invoke(page, "inside");
    const counts = try readCounts(page, "globalThis.counts");
    try testing.expectEqual(@as(u64, 200), counts[0]);
    try testing.expectEqual(@as(u64, 200), counts[1]);
    try testing.expectEqual(@as(usize, 0), self.finalized);

    page.slicing(unbounded);
    try page.exits(1);
    try testing.expectEqual(@as(usize, 200), self.finalized);
    try testing.expectEqual(@as(usize, 0), page.queued());
}

/// The hook of the beneath-a-finalizer test: inside the finalizer of object
/// 0, hold and arm 100 more, collect them, and return into script at depth
/// zero once - beneath this finalizer.
fn collectAndExitBeneath(self: *Probe) void {
    const from = self.count;
    self.hold(100) catch @panic("probe full");
    self.armHeld(from);
    self.collect();
    self.page.callBinding() catch @panic("callBinding failed");
}

// A depth-zero exit beneath a running finalizer is not a safe point: the
// finalizer's own frames - a teardown under way - are below it. What a
// collection queued just before such an exit stays uncleared, and waits
// inside a callback.
test "a depth-zero exit beneath a running finalizer clears nothing" {
    const self = try begin(200);
    defer end();
    const page = self.page;
    try Builtins.define(page);
    try page.run(look_source);
    try self.hold(1);
    self.hook = collectAndExitBeneath;
    self.hook_index = 0;
    self.armHeld(0);
    self.collect();
    try testing.expectEqual(@as(usize, 1), page.queued());

    // The safe point runs object 0's finalizer, which queues 100 more and
    // returns into script at depth zero beneath itself.
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(@as(usize, 1), self.finalized);
    try testing.expectEqual(@as(usize, 100), page.queued());

    page.slicing(.{ .max_records = 10, .gap_ns = 0, .skip_exits = 0 });
    try invoke(page, "look");
    const counts = try readCounts(page, "globalThis.counts");
    try testing.expectEqual(@as(u64, 100), counts[0]);
    try testing.expectEqual(@as(u64, 100), counts[2]);
    try testing.expectEqual(@as(usize, 1), self.finalized);

    page.slicing(unbounded);
    try page.exits(1);
    try testing.expectEqual(@as(usize, 101), self.finalized);
    try testing.expectEqual(@as(usize, 0), page.queued());
}

// ============================================================================
// R3: teardown order - cleared records waiting inside callbacks
// ============================================================================

// Records cleared and left waiting between a callback's slices meet a cancel,
// the end of the realm whose cache owns them, and the agent's end. Each must
// find them as at depth zero: a cancelled record is freed uncalled, a realm's
// end takes its own records off the queue (its cache finalizes them), and the
// agent's end runs the rest exactly once. The realms' freed state is poisoned
// (runtime.BrowserScope.poisonsFreedStateByDefault, MallocScribble for C++):
// a slice that touched a record its owner ended would read it.
test "cleared records left waiting inside callbacks meet a cancel, a realm's end and the agent's end, under the poisoning allocators" {
    const baseline = ffi.v8_Debug_LiveWeakCallbackData();
    const self = try begin(64);
    var ended = false;
    defer if (!ended) end();
    const page = self.page;
    try Builtins.define(page);
    try page.run(
        \\globalThis.one = function () { void kept.type; };
        \\globalThis.cancelThenMany = function () {
        \\  void kept.type;
        \\  cancel();
        \\  for (let i = 0; i < 32; i++) void kept.type;
        \\};
        \\globalThis.many = function () { for (let i = 0; i < 64; i++) void kept.type; };
    );

    // A cancel between a callback's slices.
    try self.hold(8);
    self.armHeld(0);
    self.collect();
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(@as(usize, 1), self.finalized);
    page.slicing(one_an_exit);
    try invoke(page, "cancelThenMany");
    const cancelled = self.cancelled orelse return error.NothingCancelled;
    try testing.expectEqual(@as(usize, 7), self.finalized);
    try testing.expectEqual(@as(u8, 0), self.runs[cancelled]);
    try testing.expectEqual(@as(usize, 0), page.queued());
    try testing.expectEqual(@as(u64, 6), page.stats().cleared_in_callback);

    // A realm's end between two callbacks' slices.
    const other = try protocol.createWindowRealm(&windowRealmOptions(test_agent.agent()));
    var other_ended = false;
    defer if (!other_ended) protocol.destroyWindowRealm(other, .global_detached);
    try protocol.runClassicScript(other, .{ .utf8 = "{ const made = []; for (let i = 0; i < 50; i++) made.push(new Event('x')); }" }, "", null, Ignored.reporter);
    self.collect();
    const waiting = page.queued();
    try testing.expect(waiting >= 50);
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(waiting - 1, page.queued());
    page.slicing(one_an_exit);
    try invoke(page, "one");
    try testing.expectEqual(waiting - 2, page.queued());
    protocol.destroyWindowRealm(other, .global_detached);
    other_ended = true;
    // Its cache took its own records off the queue (at most two of the 50
    // ran in the slices).
    try testing.expect(page.queued() + 48 <= waiting);
    try invoke(page, "many");
    try testing.expectEqual(@as(usize, 0), page.queued());

    // The agent's end with cleared records waiting.
    const from = self.count;
    try self.hold(8);
    self.armHeld(from);
    self.collect();
    page.slicing(one_a_collection);
    try page.callBinding();
    try testing.expectEqual(@as(usize, 8), self.finalized);
    page.slicing(one_an_exit);
    try invoke(page, "one");
    try testing.expectEqual(@as(usize, 9), self.finalized);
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
// R5: the pacing gap at the defaults (ruling finpile1-2)
// ============================================================================

// After a slice that ran out of time, the defaults let script run for the
// pacing gap - 0.25 ms since ruling finpile1-2, 0.5 ms before (finpace1-4) -
// and then the next binding exit that asks the clock slices again: at most
// 2/3 of the task's time while records wait. Lane finpile1's window
// (wpt-results/lanes/finpile1/v1/) found that 0.5 ms (half the time) left
// streams.enqueue-read's 560,000-record pile undrained when the next
// collection came, and the bound finished 160,000-242,000 of them at once
// (35-54 ms); at 0.25 ms the slices drained it in 3 launches of 3. Nothing
// here sets the slicing: the isolate's own defaults are the ones measured.
// The queue lets 32 exits pass before it asks (skip_exits): the 33rd of the
// 40 exits asks, at least 0.26 ms after the slice ended.
test "at the defaults, a binding exit 0.26 ms after a slice ran out of time slices again" {
    const self = try begin(400);
    defer end();
    const page = self.page;
    self.spin_ns = 20 * ns_per_us;
    try self.hold(400);
    self.armHeld(0);
    self.collect();

    try page.callBinding();
    const first = self.finalized;
    if (first == 0 or first >= 400) std.debug.print("the first binding call after the collection ran {d} of 400 finalizers\n", .{first});
    try testing.expect(first >= 1 and first < 400);

    spin(260 * ns_per_us);
    try page.exits(40);
    if (self.finalized == first) std.debug.print("0.26 ms after a slice that ran out of time: no slice in 40 exits ({d} of 400 run)\n", .{first});
    try testing.expect(self.finalized > first);
}
