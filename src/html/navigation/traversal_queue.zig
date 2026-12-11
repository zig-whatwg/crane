//! HTML 7.4.1.3 "Centralized modifications of session history": a traversable
//! navigable's session history traversal queue.
//!
//! "All modifications to a traversable navigable's session history entries
//! need to be synchronized ... we use the session history traversal parallel
//! queue structure." Its algorithm set holds algorithm steps and
//! "synchronous navigation steps" (steps that target a navigable), run one
//! after another; synchronous navigation steps may "jump the queue" while
//! "apply the history step" waits (its step 14.1, `takeSyncNavigation`).
//!
//! The spec runs the queue in parallel. Crane runs it on the traversable's
//! agent thread instead, one item per task:
//!
//! - `append` never runs an item inside its caller. When the queue is idle it
//!   asks its `schedule` callback to queue ONE service task on the
//!   traversable's event loop; that task runs the first item.
//! - An item finishes inline (`.done`) or returns `.pending` and the queue
//!   waits: whatever it waits on - a fetch populating an entry, the
//!   per-navigable tasks of "apply the history step", an intercepted
//!   traverse's resumption - calls `completeById` when the wait ends, by
//!   every way it can end (finished, failed, aborted, superseded, its
//!   navigable or document gone). Completion schedules the next service
//!   task, so other tasks interleave with the queue's items, as they do with
//!   a parallel queue, and nothing is polled.
//! - An item whose steps go on after a wait ("apply the history step" waits
//!   for its change jobs, step 14, and then for its step 18 tasks) has
//!   `proceed` steps: when its last wait ends they run from a service task
//!   of their own - never inside the call that ended the wait - and may wait
//!   again.
//! - "Apply the history step" step 14.1: while an item waits and lets them
//!   (`accepts_sync`), synchronous navigation steps whose target navigable it
//!   lets through run NESTED ("running nested apply history step") from a
//!   service task - the one whose run or proceed steps just returned, or one
//!   of their own when they are appended later - never inside the append. A
//!   nested item never waits and never runs script (lane nav2 E: "finalize a
//!   same-document navigation" applies its push/replace step inline,
//!   apply_history_step.zig says why); it is finished when it returns.
//! - A task that reads what the queue's steps write, and that the spec has
//!   run after them, first lets the queue catch up (`catchUp`): the steps
//!   appended before now run, as far as they go without waiting. The spec's
//!   queue never waits for the event loop to start an item; Crane's service
//!   task waits for the task running now. For a push/replace apply it runs
//!   in parallel, at the loop's next task boundary, ahead of the page's
//!   queued tasks (runtime Task.in_parallel; GH #220); for the others, whose
//!   steps fire events inline, it is a task behind the page's
//!   (apply_history_step.scheduleService says why).
//! - The service task and every waiter carry the traversable's ID - and a
//!   waiter its item's token - never a pointer to the queue or its context:
//!   both are looked up again (`Navigables.byId`), so a traversable freed
//!   meanwhile is simply not found.
//! - A traversable that ends drops its items (`deinit`), each destroyed once:
//!   the running one after its `run` returns, if it is on the stack.
//!
//! No engine has this queue: Blink lets the latest renderer-initiated history
//! navigation win (NavigationControllerImpl::GoToIndex discards the pending
//! entry), WebKit's NavigationScheduler keeps one scheduled history
//! navigation per page (accumulating deltas), and Gecko runs each
//! ChildSHistory::AsyncGo as its own runnable with a per-task epoch. WebKit
//! landed a spec SessionHistoryTraversalQueue in its UI process on
//! 2026-10-21 (bug 326453). The spec's queue came with whatwg/html#6315
//! (2022-10-31; WPT #36364 rewrote overlapping-navigations-and-traversals to
//! it); the integrator's golden-rule-2 ruling of 2026-10-27 (lane nav2,
//! condition 1) reads the engines as lagging.
//!
//! The owner: the top-level BrowsingContext - the traversable - keeps it
//! next to its joint session history (docs/instances.md: the Tab owns
//! session history). Read and written on its Browser's window agent thread
//! only.
//!
//! Spec: https://html.spec.whatwg.org/multipage/document-sequences.html#tn-session-history-traversal-queue

const std = @import("std");
const Allocator = std.mem.Allocator;
const browsing_context = @import("../window/browsing_context.zig");
const Navigables = browsing_context.Navigables;
const BrowsingContext = browsing_context.BrowsingContext;

/// How an item's run ended.
pub const Outcome = enum {
    /// The item is finished: the queue moves on to its next item.
    done,
    /// The item waits: the queue runs nothing else until `completeById`
    /// names it (synchronous navigation steps may still jump in, through
    /// `takeSyncNavigation`, from the waiting item's own steps).
    pending,
};

/// One entry of the algorithm set. The appender allocates it - usually as a
/// field of its own state, reached with @fieldParentPtr - and the queue owns
/// it from `append` until `destroy`, which runs exactly once.
pub const Item = struct {
    /// Non-null: "synchronous navigation steps" whose target navigable has
    /// this ID. Null: algorithm steps.
    target: ?u64 = null,
    /// The steps. `item` stays valid for the whole call, even if the
    /// traversable ends inside it.
    run: *const fn (item: *Item) Outcome,
    /// Frees what the item carries, and the item. Called once: after a
    /// `.done` run, at `completeById`, or when the queue is dropped.
    destroy: *const fn (item: *Item) void,
    /// Set by `append`: what a waiter passes to `completeById`.
    token: u64 = 0,
    /// The traversable ended while this item's run was on the stack: the
    /// service destroys it once the run returns.
    orphaned: bool = false,
    in_run: bool = false,
    /// `completeById` named it while its run was on the stack: finished
    /// whatever the run returns.
    completed: bool = false,
    /// The navigables whose population this item waits for (`waitFor`): a
    /// cross-document traversal's fetch and commit. The item completes when
    /// the last one ends - its population finished, failed, was aborted or
    /// superseded (`populationEnded`), or the navigable was destroyed
    /// (`navigableGone`). Owned by the queue.
    waiting_on: std.ArrayListUnmanaged(u64) = .empty,
    /// `waitFor` recorded a wait for this item in its current run: it is
    /// finished - or proceeds - once it has none left, even if the last
    /// ended inside that run.
    uses_waits: bool = false,
    /// Steps that go on once every wait has ended, from a service task of
    /// their own; they may wait again (`waitFor`) and return `.pending`.
    /// Null: the item is finished when its waits end.
    proceed: ?*const fn (item: *Item) Outcome = null,
    /// Its waits ended: the next service task runs `proceed`.
    proceed_pending: bool = false,
    /// `run` has been called.
    started: bool = false,
    /// "Apply the history step" step 14.1, while this item waits: whether
    /// synchronous navigation steps targeting the navigable with this ID may
    /// jump it - run nested now - rather than wait behind it. Null: none
    /// ever does.
    accepts_sync: ?*const fn (item: *Item, target: u64) bool = null,
};

/// Queue one service task - `TraversalQueue.service(navigables, id)` - on the
/// traversable's event loop, never inline. False when no task could be
/// queued (no loop to queue on, out of memory): the item stays queued, and
/// the next `append` or completion asks again.
pub const Schedule = *const fn (navigables: *Navigables, traversable_id: u64) bool;

pub const TraversalQueue = struct {
    allocator: Allocator,
    /// The Browser's browsing contexts, where the service task and waiters
    /// look the traversable up. BORROWED: it outlives every context on it.
    navigables: *Navigables,
    traversable_id: u64,
    schedule: Schedule,
    /// The algorithm set, in order. Owned items.
    items: std.ArrayListUnmanaged(*Item) = .empty,
    /// The item whose run started and has not completed.
    running: ?*Item = null,
    /// "Running nested apply history step": synchronous navigation steps are
    /// running from inside a waiting traversal (apply step 14.1, `jumpAhead`).
    running_nested_apply: bool = false,
    /// A service task is queued and has not run yet.
    service_queued: bool = false,
    next_token: u64 = 1,

    pub fn init(allocator: Allocator, navigables: *Navigables, traversable_id: u64, schedule: Schedule) TraversalQueue {
        return .{ .allocator = allocator, .navigables = navigables, .traversable_id = traversable_id, .schedule = schedule };
    }

    /// The traversable ends: every item is destroyed - a waiting one now
    /// (its waiter's `completeById` will find no queue), the one whose run
    /// is on the stack once that run returns.
    pub fn deinit(self: *TraversalQueue) void {
        if (self.running) |item| {
            self.running = null;
            if (item.in_run) {
                // Destroyed by the service once its run returns.
                item.waiting_on.deinit(self.allocator);
                item.waiting_on = .empty;
                item.orphaned = true;
            } else self.release(item);
        }
        const items = self.items;
        self.items = .empty;
        for (items.items) |item| self.release(item);
        var list = items;
        list.deinit(self.allocator);
    }

    /// Destroy `item`, and what the queue keeps for it.
    fn release(self: *TraversalQueue, item: *Item) void {
        item.waiting_on.deinit(self.allocator);
        item.waiting_on = .empty;
        item.destroy(item);
    }

    /// HTML "append session history traversal steps" (`item.target` null) or
    /// "append session history synchronous navigation steps" (non-null).
    /// Takes `item`; out of memory, it is destroyed unrun and false is
    /// returned, as a task that could not be queued.
    pub fn append(self: *TraversalQueue, item: *Item) bool {
        item.token = self.next_token;
        self.next_token += 1;
        item.orphaned = false;
        item.in_run = false;
        item.completed = false;
        item.waiting_on = .empty;
        item.uses_waits = false;
        item.proceed_pending = false;
        item.started = false;
        self.items.append(self.allocator, item) catch {
            item.destroy(item);
            return false;
        };
        self.wake();
        return true;
    }

    /// Ask for a service task if one is wanted and none is queued: for the
    /// first queued item when none runs, or for the running item's proceed
    /// steps.
    fn wake(self: *TraversalQueue) void {
        if (self.service_queued) return;
        if (self.running) |item| {
            if (!item.proceed_pending and self.firstJumpable(item) == null) return;
        } else if (self.items.items.len == 0) return;
        if (self.schedule(self.navigables, self.traversable_id)) self.service_queued = true;
    }

    /// The index of the first synchronous navigation steps that the waiting
    /// `running` item lets jump it (step 14.1.1), or null.
    fn firstJumpable(self: *const TraversalQueue, running: *Item) ?usize {
        if (running.in_run or running.proceed_pending) return null;
        const accepts = running.accepts_sync orelse return null;
        for (self.items.items, 0..) |item, i| {
            const target = item.target orelse continue;
            if (accepts(running, target)) return i;
        }
        return null;
    }

    /// "Apply the history step" step 14.1 for the waiting `running` item:
    /// while the queue holds synchronous navigation steps it lets through,
    /// take the first, and run it with "running nested apply history step"
    /// set. A nested item never waits: it is destroyed when it returns. Its
    /// steps run no script, so the traversable outlives them.
    fn jumpAhead(self: *TraversalQueue, running: *Item) void {
        while (self.running == running) {
            const index = self.firstJumpable(running) orelse return;
            const steps = self.items.orderedRemove(index);
            self.running_nested_apply = true;
            steps.in_run = true;
            steps.started = true;
            _ = steps.run(steps);
            steps.in_run = false;
            self.running_nested_apply = false;
            self.release(steps);
        }
    }

    /// The service task: run the first item of `traversable_id`'s queue, if
    /// the traversable is still there and no item is waiting - or the
    /// waiting item's proceed steps, once its waits have ended.
    pub fn service(navigables: *Navigables, traversable_id: u64) void {
        const self = queueOf(navigables, traversable_id) orelse return;
        self.service_queued = false;
        const item = if (self.running) |running| blk: {
            if (!running.proceed_pending) {
                // Woken by synchronous navigation steps appended while it
                // waits (step 14.1).
                self.jumpAhead(running);
                return;
            }
            running.proceed_pending = false;
            break :blk running;
        } else blk: {
            if (self.items.items.len == 0) return;
            const first = self.items.orderedRemove(0);
            self.running = first;
            break :blk first;
        };
        item.in_run = true;
        item.uses_waits = false;
        const outcome = if (item.started) item.proceed.?(item) else blk: {
            item.started = true;
            break :blk item.run(item);
        };
        item.in_run = false;
        // The run may have ended the traversable (script ran): look it up again.
        if (item.orphaned) {
            item.destroy(item);
            return;
        }
        // An item whose every wait ended inside its run is finished - or
        // proceeds - too: nothing else is left to tell it.
        const waits_over = item.uses_waits and item.waiting_on.items.len == 0;
        if (outcome == .done or item.completed) {
            item.completed = false;
            completeById(navigables, traversable_id, item.token);
        } else if (waits_over) {
            self.waitsOver(item);
        } else {
            // It waits: the synchronous navigation steps it lets through jump
            // it now, from this task (step 14.1).
            self.jumpAhead(item);
        }
    }

    /// Run now the steps of `traversable_id`'s queue that were appended
    /// before this call, as far as they go without waiting: each queued
    /// item in order until one waits, the running item's proceed steps once
    /// its waits have ended, and the synchronous navigation steps a waiting
    /// traversal lets through. Nothing runs when the queue asked for no
    /// service task - it is empty, or its running item still waits - or
    /// when the call comes from inside one of the queue's own steps.
    ///
    /// For a task that reads what these steps write and that the spec has
    /// run after them. HTML starts the session history traversal queue "in
    /// parallel" ("start a new session history traversal parallel queue"
    /// step 2): its steps begin when they are appended and wait for an
    /// event loop only where they queue a task on one. Crane runs them from
    /// a service task of the traversable's loop, so a task queued on that
    /// loop before the service task - or between two of an item's service
    /// tasks - runs first, and would read the state from before steps that
    /// the spec has finished by then. The caller is such a task: the one
    /// "attempt to populate the history entry's document" step 5 queues for
    /// a navigation's response, whose step 5.1 asks whether the navigation
    /// is still its navigable's ongoing navigation, which "apply the
    /// history step" step 8.4 sets to "traversal"
    /// (apply_history_step.catchUp).
    ///
    /// The caught-up steps are the ones the service task would have run,
    /// in the same order and from a task of the same loop; the service
    /// tasks already queued then find what is left, or nothing. A step may
    /// run script (a traversal's beforeunload and navigate events, step 5)
    /// and end the traversable: it is looked up again after each one. An
    /// item appended during the call waits for a service task of its own.
    ///
    /// Not a way to run other work from a task: it models one fact - the
    /// parallel queue is never behind the loop's tasks - for a caller that
    /// is itself a task of the loop, with none of the queue's steps on the
    /// stack. From inside a step (an item's run or proceed steps, or nested
    /// synchronous navigation steps) it does nothing: that step's service
    /// goes on when it returns, and a queue never re-enters itself.
    pub fn catchUp(navigables: *Navigables, traversable_id: u64) void {
        const first = queueOf(navigables, traversable_id) orelse return;
        // What is appended from here on is not caught up.
        const limit = first.next_token;
        while (true) {
            const self = queueOf(navigables, traversable_id) orelse return;
            // No service task is asked for: nothing can run now.
            if (!self.service_queued) return;
            // No re-entrancy: one of the queue's steps is on the stack.
            if (self.running_nested_apply) return;
            if (self.running) |running| {
                if (running.in_run) return;
            } else {
                if (self.items.items.len == 0) return;
                if (self.items.items[0].token >= limit) return;
            }
            service(navigables, traversable_id);
        }
    }

    /// The running `item`'s last wait ended, outside its run: its proceed
    /// steps run from the next service task, or - with none - it is
    /// finished.
    fn waitsOver(self: *TraversalQueue, item: *Item) void {
        if (item.proceed == null) return completeById(self.navigables, self.traversable_id, item.token);
        item.proceed_pending = true;
        self.wake();
    }

    /// The running item `token` of `traversable_id`'s queue waits for
    /// `navigable`'s population: it stays running until that ends
    /// (`populationEnded` or `navigableGone`). Looked up by IDs - the item's
    /// run may have ended the traversable. False when the traversable or the
    /// item is gone, or it could not be recorded (out of memory): the item
    /// does not wait for it.
    pub fn waitFor(navigables: *Navigables, traversable_id: u64, token: u64, navigable: u64) bool {
        const self = queueOf(navigables, traversable_id) orelse return false;
        const item = self.running orelse return false;
        if (item.token != token) return false;
        if (std.mem.indexOfScalar(u64, item.waiting_on.items, navigable) != null) return true;
        item.waiting_on.append(self.allocator, navigable) catch return false;
        item.uses_waits = true;
        return true;
    }

    /// The population of `navigable` that the item `token` of
    /// `traversable_id`'s queue waits for has ended - committed, failed,
    /// aborted or superseded: when it was the last, the item completes.
    /// Nothing happens when the traversable or the item is gone.
    pub fn populationEnded(navigables: *Navigables, traversable_id: u64, token: u64, navigable: u64) void {
        const self = queueOf(navigables, traversable_id) orelse return;
        const item = self.running orelse return;
        if (item.token != token) return;
        self.stopWaiting(item, navigable);
    }

    /// `navigable` was destroyed: the running item of `traversable_id`'s
    /// queue no longer waits for its population.
    pub fn navigableGone(navigables: *Navigables, traversable_id: u64, navigable: u64) void {
        const self = queueOf(navigables, traversable_id) orelse return;
        const item = self.running orelse return;
        self.stopWaiting(item, navigable);
    }

    fn stopWaiting(self: *TraversalQueue, item: *Item, navigable: u64) void {
        const index = std.mem.indexOfScalar(u64, item.waiting_on.items, navigable) orelse return;
        _ = item.waiting_on.swapRemove(index);
        // Its population is over: the navigable's view of the history is
        // written again (JointHistory.holdView), if its commit did not.
        if (self.history()) |h| h.releaseView(navigable);
        // Its last wait: finished or proceeding - by the service, once its
        // run returns, if the wait ended inside the run (more waits may
        // follow there).
        if (item.waiting_on.items.len == 0 and !item.in_run) self.waitsOver(item);
    }

    /// The traversable's session history, if it has one.
    fn history(self: *TraversalQueue) ?*@import("joint_history.zig").JointHistory {
        const traversable = self.navigables.byId(self.traversable_id) orelse return null;
        return traversable.joint_history;
    }

    /// The waiting item `token` of `traversable_id`'s queue is finished: it
    /// is destroyed and the queue moves on. Nothing happens when the
    /// traversable or the item is gone, or `token` is not the running item's.
    pub fn completeById(navigables: *Navigables, traversable_id: u64, token: u64) void {
        const self = queueOf(navigables, traversable_id) orelse return;
        const item = self.running orelse return;
        if (item.token != token) return;
        if (item.in_run) {
            // Completed from inside its own run: the service finishes it
            // once the run returns.
            item.completed = true;
            return;
        }
        self.running = null;
        self.release(item);
        // Whatever views the item held are written again.
        if (self.history()) |h| h.releaseAllViews();
        self.wake();
    }

    /// Whether `token` is the item the queue is waiting on.
    pub fn isRunning(navigables: *Navigables, traversable_id: u64, token: u64) bool {
        const self = queueOf(navigables, traversable_id) orelse return false;
        const item = self.running orelse return false;
        return item.token == token;
    }

    /// "Apply the history step" step 14.1.1-2: remove and return the first
    /// synchronous navigation steps whose target navigable is not in
    /// `excluded`, or null. The caller runs it with `running_nested_apply`
    /// set, then destroys it (`jumpAhead` does both, for the running item's
    /// `accepts_sync`).
    pub fn takeSyncNavigation(self: *TraversalQueue, excluded: []const u64) ?*Item {
        for (self.items.items, 0..) |item, i| {
            const target = item.target orelse continue;
            if (std.mem.indexOfScalar(u64, excluded, target) != null) continue;
            return self.items.orderedRemove(i);
        }
        return null;
    }

    /// The browsing context whose window's event loop the service task of
    /// `top`'s queue is queued on (integrator, condition 3 and its
    /// 2026-10-28 refinement): `top` - the traversable's active window's
    /// loop - when `has_loop` says it has one; with none (its realm is being
    /// replaced, or it shows no document), the first of its own tree,
    /// parents first; only then a context of another traversable on the
    /// same Browser's list - a Browser's window realms share one agent loop.
    /// Null when none has one: the item stays queued until the next append
    /// or completion asks again. The task never runs inline.
    pub fn serviceContext(navigables: *Navigables, top: *BrowsingContext, context: anytype, comptime has_loop: fn (@TypeOf(context), *BrowsingContext) bool) ?*BrowsingContext {
        if (has_loop(context, top)) return top;
        var tree: std.ArrayListUnmanaged(*BrowsingContext) = .empty;
        defer tree.deinit(top.allocator);
        top.collectDescendants(top.allocator, &tree) catch {};
        for (tree.items) |bc| {
            if (has_loop(context, bc)) return bc;
        }
        for (navigables.live.items) |bc| {
            if (bc.getTop() == top) continue;
            if (has_loop(context, bc)) return bc;
        }
        return null;
    }

    fn queueOf(navigables: *Navigables, traversable_id: u64) ?*TraversalQueue {
        const traversable = navigables.byId(traversable_id) orelse return null;
        return traversable.traversal_queue;
    }
};
