//! Lane keepaudit1 (queue 245, [ruling keepaudit1-1]): a keep that ends
//! after its realm was detached lets the wrapper go, as it does in an
//! attached realm.
//!
//! A detached realm (its navigable destroyed, or its document replaced) has
//! no strong handle into it: its wrapper cache keeps each wrapper that should
//! be held from the realm's retained store - an edge from its global object,
//! never a root (WrapperCache.detach). Until this lane that edge was "drawn
//! once and never withdrawn" (wrapper_cache.zig syncEntry, since 62092f0fd):
//! a keep that ended after the detach - an AbortSignal's timer that fired, a
//! constructed sheet's replace() task, a node an element task held - only
//! lowered a count, and the object lived for as long as anything held the
//! detached global (a parent holding the removed frame's WindowProxy).
//!
//! The browsers keep nothing of a destroyed context for its pending
//! activity: Blink's ActiveScriptWrappableManager
//! (platform/bindings/active_script_wrappable_manager.cc,
//! ScriptWrappableIsActive: `if (asw.IsContextDestroyed()) return false;`)
//! and WebKit's generated isReachableFromOpaqueRoots
//! (`!wrapped.isContextStopped() && wrapped.hasPendingActivity()`). Crane
//! frees the instance with its wrapper (Blink's Oilpan keeps the C++ object
//! when the wrapper goes), so it cannot drop a keep whose work is still in
//! flight; it lets the wrapper go when the LAST keep ends, as an attached
//! cache does - no lifetime an attached realm does not already have.
//!
//! Real V8, real collections, a real WrapperCache detached onto a store
//! the test holds: the store stands for the detached global, so dropping it
//! is the parent letting go of the frame's WindowProxy.
//!
//! - REDs: a wrapper kept across the detach and released after it is
//!   collected while the store lives; one kept and released after the
//!   detach, likewise.
//! - GUARDs: a detached cache still keeps a kept wrapper while its store
//!   lives, and lets it go with the store; and the attached path - keep,
//!   release, gc in a live realm - is unchanged ([ruling keepaudit1-1]
//!   condition 1).

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const engine = @import("engine");
const v8 = @import("v8");
const ffi = v8.ffi;

const WrapperCache = v8.WrapperCache;

var test_isolate: ?*ffi.Isolate = null;
var test_data: ?*runtime.ContextData = null;
var test_cache: ?*WrapperCache = null;

/// An instance as (address, slab generation): a freed slot is reissued.
const Made = struct {
    instance: *runtime.Instance,
    generation: u64,

    fn of(instance: *runtime.Instance) Made {
        return .{ .instance = instance, .generation = runtime.SlabAllocator.generationOf(instance) };
    }
};

/// Instances whose deinit ran - a collected wrapper's teardown.
var freed: std.ArrayListUnmanaged(Made) = .empty;

fn countingDeinit(instance: *runtime.Instance) void {
    freed.append(std.heap.page_allocator, Made.of(instance)) catch {};
}

const mock_methods: u8 = 0;
/// An interface nobody owns (no node, no window's Location): the weak
/// default, held only for its pending activity.
const mock_vtable = runtime.VTable{
    .name = "MockDetachedKeep",
    .deinit = countingDeinit,
    .methods_ptr = &mock_methods,
};
var mock_state: u64 = 0;

var test_agent: test_process.TestAgent = .{ .reset = reset };

fn reset() void {
    test_isolate = null;
    test_data = null;
    test_cache = null;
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

fn endCache(cache: ?*anyopaque) void {
    const self: *WrapperCache = @ptrCast(@alignCast(cache.?));
    self.deinit();
    std.heap.page_allocator.destroy(self);
}

fn wrapped() !Made {
    const instance = try runtime.BrowserScope.standalone().?.slab.alloc(&mock_vtable);
    instance.state = @ptrCast(&mock_state);
    instance.ctx = test_data.?;
    const made = Made.of(instance);
    const wrapper = ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed;
    _ = try test_cache.?.set(made.instance, @ptrCast(wrapper), @ptrCast(test_isolate.?));
    return made;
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

/// The retained store the cache is detached onto, held strongly by the test
/// as script holds a detached global: an object of the test's context.
/// OWNED: `dropStore`.
fn newStore() !*ffi.Value {
    const store = ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed;
    return @ptrCast(store);
}

/// The test lets go of the store - the parent drops the frame's
/// WindowProxy: only the cache's weak clone of it is left.
fn dropStore(store: *ffi.Value) void {
    ffi.v8_Global_Dispose(store);
}

/// The realm is detached: WrapperCache.detach, as protocol_realms.detach
/// calls it with the realm's retained store.
fn detach(store: *ffi.Value) void {
    test_cache.?.detach(store);
}

// ============================================================================
// REDs
// ============================================================================

test "ka1 RED: a wrapper kept across its realm's detach is collected once its keep ends after the detach, while the retained store lives" {
    defer test_agent.close();
    try setup();
    const store = try newStore();
    defer dropStore(store);
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    detach(store);
    // Kept from the store, never strongly: a detached realm has no root.
    try std.testing.expect(!isStrong(kept));
    collect();
    try std.testing.expect(!wasFreed(kept));

    // The keep ends after the detach - a timer that fired, a task that ran
    // behind the detach task. At main the store's edge stayed, and the
    // object lived as long as the store: wasFreed false.
    v8.worker_realm.releasePlatformObject(kept.instance);
    collect();
    try std.testing.expect(wasFreed(kept));
}

test "ka1 RED: a keep taken and ended after its realm's detach lets the wrapper go, while the retained store lives" {
    defer test_agent.close();
    try setup();
    const store = try newStore();
    defer dropStore(store);
    detach(store);
    const late = try wrapped();
    // A keep a detached realm's object takes (an AbortSignal.timeout() made
    // in a removed frame): kept from the store.
    try v8.worker_realm.keepPlatformObjectAlive(late.instance);
    collect();
    try std.testing.expect(!wasFreed(late));
    v8.worker_realm.releasePlatformObject(late.instance);
    collect();
    try std.testing.expect(wasFreed(late));
}

test "ka1 RED: a counted keep in a detached realm lets go only at its last release, and a new keep holds it again" {
    defer test_agent.close();
    try setup();
    const store = try newStore();
    defer dropStore(store);
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    detach(store);
    v8.worker_realm.releasePlatformObject(kept.instance);
    collect();
    // One keep is left: still kept from the store.
    try std.testing.expect(!wasFreed(kept));
    v8.worker_realm.releasePlatformObject(kept.instance);
    // A new keep before any collection: kept again, from the store.
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    collect();
    try std.testing.expect(!wasFreed(kept));
    v8.worker_realm.releasePlatformObject(kept.instance);
    collect();
    try std.testing.expect(wasFreed(kept));
}

// ============================================================================
// GUARDs
// ============================================================================

test "ka1 GUARD: a detached realm's kept wrapper is kept from the retained store, and goes with it when script lets the store go" {
    defer test_agent.close();
    try setup();
    const store = try newStore();
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    detach(store);
    collect();
    try std.testing.expect(!wasFreed(kept));
    // The parent drops the frame's WindowProxy: the store, and everything
    // it kept, is garbage together - a keep is an edge, never a root.
    dropStore(store);
    collect();
    try std.testing.expect(wasFreed(kept));
    // Its owner's release after its teardown finds no keep (decision D9):
    // the realm's own end would say so; here the instance is gone, and the
    // test releases nothing.
}

test "ka1 GUARD: attached - a kept wrapper is strong and survives a full GC; released, it is weak and collected (unchanged)" {
    defer test_agent.close();
    try setup();
    const live = try wrapped();
    try std.testing.expect(!isStrong(live));
    try v8.worker_realm.keepPlatformObjectAlive(live.instance);
    try std.testing.expect(isStrong(live));
    collect();
    try std.testing.expect(!wasFreed(live));
    v8.worker_realm.releasePlatformObject(live.instance);
    try std.testing.expect(!isStrong(live));
    collect();
    try std.testing.expect(wasFreed(live));
}

test "ka1 GUARD: attached - a wrapper nothing keeps is collected, and one kept twice is held until its second release (unchanged)" {
    defer test_agent.close();
    try setup();
    const plain = try wrapped();
    const twice = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(twice.instance);
    try v8.worker_realm.keepPlatformObjectAlive(twice.instance);
    collect();
    try std.testing.expect(wasFreed(plain));
    try std.testing.expect(!wasFreed(twice));
    v8.worker_realm.releasePlatformObject(twice.instance);
    try std.testing.expect(isStrong(twice));
    collect();
    try std.testing.expect(!wasFreed(twice));
    v8.worker_realm.releasePlatformObject(twice.instance);
    collect();
    try std.testing.expect(wasFreed(twice));
}

// ============================================================================
// The detached realm's tagged handles ([ruling keepaudit1-5])
// ============================================================================
//
// A realm-tagged handle - a callback a target stores, a promise capability an
// object holds - is made weak at its realm's detach and its value kept by an
// edge from the realm's retained store (v8_Object_WeakenTaggedHandles). Its
// owner still disposes it; at main the edge stayed (an append-only array
// entry), so a value its owner let go lived as long as the store: a removed
// frame's CSSStyleSheet.replace() promise, resolved with the sheet after the
// detach, kept the sheet.

/// The realm key the tagged handles of these tests carry: a value no live
/// realm's context key takes (the context manager's keys are addresses).
const tag_key: usize = 0x6b61_3100;
const retained_key = "crane:retained";

fn markCollected(data: ?*anyopaque, _: usize) callconv(.c) void {
    const flag: *bool = @ptrCast(@alignCast(data.?));
    flag.* = true;
}

/// A value of the test's realm, tagged as an API of `key`'s realm stores its
/// callbacks, and a weak probe on the same object that says when it is
/// collected. OWNED: the caller disposes both.
const Tagged = struct {
    handle: *ffi.Value,
    probe: *ffi.Value,
    collected: bool = false,

    fn make(self: *Tagged, isolate: *ffi.Isolate, key: usize) !void {
        const object = ffi.v8_Object_New(isolate) orelse return error.ObjectFailed;
        self.handle = @ptrCast(object);
        ffi.v8_Global_TagRealm(self.handle, key);
        self.probe = ffi.v8_Global_Clone(self.handle) orelse return error.CloneFailed;
        self.collected = false;
        ffi.v8_Global_SetWeak(@ptrCast(self.probe), &self.collected, markCollected);
    }

    fn disposeHandle(self: *Tagged) void {
        ffi.v8_Global_Dispose(self.handle);
    }

    fn disposeProbe(self: *Tagged) void {
        ffi.v8_Global_Dispose(self.probe);
    }
};

/// The count of weakened tagged handles kept by the detached stores of the
/// current isolate (v8_Debug_RetainedTagHandleCount). (The REDs ran at main
/// with this read behind a comptime guard - red3, 54f287cf8 - and read by
/// their collections alone.)
fn retainedTags() usize {
    return ffi.v8_Debug_RetainedTagHandleCount();
}

/// The count is `base` plus `more`.
fn expectRetained(base: usize, more: usize) !void {
    try std.testing.expectEqual(base + more, retainedTags());
}

fn weaken(store: *ffi.Value, key: usize) c_int {
    return ffi.v8_Object_WeakenTaggedHandles(store, key, retained_key.ptr, @intCast(retained_key.len));
}

test "ka1 RED: a detached realm's weakened tagged value is collected once its owner disposes the handle, while the retained store lives" {
    defer test_agent.close();
    try setup();
    const retained = retainedTags();
    const store = try newStore();
    defer dropStore(store);
    var value: Tagged = undefined;
    try value.make(test_isolate.?, tag_key);
    defer value.disposeProbe();
    try std.testing.expectEqual(@as(c_int, 1), weaken(store, tag_key));
    collect();
    // Kept from the store while its owner holds it.
    try std.testing.expect(!value.collected);
    // The owner is done with it (a capability released, a listener removed):
    // at main the store's array entry stayed, and the value lived.
    value.disposeHandle();
    collect();
    try std.testing.expect(value.collected);
    try expectRetained(retained, 0);
}

test "ka1 RED: a detached realm's weakened tagged values share one record, freed with the last handle" {
    defer test_agent.close();
    try setup();
    const retained = retainedTags();
    const store = try newStore();
    defer dropStore(store);
    var first: Tagged = undefined;
    var second: Tagged = undefined;
    try first.make(test_isolate.?, tag_key);
    defer first.disposeProbe();
    try second.make(test_isolate.?, tag_key);
    defer second.disposeProbe();
    try std.testing.expectEqual(@as(c_int, 2), weaken(store, tag_key));
    try expectRetained(retained, 2);
    first.disposeHandle();
    collect();
    try std.testing.expect(first.collected);
    // The other is still its owner's: still kept.
    try std.testing.expect(!second.collected);
    try expectRetained(retained, 1);
    second.disposeHandle();
    collect();
    try std.testing.expect(second.collected);
    try expectRetained(retained, 0);
}

test "ka1 GUARD: a detached realm's weakened tagged value its owner still holds goes with the store, and its later dispose frees its record" {
    defer test_agent.close();
    try setup();
    const retained = retainedTags();
    const store = try newStore();
    var value: Tagged = undefined;
    try value.make(test_isolate.?, tag_key);
    defer value.disposeProbe();
    try std.testing.expectEqual(@as(c_int, 1), weaken(store, tag_key));
    // Script lets the detached global go: the store and what it kept are
    // garbage together, and the weak handle reads empty.
    dropStore(store);
    collect();
    try std.testing.expect(value.collected);
    // The owner's dispose of the emptied handle finds its record and frees it.
    value.disposeHandle();
    try expectRetained(retained, 0);
}

/// One agent on a thread of its own: its own detached store keeps `count`
/// tagged values of one record, which are then disposed while the other
/// thread's agent does the same: two isolates disposing at once, each with
/// its own table (IsolateData::retained_tags), its records shared only by the
/// handles of one realm of it. Crane runs each isolate on its own thread with
/// no Locker, so nothing of one isolate's is another thread's. ThreadSanitizer
/// sees the Zig side only (v8_wrapper.cpp is built apart, uninstrumented):
/// the collections and each isolate's own count say whether every value and
/// record went.
const DisposeRace = struct {
    key: usize,
    ready: *std.atomic.Value(u32),
    failure: ?anyerror = null,
    const count = 64;

    fn run(self: *DisposeRace) void {
        self.race() catch |err| {
            self.failure = err;
        };
    }

    fn race(self: *DisposeRace) !void {
        // The other thread waits for this one at the barrier below: one that
        // fails before it must not leave the other spinning.
        var arrived = false;
        defer if (!arrived) {
            _ = self.ready.fetchAdd(1, .acq_rel);
        };
        // An agent of the thread's own, made and ended as a worker's is on
        // its thread (engine.createAgent; no Browser scope, no realm): the
        // test file's TestAgent swaps the process's standalone scope, which
        // two threads at once must not.
        const made = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &test_process.no_hooks, .host = null, .allocator = std.heap.c_allocator });
        defer engine.destroyAgent(made);
        const isolate: *ffi.Isolate = @ptrCast(@alignCast(made));
        ffi.v8_Isolate_Enter(isolate);
        defer ffi.v8_Isolate_Exit(isolate);
        const handle_scope = ffi.v8_HandleScope_New(isolate);
        defer ffi.v8_HandleScope_Dispose(handle_scope);
        const context = ffi.v8_Context_New(isolate) orelse return error.ContextCreationFailed;
        ffi.v8_Context_Enter(context);
        defer {
            ffi.v8_Context_Exit(context);
            ffi.v8_Context_Dispose(context);
        }
        // The isolate's own table (its record's): read with it current.
        const retained = retainedTags();
        const store_object = ffi.v8_Object_New(isolate) orelse return error.ObjectFailed;
        const store: *ffi.Value = @ptrCast(store_object);
        defer ffi.v8_Global_Dispose(store);
        var values: [count]Tagged = undefined;
        for (&values) |*value| try value.make(isolate, self.key);
        defer for (&values) |*value| value.disposeProbe();
        if (weaken(store, self.key) != count) return error.NotAllWeakened;
        // Both threads dispose at once.
        arrived = true;
        _ = self.ready.fetchAdd(1, .acq_rel);
        while (self.ready.load(.acquire) < 2) std.atomic.spinLoopHint();
        for (&values) |*value| value.disposeHandle();
        ffi.v8_Isolate_RequestGarbageCollection(isolate);
        for (values) |value| if (!value.collected) return error.ValueKept;
        // Every record of this isolate went with its last handle.
        try expectRetained(retained, 0);
    }
};

test "ka1 RED: two agents' detached stores' tagged handles disposed at once on two threads - every value collected, every record freed" {
    // What every test may assume - the engine started - before the threads.
    test_process.start();
    var ready: std.atomic.Value(u32) = .init(0);
    var races = [_]DisposeRace{ .{ .key = tag_key + 1, .ready = &ready }, .{ .key = tag_key + 2, .ready = &ready } };
    var threads: [2]std.Thread = undefined;
    for (&threads, &races) |*thread, *race| thread.* = try std.Thread.spawn(.{ .stack_size = 16 * 1024 * 1024 }, DisposeRace.run, .{race});
    for (threads) |thread| thread.join();
    for (races) |race| if (race.failure) |err| return err;
}

test "ka1 GUARD: a weakened tagged handle disposed while its isolate is not current is counted on its isolate, and its value stays kept until the store goes" {
    defer test_agent.close();
    try setup();
    const isolate = test_isolate.?;
    const misses = ffi.v8_Debug_RetainedTagMisses();
    const store = try newStore();
    var value: Tagged = undefined;
    try value.make(isolate, tag_key);
    defer value.disposeProbe();
    try std.testing.expectEqual(@as(c_int, 1), weaken(store, tag_key));
    // Disposed with no isolate current: the table is found through the
    // current isolate, so this one is not - counted, and kept.
    ffi.v8_Isolate_Exit(isolate);
    value.disposeHandle();
    ffi.v8_Isolate_Enter(isolate);
    try std.testing.expectEqual(misses + 1, ffi.v8_Debug_RetainedTagMisses());
    collect();
    try std.testing.expect(!value.collected);
    // Bounded by the store - the detached global - as before lane keepaudit1.
    dropStore(store);
    collect();
    try std.testing.expect(value.collected);
}
