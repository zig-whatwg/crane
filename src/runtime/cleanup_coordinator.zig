//! Cleanup Coordinator - Single Source of Truth for Lifecycle Management
//!
//! This module coordinates cleanup between multiple paths to prevent:
//! - Double-free: Multiple cleanup paths trying to free the same resource
//! - Missed cleanup: Resources escaping all cleanup paths
//! - Race conditions: GC callbacks racing with context teardown
//!
//! ## Problem (RC2)
//!
//! Without coordination, there are two competing cleanup paths:
//! 1. **Context teardown**: context_manager.deinit → wrapper_cache.deinit → individual deinit
//! 2. **GC-driven cleanup**: V8 GC → weak callback → onObjectFreed → individual deinit
//!
//! These can conflict when:
//! - Context teardown starts while GC callbacks are pending
//! - Individual deinit is called via both paths
//! - Resources are freed in inconsistent order
//!
//! ## Solution
//!
//! The CleanupCoordinator provides:
//! 1. **State tracking**: Know what has/hasn't been cleaned up
//! 2. **Ordering**: Ensure cleanup happens in correct order
//! 3. **Guard rails**: Prevent double-cleanup via state checks
//!
//! ## Architecture
//!
//! ```
//! Context Teardown Path:
//!   context_manager.removeContextByKey() (a realm's end), or
//!   context_manager.endAgentRealms() (its agent's end)
//!     → CleanupCoordinator.beginContextCleanup()
//!     → [ordered cleanup via coordinator]
//!     → CleanupCoordinator.endContextCleanup()
//!
//! GC-Driven Path:
//!   V8 weak callback fires
//!     → check CleanupCoordinator.isContextTearingDown()
//!     → if true: skip (context teardown handles it)
//!     → if false: proceed with GC cleanup
//! ```
//!
//! ## Usage
//!
//! ```zig
//! // During context teardown
//! const coordinator = CleanupCoordinator.getForContext(ctx) orelse return;
//! coordinator.beginContextCleanup();
//! defer coordinator.endContextCleanup();
//!
//! // Cleanup in order...
//! coordinator.cleanupPhase(.dom_tree);
//! coordinator.cleanupPhase(.wrapper_cache);
//! coordinator.cleanupPhase(.static_registries);
//! ```

const std = @import("std");
const Instance = @import("instance.zig").Instance;
const SlabAllocator = @import("slab_allocator.zig").SlabAllocator;
const instance_lifecycle = @import("instance_lifecycle.zig");
const gc_integration = @import("gc_integration.zig");
const BrowserScope = @import("browser_scope.zig").BrowserScope;

/// Cleanup phases in order of execution
/// These must be cleaned up in this order to avoid use-after-free
pub const CleanupPhase = enum(u8) {
    /// Phase 0: Not started
    not_started = 0,

    /// Phase 1: DOM tree cleanup (Document → children → grandchildren)
    /// Must happen first to clear DOM references before wrapper cache
    dom_tree = 1,

    /// Phase 2: Wrapper cache cleanup (V8 handles and cache entries)
    /// After DOM tree so DOM nodes can unregister themselves
    wrapper_cache = 2,

    /// Phase 3: Static registries (ObservableArray, Intl, etc.)
    /// After wrapper cache since some may have V8 weak callbacks
    static_registries = 3,

    /// Phase 4: Event loop and timers
    /// After everything that might schedule timers
    event_loop = 4,

    /// Phase 5: Realm cleanup
    realm = 5,

    /// Phase 6: Context data cleanup
    /// Last phase, cleans up the context itself
    context_data = 6,

    /// Phase 7: Complete
    complete = 7,
};

/// Cleanup Coordinator
///
/// Per-context coordinator for managing cleanup lifecycle.
/// Ensures cleanup happens in correct order and prevents double-cleanup.
pub const CleanupCoordinator = struct {
    /// Current cleanup phase
    current_phase: CleanupPhase = .not_started,

    /// Whether context teardown has started
    /// When true, GC callbacks should skip cleanup (context handles it)
    context_teardown_started: bool = false,

    /// Whether context teardown is complete
    context_teardown_complete: bool = false,

    /// Allocator for internal structures
    allocator: std.mem.Allocator,

    /// The storage of instances this teardown tore down that no engine
    /// object ever reached (runtime.instance_lifecycle.provablyUnwrapped: a
    /// node no wrapper of any realm was bound to), returned by
    /// `releaseDeferredStorage` once the teardown's last phase is done. Not
    /// inline: every phase after the one that tore the instance down still
    /// sees exactly what it saw before (lane unwrapped1). What the owner
    /// never releases stays with its Browser's slab, as before.
    deferred_storage: std.ArrayListUnmanaged(DeferredStorage) = .empty,

    /// The scopes of instances whose release `deferred_storage` could not
    /// take (out of memory, `deferStorageRelease`): their slots carry
    /// instance_lifecycle's `storage_release_pending`, and
    /// `releaseDeferredStorage` walks these scopes' slots for it. No
    /// allocation: a teardown is one Browser's, so one entry is the rule and
    /// four are room to spare.
    pending_scopes: [max_pending_scopes]*BrowserScope = undefined,
    pending_scope_count: usize = 0,

    const max_pending_scopes = 4;

    const Self = @This();

    /// Initialize a new cleanup coordinator
    pub fn init(allocator: std.mem.Allocator) Self {
        return .{
            .allocator = allocator,
        };
    }

    /// An instance whose storage `releaseDeferredStorage` returns, as it was
    /// when its teardown handed it over.
    pub const DeferredStorage = struct {
        instance: *Instance,
        generation: u64,
    };

    /// Deinitialize the coordinator. Storage still deferred is left to the
    /// Browser's slab, which frees it with itself.
    pub fn deinit(self: *Self) void {
        self.deferred_storage.deinit(self.allocator);
    }

    /// `instance`, torn down by this teardown and provably never reached by
    /// an engine object, gives its storage back at the teardown's end
    /// (`releaseDeferredStorage`) - out of memory too. A list that cannot
    /// take the record leaves it on the slot instead, with no allocation:
    /// instance_lifecycle's `storage_release_pending` bit, and its scope on
    /// this coordinator for the walk at the end. It was dropped there, and
    /// the storage stayed issued until the Browser ended (GH #317: a
    /// realm's Location after an out-of-memory navigation, 22 to 139 per
    /// test).
    pub fn deferStorageRelease(self: *Self, instance: *Instance, generation: u64) void {
        self.deferred_storage.append(self.allocator, .{ .instance = instance, .generation = generation }) catch {
            // Only while the slot still holds the instance handed over: the
            // bit is the slot's, and a reissued slot is another's.
            if (SlabAllocator.generationOf(instance) != generation) return;
            instance_lifecycle.markStorageReleasePending(instance);
            self.notePendingScope(BrowserScope.ofInstance(instance));
        };
    }

    /// `scope` has a slot `releaseDeferredStorage` must find by its bit.
    fn notePendingScope(self: *Self, scope: *BrowserScope) void {
        for (self.pending_scopes[0..self.pending_scope_count]) |known| if (known == scope) return;
        if (self.pending_scope_count == max_pending_scopes) {
            // More Browsers than one teardown reaches: the slot keeps its
            // bit, and its Browser's end reports it.
            std.log.scoped(.heap).err("a cleanup coordinator met more than {d} Browsers' instances it could not record: one keeps its storage until its Browser ends", .{max_pending_scopes});
            return;
        }
        self.pending_scopes[self.pending_scope_count] = scope;
        self.pending_scope_count += 1;
    }

    /// The teardown's last phase is done: return the storage handed over,
    /// each only while its slot still holds the instance handed over (the
    /// generation) and its cleanup completed - never twice, never a newcomer's.
    /// Then the releases no record could hold: each scope's slots that carry
    /// `storage_release_pending` (`deferStorageRelease`), by the same rule.
    pub fn releaseDeferredStorage(self: *Self) void {
        for (self.deferred_storage.items) |deferred| {
            if (SlabAllocator.generationOf(deferred.instance) != deferred.generation) continue;
            if (!instance_lifecycle.isCleanedUp(deferred.instance)) continue;
            gc_integration.releaseStorage(deferred.instance);
        }
        self.deferred_storage.clearAndFree(self.allocator);
        for (self.pending_scopes[0..self.pending_scope_count]) |scope| _ = scope.releasePendingStorage();
        self.pending_scope_count = 0;
    }

    /// Begin context teardown
    ///
    /// Sets the teardown flag to signal GC callbacks to skip cleanup.
    /// Must be paired with endContextCleanup().
    pub fn beginContextCleanup(self: *Self) void {
        self.context_teardown_started = true;
        self.current_phase = .not_started;
    }

    /// Check if context is currently tearing down
    ///
    /// GC callbacks should check this and skip cleanup if true.
    /// Context teardown handles all cleanup in correct order.
    pub fn isContextTearingDown(self: *const Self) bool {
        return self.context_teardown_started and !self.context_teardown_complete;
    }

    /// Check if cleanup is complete
    pub fn isCleanupComplete(self: *const Self) bool {
        return self.context_teardown_complete;
    }

    /// Enter a cleanup phase
    ///
    /// Tracks the current phase; a phase already passed is skipped.
    /// context_manager's teardowns run the phases one by one.
    pub fn cleanupPhase(self: *Self, phase: CleanupPhase) void {
        // Validate phase ordering
        if (@backingInt(phase) <= @backingInt(self.current_phase)) {
            // Phase already executed or going backwards - skip
            return;
        }

        // Update current phase
        self.current_phase = phase;
    }

    /// End context teardown
    ///
    /// Marks cleanup as complete. After this, isContextTearingDown() returns false.
    pub fn endContextCleanup(self: *Self) void {
        self.current_phase = .complete;
        self.context_teardown_complete = true;
    }
};

// ============================================================================
// Thread-local Coordinator Storage
// ============================================================================

/// The coordinated teardown running on this thread's stack, if any: a realm's
/// or an agent's end (context_manager) sets it around its phases and puts
/// back the one it replaced, so a teardown nested in another's restores the
/// outer one. While it is set, what the collector and the owners release
/// (gc_integration.releaseOwned and releaseSevered, the wrapper cache's
/// sweeps) defers its storage until that teardown's last phase.
///
/// Its owner is the call stack, not an agent or a realm: two agents on one
/// thread only nest, and a release must defer to whichever teardown encloses
/// it - an object of another realm, freed mid-teardown, included (the
/// nested-coordinator bug, tests/v8/cleanup_coordinator_nested_test.zig).
/// The readers are the collector's paths, which make no engine call, so it
/// cannot be found through the isolate either. Blink keeps the same kind of
/// call-scoped state per thread (ThreadState's GC and sweep flags,
/// ScriptForbiddenScope). Written only through `setActiveCoordinator`;
/// `pub` only so the Crane test runner's digest (tests/test_runner/
/// globals.zig, which reads pub declarations) sees a test that leaves it set.
// per-thread: a call-stack extent - the coordinated teardown running on this thread's stack, set and restored around its phases (nested teardowns restore the outer one); read by the collector's release paths on the same thread, which make no engine call.
pub threadlocal var active_coordinator: ?*CleanupCoordinator = null;

/// Set the active coordinator for this thread
pub fn setActiveCoordinator(coordinator: ?*CleanupCoordinator) void {
    active_coordinator = coordinator;
}

/// Get the active coordinator for this thread
pub fn getActiveCoordinator() ?*CleanupCoordinator {
    return active_coordinator;
}

/// Hand `instance`'s storage to the teardown in progress
/// (`CleanupCoordinator.deferStorageRelease`); nothing when none is.
pub fn deferStorageRelease(instance: *Instance, generation: u64) void {
    const coordinator = active_coordinator orelse return;
    if (!coordinator.isContextTearingDown()) return;
    coordinator.deferStorageRelease(instance, generation);
}

/// Check if context teardown is in progress
///
/// Convenience function for GC callbacks to check if they should skip cleanup.
/// Returns false if no coordinator is active (safe to proceed with cleanup).
pub fn isContextTearingDown() bool {
    if (active_coordinator) |coordinator| {
        return coordinator.isContextTearingDown();
    }
    return false;
}

// ============================================================================
// Tests
// ============================================================================

const testing = std.testing;

test "CleanupCoordinator - thread-local storage" {
    var coordinator = CleanupCoordinator.init(testing.allocator);
    defer coordinator.deinit();

    // No active coordinator initially
    try testing.expect(getActiveCoordinator() == null);
    try testing.expect(!isContextTearingDown());

    // Set active coordinator
    setActiveCoordinator(&coordinator);
    try testing.expect(getActiveCoordinator() != null);

    // Not tearing down yet
    try testing.expect(!isContextTearingDown());

    // Begin teardown
    coordinator.beginContextCleanup();
    try testing.expect(isContextTearingDown());

    // End teardown
    coordinator.endContextCleanup();
    try testing.expect(!isContextTearingDown());

    // Clear active coordinator
    setActiveCoordinator(null);
    try testing.expect(getActiveCoordinator() == null);
}
