//! A frame's window whose document is destroyed while its realm lives on -
//! and a window's map of active timers, which its document's unload reads,
//! the back/forward cache holds, and HTML "run steps after a timeout" enters
//! (AbortSignal.timeout(): `startTimeoutSteps`).
//! HTML "destroy a child navigable" destroys the documents of the frame and
//! of every frame inside it; the realms stay for as long as script holds their
//! windows. The document's "unloading document cleanup steps" clear its
//! window's map of active timers, and its animation frame callbacks go with
//! it - state the browser layer keeps (browser/Context.zig's window
//! operations), which no impl reaches. So the browser layer installs this
//! hook, and HTMLIFrameElement calls it for each destroyed frame's realm.
//!
//! The installer is src/browser/Context.zig, not an impl.
//! lint-impls: hook for Context
const std = @import("std");
const Hook = @import("hook.zig").Hook;

const runtime = @import("runtime");

/// What becomes of the Window of a document that is destroyed: it is
/// discarded with it, or the next document of its navigable keeps it (HTML
/// "create and initialize a Document object" step 6: an initial about:blank
/// replaced by a same origin-domain document - "both ... will share the same
/// Window object").
pub const WindowFate = enum { discarded, kept_for_next_document };

/// What the browser layer supplies.
pub const Implementation = struct {
    /// `realm`'s window's document was destroyed: its timers and animation
    /// frame callbacks end, and the unloading document cleanup steps run -
    /// the global teardown ones only when `fate` is `.discarded`
    /// (dom.unloading_cleanup).
    destroyed: *const fn (realm: runtime.Context, fate: WindowFate) void,
    /// The keys of `realm`'s window's map of active timers - the ids
    /// setTimeout and setInterval returned that are neither cleared nor
    /// done - in `allocator`'s memory, OWNED by the caller.
    active_timer_handles: *const fn (realm: runtime.Context, allocator: std.mem.Allocator) error{OutOfMemory}![]runtime.TimerId,
    /// `realm`'s window's document is kept in the back/forward cache: each
    /// timer of its map of active timers stops, keeping how long it still
    /// had to wait, and its animation frame callbacks wait without a frame
    /// being scheduled for them.
    suspend_timers: *const fn (realm: runtime.Context) void = &noTimers,
    /// The document is reactivated: each suspended timer waits what it still
    /// had to - HTML "reactivate" step 2 shifts each by the suspension's
    /// length - and its animation frame callbacks may run again.
    resume_timers: *const fn (realm: runtime.Context) void = &noTimers,
    /// HTML "run steps after a timeout" given `realm`'s Window, `ms` and
    /// `steps` (`TimeoutSteps`, handed `data`): an entry of its window's map
    /// of active timers under a key script never sees, held and re-armed as
    /// the window's timers are and cleared with them (`TimeoutStart`).
    start_timeout_steps: *const fn (realm: runtime.Context, ms: u64, steps: *const TimeoutSteps, data: *anyopaque) TimeoutStart = &noTimeoutSteps,
    /// The entry `key` names leaves the map before its timeout completed -
    /// its caller no longer needs it: true when none of its steps will run
    /// (the caller keeps `data`); false when its task is already queued or
    /// its native timer could not be confirmed cancelled, and the steps will
    /// still hand `data` to `dropped`.
    cancel_timeout_steps: *const fn (realm: runtime.Context, key: usize) bool = &noCancelTimeoutSteps,
};

/// What "run steps after a timeout" given a realm's global became.
pub const TimeoutStart = union(enum) {
    /// An entry of the window's map of active timers: its key, for
    /// `cancelTimeoutSteps`. `data` is the entry's until one of its steps.
    started: usize,
    /// A Window whose document is gone (destroyed, its realm ended): step 4.1
    /// waits for a document fully active again, which never comes, so the
    /// steps never run - nothing is armed, and the caller holds nothing for
    /// them. `data` stays the caller's.
    never,
    /// No window map here - a worker's global, a realm with no event loop
    /// (an engine test's), or none could be made: the caller arms its
    /// realm's own timer (a worker's clock stands still while the worker is
    /// suspended: html/worker_event_loop.zig `SuspendClock`). `data` stays
    /// the caller's.
    elsewhere,
};

/// What a "run steps after a timeout" entry does with its caller's `data`:
/// exactly one of these is called, once, and each frees what it must.
pub const TimeoutSteps = struct {
    /// The timeout completed, and the task "queue a global task on the timer
    /// task source given global" queued runs: from the event loop, on the
    /// window's thread.
    completed: *const fn (data: *anyopaque) void,
    /// It will never complete: its window's map of active timers was cleared
    /// - its document unloaded or destroyed, its window ended - on the
    /// window's thread, its realm still standing, so the engine may be
    /// called.
    cleared: *const fn (data: *anyopaque) void,
    /// It will never complete, and nothing of its window may be assumed: the
    /// event loop dropped its task or its timer (its loop is ending), or it
    /// was cancelled once its task was queued. Bytes only - no engine call.
    dropped: *const fn (data: *anyopaque) void,
};

fn noTimers(_: runtime.Context) void {}

fn noTimeoutSteps(_: runtime.Context, _: u64, _: *const TimeoutSteps, _: *anyopaque) TimeoutStart {
    return .elsewhere;
}

fn noCancelTimeoutSteps(_: runtime.Context, _: usize) bool {
    return true;
}

var implementation: Hook(?Implementation) = .init(null);

/// Called by the browser layer. Idempotent: every call installs the same
/// function.
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// `realm`'s window's document was destroyed, and the window with it.
/// Nothing to end without an installed implementation (no window operations
/// were installed either).
pub fn destroyed(realm: runtime.Context) void {
    const impl = implementation.get() orelse return;
    impl.destroyed(realm, .discarded);
}

/// `realm`'s window's document was destroyed, and the next document of its
/// navigable keeps the window (`WindowFate.kept_for_next_document`): the
/// document's state ends, the global's does not.
pub fn documentReplaced(realm: runtime.Context) void {
    const impl = implementation.get() orelse return;
    impl.destroyed(realm, .kept_for_next_document);
}

/// Request a rendering opportunity for Document-owned native work: the
/// event loop's frame request (dom.update_the_rendering.requestFrame), which
/// this forwards to for its existing callers.
pub fn requestRendering(document: *runtime.Instance) void {
    @import("update_the_rendering.zig").requestFrame(document);
}

/// The back/forward cache keeps `realm`'s window's document (see
/// Implementation.suspend_timers). Nothing without an installed
/// implementation.
pub fn suspendTimers(realm: runtime.Context) void {
    const impl = implementation.get() orelse return;
    impl.suspend_timers(realm);
}

/// HTML "reactivate" step 2 for `realm`'s window (see
/// Implementation.resume_timers).
pub fn resumeTimers(realm: runtime.Context) void {
    const impl = implementation.get() orelse return;
    impl.resume_timers(realm);
}

/// HTML "unload a document" step 16: "the result of getting the keys for the
/// map of active timers" of `realm`'s window, OWNED by the caller. None
/// without an installed implementation (no window operations were installed
/// either, so no timer was set).
pub fn activeTimerHandles(realm: runtime.Context, allocator: std.mem.Allocator) error{OutOfMemory}![]runtime.TimerId {
    const impl = implementation.get() orelse return &.{};
    return impl.active_timer_handles(realm, allocator);
}

/// HTML "run steps after a timeout" given `realm`'s Window (see
/// Implementation.start_timeout_steps and `TimeoutStart`); `.elsewhere`
/// without an installed implementation.
pub fn startTimeoutSteps(realm: runtime.Context, ms: u64, steps: *const TimeoutSteps, data: *anyopaque) TimeoutStart {
    const impl = implementation.get() orelse return .elsewhere;
    return impl.start_timeout_steps(realm, ms, steps, data);
}

/// The entry `key` leaves its window's map (see
/// Implementation.cancel_timeout_steps).
pub fn cancelTimeoutSteps(realm: runtime.Context, key: usize) bool {
    const impl = implementation.get() orelse return true;
    return impl.cancel_timeout_steps(realm, key);
}
