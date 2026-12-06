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
