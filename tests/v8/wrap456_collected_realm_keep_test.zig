//! GH #456 (lane wrap456, [ruling wrap456-1]): the wrapper cache's rule for a keep in a realm the collector
//! took, and the unmatched release it still reports in a live realm.
//!
//! A pending-activity keep is a count on its wrapper's record (WrapperCache.holdForPendingActivity). In a
//! detached realm a kept record hangs from the realm's retained store, so the collection that takes the
//! realm takes the record and its count with it (WrapperCache.died) and sets `realm_collected`
//! (protocol_realms.realmCollected); the realm's end, a queued task, then frees the instances, and their
//! teardown releases the keeps their owners still believe they hold. Those keeps ended with the realm: such
//! a release ends nothing and reports nothing, as one in a cache being torn down. In a realm the collector
//! has not taken, a release with no keep left is still an owner's bug, reported (an error log in Debug
//! builds, counted on the cache).
//!
//! Real V8, real collections, a real WrapperCache detached onto a store the test holds (as
//! tests/v8/ka1_detached_release_test.zig): dropping the store is the parent letting go of the frame, and
//! the test sets `realm_collected` as realmCollected does in the same collection's first pass - so the
//! records' finalizers wait for the realm's end, as they do in a Browser.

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

/// Instances whose deinit ran.
var freed: std.ArrayListUnmanaged(Made) = .empty;

fn countingDeinit(instance: *runtime.Instance) void {
    freed.append(std.heap.page_allocator, Made.of(instance)) catch {};
}

const mock_methods: u8 = 0;
/// An interface nobody owns: the weak default, held only for its pending activity.
const mock_vtable = runtime.VTable{
    .name = "MockCollectedRealmKeep",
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

fn hasRecord(made: Made) bool {
    return test_cache.?.cache.get(made.instance) != null;
}

/// The realm is detached onto a store the test holds - the detached global - then the parent lets it go
/// and one collection takes it all: `realm_collected` is set as protocol_realms.realmCollected sets it in
/// that collection's first pass, so the dead records wait for the realm's end (finalizeCollected), and their
/// instances live until it.
fn detachAndCollectRealm() !void {
    const store: *ffi.Value = @ptrCast(ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed);
    test_cache.?.detach(store);
    ffi.v8_Global_Dispose(store);
    test_cache.?.realm_collected = true;
    collect();
}

test "wrap456 RED: a keep the collection ended with its realm is released at the realm's end without an unmatched release" {
    defer test_agent.close();
    try setup();
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    try detachAndCollectRealm();
    // The record went with the realm's global, its keep with it; the instance waits for the realm's end.
    try std.testing.expect(!hasRecord(kept));
    try std.testing.expect(!wasFreed(kept));
    // Its owner's teardown ends the keep it took (an IntersectionObserver's last target torn down). On main
    // this found no record and nothing waiting: an unmatched release, an error log - this test failed.
    v8.worker_realm.releasePlatformObject(kept.instance);
    try std.testing.expectEqual(@as(usize, 0), test_cache.?.unmatched_releases);
}

test "wrap456: in a collected realm a keep and its release are both no-ops - nothing is recorded, nothing reported" {
    defer test_agent.close();
    try setup();
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    try detachAndCollectRealm();
    // A keep taken during the realm's end, on an instance whose record is gone: nothing to count it on -
    // and nothing waits for a wrap in a realm no wrapper is made in any more.
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    try std.testing.expectEqual(@as(usize, 0), test_cache.?.pending_before_wrap.count());
    v8.worker_realm.releasePlatformObject(kept.instance);
    v8.worker_realm.releasePlatformObject(kept.instance);
    try std.testing.expectEqual(@as(usize, 0), test_cache.?.unmatched_releases);
}

test "wrap456 GUARD: in a live realm a release with no keep left is still an unmatched release, reported and counted" {
    defer test_agent.close();
    try setup();
    const live = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(live.instance);
    v8.worker_realm.releasePlatformObject(live.instance);
    try std.testing.expectEqual(@as(usize, 0), test_cache.?.unmatched_releases);
    // The owner's second release: a bug in it. The cache reports it - an error log in a Debug build,
    // which this test takes as expected (`unmatched_expected_for_test`) and counts instead.
    test_cache.?.unmatched_expected_for_test = 1;
    v8.worker_realm.releasePlatformObject(live.instance);
    try std.testing.expectEqual(@as(usize, 1), test_cache.?.unmatched_releases);
    try std.testing.expectEqual(@as(u32, 0), test_cache.?.unmatched_expected_for_test);
}

test "wrap456 GUARD: in a detached realm the collector has not taken, a release with no keep left is still reported" {
    defer test_agent.close();
    try setup();
    const store: *ffi.Value = @ptrCast(ffi.v8_Object_New(test_isolate.?) orelse return error.ObjectFailed);
    defer ffi.v8_Global_Dispose(store);
    const kept = try wrapped();
    try v8.worker_realm.keepPlatformObjectAlive(kept.instance);
    test_cache.?.detach(store);
    v8.worker_realm.releasePlatformObject(kept.instance);
    try std.testing.expectEqual(@as(usize, 0), test_cache.?.unmatched_releases);
    test_cache.?.unmatched_expected_for_test = 1;
    v8.worker_realm.releasePlatformObject(kept.instance);
    try std.testing.expectEqual(@as(usize, 1), test_cache.?.unmatched_releases);
}
