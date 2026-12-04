//! The one object both threads of a worker touch: its owner's (the thread of
//! the Worker object - a window's, or an outer worker's) and its own.
//!
//! Every worker runs its agent on a thread of its own (docs/instances.md,
//! "Decisions"). Its owner never reaches into that thread's objects: it posts
//! tasks to the worker's TaskSink, and the worker posts tasks back to the
//! owner's. What both sides need beyond that is here: the worker's life
//! (`state`), its agent while it exists - so that the owner can abort the
//! script running in it ("terminate a worker") - and the thread, which the
//! owner joins.
//!
//! The agent pointer is Blink's WorkerThread::lock_ ("protects shared states
//! between the parent thread and the worker thread", worker_thread.cc): the
//! owner calls `engine.abortRunningScript` only while holding `agent_lock`,
//! and the worker clears `agent` under the same lock before it destroys the
//! agent, so the owner never touches an agent that is gone. The lock is held
//! for a few instructions, never across a task.
//!
//! The link is reference counted: the owner side holds one, the worker side
//! one, and so does every cross-thread task that carries it (the worker's
//! end, posted to the owner).

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const engine = @import("engine");
const TaskSink = runtime.TaskSink;

/// Where a worker is in its life, as both threads see it.
pub const State = enum(u8) {
    /// The thread is starting: no agent yet, or its script has not run.
    starting,
    /// The worker's event loop is running tasks.
    running,
    /// close() in the worker, or "terminate a worker" from its owner: the
    /// loop runs no further task, and the worker is ending.
    closing,
    /// The thread's work is over: its agent is destroyed.
    ended,
};

pub const WorkerLink = struct {
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    state: std.atomic.Value(State) = .init(.starting),

    /// Protects `agent`. Never held across a task or a script.
    agent_lock: std.Io.Mutex = .init,
    /// The worker's agent, while it exists: set by the worker thread once it
    /// has made it, cleared by the worker thread before it destroys it. The
    /// owner reads it only under `agent_lock`.
    agent: ?*engine.Agent = null,

    /// The worker's loop's inbox: what the owner posts to the worker (its
    /// messages, the wake of "terminate a worker"). Made by the owner before
    /// the thread starts, so a message posted before the worker's script ran
    /// simply waits there. A reference.
    worker_sink: *TaskSink,
    /// The owner's loop's inbox: what the worker posts back (its messages,
    /// its errors, its end). A reference; it counts the worker as a source
    /// for as long as the worker may post (`TaskSink.addSource`).
    owner_sink: *TaskSink,

    /// The realm of the Worker object - the worker's owner - as an opaque
    /// key: "terminate a worker" for every worker a realm owns when that
    /// realm ends (`WorkerRegistry.terminateOwnedByRealm`). Compared, never
    /// dereferenced; set by the owner before the thread starts.
    owner_realm: ?*const anyopaque = null,

    /// HTML "suspendable" (10.2.3): the worker is not actively needed - no
    /// owner of it is a fully active Document or an actively needed worker -
    /// but it is permissible, so "the user agent suspends execution of script"
    /// in it ("run a worker" step 8, *suspending workers*) until it is
    /// resumed or closing. Set and cleared by the side that knows its owners:
    /// the back/forward cache's store and restore steps on the owner's
    /// thread (`WorkerRegistry.suspendOwnedByRealm`), the shared worker
    /// manager for a shared worker. The worker's loop reads it between
    /// tasks and parks while it is set (WorkerEventLoop.parkWhileSuspended);
    /// `resumeFromSuspension` wakes it.
    suspended: std.atomic.Value(bool) = .init(false),
    /// The WorkerRegistry's scratch: the number of its last subtree walk
    /// that reached this link. Read and written only under the registry's
    /// lock.
    registry_walk: u64 = 0,

    /// Protects `terminate_listener`. Held while the listener runs, so a
    /// `setTerminateListener` returns only once no call of the old one is
    /// running; never held across a task or a script.
    listener_lock: std.Io.Mutex = .init,
    /// Who hears "terminate a worker" at once, on the terminating thread:
    /// the worker's DevTools relay, which lets go of the requests its
    /// sessions hold while the worker's thread waits in them - a blocking
    /// fetch (importScripts) its thread would otherwise never return from.
    /// Blink does the same: ThreadedMessagingProxyBase::TerminateGlobalScope
    /// signals the worker's terminate_sync_load_event_ before it terminates
    /// the worker thread, and the synchronous load in flight ends
    /// (third_party/blink/renderer/core/workers/
    /// threaded_messaging_proxy_base.cc, public/platform/
    /// web_worker_fetch_context.h SetTerminateSyncLoadEvent; Chromium,
    /// BSD-3: the design, not the code; lane cdpworker1 F3c2a).
    terminate_listener: ?TerminateListener = null,

    /// Protects `thread`.
    thread_lock: std.Io.Mutex = .init,
    /// The worker's thread, until someone joins it (`join`): its owner, at
    /// the worker's end, or the Browser's end.
    thread: ?std.Thread = null,

    /// A link for a worker whose owner's loop posts through `owner_sink`. The
    /// caller holds the one reference (the owner side's); the worker side
    /// takes its own when its thread starts (`retain`).
    pub fn create(allocator: Allocator, owner_sink: *TaskSink) Allocator.Error!*WorkerLink {
        const worker_sink = try TaskSink.create(allocator);
        errdefer worker_sink.release();
        const self = try allocator.create(WorkerLink);
        self.* = .{
            .allocator = allocator,
            .worker_sink = worker_sink,
            .owner_sink = owner_sink.retain(),
        };
        owner_sink.addSource();
        return self;
    }

    pub fn retain(self: *WorkerLink) *WorkerLink {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    /// Give a reference back; the last one frees the link. A thread no one
    /// joined - its owner and its registry let it go without joining, which
    /// only a worker with no Browser does - is detached: it has posted its
    /// end, so it is at its last instructions.
    pub fn release(self: *WorkerLink) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        if (self.thread) |thread| thread.detach();
        self.thread = null;
        std.debug.assert(self.agent == null);
        if (self.state.load(.acquire) != .ended) {
            // A worker that never started (its thread was never spawned):
            // it posts nothing.
            self.owner_sink.removeSource();
        }
        self.worker_sink.release();
        self.owner_sink.release();
        self.allocator.destroy(self);
    }

    pub fn getState(self: *const WorkerLink) State {
        return self.state.load(.acquire);
    }

    /// Whether the worker's loop runs tasks: not once it is closing.
    pub fn runsTasks(self: *const WorkerLink) bool {
        return switch (self.getState()) {
            .starting, .running => true,
            .closing, .ended => false,
        };
    }

    /// The worker thread: its script is about to run - unless the owner
    /// terminated it first. Whether it still runs.
    pub fn markRunning(self: *WorkerLink) bool {
        return self.state.cmpxchgStrong(.starting, .running, .acq_rel, .acquire) == null;
    }

    /// The worker thread has made its agent: from now on the owner can abort
    /// script in it. False when the owner terminated the worker before it
    /// started - the caller runs nothing then, and ends.
    pub fn publishAgent(self: *WorkerLink, agent: *engine.Agent) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.agent_lock);
        defer std.Io.Threaded.mutexUnlock(&self.agent_lock);
        self.agent = agent;
        return self.runsTasks();
    }

    /// The worker thread is about to destroy its agent: after this the owner
    /// can no longer reach it. The agent, for the caller to destroy.
    pub fn retireAgent(self: *WorkerLink) ?*engine.Agent {
        std.Io.Threaded.mutexLockUncancelable(&self.agent_lock);
        defer std.Io.Threaded.mutexUnlock(&self.agent_lock);
        const agent = self.agent;
        self.agent = null;
        return agent;
    }

    /// The worker's agent, for a task of the worker's own loop - on the
    /// worker's OWN thread only. That thread alone writes `agent`
    /// (`publishAgent`, `retireAgent`), so it reads it without the lock,
    /// which is never held across a task. Null before the agent is made
    /// and once it is retired.
    pub fn agentOnOwnThread(self: *const WorkerLink) ?*engine.Agent {
        return self.agent;
    }

    /// HTML "terminate a worker", the steps that reach the worker's thread,
    /// from the owner (or the Browser's end) on any thread: 1. set the
    /// closing flag; 3. abort the script running in it - V8's termination,
    /// which also wakes an Atomics.wait (callable from any thread while the
    /// agent lives: docs/engine-protocol.md, the thread contract); and wake
    /// its loop, which then sees the flag and ends. Step 2 (discard the
    /// worker's tasks) is the worker loop's own at its end; step 4 (empty
    /// the port queue the worker posts to) is the owner's. Whether this call
    /// moved the worker to closing (false: it was already closing or ended).
    pub fn terminate(self: *WorkerLink) bool {
        const moved = self.requestClose();
        // What the worker's thread waits in outside its loop ends now
        // (`terminate_listener`): on every call, the closing flag set first,
        // so the listener refuses to hold anything more - a worker closing
        // by its own close() may still be waiting in one.
        self.callTerminateListener();
        // Only the call that moved the worker to closing aborts its script:
        // a worker already closing - close() in its own script, or an earlier
        // terminate - is past its last task, and an abort requested now would
        // land in its teardown.
        if (moved) {
            std.Io.Threaded.mutexLockUncancelable(&self.agent_lock);
            defer std.Io.Threaded.mutexUnlock(&self.agent_lock);
            if (self.agent) |agent| {
                if (comptime engine.capabilities.script_abort != .unsupported) engine.abortRunningScript(agent);
            }
        }
        self.wake();
        return moved;
    }

    /// Install `listener` (null: none) as the worker's terminate listener.
    /// Any thread. Once this returns, no call of the listener it replaced is
    /// running, and none will start: its context may go.
    pub fn setTerminateListener(self: *WorkerLink, listener: ?TerminateListener) void {
        std.Io.Threaded.mutexLockUncancelable(&self.listener_lock);
        defer std.Io.Threaded.mutexUnlock(&self.listener_lock);
        self.terminate_listener = listener;
    }

    fn callTerminateListener(self: *WorkerLink) void {
        std.Io.Threaded.mutexLockUncancelable(&self.listener_lock);
        defer std.Io.Threaded.mutexUnlock(&self.listener_lock);
        if (self.terminate_listener) |l| l.call(l.context);
    }

    /// Set the closing flag (close() in the worker, or termination). Whether
    /// it moved: false when the worker was already closing or ended.
    pub fn requestClose(self: *WorkerLink) bool {
        var current = self.state.load(.acquire);
        while (true) {
            switch (current) {
                .closing, .ended => return false,
                .starting, .running => {},
            }
            current = self.state.cmpxchgWeak(current, .closing, .acq_rel, .acquire) orelse return true;
        }
    }

    /// Whether the worker is suspended (see `suspended`). Any thread.
    pub fn isSuspended(self: *const WorkerLink) bool {
        return self.suspended.load(.acquire);
    }

    /// Suspend the worker: its loop runs no further task, timer or engine
    /// task once it reaches its next task boundary, until it is resumed or
    /// closing. A script running now runs to its end - Blink freezes a
    /// worker's task queues (WorkerThread::Freeze, "pause or freeze" at a
    /// task boundary), Gecko's WorkerPrivate::Freeze is a control runnable.
    /// No wake: a loop waiting for work runs nothing, and parks at the post
    /// that wakes it. Whether this call suspended it (false: it already was).
    /// Any thread.
    pub fn suspendExecution(self: *WorkerLink) bool {
        return !self.suspended.swap(true, .acq_rel);
    }

    /// Resume a suspended worker: its loop, parked or not, runs again. The
    /// flag is cleared before the wake is posted, so a loop that read it set
    /// and is about to wait finds the post (TaskSink.waitForWork returns at
    /// once for a post that landed before it waits). Whether this call
    /// resumed it (false: it was not suspended). Any thread.
    pub fn resumeFromSuspension(self: *WorkerLink) bool {
        const was = self.suspended.swap(false, .acq_rel);
        if (was) self.wake();
        return was;
    }

    /// Wake the worker's loop if it waits for work: a post with nothing to
    /// run. A closed sink - the worker already ending - drops it.
    pub fn wake(self: *WorkerLink) void {
        _ = self.worker_sink.post(.{ .run = noop, .drop = noop, .data = null, .source = .internal });
    }

    fn noop(_: ?*anyopaque) void {}

    /// The worker thread's last step before its end is posted: the worker
    /// will post nothing more, and its owner's loop no longer waits for it.
    pub fn markEnded(self: *WorkerLink) void {
        self.state.store(.ended, .release);
        self.owner_sink.removeSource();
    }

    /// Record the thread the owner spawned for the worker.
    pub fn setThread(self: *WorkerLink, thread: std.Thread) void {
        std.Io.Threaded.mutexLockUncancelable(&self.thread_lock);
        defer std.Io.Threaded.mutexUnlock(&self.thread_lock);
        std.debug.assert(self.thread == null);
        self.thread = thread;
    }

    /// Join the worker's thread, if no one has: blocks until it has ended.
    /// Whoever takes the thread joins it - the owner at the worker's end, or
    /// the Browser's end - and a second caller returns at once.
    pub fn join(self: *WorkerLink) void {
        const thread = blk: {
            std.Io.Threaded.mutexLockUncancelable(&self.thread_lock);
            defer std.Io.Threaded.mutexUnlock(&self.thread_lock);
            const taken = self.thread;
            self.thread = null;
            break :blk taken;
        };
        if (thread) |t| t.join();
    }

    /// Whether a thread is still waiting to be joined.
    pub fn hasThread(self: *WorkerLink) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.thread_lock);
        defer std.Io.Threaded.mutexUnlock(&self.thread_lock);
        return self.thread != null;
    }
};

/// Who hears "terminate a worker" on the terminating thread
/// (`WorkerLink.terminate_listener`).
pub const TerminateListener = struct {
    context: *anyopaque,
    /// Any thread, with the link's listener lock held: it must not post to
    /// the worker, take the link's other locks, run script or wait for the
    /// worker's thread.
    call: *const fn (context: *anyopaque) void,
};

test "terminate calls the worker's terminate listener on every call, after the closing flag is set, and not once it is cleared" {
    const Heard = struct {
        link: *WorkerLink,
        calls: usize = 0,
        closing_seen: bool = true,

        fn call(context: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.calls += 1;
            if (self.link.getState() != .closing) self.closing_seen = false;
        }
    };
    const owner = try TaskSink.create(std.testing.allocator);
    defer owner.release();
    const link = try WorkerLink.create(std.testing.allocator, owner);
    defer link.release();
    var heard: Heard = .{ .link = link };
    link.setTerminateListener(.{ .context = &heard, .call = Heard.call });
    try std.testing.expect(link.terminate());
    try std.testing.expect(!link.terminate());
    try std.testing.expectEqual(@as(usize, 2), heard.calls);
    try std.testing.expect(heard.closing_seen);
    link.setTerminateListener(null);
    _ = link.terminate();
    try std.testing.expectEqual(@as(usize, 2), heard.calls);
}

test "a terminate listener cleared while other threads terminate the worker is never running once the clear returns - its context may go (TSan)" {
    // The relay clears its listener at the worker's end, then may be freed,
    // while the worker's owner, the Browser's end or DevTools' closeTarget
    // calls terminate on other threads. Each round: a heap context, three
    // threads terminating in a loop, the clear, then the context freed and
    // `gone` set - a call still running after the clear would read freed
    // memory (TSan, the testing allocator) or see `gone`.
    const Context = struct {
        gone: *std.atomic.Value(bool),
        calls: std.atomic.Value(u32) = .init(0),

        fn call(context: *anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            _ = self.calls.fetchAdd(1, .monotonic);
            // Widen the window a call could still be running in.
            var spin: u32 = 0;
            while (spin < 200) : (spin += 1) std.atomic.spinLoopHint();
            if (self.gone.load(.acquire)) @panic("terminate listener called after it was cleared");
            _ = self.calls.fetchAdd(1, .monotonic);
        }
    };
    const Terminator = struct {
        fn run(link: *WorkerLink, stop: *std.atomic.Value(bool)) void {
            while (!stop.load(.acquire)) _ = link.terminate();
        }
    };
    const owner = try TaskSink.create(std.testing.allocator);
    defer owner.release();
    for (0..50) |_| {
        const link = try WorkerLink.create(std.testing.allocator, owner);
        defer link.release();
        var gone: std.atomic.Value(bool) = .init(false);
        var stop: std.atomic.Value(bool) = .init(false);
        const context = try std.testing.allocator.create(Context);
        context.* = .{ .gone = &gone };
        link.setTerminateListener(.{ .context = context, .call = Context.call });
        var threads: [3]std.Thread = undefined;
        for (&threads) |*t| t.* = try std.Thread.spawn(.{}, Terminator.run, .{ link, &stop });
        // Let some calls start.
        while (context.calls.load(.acquire) < 4) std.atomic.spinLoopHint();
        link.setTerminateListener(null);
        gone.store(true, .release);
        std.testing.allocator.destroy(context);
        stop.store(true, .release);
        for (threads) |t| t.join();
    }
}
