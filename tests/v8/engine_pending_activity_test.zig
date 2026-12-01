//! Why a wrapper is held: keepPlatformObjectAlive / releasePlatformObject, and
//! the wrapper cache's reasons for holding a wrapper strongly
//! (wrapper_cache.zig `Holds`, `shouldBeStrong`).
//!
//! A platform object with pending activity - a running Worker - must outlive
//! whatever script holds of it: Blink's ActiveScriptWrappable keeps the wrapper
//! alive while HasPendingActivity() is true, and only while it is. Crane's
//! first version held the wrapper with holdStrong, a window's document's
//! one-way hold, so a page that started and terminated many Workers pinned
//! every one until the realm ended. Each reason to hold a wrapper is now its
//! own flag, and the wrapper is weak only when no reason remains.
//!
//! Real V8, real collections: a full GC (LowMemoryNotification) runs the weak
//! callback of every wrapper nothing holds, and the callback runs the
//! instance's deinit - which is what these tests count.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;

const WrapperCache = v8.WrapperCache;

var test_isolate: ?*ffi.Isolate = null;
var test_data: ?*runtime.ContextData = null;
var test_cache: ?*WrapperCache = null;

/// An instance as (address, slab generation): a freed slot is reissued to the
/// next instance, so the address alone does not say which one it was.
const Made = struct {
    instance: *runtime.Instance,
    generation: u64,

    fn of(instance: *runtime.Instance) Made {
        return .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
    }
};

/// Instances whose deinit ran - the weak callback's onObjectFreed.
var freed: std.ArrayListUnmanaged(Made) = .empty;

fn countingDeinit(instance: *runtime.Instance) void {
    freed.append(std.heap.page_allocator, Made.of(instance)) catch {};
}

const mock_methods: u8 = 0;
/// An interface nobody owns (not a node, not a streams object, not a window's
/// Location): its wrapper takes the weak default.
const mock_vtable = runtime.VTable{
    .name = "MockPendingActivity",
    .deinit = countingDeinit,
    .methods_ptr = &mock_methods,
};
var mock_state: u64 = 0;

/// The test's own agent, ended with the test (test_process.TestAgent);
/// `reset` clears what the file caches of it.
var test_agent: test_process.TestAgent = .{ .reset = reset };

fn reset() void {
    test_isolate = null;
    test_data = null;
    test_cache = null;
    // Each test's agent has a standalone scope of its own, whose slab may
    // issue the same address at the same generation again: a record left
    // from an earlier test (verify mode runs them 10 times in one process)
    // would answer `wasFreed` for a live instance of a later one.
    freed.clearAndFree(std.heap.page_allocator);
}

fn setup() !void {
    const isolate = try test_agent.open(.{ .realm_allocator = std.heap.page_allocator });
    if (test_data == null) {
        const context = test_agent.context.?;
        const data = try test_agent.contextData(std.heap.page_allocator, .{ .engine_ctx = context });
        data.agent = @ptrCast(isolate);
        const cache = try std.heap.page_allocator.create(WrapperCache);
        cache.* = try WrapperCache.init(std.heap.page_allocator, @ptrCast(context));
        data.setV8WrapperCacheStorage(@ptrCast(cache));
        test_agent.endWith(.{ .call = .{ .call = endCache, .data = cache } });
        test_isolate = isolate;
        test_data = data;
        test_cache = cache;
    }
}

/// The test's wrapper cache ends before its realm's data and its agent, as a
/// realm's end takes its cache down (context_manager): every wrapper's weak
/// callback cleared, every instance torn down, and the cache out of the
/// thread's live caches (`wrappedElsewhere` reads every one of them).
fn endCache(cache: ?*anyopaque) void {
    const self: *WrapperCache = @ptrCast(@alignCast(cache.?));
    self.deinit();
    std.heap.page_allocator.destroy(self);
}

/// A new instance of the realm, wrapped: a real V8 object, owned by the
/// cache - as the binding leaves a platform object script has seen.
fn wrapped() !Made {
    const made = try unwrapped();
    try wrap(made);
    return made;
}

/// A new instance of the realm that script has not seen: no wrapper.
fn unwrapped() !Made {
    const instance = try runtime.BrowserScope.standalone().?.slab.alloc(&mock_vtable);
    instance.state = @ptrCast(&mock_state);
    instance.ctx = test_data.?;
    return Made.of(instance);
}

fn wrap(made: Made) !void {
    const wrapper = ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed;
    _ = try test_cache.?.set(made.instance, @ptrCast(wrapper), @ptrCast(test_isolate.?));
}

fn collect() void {
    ffi.v8_Isolate_RequestGarbageCollection(test_isolate.?);
}

fn wasFreed(made: Made) bool {
    for (freed.items) |f| if (f.instance == made.instance and f.generation == made.generation) return true;
    return false;
}

fn isStrong(made: Made) bool {
    const entry = test_cache.?.cache.get(made.instance) orelse return false;
    return entry.bits.strong;
}

/// Whether the cache keeps a record for `made`'s address - asked of its map,
/// never through the instance, which may be freed by now (the heap zeroes a
/// freed slot's Instance words; `get` reads its vtable).
fn isCached(made: Made) bool {
    return test_cache.?.cache.get(made.instance) != null;
}

test "a wrapper nothing holds is weak, and a full GC frees its instance" {
    defer test_agent.close();
    try setup();
    const plain = try wrapped();
    // The predicate's default: no reason, not a node, never held - weak.
    try std.testing.expect(!isStrong(plain));
    collect();
    try std.testing.expect(wasFreed(plain));
}

test "a kept wrapper survives a full GC; released, it is collected and its deinit runs" {
    defer test_agent.close();
    try setup();
    const worker = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(worker.instance);
    try std.testing.expect(isStrong(worker));
    collect();
    try std.testing.expect(!wasFreed(worker));
    try std.testing.expect(isCached(worker));

    v8.worker_realm.releasePlatformObject(worker.instance);
    try std.testing.expect(!isStrong(worker));
    collect();
    try std.testing.expect(wasFreed(worker));
}

test "pending activity is counted: each keep is ended by its own release" {
    defer test_agent.close();
    try setup();
    // Two owners keep one object - a script element's queued task and its
    // fetch (WebKit's m_pendingActivityInstanceCount, design 2.3): the first
    // owner's release leaves the second's keep.
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    v8.worker_realm.releasePlatformObject(kept.instance);
    try std.testing.expect(isStrong(kept));
    collect();
    try std.testing.expect(!wasFreed(kept));
    try std.testing.expect(isCached(kept));
    v8.worker_realm.releasePlatformObject(kept.instance);
    try std.testing.expect(!isStrong(kept));
    collect();
    try std.testing.expect(wasFreed(kept));
}

test "pending activity kept twice before the wrapper exists is taken whole by the wrapper" {
    defer test_agent.close();
    try setup();
    const early = try unwrapped();
    try v8.worker_realm.keepPlatformObjectAlive(early.instance);
    try v8.worker_realm.keepPlatformObjectAlive(early.instance);
    v8.worker_realm.releasePlatformObject(early.instance);
    try wrap(early);
    try std.testing.expect(isStrong(early));
    collect();
    try std.testing.expect(!wasFreed(early));
    v8.worker_realm.releasePlatformObject(early.instance);
    collect();
    try std.testing.expect(wasFreed(early));
}

test "releasing pending activity leaves a wrapper held for another reason" {
    defer test_agent.close();
    try setup();
    // A window's document's hold (holdStrong) and pending activity are
    // separate reasons: ending one leaves the other.
    const both = try wrapped();
    v8.wrapper_cache_mod.holdStrong(both.instance);
    try v8.worker_realm.keepPlatformObjectAlive(both.instance);
    v8.worker_realm.releasePlatformObject(both.instance);
    try std.testing.expect(isStrong(both));
    collect();
    try std.testing.expect(!wasFreed(both));
    try std.testing.expect(isCached(both));
}

test "a hold placed before the wrapper exists is taken by the wrapper when it is made" {
    defer test_agent.close();
    try setup();
    // A timeout signal's timer is armed before the binding wraps the signal.
    const early = try unwrapped();
    try v8.worker_realm.keepPlatformObjectAlive(early.instance);
    try wrap(early);
    try std.testing.expect(isStrong(early));
    collect();
    try std.testing.expect(!wasFreed(early));
    v8.worker_realm.releasePlatformObject(early.instance);
    collect();
    try std.testing.expect(wasFreed(early));

    // Released before it was wrapped: nothing is left to take.
    const brief = try unwrapped();
    try v8.worker_realm.keepPlatformObjectAlive(brief.instance);
    v8.worker_realm.releasePlatformObject(brief.instance);
    try wrap(brief);
    try std.testing.expect(!isStrong(brief));
    collect();
    try std.testing.expect(wasFreed(brief));
}

test "a hold recorded for a freed instance is not inherited by its slot's next occupant" {
    defer test_agent.close();
    try setup();
    const first = try unwrapped();
    try v8.worker_realm.keepPlatformObjectAlive(first.instance);
    // The instance goes without ever being wrapped, and its slot is reissued.
    runtime.BrowserScope.standalone().?.slab.free(first.instance);
    const second = try unwrapped();
    try std.testing.expectEqual(first.instance, second.instance);
    try wrap(second);
    try std.testing.expect(!isStrong(second));
    collect();
    try std.testing.expect(wasFreed(second));
}

// The protocol's operations are the table's: `engine` here names the table,
// so the facade is `protocol`.
const protocol = @import("engine");

test "protocol: keepPlatformObjectAlive holds a wrapper through a full GC, and releasePlatformObject ends the hold" {
    defer test_agent.close();
    try setup();
    const worker = try wrapped();
    protocol.keepPlatformObjectAlive(worker.instance);
    try std.testing.expect(isStrong(worker));
    collect();
    try std.testing.expect(!wasFreed(worker));

    protocol.releasePlatformObject(worker.instance);
    try std.testing.expect(!isStrong(worker));
    collect();
    try std.testing.expect(wasFreed(worker));
}

// ============================================================================
// Teardown and the collector (engine_protocol.zig 4.12)
// ============================================================================
//
// An instance's teardown never runs while the engine is collecting. V8 allows
// no API call in the first pass of its weak callbacks (v8-weak-callback-info.h)
// - another handle of the same collection may still hold the 0xCA11 zap value -
// so the wrapper cache only unlinks a collected entry there, and the instance's
// deinit runs in the second pass.

/// What each probe's deinit saw.
const Probe = struct {
    ran: bool = false,
    in_first_pass: bool = false,
    /// A weak handle to another object this probe's deinit reads, and what it
    /// read: whether it was empty, and, if not, whether it was an object.
    other: ?*ffi.Value = null,
    other_empty: ?bool = null,
};
var probes: [64]Probe = @as([64]Probe, @splat(.{}));
var probe_states: [64]u64 = @as([64]u64, @splat(0));

fn probingDeinit(instance: *runtime.Instance) void {
    const index = @as(*u64, @ptrCast(@alignCast(instance.state))).*;
    const probe = &probes[index];
    probe.ran = true;
    probe.in_first_pass = ffi.v8_Debug_InFirstPassWeakCallback();
    // An engine call a teardown may make once the collection is over: read
    // a handle whose object died in the same collection.
    if (probe.other) |other| {
        const empty = ffi.v8_Global_IsEmpty(other);
        probe.other_empty = empty;
        if (!empty) _ = ffi.v8_Value_IsObject(other);
    }
}

const probe_vtable = runtime.VTable{
    .name = "MockTeardownProbe",
    .deinit = probingDeinit,
    .methods_ptr = &mock_methods,
};

fn noopCollected(_: ?*anyopaque, _: usize) callconv(.c) void {}

/// A wrapped probe instance whose state is its index.
fn probeAt(index: usize) !Made {
    const instance = try runtime.BrowserScope.standalone().?.slab.alloc(&probe_vtable);
    probe_states[index] = index;
    instance.state = @ptrCast(&probe_states[index]);
    instance.ctx = test_data.?;
    const made = Made.of(instance);
    // Made and cached in a scope of its own: no Local of the test's keeps it.
    const scope = ffi.v8_HandleScope_New(test_isolate.?);
    defer if (scope) |s| ffi.v8_HandleScope_Dispose(s);
    try wrap(made);
    return made;
}

test "a collected wrapper's instance is torn down after the collection, not inside it" {
    defer test_agent.close();
    try setup();
    probes[0] = .{};
    const made = try probeAt(0);
    collect();
    try std.testing.expect(probes[0].ran);
    // The deinit ran outside V8's first pass, where engine calls are allowed.
    try std.testing.expect(!probes[0].in_first_pass);
    try std.testing.expect(!isCached(made));
}

test "a teardown may read a handle whose object died in the same collection" {
    defer test_agent.close();
    try setup();
    // Pairs that die together: each probe's deinit reads a weak handle to an
    // object of the same collection. Inside the first pass that handle may
    // still hold V8's zap value (a SIGSEGV at 0xca10 when read); after it,
    // every handle of the collection has been Reset.
    const pairs = 32;
    var handles: [pairs]*ffi.Value = undefined;
    for (0..pairs) |i| {
        probes[i] = .{};
        const scope = ffi.v8_HandleScope_New(test_isolate.?);
        defer if (scope) |s| ffi.v8_HandleScope_Dispose(s);
        const object = ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed;
        ffi.v8_Global_SetWeak(@ptrCast(object), null, noopCollected);
        handles[i] = @ptrCast(object);
        probes[i].other = handles[i];
        _ = try probeAt(i);
    }
    collect();
    for (0..pairs) |i| {
        try std.testing.expect(probes[i].ran);
        try std.testing.expect(!probes[i].in_first_pass);
        try std.testing.expectEqual(@as(?bool, true), probes[i].other_empty);
        ffi.v8_Value_Dispose(handles[i]);
    }
}

test "a teardown the collection deferred is not run for an instance wrapped again before it" {
    defer test_agent.close();
    try setup();
    probes[0] = .{};
    const made = try probeAt(0);
    // The record leaves the cache when the collection takes its wrapper; a
    // wrap before the agent's safe point makes a new wrapper, which owns the
    // instance from then on.
    try std.testing.expect(test_cache.?.collectForTest(made.instance));
    try wrap(made);
    test_cache.?.finalizePendingForTest();
    try std.testing.expect(!probes[0].ran);
    try std.testing.expect(isCached(made));
}

// ---------------------------------------------------------------------------
// The cache's two side maps under churn (lane hashmaps1). Each realm's
// `pending_before_wrap` and `edges_before_wrap` see a key per platform object
// that is kept, or traces a child, before script sees it - a new address
// each time - put then, removed when its wrapper is made. std's map never
// grows while puts and removes balance and never clears its tombstones
// (src/infra/tombstones.zig): a 1,069-file runner sample had
// edges_before_wrap at capacity 16,384 with 73 free (1,338 of 14,167 samples
// starved), and pending_before_wrap starved in 151 of 2,432.
// ---------------------------------------------------------------------------

const tombstones = @import("webidl").utils.tombstones;

const SideWorst = struct {
    probe: usize = 0,
    starved: usize = 0,

    fn note(self: *SideWorst, map: anytype) void {
        self.probe = @max(self.probe, tombstones.meanMissProbe(map));
        if (!tombstones.slotCounts(map).halfOfUnusedFree()) self.starved += 1;
    }

    fn check(self: SideWorst, comptime what: []const u8, map: anytype) !void {
        if (self.starved == 0 and self.probe <= 8) return;
        const counts = tombstones.slotCounts(map);
        std.debug.print(what ++ ": {d} of 300 pages began with fewer than half the unused slots free; worst mean miss {d} (capacity {d}, live {d}, free {d})\n", .{ self.starved, self.probe, counts.capacity, counts.live, counts.free });
        return error.TombstonesFilledTheMap;
    }
};

test "pending activity kept before the wrapper exists keeps half the side map's unused slots free, page after page" {
    defer test_agent.close();
    try setup();
    const cache = test_cache.?;
    var worst: SideWorst = .{};
    // The objects released unwrapped are the test's own to free - nothing
    // wraps them, so no collection will - and are freed once the measuring
    // is done, so the slab hands out fresh slots throughout as before. Left
    // in the process's standalone slab they were 4,400 objects every later
    // test of the process inherited (the Crane test runner's
    // runtime.standalone_objects).
    var released: std.ArrayListUnmanaged(*runtime.Instance) = .empty;
    defer {
        for (released.items) |instance| runtime.BrowserScope.standalone().?.slab.free(instance);
        released.deinit(std.testing.allocator);
    }
    // A burst first: a page that keeps 2,000 objects before wrapping them.
    var burst: [2000]Made = undefined;
    for (&burst) |*made| {
        made.* = try unwrapped();
        try v8.worker_realm.keepPlatformObjectAlive(made.instance);
    }
    for (burst) |made| {
        v8.worker_realm.releasePlatformObject(made.instance);
        try released.append(std.testing.allocator, made.instance);
    }
    for (0..300) |_| {
        var page: [16]Made = undefined;
        for (&page, 0..) |*made, i| {
            made.* = try unwrapped();
            try v8.worker_realm.keepPlatformObjectAlive(made.instance);
            if (i == 0) worst.note(&cache.pending_before_wrap);
        }
        // Half are wrapped (the wrapper takes the keep), half released
        // unwrapped.
        for (page, 0..) |made, i| {
            if (i % 2 == 0) {
                try wrap(made);
                v8.worker_realm.releasePlatformObject(made.instance);
            } else {
                v8.worker_realm.releasePlatformObject(made.instance);
                try released.append(std.testing.allocator, made.instance);
            }
        }
    }
    try std.testing.expectEqual(@as(usize, 0), cache.pending_before_wrap.count());
    try worst.check("pending_before_wrap", &cache.pending_before_wrap);
}

test "edges traced from owners script has not seen keep half the side map's unused slots free, page after page" {
    defer test_agent.close();
    try setup();
    const cache = test_cache.?;
    var worst: SideWorst = .{};
    for (0..300) |page| {
        // A page's owners: each traces a child before its own wrapper is
        // made (a signal's reason, a control's ValidityState), then is
        // wrapped, which draws the edges and takes the owner out.
        const owners_per_page: usize = if (page == 0) 2_000 else 16;
        var owners: std.ArrayListUnmanaged(Made) = .empty;
        defer owners.deinit(std.heap.page_allocator);
        for (0..owners_per_page) |i| {
            const owner = try unwrapped();
            try owners.append(std.heap.page_allocator, owner);
            const child = ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed;
            try cache.deferEdge(owner.instance, "child", @ptrCast(child));
            if (i == 0 and page > 0) worst.note(&cache.edges_before_wrap);
        }
        for (owners.items) |owner| try wrap(owner);
    }
    try std.testing.expectEqual(@as(usize, 0), cache.edges_before_wrap.count());
    try worst.check("edges_before_wrap", &cache.edges_before_wrap);
}
