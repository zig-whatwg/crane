//! A loop's inbox for tasks posted from other threads.
//!
//! Every worker runs its agent on a thread of its own (docs/instances.md,
//! "Decisions"), and what crosses between the threads - a message posted to
//! a worker, a port's "has messages", a worker's end - is a task for the
//! RECEIVING thread's event loop. An event loop's task queue is its own
//! thread's (it runs script); this is the one door other threads use. Each
//! event loop owns one sink, takes what was posted at the start of a turn
//! (`takeAll`), runs it as tasks of its own, and closes the sink when it ends.
//!
//! Blink's rule for the same object (worker_thread.h, the worker's task
//! runners): "When the worker global scope is destroyed, the task runner
//! starts failing PostTask calls and discards queued tasks. This function can
//! be called from any threads." So: `post` fails once the sink is closed, and
//! `close` drops what is queued.
//!
//! A posted task is engine-neutral. Its `run` executes on the sink's thread as
//! a task of its loop; its `drop` - for a task that will never run - frees
//! what the task carries and may run on ANY thread, so it touches no engine
//! and no thread-affine object (it frees bytes, discards port ends, releases
//! references).
//!
//! The sink is reference counted: the loop holds one reference, and so does
//! every holder that may post to it later (a worker's link, a port's owner
//! record), and every post for its own steps (`post`: the task it hands over
//! may carry its poster's only reference). Its memory goes with the last
//! reference; a sink outlives its loop while a holder still has it, closed.
//!
//! One mutex protects the inbox and `closed`; it is held for a few
//! instructions and never across a task's `run` or `drop`.

const std = @import("std");
const invariant = @import("invariant");
const builtin = @import("builtin");
const Allocator = std.mem.Allocator;

pub const TaskSource = @import("event_loop").TaskSource;

const log = std.log.scoped(.task_sink);

/// A task posted to another thread's loop.
pub const CrossThreadTask = struct {
    /// Runs on the sink's thread, as a task of its loop.
    run: *const fn (data: ?*anyopaque) void,
    /// The task will never run: free `data`. May run on any thread.
    drop: *const fn (data: ?*anyopaque) void,
    data: ?*anyopaque,
    /// The task source of the task it becomes on the receiving loop
    /// (`Task.source`).
    source: TaskSource,
    /// For HTML's "queue a global task" across threads: the RECEIVING
    /// thread's Window the task is queued given, or null (no global task, a
    /// worker's global - which has no Document - or a context built for
    /// tests). The receiving window event loop makes it the task's document
    /// (`Task.document`), so the task runs only while that Window's Document
    /// is fully active, waits while the back/forward cache keeps the page,
    /// and is dropped once it can never be fully active again - as a task
    /// queued on that thread is (runtime.global_tasks, lane queuetask1).
    ///
    /// The cross-thread contract: it is CAPTURED ON THE RECEIVING THREAD,
    /// where the endpoint the poster uses was made or bound
    /// (runtime.global_tasks.crossThreadGlobal), together with
    /// `global_generation`; the poster COPIES both and NEVER DEREFERENCES
    /// them - a Window is thread-affine and may be freed meanwhile; only the
    /// receiving loop reads them, on its own thread, comparing the slab
    /// generation first (dom.document_activity.activity), so a freed Window
    /// is gone, never read. A `drop` stays any-thread either way.
    global: ?*anyopaque = null,
    /// `global`'s slab generation when it was captured, on the receiving
    /// thread (runtime.SlabAllocator.generationOf): a Window freed since,
    /// its slot reissued, compares unequal and its task is dropped.
    global_generation: u64 = 0,
    /// The bytes `data` holds beyond the task itself - a message's
    /// serialization - for the hold budget of a suspended worker's sink
    /// (`TaskSink.chargeHeld`): 0 for a task that carries no payload.
    size: usize = 0,
};

/// The most a suspended worker's sink holds, in bytes (GitHub #633, [ruling
/// bfw2-3]): past it, the pages that keep the worker suspended are evicted,
/// saying "masked" (html.worker_host `evictOwnerPages`).
///
/// A worker whose owner Documents are all in the back/forward cache is
/// suspended (HTML "run a worker" step 8), and everything another thread
/// posts to it waits in its loop until a page is shown again: a
/// BroadcastChannel sender, a MessagePort peer, a service worker. No spec
/// step bounds that, and no browser does (measured 2026-12-19, Chrome 159,
/// Firefox 161, Safari 27.3: 10,000 x 1,000 B and 2 x 16 MiB to a cached
/// page's worker were all delivered at the restore; wpt-results/lanes/bfw2/
/// measurements). Crane bounds it (docs/deviations.md): a page that may
/// stay cached for ten minutes must not grow without end for messages it
/// cannot run, and a page past the budget is reloaded on the way back,
/// losing nothing it had not lost by being cached that long.
///
/// A byte budget, not a count: the harm is memory - a count lets a few huge
/// messages through or evicts a chatty subscriber of small ones - and
/// `hold_item_bytes` makes it a count too (at most 4,096 items a MiB), which
/// bounds the replay at the restore. Its size follows the bound Chrome puts
/// on what a cached page accumulates from the network: 1,024,000 bytes of
/// response bodies buffered per renderer process while in the cache, past
/// which the page is evicted (third_party/blink/renderer/platform/
/// back_forward_cache_buffer_limit_tracker.cc,
/// kDefaultMaxBufferedBodyBytesPerProcess; chromium 2e196eedb396, BSD-3:
/// the design, not the code). A worker hearing 1 KB a second stays under it
/// for the cache's ten-minute time to live.
pub const hold_budget_bytes: u64 = 1 << 20;

/// What each held item - a posted task, a port message - is charged on top
/// of its payload: what it costs to hold one beyond its bytes (its task
/// record in the inbox and then in the loop's queue, the record carrying
/// it, its copied origin), so a flood of empty messages is bounded too.
pub const hold_item_bytes: u64 = 256;

/// A sink's hold meter (`TaskSink.hold`), while the worker it feeds is
/// suspended. Atomics only: charged from any posting thread, answered on
/// the loop's.
pub const HoldMeter = struct {
    pub const State = enum(u8) {
        /// Not suspended: nothing is charged.
        off,
        /// Suspended: every post and port message is charged.
        holding,
        /// The budget was passed; the loop has not answered yet.
        tripped,
        /// Answered (`takeHoldTrip`): charged on, never tripped again until
        /// the next suspension.
        spent,
    };
    state: std.atomic.Value(State) = .init(.off),
    bytes: std.atomic.Value(u64) = .init(0),
};

/// What a test build counts and holds, for the tests that pin how a loop
/// waits (tests/html/rep2_window_wake_test.zig) and what a post touches after
/// its handoff (GH #430): nothing outside one, as the timer manager's
/// (native_timer.zig Probe).
pub const Probe = if (builtin.is_test) struct {
    /// The waits of `waitForWork` that blocked: no task was posted and the
    /// sink was open when the loop asked. Written by the loop's thread only.
    waits: u64 = 0,
    /// The waits of `waitForWorkSince` that found the wake word already
    /// moved past `seen` - a post or notify landed after the caller's look -
    /// so the futex returns at once instead of sleeping the timeout
    /// (tests/html/tabclose1_idle_loop_test.zig, [ruling count1-11]).
    /// Written by the loop's thread only.
    stale_waits: u64 = 0,
    /// Every `notify`, from any thread: a post's wake, or a bare one - the
    /// network's news, a task the engine posted for the agent from another
    /// thread (GH #469: the window agent's engine posts woke no sink;
    /// tests/browser/oom422_window_agent_wake_test.zig counts them).
    notifies: std.atomic.Value(u64) = .init(0),
    /// Called by `post` and `postUrgent` on the posting thread at the moment
    /// the loop may take the task - it is in the inbox and the lock is let
    /// go - before the post's own wake: a test holds the poster there to
    /// make the loop run (or drop) the task and end before the post returns
    /// (tests/runtime/uaf430_post_holds_sink_test.zig, GH #430). Set before
    /// the post; read by the posting thread.
    after_handoff: ?Hold = null,
} else struct {};

/// A test's hold on a posting thread (`Probe.after_handoff`).
pub const Hold = struct {
    context: *anyopaque,
    call: *const fn (context: *anyopaque) void,
};

comptime {
    // No byte of a sink outside a test build - its counts and its hold
    // (`Probe.after_handoff`) - and no instruction: the hold is called only
    // under `if (comptime builtin.is_test)` (`post`, `postUrgent`).
    if (!builtin.is_test and @sizeOf(Probe) != 0) @compileError("a TaskSink's Probe takes a byte outside a test build");
}

pub const TaskSink = struct {
    /// Thread-safe: a task's data is often freed on another thread than the
    /// one that made it, and the sink itself by its last holder.
    allocator: Allocator,
    /// Protects `inbox` and `closed`. Never held across a task's steps.
    mutex: std.Io.Mutex = .init,
    inbox: std.ArrayListUnmanaged(CrossThreadTask) = .empty,
    /// The urgent posts (`postUrgent`): the browser's own work - a
    /// navigation the browser's UI or a host starts, CDP's Page.navigate -
    /// that a window loop runs at its next task boundary, ahead of the
    /// page's queued tasks (browser/event_loop.zig `between_tasks`). Under
    /// `mutex`.
    urgent: std.ArrayListUnmanaged(CrossThreadTask) = .empty,
    /// How many urgent posts wait: what the loop reads, without the lock,
    /// between every two tasks.
    urgent_count: std.atomic.Value(u32) = .init(0),
    /// Set by the loop's end: posts fail from then on.
    closed: bool = false,
    /// The loop's reference and every holder's.
    refs: std.atomic.Value(u32) = .init(1),
    /// Bumped by every post and by close: the futex word the loop waits on.
    wake: std.atomic.Value(u32) = .init(0),
    /// Live sources that may still post to this sink - a running worker whose
    /// owner's loop this is. A loop with a source left is not idle: a worker
    /// that is running may post at any time (`hasPendingWork`).
    sources: std.atomic.Value(u32) = .init(0),
    /// The hold meter, while the worker this sink feeds is suspended
    /// (`beginHolding`; GitHub #633): what is posted meanwhile, charged in
    /// bytes against `hold_budget_bytes`. Off for every other sink.
    hold: HoldMeter = .{},
    probe: Probe = .{},

    /// A new sink, its one reference the caller's (the loop's).
    pub fn create(allocator: Allocator) Allocator.Error!*TaskSink {
        const self = try allocator.create(TaskSink);
        self.* = .{ .allocator = allocator };
        return self;
    }

    /// Another reference: a holder that may post later.
    pub fn retain(self: *TaskSink) *TaskSink {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    /// Give a reference back; the last one closes the sink (dropping what it
    /// still holds) and frees it.
    pub fn release(self: *TaskSink) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        self.close();
        self.inbox.deinit(self.allocator);
        self.urgent.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// A reference for one post's own steps (GH #430). The task a post
    /// hands over may carry the poster's only reference to the sink - an
    /// image decode's answer does (dom.image_decodes.Job holds the asker's
    /// loop's sink and lets it go when the answer runs or is dropped) - and
    /// from the moment the lock is let go, the loop may take the task, run
    /// it or drop it, and end, letting go of every other reference, before
    /// the post's wake writes `wake`: a write into a freed sink, which a
    /// Browser's end found as "write after free" in its TaskSink. So the
    /// post holds the sink until its last step. Chromium's posts hold their
    /// queue the same way: TaskQueueImpl::GuardedTaskPoster::PostTask keeps
    /// an operation token of the poster's OperationsController for the whole
    /// TaskQueueImpl::PostTask - whose ScheduleWork runs after the queue's
    /// lock is let go (PostImmediateTaskImpl: "important to call this
    /// outside of a lock") - and UnregisterTaskQueue waits for every token
    /// (ShutdownAndWaitForZeroOperations) before the queue goes
    /// (base/task/sequence_manager/task_queue_impl.cc,
    /// base/task/common/operations_controller.h; Chromium 6b87550995c8,
    /// BSD-3: the design, not the code). A reference is Crane's token, and
    /// the last holder frees the sink, where Chromium's teardown waits.
    ///
    /// None (false) only for a sink whose last reference has gone and which
    /// is closing: a queued task's `drop`, run by `close` from that last
    /// `release`, that posts to the sink dropping it. That post finds the
    /// sink closed, drops its own task and touches the sink no more; a
    /// reference taken from zero would free the sink a second time.
    fn holdForPost(self: *TaskSink) bool {
        var refs = self.refs.load(.monotonic);
        while (refs != 0) refs = self.refs.cmpxchgWeak(refs, refs + 1, .monotonic, .monotonic) orelse return true;
        return false;
    }

    /// Post `task` to the sink's loop. The sink TAKES the task whatever
    /// happens: when the sink is closed - its loop has ended or is ending -
    /// or the inbox cannot grow, the task's `drop` runs here, on the
    /// poster's thread, and the answer is false. So a caller never frees a
    /// posted task's data itself. The task may carry the caller's only
    /// reference to the sink: the post holds one of its own for its steps
    /// (`holdForPost`).
    pub fn post(self: *TaskSink, task: CrossThreadTask) bool {
        // The post holds the sink until its last step, the wake (GH #430;
        // `holdForPost`).
        const held = self.holdForPost();
        defer if (held) self.release();
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const accepted = if (self.closed) false else if (self.inbox.append(self.allocator, task)) true else |_| blk: {
            log.debug("out of memory posting a task; dropped", .{});
            break :blk false;
        };
        std.Io.Threaded.mutexUnlock(&self.mutex);
        if (!accepted) {
            task.drop(task.data);
            return false;
        }
        // A suspended worker holds it (GitHub #633): charged. The wake below
        // brings the loop to a trip.
        _ = self.chargeHeld(hold_item_bytes + task.size);
        if (comptime builtin.is_test) if (self.probe.after_handoff) |hold| hold.call(hold.context);
        self.notify();
        return true;
    }

    /// Post `task` as urgent: the loop runs it at its next task boundary -
    /// after the task running now and its microtask checkpoint, ahead of
    /// every task queued - in the order urgent posts were made. Chrome's
    /// urgent messages: the browser process sends a visible main frame's
    /// CommitNavigation in a mojo::UrgentMessageScope
    /// (content/browser/renderer_host/render_frame_host_impl.cc,
    /// RenderFrameHostImpl::MakeUrgentMessageScopeIfNeeded; the
    /// [SupportsUrgent] NavigationClient.CommitNavigation of
    /// content/common/navigation_client.mojom), and the renderer raises its
    /// IPC queue above the page's tasks while one is pending
    /// (third_party/blink/renderer/platform/scheduler/main_thread/
    /// main_thread_scheduler_impl.cc, should_prioritize_ipc_tasks; Chromium
    /// 29629dfc99, BSD-3: the design, not the code). Crane's browser and
    /// renderer share the Browser's thread, so the browser's own commands
    /// for a navigation take that place (GH #220, [ruling busynav1-1]). As
    /// `post` otherwise: the sink takes the task whatever happens.
    pub fn postUrgent(self: *TaskSink, task: CrossThreadTask) bool {
        // As `post`: held until the wake (GH #430).
        const held = self.holdForPost();
        defer if (held) self.release();
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        const accepted = if (self.closed) false else if (self.urgent.append(self.allocator, task)) true else |_| blk: {
            log.debug("out of memory posting an urgent task; dropped", .{});
            break :blk false;
        };
        if (accepted) _ = self.urgent_count.fetchAdd(1, .release);
        std.Io.Threaded.mutexUnlock(&self.mutex);
        if (!accepted) {
            task.drop(task.data);
            return false;
        }
        if (comptime builtin.is_test) if (self.probe.after_handoff) |hold| hold.call(hold.context);
        self.notify();
        return true;
    }

    /// Whether an urgent post waits: one atomic load, for the loop's check
    /// between every two tasks.
    pub fn hasUrgent(self: *const TaskSink) bool {
        return self.urgent_count.load(.acquire) != 0;
    }

    /// The loop's thread: move the urgent posts made so far to the end of
    /// `out`, in the order they were posted. On OutOfMemory nothing moved.
    pub fn takeUrgent(self: *TaskSink, out: *std.ArrayListUnmanaged(CrossThreadTask), out_allocator: Allocator) Allocator.Error!void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        if (self.urgent.items.len == 0) return;
        try out.appendSlice(out_allocator, self.urgent.items);
        self.urgent.clearRetainingCapacity();
        self.urgent_count.store(0, .release);
    }

    /// Wake the loop's wait (`waitForWork`), with no task: something the loop
    /// asks for each turn has come (the Browser's network thread's news for
    /// this agent, fetch.network.NetworkThread). Any thread.
    pub fn notify(self: *TaskSink) void {
        if (comptime builtin.is_test) _ = self.probe.notifies.fetchAdd(1, .monotonic);
        _ = self.wake.fetchAdd(1, .release);
        futexIo().futexWake(u32, &self.wake.raw, 1);
    }

    /// The loop's thread: move everything posted so far to the end of `out`,
    /// in the order it was posted. On OutOfMemory nothing moved, and the
    /// tasks stay for the next call.
    pub fn takeAll(self: *TaskSink, out: *std.ArrayListUnmanaged(CrossThreadTask), out_allocator: Allocator) Allocator.Error!void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        if (self.inbox.items.len == 0) return;
        try out.appendSlice(out_allocator, self.inbox.items);
        self.inbox.clearRetainingCapacity();
    }

    /// Whether a task waits to be taken, urgent or not.
    pub fn hasPosted(self: *TaskSink) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.inbox.items.len > 0 or self.urgent.items.len > 0;
    }

    /// The loop's end: posts fail from now on, and every task still queued
    /// is dropped - outside the lock, since a task's `drop` may itself post
    /// (to another sink) or release a reference to this one. Closing twice
    /// does nothing more.
    pub fn close(self: *TaskSink) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        self.closed = true;
        var queued = self.inbox;
        self.inbox = .empty;
        var urgent = self.urgent;
        self.urgent = .empty;
        self.urgent_count.store(0, .release);
        std.Io.Threaded.mutexUnlock(&self.mutex);
        for (urgent.items) |task| task.drop(task.data);
        urgent.deinit(self.allocator);
        for (queued.items) |task| task.drop(task.data);
        queued.deinit(self.allocator);
        self.notify();
    }

    /// Whether the sink is closed.
    pub fn isClosed(self: *TaskSink) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.closed;
    }

    /// The loop's thread, with nothing to do: block until a task is posted,
    /// the sink is closed, or `timeout_ns` passes (null: no limit). Returns
    /// at once when a task already waits. Spurious returns are allowed - the
    /// caller's loop asks again.
    pub fn waitForWork(self: *TaskSink, timeout_ns: ?u64) void {
        // Read the word before looking at the inbox: a post that lands after
        // the look has bumped it, and the wait below returns at once.
        self.waitForWorkSince(self.wakeWord(), timeout_ns);
    }

    /// The wake word now: what a loop reads BEFORE it looks at what it has
    /// to do, to hand to `waitForWorkSince` once it found nothing.
    pub fn wakeWord(self: *TaskSink) u32 {
        return self.wake.load(.acquire);
    }

    /// `waitForWork`, ending at once when the wake word has moved since
    /// `seen` - read by `wakeWord` before the caller's look. A bare `notify`
    /// carries no task for the look to find (the network's news of a fetch,
    /// the engine's posted tasks): one that lands after the look and before
    /// the wait is seen here, where `waitForWork`, reading the word itself,
    /// would sleep through it (GH #138: the window loop's wait is no longer
    /// capped at a millisecond). Chromium's pump has the same guarantee from
    /// its WaitableEvent, which stays signalled until the pump consumes it
    /// (base/message_loop/message_pump_default.cc, ScheduleWork ->
    /// event_.Signal()).
    pub fn waitForWorkSince(self: *TaskSink, seen: u32, timeout_ns: ?u64) void {
        if (self.hasPosted() or self.isClosed()) return;
        if (builtin.is_test) {
            self.probe.waits += 1;
            if (self.wake.load(.acquire) != seen) self.probe.stale_waits += 1;
        }
        const timeout: std.Io.Timeout = if (timeout_ns) |ns| .{ .duration = .{
            .raw = .fromNanoseconds(ns),
            .clock = .awake,
        } } else .none;
        futexIo().futexWaitTimeout(u32, &self.wake.raw, seen, timeout) catch {};
    }

    /// The worker this sink feeds is suspended (WorkerLink.
    /// suspendExecution): what is posted from now on - and every port
    /// message for an end its realm owns (port_channels End.post) - is held
    /// and charged (`chargeHeld`), from nothing. Any thread.
    pub fn beginHolding(self: *TaskSink) void {
        self.hold.bytes.store(0, .monotonic);
        self.hold.state.store(.holding, .release);
    }

    /// The worker is resumed (WorkerLink.resumeFromSuspension): what it
    /// held runs, and nothing is charged until its next suspension. Any
    /// thread.
    pub fn endHolding(self: *TaskSink) void {
        self.hold.state.store(.off, .release);
        self.hold.bytes.store(0, .monotonic);
    }

    /// Charge `bytes` held for the suspended worker: whether this charge
    /// took the total past `hold_budget_bytes` - the trip, which only one
    /// charge of a suspension makes; the caller wakes the loop, which
    /// answers it (`takeHoldTrip`). Nothing, and false, when the sink is not
    /// holding: one load and one compare on every post. Any thread.
    pub inline fn chargeHeld(self: *TaskSink, bytes: u64) bool {
        if (self.hold.state.load(.monotonic) == .off) return false;
        return self.chargeHolding(bytes);
    }

    fn chargeHolding(self: *TaskSink, bytes: u64) bool {
        const total = self.hold.bytes.fetchAdd(bytes, .monotonic) +% bytes;
        if (total <= hold_budget_bytes) return false;
        return self.hold.state.cmpxchgStrong(.holding, .tripped, .acq_rel, .monotonic) == null;
    }

    /// The loop's thread: whether the budget was passed and not yet
    /// answered - true once per suspension.
    pub fn takeHoldTrip(self: *TaskSink) bool {
        return self.hold.state.cmpxchgStrong(.tripped, .spent, .acq_rel, .monotonic) == null;
    }

    /// The bytes charged since the worker was suspended (0 when it is not).
    pub fn heldBytes(self: *TaskSink) u64 {
        return self.hold.bytes.load(.monotonic);
    }

    /// A source that may post was added (a worker started for this loop).
    pub fn addSource(self: *TaskSink) void {
        _ = self.sources.fetchAdd(1, .monotonic);
    }

    /// A source ended (the worker's end reached this loop).
    pub fn removeSource(self: *TaskSink) void {
        const before = self.sources.fetchSub(1, .monotonic);
        invariant.assert(before > 0, @src());
    }

    /// How many sources may still post.
    pub fn sourceCount(self: *TaskSink) u32 {
        return self.sources.load(.monotonic);
    }
};

/// A one-shot completion: one thread waits (`wait`) until another sets it
/// (`set`) - a host thread blocked on a command it posted to a Browser's
/// loop (browser.BrowserHost.call), released when the command's task ran or
/// was dropped. Set once; never reset. The waiter may free it as soon as
/// `wait` returns: `set` touches nothing of it after the store but the
/// futex wake, which only names the address (as std.Thread.ResetEvent).
pub const Signal = struct {
    state: std.atomic.Value(u32) = .init(0),

    pub fn set(self: *Signal) void {
        self.state.store(1, .release);
        futexIo().futexWake(u32, &self.state.raw, std.math.maxInt(u32));
    }

    pub fn isSet(self: *const Signal) bool {
        return self.state.load(.acquire) != 0;
    }

    /// Block until `set`. Spurious wakes are waited out.
    pub fn wait(self: *Signal) void {
        while (self.state.load(.acquire) == 0) {
            futexIo().futexWaitTimeout(u32, &self.state.raw, 0, .none) catch {};
        }
    }

    /// Block until `set` or for about `timeout_ns`, whichever comes first
    /// (a spurious wake may return sooner: the caller that keeps a deadline
    /// asks again with what is left). Whether it is set.
    pub fn waitTimeout(self: *Signal, timeout_ns: u64) bool {
        if (self.state.load(.acquire) != 0) return true;
        const timeout: std.Io.Timeout = .{ .duration = .{
            .raw = .fromNanoseconds(timeout_ns),
            .clock = .awake,
        } };
        futexIo().futexWaitTimeout(u32, &self.state.raw, 0, timeout) catch {};
        return self.state.load(.acquire) != 0;
    }
};

/// The futex calls' `Io`. A futex wait and wake are plain system calls on an
/// address, the same through any `Io.Threaded`; the process's own (the
/// `host` module's) is reserved for its filesystem bridge, so this uses the
/// standard library's static instance, whose missing concurrency and
/// cancelation these calls do not use.
fn futexIo() std.Io {
    return std.Io.Threaded.global_single_threaded.io();
}
