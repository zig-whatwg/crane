//! What the lifecycle registry remembers about an instance after its cleanup.
//!
//! A DOM node is torn down twice over when its context goes: once by its
//! tree (`Node.deinit` walking the children of a node whose wrapper the cache
//! frees) and once by its own wrapper-cache entry. The cache skips an entry
//! whose instance `isCleanupStarted`, and every type's deinit guards itself with
//! `markCleanupStarted`. Both depend on the registry still answering "cleaned
//! up" after `markCleanupComplete`, for as long as the slot is not reissued.
//!
//! It did not: `markCleanupComplete` removed the record, so the cache's check
//! found an instance that looked untouched, and an iframe's deinit ran twice -
//! freeing its IFrameIntegration block twice. The arena then handed that block
//! to the next page's Window state AND to a DocumentType, whose zeroing wiped
//! the Window's browsing context (a SEGV at 0x20 in BrowsingContext.initChild).
//! The flags live in the instance's slab slot (instances B1): they belong to
//! the instance's Browser, survive the instance's free, and start empty when
//! the slab issues the slot again.

const std = @import("std");
const testing = std.testing;
const runtime = @import("runtime");
const lifecycle = runtime.instance_lifecycle;

const no_methods = .{};
const vtable: runtime.VTable = .{ .name = "Lifecycle", .deinit = null, .methods_ptr = &no_methods };

test "a completed cleanup is still a started one, until the slot is reused" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;
    const instance = try slab.alloc(&vtable);

    try testing.expect(lifecycle.markCleanupStarted(instance));
    lifecycle.markCleanupComplete(instance);

    // What the wrapper cache and every type's guard read.
    try testing.expect(lifecycle.isCleanupStarted(instance));
    try testing.expect(lifecycle.isCleanedUp(instance));
    try testing.expect(!lifecycle.markCleanupStarted(instance));

    // And after the slot is freed: a teardown that still holds the address
    // reads "cleaned up", not "untouched".
    slab.free(instance);
    try testing.expect(lifecycle.isCleanupStarted(instance));
    try testing.expect(lifecycle.isCleanedUp(instance));
}

test "a reissued slot starts fresh" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;
    const instance = try slab.alloc(&vtable);

    try testing.expect(lifecycle.markCleanupStarted(instance));
    lifecycle.markCleanupComplete(instance);
    lifecycle.markAttachedToDOM(instance);
    slab.free(instance);

    // The slab clears the flags of the slot it hands out.
    const again = try slab.alloc(&vtable);
    defer slab.free(again);
    try testing.expectEqual(instance, again);
    try testing.expect(!lifecycle.isCleanupStarted(again));
    try testing.expect(!lifecycle.isAttachedToDOM(again));
    try testing.expect(lifecycle.markCleanupStarted(again));
}

test "flags are each instance's own, and never change its generation" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;
    const first = try slab.alloc(&vtable);
    defer slab.free(first);
    const second = try slab.alloc(&vtable);
    defer slab.free(second);
    const generation = runtime.SlabAllocator.generationOf(first);

    lifecycle.markGCWeakCallbackPending(first);
    lifecycle.markAttachedToDOM(first);
    try testing.expect(lifecycle.hasGCWeakCallbackPending(first));
    try testing.expect(!lifecycle.hasGCWeakCallbackPending(second));
    try testing.expect(lifecycle.shouldCleanup(second));
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(first));
    lifecycle.clearGCWeakCallbackPending(first);
    lifecycle.markDetachedFromDOM(first);
    try testing.expect(!lifecycle.hasGCWeakCallbackPending(first));
    try testing.expect(!lifecycle.isAttachedToDOM(first));
}

// Lane unwrapped1: the wrap mark (`wrapped`), which a realm's end reads to
// free the storage of nodes no wrapper ever reached.

test "a wrap mark is sticky until the slab issues the slot again" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;
    const instance = try slab.alloc(&vtable);
    const generation = runtime.SlabAllocator.generationOf(instance);

    try testing.expect(!lifecycle.wasWrapped(instance));
    lifecycle.markWrapped(instance);
    try testing.expect(lifecycle.wasWrapped(instance));
    // Nothing else clears it - not a cleanup, not the free - and it never
    // touches the generation or the other flags.
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(instance));
    try testing.expect(lifecycle.markCleanupStarted(instance));
    lifecycle.markCleanupComplete(instance);
    try testing.expect(lifecycle.wasWrapped(instance));
    try testing.expect(lifecycle.isCleanedUp(instance));
    slab.free(instance);
    try testing.expect(lifecycle.wasWrapped(instance));

    const again = try slab.alloc(&vtable);
    defer slab.free(again);
    try testing.expectEqual(instance, again);
    try testing.expect(!lifecycle.wasWrapped(again));
}

test "the DEFAULT: an engine that does not track wraps proves no instance unwrapped" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;
    const instance = try slab.alloc(&vtable);
    defer slab.free(instance);

    // Unmarked, on an engine that does not mark (JavaScriptCore, QuickJS,
    // the test adapter): the missing mark proves nothing, so nothing may be
    // freed on its strength - a realm's end keeps the slot (the safe answer).
    try testing.expect(!lifecycle.provablyUnwrapped(false, instance));
    lifecycle.markWrapped(instance);
    try testing.expect(!lifecycle.provablyUnwrapped(false, instance));

    // On an engine that marks every wrap, only an unmarked instance is.
    const unmarked = try slab.alloc(&vtable);
    defer slab.free(unmarked);
    try testing.expect(lifecycle.provablyUnwrapped(true, unmarked));
    try testing.expect(!lifecycle.provablyUnwrapped(true, instance));
}

// Lane pageretention1: the release of a wrap (`wrapper_gone`), which the
// adapter sets when it finalizes the last engine object of an instance the
// host keeps. The mark is then the present, not only the history.

test "the DEFAULT of a released wrap: only a release the adapter recorded proves an instance unreachable" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;

    // Marked and never released: reachable, tracked or not.
    const held = try slab.alloc(&vtable);
    defer slab.free(held);
    lifecycle.markWrapped(held);
    try testing.expect(!lifecycle.provablyUnwrapped(true, held));
    try testing.expect(!lifecycle.provablyUnwrapped(false, held));

    // Released: unreachable - but only on an engine that tracks wraps. An
    // engine that does not (JavaScriptCore, QuickJS, the test adapter)
    // proves nothing, released or not: the slot is kept.
    const released = try slab.alloc(&vtable);
    defer slab.free(released);
    lifecycle.markWrapped(released);
    lifecycle.markWrapperGone(released);
    try testing.expect(lifecycle.provablyUnwrapped(true, released));
    try testing.expect(!lifecycle.provablyUnwrapped(false, released));
    // The history stays: it was wrapped.
    try testing.expect(lifecycle.wasWrapped(released));

    // A release on an instance never wrapped records nothing: there is no
    // bind for a later one to undo.
    const never = try slab.alloc(&vtable);
    defer slab.free(never);
    lifecycle.markWrapperGone(never);
    try testing.expectEqual(@as(u8, 0), runtime.SlabAllocator.lifecycleBitsOf(never));
    try testing.expect(lifecycle.provablyUnwrapped(true, never));
}

test "a new bind undoes a released wrap, and a reissued slot starts with neither" {
    var slab_scope = runtime.BrowserScope.init(testing.allocator);
    defer slab_scope.deinit();
    const slab = &slab_scope.slab;
    const instance = try slab.alloc(&vtable);
    lifecycle.markWrapped(instance);
    lifecycle.markWrapperGone(instance);
    try testing.expect(lifecycle.provablyUnwrapped(true, instance));

    // Script reached it again (a fresh wrapper): reachable until that one
    // is released too.
    lifecycle.markWrapped(instance);
    try testing.expect(!lifecycle.provablyUnwrapped(true, instance));
    // A release never touches the cleanup flags or the generation.
    const generation = runtime.SlabAllocator.generationOf(instance);
    try testing.expect(lifecycle.markCleanupStarted(instance));
    lifecycle.markWrapperGone(instance);
    try testing.expect(lifecycle.isCleanupStarted(instance));
    try testing.expect(!lifecycle.isCleanedUp(instance));
    try testing.expectEqual(generation, runtime.SlabAllocator.generationOf(instance));

    slab.free(instance);
    const again = try slab.alloc(&vtable);
    defer slab.free(again);
    try testing.expectEqual(instance, again);
    try testing.expect(!lifecycle.wasWrapped(again));
    try testing.expect(lifecycle.provablyUnwrapped(true, again));
}

test "the lifecycle flags' layout is pinned: each flag's bit, and one byte in all" {
    // The slab stores these eight bits above a slot's generation
    // (SlabAllocator.lifecycleBitsOf / setLifecycleBits), every write a
    // read-modify-write of the whole byte through instance_lifecycle's `read`
    // and `write`; the slab's issue clears them and its free keeps them. Readers outside
    // this file: runtime.BrowserScope.reportLiveInstances prints the byte
    // (its legend names the bits from bit 0), and tests read them through
    // `get`. A flag moved or added changes what those read: this test says
    // so first (GH #317, [ruling rfail1-10]: `storage_release_pending` took
    // a reserved bit).
    comptime {
        std.debug.assert(@bitSizeOf(lifecycle.LifecycleFlags) == 8);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "cleanup_started") == 0);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "cleanup_complete") == 1);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "attached_to_dom") == 2);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "gc_weak_callback_pending") == 3);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "wrapped") == 4);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "wrapper_gone") == 5);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "storage_release_pending") == 6);
        std.debug.assert(@bitOffsetOf(lifecycle.LifecycleFlags, "_reserved") == 7);
        // Bit 6 is storage_release_pending's alone: no other flag, and no
        // wider field, covers it [ruling rfail1-13].
        const Flags = lifecycle.LifecycleFlags;
        std.debug.assert(@typeInfo(Flags).@"struct".field_names.len == 8);
        for (@typeInfo(Flags).@"struct".field_names, @typeInfo(Flags).@"struct".field_types) |name, T| {
            const first = @bitOffsetOf(Flags, name);
            const last = first + @bitSizeOf(T) - 1;
            const covers_bit_6 = first <= 6 and 6 <= last;
            if (covers_bit_6 and !std.mem.eql(u8, name, "storage_release_pending")) @compileError("bit 6 of the lifecycle flags is storage_release_pending's, not " ++ name ++ "'s");
        }
    }
    const flags: lifecycle.LifecycleFlags = .{ .storage_release_pending = true };
    try testing.expectEqual(@as(u8, 0b0100_0000), @as(u8, @bitCast(flags)));
}
