//! Where a Browser's localStorage writes reach its Profile's shared areas:
//! its cached areas' checkpoint (storage.CachedAreas; GH #413, lane conc1
//! #413-5b, [rulings conc1-70, conc1-71, conc1-72]).
//!
//! Firefox's LSSnapshot keeps a task's writes and checkpoints them once the
//! task ends: LSSnapshot::Init queues LSSnapshot::Run through
//! nsContentUtils::RunInStableState, and CycleCollectedJSContext::
//! AfterProcessTask runs that queue after the task's microtask checkpoint
//! (ProcessStableStateQueue; never after a microtask checkpoint within a
//! task - xpcom/base/CycleCollectedJSContext.cpp, read 2026-12-13). A
//! nested event loop's tasks reach it the same way, so a Browser's tasks
//! run by a spin checkpoint at their ends. Where script stops mid-task with
//! no task to end - a synchronous XMLHttpRequest, a simple dialog's pause -
//! and at a document's unload and the Browser's end, the callers here
//! checkpoint explicitly.
//!
//! The Browser's scope publishes its cached areas once it makes them
//! (runtime.BrowserScope.storage_checkpoint, by dom.browser_state
//! .cachedAreasOf), so every caller pays one atomic load while the Browser
//! has none. On the Browser's window thread only: localStorage is a
//! Window's, and the areas are that thread's.

const std = @import("std");
const runtime = @import("runtime");
const storage = @import("storage");

/// The end of a task of the window event loop, after its microtask
/// checkpoint: `areas` is the scope's published storage.CachedAreas.
pub fn flush(areas: *anyopaque) void {
    const cached: *storage.CachedAreas = @ptrCast(@alignCast(areas));
    cached.checkpointAll();
}

/// Checkpoint `scope`'s Browser's cached areas, if it has any.
pub fn flushIn(scope: *runtime.BrowserScope) void {
    const areas = scope.storage_checkpoint.load(.acquire) orelse return;
    flush(areas);
}

/// Checkpoint the cached areas of `environment`'s Browser, on its window
/// thread: script pauses mid-task (a synchronous XMLHttpRequest's send, a
/// simple dialog), or a document unloads (installed as a document-only
/// unloading document cleanup step: a worker's end, on its own thread,
/// never reaches the window thread's areas).
pub fn flushRealm(environment: runtime.Context) void {
    const scope = environment.browser_scope orelse return;
    flushIn(scope);
}

/// The Browser's end, once no script of it can run again: the last
/// checkpoint, then the scope's slot cleared, before the scope frees the
/// areas ([ruling conc1-71]).
pub fn finish(scope: *runtime.BrowserScope) void {
    flushIn(scope);
    scope.storage_checkpoint.store(null, .release);
}
