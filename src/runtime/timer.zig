//! Host-Agnostic Timer Interface
//!
//! This module defines a timer interface that can be implemented by different
//! host environments (V8+libuv, JavaScriptCore, standalone Zig, etc.).
//!
//! ## Design
//!
//! The timer interface is deliberately minimal and host-agnostic:
//! - `setTimeout` schedules a one-shot callback after N milliseconds
//! - `clearTimeout` cancels a pending timer
//!
//! Each host provides its own implementation. For V8 this is
//! native_timer.zig, which needs only a monotonic clock.
//! Future hosts can use their native timer facilities.
//!
//! ## Usage (Legacy anyopaque API)
//!
//! ```zig
//! // Get timer interface from runtime context
//! const timer = ctx.timer orelse return error.NoTimerSupport;
//!
//! // Schedule a timer
//! const id = timer.schedule(1000, myCallback, &myData);
//!
//! // Cancel if needed
//! timer.cancel(id);
//! ```
//!
//! ## Lifetime Contracts
//!
//! ### Timer Callbacks
//! - UserData must remain valid until timer fires OR is cancelled
//! - After callback invocation, timer system no longer references data
//! - If timer is cancelled, callback is NOT invoked - caller must clean up data

const std = @import("std");

/// Unique identifier for a scheduled timer.
/// Used to cancel pending timers via clearTimeout.
pub const TimerId = u64;

/// Callback function signature for timer expiration.
/// Called when the timer fires with the user-provided data.
pub const TimerCallback = *const fn (user_data: ?*anyopaque) void;

/// Frees a timer's user_data when the timer will never fire: its timer
/// manager ended with it armed. Never called for a timer that fired, or one
/// a successful clearTimeout removed (the caller frees then, as for any
/// timer).
pub const TimerDrop = *const fn (user_data: ?*anyopaque) void;

/// VTable for timer operations.
/// Host implementations provide these function pointers.
pub const TimerVTable = struct {
    /// Schedule a one-shot timer.
    setTimeout: *const fn (ctx: *anyopaque, ms: u64, callback: TimerCallback, user_data: ?*anyopaque) TimerId,

    /// Schedule a one-shot timer that owns `user_data`: if the timer manager
    /// ends with it still armed - its loop is gone and it will never fire -
    /// `drop(user_data)` runs then. A task deferred to a loop that never
    /// turns again otherwise leaks what it carries (docs/lessons, "A task
    /// queued on a loop that never runs again leaks its data"). Null for an
    /// implementation that cannot promise the drop:
    /// `TimerInterface.setTimeoutOwned` then arms nothing (returns 0).
    setTimeoutOwned: ?*const fn (ctx: *anyopaque, ms: u64, callback: TimerCallback, user_data: ?*anyopaque, drop: TimerDrop) TimerId = null,

    /// Schedule a one-shot BACKGROUND timer, which owns `user_data` as
    /// `setTimeoutOwned`'s does: the engine's own housekeeping - a cache
    /// dropped some seconds after its last use - that no page waits for. It
    /// fires as any timer does, when its loop polls after its deadline, but
    /// an armed one is not pending work: a loop with nothing else to do is
    /// idle, does not wake for it, and a virtual clock does not move to it
    /// (libuv's unreferenced handle, uv_unref: "the event loop will exit
    /// when there are no more active and referenced handles"; Node's
    /// timeout.unref()). Null for an implementation that has no such timer:
    /// `TimerInterface.setBackgroundTimeout` then arms nothing (returns 0).
    setBackgroundTimeout: ?*const fn (ctx: *anyopaque, ms: u64, callback: TimerCallback, user_data: ?*anyopaque, drop: TimerDrop) TimerId = null,

    /// Schedule a one-shot UNREFERENCED timer, which owns `user_data` as
    /// `setTimeoutOwned`'s does: engine work a host may be waiting for - a
    /// document's network idleness check (src/browser/network_idleness.zig)
    /// - that must not hold a loop run until idle. An armed one is not
    /// pending work (an event loop with nothing else to do is idle), but a
    /// loop that waits anyway wakes for it, a virtual clock moves to it, and
    /// it fires in firing order with every other timer: libuv's uv_unref
    /// proper (a running loop's poll still times out at an unreferenced
    /// timer). A background timer, above, is not even waited for. Null for
    /// an implementation that has no such timer:
    /// `TimerInterface.setUnreferencedTimeout` then arms nothing (returns 0).
    setUnreferencedTimeout: ?*const fn (ctx: *anyopaque, ms: u64, callback: TimerCallback, user_data: ?*anyopaque, drop: TimerDrop) TimerId = null,

    /// How long until the pending timer `id` is due, in whole milliseconds
    /// rounded up (0 when due already); null when it fired, was cancelled or
    /// is unknown. Null for an implementation that cannot say:
    /// `TimerInterface.remainingMs` then answers null ("unknown"), which a
    /// suspension takes as "due now" (the timer runs as soon as it resumes).
    remainingMs: ?*const fn (ctx: *anyopaque, id: TimerId) ?u64 = null,

    /// A new id from the ids `setTimeout` gives, naming no timer: for work
    /// that is due at once and is queued, not armed - a zero-delay window
    /// timer's task, queued at the setTimeout call as Chromium and Gecko
    /// queue it (lane loadpath1) - so that its id and an armed timer's never
    /// coincide. 0 when none could be given; null for an implementation
    /// that has none to give (`TimerInterface.reserveId`).
    reserveId: ?*const fn (ctx: *anyopaque) TimerId = null,

    /// Cancel a pending timer.
    ///
    /// Returns true only if a live timer with this id was found and cancelled.
    /// False means the callback may still fire - the id was unknown to THIS
    /// implementation, which is the normal cross-realm case: the thread-local
    /// TimerInterface belongs to the realm calling clearTimeout, not necessarily
    /// the realm that scheduled the timer. A caller that frees the callback's
    /// user_data on a false return frees memory the timer still points at.
    clearTimeout: *const fn (ctx: *anyopaque, id: TimerId) bool,
};

/// Host-agnostic timer interface.
///
/// Implementations provide the actual timer scheduling mechanism.
/// This could be libuv, platform APIs, or even a test mock.
pub const TimerInterface = struct {
    /// VTable with timer operations
    vtable: *const TimerVTable,

    /// Opaque context pointer for the timer implementation.
    /// This is passed as the first argument to vtable functions.
    ctx: *anyopaque,

    const Self = @This();

    /// Schedule a one-shot timer.
    ///
    /// Returns a TimerId that can be used to cancel the timer.
    /// The callback will be invoked after `ms` milliseconds with `user_data`.
    ///
    /// If `ms` is 0, the callback is scheduled to run as soon as possible
    /// (typically on the next event loop iteration).
    pub fn setTimeout(self: Self, ms: u64, callback: TimerCallback, user_data: ?*anyopaque) TimerId {
        return self.vtable.setTimeout(self.ctx, ms, callback, user_data);
    }

    /// Schedule a one-shot timer that owns `user_data`: `drop(user_data)`
    /// runs if the timer manager ends with the timer still armed. 0 when no
    /// timer was armed - the implementation cannot promise the drop, or it
    /// failed - and the caller still owns `user_data`. A successful
    /// clearTimeout hands it back to the caller, as for any timer.
    /// The pending timer `id`'s wait still to go (TimerVTable.remainingMs);
    /// null when it fired, was cancelled, is unknown, or the implementation
    /// cannot say.
    pub fn remainingMs(self: Self, id: TimerId) ?u64 {
        const remaining = self.vtable.remainingMs orelse return null;
        return remaining(self.ctx, id);
    }

    pub fn setTimeoutOwned(self: Self, ms: u64, callback: TimerCallback, user_data: ?*anyopaque, drop: TimerDrop) TimerId {
        const owned = self.vtable.setTimeoutOwned orelse return 0;
        return owned(self.ctx, ms, callback, user_data, drop);
    }

    /// Schedule a one-shot background timer that owns `user_data`
    /// (TimerVTable.setBackgroundTimeout): it fires when its loop polls
    /// after `ms`, and while armed it keeps no loop busy. `drop(user_data)`
    /// runs if the timer manager ends with it still armed. 0 when no timer
    /// was armed - the implementation has no background timers, or it
    /// failed - and the caller still owns `user_data`. A successful
    /// clearTimeout hands it back to the caller, as for any timer.
    pub fn setBackgroundTimeout(self: Self, ms: u64, callback: TimerCallback, user_data: ?*anyopaque, drop: TimerDrop) TimerId {
        const background = self.vtable.setBackgroundTimeout orelse return 0;
        return background(self.ctx, ms, callback, user_data, drop);
    }

    /// Schedule a one-shot unreferenced timer that owns `user_data`
    /// (TimerVTable.setUnreferencedTimeout): no loop is busy for it, but a
    /// waiting loop wakes for it. 0 when no timer was armed - the
    /// implementation has no unreferenced timers, or it failed - and the
    /// caller still owns `user_data`. A successful clearTimeout hands it
    /// back to the caller, as for any timer.
    pub fn setUnreferencedTimeout(self: Self, ms: u64, callback: TimerCallback, user_data: ?*anyopaque, drop: TimerDrop) TimerId {
        const unreferenced = self.vtable.setUnreferencedTimeout orelse return 0;
        return unreferenced(self.ctx, ms, callback, user_data, drop);
    }

    /// A new id naming no timer (TimerVTable.reserveId); null when the
    /// implementation has none to give or could not give one.
    pub fn reserveId(self: Self) ?TimerId {
        const reserve = self.vtable.reserveId orelse return null;
        const id = reserve(self.ctx);
        return if (id == 0) null else id;
    }

    /// Cancel a pending timer.
    ///
    /// If the timer has already fired or was already cancelled, this is a no-op.
    /// It is safe to call clearTimeout multiple times with the same id.
    /// Cancel a pending timer. See `TimerVTable.clearTimeout` - the return value
    /// must be honoured before freeing any user_data the timer holds.
    pub fn clearTimeout(self: Self, id: TimerId) bool {
        return self.vtable.clearTimeout(self.ctx, id);
    }
};

/// Error returned when timer operations are not available.
pub const TimerError = error{
    /// No timer interface is configured in the runtime context.
    NoTimerSupport,
    /// Timer allocation failed (too many concurrent timers).
    TimerAllocationFailed,
    /// The timer system is not initialized.
    TimerNotInitialized,
};

// ============================================================================
// Tests
// ============================================================================

// ============================================================================
// HTML timer nesting (the timer initialization steps, §8.6 step 5)
// ============================================================================
//
// Spec state, not engine state: it lived in the V8 adapter's native timer
// manager, where engine-neutral callers (the window's and the worker's timer
// steps) could not reach it without a V8 reference.

/// Minimum delay once nested deeper than `nesting_threshold`. HTML §8.6 step 5.
pub const nested_min_delay_ms: i64 = 4;

/// Nesting depth beyond which `nested_min_delay_ms` applies. HTML §8.6 step 5.
pub const nesting_threshold: u32 = 5;

// The "current timer nesting level" itself - 0 on the event loop's own turn,
// the running timer's level while its callback runs - is the agent's: its event
// loop's running task's (html AgentHost.timer_nesting_level, set by the
// window's timers in browser/Context.zig and a worker's in html.worker_host).
// It was a threadlocal here, which two agents on one thread shared.

/// Apply the clamping half of the timer initialisation steps.
pub fn clampTimeout(requested_ms: i64, nesting: u32) i64 {
    var timeout = requested_ms;
    if (timeout < 0) timeout = 0;
    if (nesting > nesting_threshold and timeout < nested_min_delay_ms) {
        timeout = nested_min_delay_ms;
    }
    return timeout;
}
