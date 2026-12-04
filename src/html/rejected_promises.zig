//! Unhandled promise rejections: the "unhandledrejection" and
//! "rejectionhandled" events.
//!
//! Spec: https://html.spec.whatwg.org/multipage/webappapis.html#unhandled-promise-rejections
//!       https://html.spec.whatwg.org/multipage/webappapis.html#the-hostpromiserejectiontracker-implementation
//!
//! The spec's side is `hooks`, the engine's HostHooks: HostPromiseRejectionTracker
//! (`promiseRejectionTracker`) and "perform a microtask checkpoint" step 5
//! (`afterMicrotaskCheckpoint`), over the engine protocol's types. The engine
//! hands the rejection reason over at "reject" - [[PromiseResult]] from then on,
//! which no protocol operation reads - and it is kept beside its promise.
//!
//! Nothing installed either callback before, so no page ever saw an
//! unhandledrejection event, and a test waiting on one waited out the harness
//! timeout.
//!
//! The "outstanding rejected promises weak set" holds nothing (lane
//! rejprom1, ruling rejprom1-1): HTML says it "must not create strong
//! references to any of its members", and none of the three browsers' does.
//! Blink makes each reported Message's promise and exception weak
//! (RejectedPromises::ProcessQueueNow -> MakePromiseWeak, third_party/blink/
//! renderer/bindings/core/v8/rejected_promises.cc, chromium/src 6262b2534c82;
//! BSD-3 - reproduced, not copied); WebKit keeps a JSC::WeakGCMap
//! (Source/WebCore/dom/RejectedPromiseTracker.h, WebKit 3975f44b9b66; BSD-2 -
//! reproduced, not copied); Gecko keeps no set at all - SpiderMonkey reports
//! "handle" once per rejected promise with no handler, and every one not
//! pending is taken as outstanding (xpcom/base/CycleCollectedJSContext.cpp
//! PromiseRejectionTrackerCallback, mozilla-firefox/firefox 7de980e71adb;
//! MPL - read, not copied). A member here is a weak hold of its promise and
//! one of its reason (engine.WeakHold: Blink's two weak handles; the promise's
//! [[PromiseResult]] keeps the reason while the promise lives), strong again
//! only for the rejectionhandled task that takes it out (Blink's
//! MakePromiseStrong, WebKit's DOMPromise). A promise nobody holds is
//! collected and its member reads empty: swept as the set grows. The probe
//! (tmp/rejprom1/probe/probe.html, 2026-11-30: Chrome 157, Firefox 161,
//! Safari 27.0.1) read what this changes: 200 reported promises nothing
//! held were collected 200/200 in each browser (0/200 here before), and a
//! removed frame whose Error was the reason of a rejection reported at the
//! top global was collected in each (kept by the top global's set here
//! before). It was a strong set bounded at 1,024 until then.
//!
//! The set has NO bound (the user's ruling rejprom1-2, 2026-11-30): HTML lets
//! an implementation limit its size, and the browsers split - Firefox and
//! Safari keep no bound (2,500 reported, kept and handled rejections: 2,500
//! rejectionhandled events), Chrome bounds it at 1,000 per agent and drops
//! the oldest 100 at a time (kMaxReportedHandlersPendingResolution, as above:
//! 1,000 events); the user ruled for Firefox's and Safari's. With no bound,
//! the set is keyed by its promises' identity hashes (engine.identityHash),
//! so "handle" finds its member in one probe - as WebKit's map and Gecko's
//! promise-ID table do - not by a walk of the whole set.
//!
//! A DISCARDED global keeps nothing (`globalDiscarded`, a global teardown step
//! of dom.unloading_cleanup, lane hleakoac1): its document destroyed with no
//! successor in it, or its realm detached - a closed popup's, a removed
//! frame's, a document a navigation replaced - its whole record is released:
//! the strong about-to-be-notified list, and the outstanding set's weak holds,
//! which must be released while the agent lives. The record once went only
//! when the global went away, and the global of a detached realm goes away
//! only when the collector takes the realm - which the strong promise and
//! reason the set then held kept from it: a cycle through a root (a heap
//! snapshot of html/cross-origin-opener-policy/reporting/access-reporting/
//! property-opener-set.https.html; tests/html/hleakoac1_closed_popup_window_
//! test.zig). Releasing the record changes nothing a page can see: no task of
//! a discarded global runs again (HTML "destroy a document" step 7;
//! engine.runTaskInRealm refuses a detached realm), so "notify about rejected
//! promises" can fire neither unhandledrejection nor rejectionhandled at it.
//! A rejection in a detached realm is queued and dropped (its notification's
//! task fails runTaskInRealm and releases it), so nothing reaches a detached
//! realm's outstanding set - `notifyOne` runs only inside a task that runs -
//! and one between a document's destroy and its realm's detach is released at
//! the detach, which runs this step again. A page the back/forward cache keeps
//! is not discarded, and keeps its record. Blink comes to the same: a Message
//! reads IsCollected() once its context is disposed
//! (`!script_state_->ContextIsValid()`), and is then neither reported nor kept
//! (rejected_promises.cc, as above).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const engine = @import("engine");

const log = std.log.scoped(.rejected_promises);

/// The engine's host hooks for promise rejection tracking. The host that
/// creates an agent installs them (AgentOptions.hooks).
pub const hooks: engine.HostHooks = .{
    .promiseRejectionTracker = promiseRejectionTracker,
    .afterMicrotaskCheckpoint = afterMicrotaskCheckpoint,
};

/// A rejected promise and its [[PromiseResult]], both held (OWNED).
const Rejected = struct {
    promise: engine.Owned,
    /// Null when the engine gave none.
    reason: ?engine.Owned,
    /// The agent's inspector's id for the rejection it was told of
    /// (`reportToInspector`), for Runtime.exceptionRevoked when a handler
    /// comes; 0: none.
    inspector_id: u32 = 0,
    /// Where it was rejected, for the inspector's report
    /// (`reportToInspector`): the stack of the call that rejected, captured
    /// in HostPromiseRejectionTracker's "reject" - after which nothing of it
    /// is on the stack - as Blink's V8Initializer::PromiseRejectHandler
    /// captures its SourceLocation (third_party/blink/renderer/bindings/
    /// core/v8/v8_initializer.cc; BSD-3 - reproduced, not copied). OWNED;
    /// null when the agent has no inspector. Released once reported, and
    /// with the record (handled, revoked, dropped).
    site: ?*engine.InspectorStack = null,
    /// The isolated world of the realm that rejected it (engine section
    /// 4.2a), whose listeners alone hear of it - Blink's PromiseRejectionEvent
    /// ::CanBeDispatchedInWorld (third_party/blink/renderer/core/events/
    /// promise_rejection_event.cc; BSD-3 - reproduced, not copied) - or every
    /// listener's, for a Browser with no world (dom.fire_event.reportWorldOf).
    world: u32 = @import("dom").event_dispatch.DispatchPath.any_world,

    fn release(self: Rejected) void {
        self.promise.release();
        if (self.reason) |reason| reason.release();
        self.releaseSite();
    }

    fn releaseSite(self: Rejected) void {
        if (engine.capabilities.inspector_protocol != .unsupported) {
            if (self.site) |site| engine.inspectorReleaseStack(site);
        }
    }

    fn reasonValue(self: Rejected) ?runtime.JSValue {
        return if (self.reason) |reason| reason.borrow() else null;
    }
};

/// A member of a global's outstanding rejected promises weak set: its
/// promise and the promise's [[PromiseResult]], both held WEAKLY (OWNED
/// holds).
const Outstanding = struct {
    promise: engine.WeakHold,
    /// Null when the engine gave none.
    reason: ?engine.WeakHold,
    /// As `Rejected.inspector_id`.
    inspector_id: u32,
    /// As `Rejected.world`.
    world: u32,

    fn release(self: Outstanding) void {
        self.promise.release();
        if (self.reason) |reason| reason.release();
    }

    /// Whether the collector took its promise: it can never be handled.
    fn collected(self: Outstanding) bool {
        return self.promise.isEmpty();
    }
};

/// "Outstanding rejected promises weak set": its members by their promise's
/// identity hash (engine.identityHash), a bucket for each hash - "handle"
/// finds its promise's member in one probe, confirmed by identity
/// (engine.weakHoldIs). Members whose promise was collected are swept when
/// the set has doubled since the last sweep (protocol_worlds' mirrored list
/// does the same): what is left of a collected member is a handle that reads
/// empty.
const OutstandingSet = struct {
    buckets: std.AutoHashMapUnmanaged(u32, std.ArrayListUnmanaged(Outstanding)) = .empty,
    /// Bounds `buckets`' tombstones: a page's rejections come and go for
    /// the global's life (src/infra/tombstones.zig).
    guard: @import("infra").tombstones.TombstoneGuard = .{},
    count: usize = 0,
    sweep_at: usize = min_sweep_at,

    const min_sweep_at = 64;

    /// Append `rejected` - its promise and reason, held strongly - as a
    /// member, held weakly; what `rejected` held is released either way.
    fn append(self: *OutstandingSet, alloc: std.mem.Allocator, realm: runtime.Context, rejected: Rejected) void {
        defer rejected.release();
        const hash = engine.identityHash(realm, rejected.promise.value) catch return;
        const promise = engine.keepValueWeak(realm, rejected.promise.value) catch return;
        const reason: ?engine.WeakHold = if (rejected.reason) |owned| engine.keepValueWeak(realm, owned.value) catch {
            promise.release();
            return;
        } else null;
        const member: Outstanding = .{
            .promise = promise,
            .reason = reason,
            .inspector_id = rejected.inspector_id,
            .world = rejected.world,
        };
        self.guard.beforeInsert(&self.buckets);
        const entry = self.buckets.getOrPut(alloc, hash) catch return member.release();
        if (!entry.found_existing) entry.value_ptr.* = .empty;
        entry.value_ptr.append(alloc, member) catch {
            if (entry.value_ptr.items.len == 0) {
                self.buckets.removeByPtr(entry.key_ptr);
                self.guard.noteRemoval(&self.buckets);
            }
            return member.release();
        };
        self.count += 1;
        if (self.count >= self.sweep_at) {
            self.sweepCollected(alloc);
            self.sweep_at = @max(min_sweep_at, self.count * 2);
        }
    }

    /// Remove `promise`'s member and return it (OWNED), or null when the set
    /// does not contain `promise`.
    fn take(self: *OutstandingSet, alloc: std.mem.Allocator, realm: runtime.Context, promise: runtime.JSValue) ?Outstanding {
        if (self.count == 0) return null;
        const hash = engine.identityHash(realm, promise) catch return null;
        const bucket = self.buckets.getPtr(hash) orelse return null;
        for (bucket.items, 0..) |member, i| {
            if (!engine.weakHoldIs(realm, member.promise, promise)) continue;
            const taken = bucket.swapRemove(i);
            if (bucket.items.len == 0) {
                bucket.deinit(alloc);
                _ = self.buckets.remove(hash);
                self.guard.noteRemoval(&self.buckets);
            }
            self.count -= 1;
            return taken;
        }
        return null;
    }

    /// Release every member whose promise the collector took.
    fn sweepCollected(self: *OutstandingSet, alloc: std.mem.Allocator) void {
        // Buckets left empty go after the walk: a hash map is not changed
        // under its own iterator. One that cannot be recorded stays, empty,
        // which `append` and `take` both read as no member.
        var emptied: std.ArrayListUnmanaged(u32) = .empty;
        defer emptied.deinit(alloc);
        var it = self.buckets.iterator();
        while (it.next()) |entry| {
            const bucket = entry.value_ptr;
            var i: usize = 0;
            while (i < bucket.items.len) {
                if (bucket.items[i].collected()) {
                    bucket.swapRemove(i).release();
                    self.count -= 1;
                } else i += 1;
            }
            if (bucket.items.len == 0) emptied.append(alloc, entry.key_ptr.*) catch {};
        }
        for (emptied.items) |hash| {
            const bucket = self.buckets.getPtr(hash) orelse continue;
            bucket.deinit(alloc);
            _ = self.buckets.remove(hash);
            self.guard.noteRemoval(&self.buckets);
        }
    }

    fn deinit(self: *OutstandingSet, alloc: std.mem.Allocator) void {
        var it = self.buckets.valueIterator();
        while (it.next()) |bucket| {
            for (bucket.items) |member| member.release();
            bucket.deinit(alloc);
        }
        self.buckets.deinit(alloc);
        self.* = .{};
    }
};

/// One global's rejection bookkeeping.
const Tracked = struct {
    /// The agent's allocator (`AgentHost`'s, from the Browser's heap).
    allocator: std.mem.Allocator,
    /// The global, held as (address, slab generation): the slab reuses a freed
    /// Window's slot, and a stale entry must not be mistaken for the new one.
    global: *runtime.Instance,
    generation: u64,
    /// "about-to-be-notified rejected promises list": strong, as HTML's list.
    about_to_be_notified: std.ArrayListUnmanaged(Rejected) = .empty,
    /// "outstanding rejected promises weak set".
    outstanding: OutstandingSet = .{},

    fn isAlive(self: *const Tracked) bool {
        return runtime.SlabAllocator.generationOf(self.global) == self.generation;
    }

    fn destroy(self: *Tracked) void {
        const alloc = self.allocator;
        releaseAll(self.about_to_be_notified.items);
        self.about_to_be_notified.deinit(alloc);
        self.outstanding.deinit(alloc);
        alloc.destroy(self);
    }
};

const HostList = struct {
    list: *std.ArrayListUnmanaged(*anyopaque),
    allocator: std.mem.Allocator,
};

/// The bookkeeping of every global of `agent`'s realms: a list on the
/// agent's host (html_core AgentHost.rejections - agent state lives with
/// the agent, docs/instances.md), each entry a `*Tracked` it OWNS. Every
/// promise in it is one of the agent's handles, so the list is read,
/// changed and released only on the agent's thread, and released before the
/// agent ends (`releaseAgent`). (It was one process-wide list, and a
/// Browser's end released every Browser's entries - another Browser's
/// handles, into another isolate.) Null for an agent with no host (a unit
/// test's bare agent): nothing is tracked.
fn listOf(agent: ?*engine.Agent) ?HostList {
    const host: *@import("html_core").agent_host.AgentHost = @import("dom").agent_hosts.ofAgent(agent orelse return null) orelse return null;
    return .{ .list = &host.rejections, .allocator = host.deferred_teardown.allocator };
}

/// `listOf` for `realm`'s agent, from the host state cached on the realm
/// (dom.agent_hosts.ofOwnAgent): one load, no registry lookup - what every
/// rejection's bookkeeping asks (lane tpc).
fn listOfRealm(realm: runtime.Context) ?HostList {
    const host: *@import("html_core").agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(realm) orelse return null;
    return .{ .list = &host.rejections, .allocator = host.deferred_teardown.allocator };
}

fn trackedAt(list: *std.ArrayListUnmanaged(*anyopaque), i: usize) *Tracked {
    return @ptrCast(@alignCast(list.items[i]));
}

fn releaseAll(list: []const Rejected) void {
    for (list) |rejected| rejected.release();
}

/// Release every promise `agent`'s globals hold, before the agent is
/// destroyed: the Browser's end for its window agent, a worker's for its.
pub fn releaseAgent(agent: *engine.Agent) void {
    const hl = listOf(agent) orelse return;
    var taken = hl.list.*;
    hl.list.* = .empty;
    for (taken.items) |entry| {
        const t: *Tracked = @ptrCast(@alignCast(entry));
        t.destroy();
    }
    taken.deinit(hl.allocator);
}

/// Release what is held for `global` - its lists - while its agent still
/// exists: a worker's realm ends, then its agent (worker_host teardownRealm,
/// on the worker's thread; the notifications queued for it on the worker's
/// loop were dropped before, and their drop released their promises).
/// Every promise here is a Global of that agent, and releasing one after its
/// isolate is disposed touches freed memory: before disposing an isolate,
/// find everything the process keeps for it
/// (docs/lessons/architecture-before-disposing-an-isolate-find-everything-the.md).
pub fn forgetGlobal(global: *runtime.Instance) void {
    const hl = listOfRealm(global.ctx) orelse return;
    const list = hl.list;
    for (list.items, 0..) |_, i| {
        const t = trackedAt(list, i);
        if (t.global != global) continue;
        _ = list.swapRemove(i);
        t.destroy();
        break;
    }
    if (list.items.len == 0) list.clearAndFree(hl.allocator);
}

/// The global teardown step (dom.unloading_cleanup.installGlobalTeardown,
/// installed by PromiseRejectionEvent's installHooks): `environment`'s global
/// is discarded - its document destroyed with no successor in it, or its
/// realm detached (protocol_realms detach step 1, through the window
/// operations' windowDestroyed) - so its record goes: the promises and
/// reasons of its about-to-be-notified list and of its outstanding set. A
/// realm detached and still alive (script holds its WindowProxy) is collected
/// once nothing else reaches it; the record kept it from that (the module doc
/// says how). A worker's end has released its agent's records already
/// (worker_host, releaseAgent): nothing is found. Running it again finds
/// nothing.
pub fn globalDiscarded(environment: runtime.Context) void {
    const global = globalOf(environment) orelse return;
    forgetGlobal(global);
}

/// The bookkeeping for `global`, created on first use. Entries of the agent
/// whose global has gone are released on the way.
fn trackedFor(global: *runtime.Instance, create: bool) ?*Tracked {
    const hl = listOfRealm(global.ctx) orelse return null;
    const list = hl.list;
    const alloc = hl.allocator;
    var i: usize = 0;
    var found: ?*Tracked = null;
    while (i < list.items.len) {
        const t = trackedAt(list, i);
        if (!t.isAlive()) {
            _ = list.swapRemove(i);
            t.destroy();
            continue;
        }
        if (t.global == global) found = t;
        i += 1;
    }
    if (found != null or !create) return found;

    const t = alloc.create(Tracked) catch return null;
    t.* = .{ .allocator = alloc, .global = global, .generation = runtime.SlabAllocator.generationOf(global) };
    list.append(alloc, t) catch {
        alloc.destroy(t);
        return null;
    };
    return t;
}

/// The global object of `realm`'s settings object.
fn globalOf(realm: runtime.Context) ?*runtime.Instance {
    const record = realm.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

/// Remove the entry of `list` whose promise is `promise`, returning it
/// (owned). Promises are objects: SameValue is their identity.
fn takeMatching(realm: runtime.Context, list: *std.ArrayListUnmanaged(Rejected), promise: runtime.JSValue) ?Rejected {
    for (list.items, 0..) |candidate, i| {
        if (engine.sameValue(realm, candidate.promise.value, promise)) return list.orderedRemove(i);
    }
    return null;
}

/// HostPromiseRejectionTracker(promise, operation). `promise` and `reason`
/// are OWNED by this hook.
fn promiseRejectionTracker(host: ?*anyopaque, realm: runtime.Context, promise: engine.Owned, operation: engine.RejectionOperation, reason: ?engine.Owned) void {
    _ = host;
    var rejected: Rejected = .{ .promise = promise, .reason = reason, .world = @import("dom").fire_event.reportWorldOf(realm) };
    // Operation "reject" - V8's kPromiseRejectWithNoHandler, a rejection
    // with no handler yet - runs inside the call that rejected: its stack
    // is captured now for the inspector's report, as Blink's
    // PromiseRejectHandler does for that event alone (never for "handle").
    if (operation == .reject and engine.capabilities.inspector_protocol != .unsupported) {
        rejected.site = engine.inspectorCaptureStack(realm);
    }

    // Steps 1-5: the current settings object's global. (Step 2's muted-errors
    // exception needs the running script, which the engine does not report
    // here; step 4's script settings object is the current one for every
    // script this engine runs.)
    const global = globalOf(realm) orelse return rejected.release();

    switch (operation) {
        // Step 6: operation "reject" - append promise to the global's
        // about-to-be-notified rejected promises list.
        .reject => {
            const t = trackedFor(global, true) orelse return rejected.release();
            t.about_to_be_notified.append(t.allocator, rejected) catch rejected.release();
        },
        // Step 7: operation "handle".
        .handle => {
            const t = trackedFor(global, false) orelse return rejected.release();
            // 7.1: still waiting to be notified - remove it and return.
            if (takeMatching(realm, &t.about_to_be_notified, promise.value)) |pending| {
                pending.release();
                return rejected.release();
            }
            // 7.2: not outstanding - nothing was ever reported.
            // 7.3: remove promise from the outstanding rejected promises weak set.
            const member = t.outstanding.take(t.allocator, realm, promise.value) orelse return rejected.release();
            defer member.release();
            // 7.4: queue a global task to fire rejectionhandled - holding the
            // promise and its [[PromiseResult]] STRONGLY until it runs: the
            // promise as this operation was given it, the reason read from
            // its weak hold (alive: its promise is). Blink's HandlerAdded
            // makes the Message strong again (MakePromiseStrong) before it
            // posts RevokeNow; WebKit's task holds a DOMPromise.
            var handled = rejected;
            if (member.reason) |weak_reason| handled.reason = engine.weakHoldValue(realm, weak_reason) catch null;
            handled.inspector_id = member.inspector_id;
            handled.world = member.world;
            queueNotification(global, .rejection_handled, &.{handled});
        },
    }
}

/// "Perform a microtask checkpoint" step 5: "for each environment settings
/// object settingsObject whose responsible event loop is this event loop,
/// notify about rejected promises given settingsObject's global object" -
/// the globals of the checkpointing agent's realms: a window's and its
/// frames' share one, a worker's is its own. Every tracked global used to
/// be notified at every checkpoint, which once workers track rejections too
/// would notify the page's at a worker's.
pub fn afterMicrotaskCheckpoint(host: ?*anyopaque, agent: *engine.Agent) void {
    _ = agent;
    // The hook's host: html's AgentHost, which html made the agent with
    // together with this hook (html.microtask_checkpoint reads it the same
    // way) - no registry lookup at every checkpoint.
    const agent_host: *@import("html_core").agent_host.AgentHost = @ptrCast(@alignCast(host orelse return));
    const list = &agent_host.rejections;
    const alloc = agent_host.deferred_teardown.allocator;
    // This agent's live entries, taken first: notifying queues tasks, and
    // the list must not move under the walk. Gone globals' entries are
    // released on the way.
    var mine: std.ArrayListUnmanaged(*Tracked) = .empty;
    defer mine.deinit(alloc);
    var i: usize = 0;
    while (i < list.items.len) {
        const t = trackedAt(list, i);
        if (!t.isAlive()) {
            _ = list.swapRemove(i);
            t.destroy();
            continue;
        }
        i += 1;
        mine.append(alloc, t) catch continue;
    }
    for (mine.items) |t| {
        // Steps 1-3: take the list, leaving it empty; nothing to do when it
        // is empty.
        if (t.about_to_be_notified.items.len == 0) continue;
        const taken = t.about_to_be_notified.toOwnedSlice(t.allocator) catch continue;
        defer t.allocator.free(taken);
        // Step 4: queue a global task.
        queueNotification(t.global, .unhandled_rejection, taken);
    }
}

const Kind = enum { unhandled_rejection, rejection_handled };

const Notification = struct {
    allocator: std.mem.Allocator,
    global: *runtime.Instance,
    generation: u64,
    kind: Kind,
    /// Owned.
    promises: []Rejected,

    /// The task will not run: release what it carries.
    fn discard(self: *Notification) void {
        const alloc = self.allocator;
        releaseAll(self.promises);
        alloc.free(self.promises);
        alloc.destroy(self);
    }
};

/// Queue a global task on the DOM manipulation task source to run
/// `runNotification`. Takes ownership of every entry in `promises` (the
/// slice itself is copied).
///
/// A window's realm and a worker's have an event loop - a worker's its own,
/// on its own thread - which owns the task until it runs or is dropped
/// (`dropNotification`). A bare realm with none (a unit test's) notifies
/// nothing.
fn queueNotification(global: *runtime.Instance, kind: Kind, promises: []const Rejected) void {
    if (global.ctx.getOptionalEventLoop() == null) return releaseAll(promises);
    const alloc = runtime.allocatorOf(global);
    const task = alloc.create(Notification) catch return releaseAll(promises);
    const copy = alloc.dupe(Rejected, promises) catch {
        alloc.destroy(task);
        return releaseAll(promises);
    };
    task.* = .{
        .allocator = alloc,
        .global = global,
        .generation = runtime.SlabAllocator.generationOf(global),
        .kind = kind,
        .promises = copy,
    };
    // A Window's task names the Window: it runs only while the Window's
    // Document is fully active, and a removed frame's is dropped (HTML
    // 8.1.7.1; lane queuetask1).
    runtime.global_tasks.queueGlobalTask(global, .dom_manipulation, &runNotification, task, &dropNotification) catch task.discard();
}

/// The queued global task: its steps run as a task of the global's realm -
/// for a worker's, ended the worker's way.
fn runNotification(data: ?*anyopaque) void {
    const task: *Notification = @ptrCast(@alignCast(data orelse return));
    const alloc = task.allocator;
    defer {
        alloc.free(task.promises);
        alloc.destroy(task);
    }
    if (runtime.SlabAllocator.generationOf(task.global) != task.generation) return releaseAll(task.promises);
    engine.runTaskInRealm(task.global.ctx, notificationSteps, task) catch releaseAll(task.promises);
}

/// The queued global task will never run: its loop dropped it - a closing
/// worker's loop discards its tasks (HTML close() and "terminate a
/// worker"), and a window's loop drops a task it ends with. What it carries
/// is released: its record, its list, and the promises and reasons it holds.
/// Both loops drop while the task's agent lives (a worker's queueTask drops
/// a closing worker's task at once; the window loop ends before its agent),
/// so the handles are released into a live isolate.
fn dropNotification(data: ?*anyopaque) void {
    const task: *Notification = @ptrCast(@alignCast(data orelse return));
    task.discard();
}

fn notificationSteps(data: ?*anyopaque) void {
    const task: *Notification = @ptrCast(@alignCast(data.?));
    for (task.promises) |rejected| {
        switch (task.kind) {
            .unhandled_rejection => notifyOne(task.global, rejected),
            .rejection_handled => {
                defer rejected.release();
                revokeAtInspector(inspectorRealm(task.global, rejected), rejected);
                _ = firePromiseRejectionEvent(task.global, "rejectionhandled", rejected, false);
            },
        }
    }
}

/// [[PromiseIsHandled]]. Only an engine with promise rejection tracking calls
/// the hooks at all; on another this is never reached.
fn isHandled(realm: runtime.Context, promise: runtime.JSValue) bool {
    if (engine.capabilities.promise_rejection_tracking != .unsupported) return engine.promiseIsHandled(realm, promise);
    return false;
}

/// "Notify about rejected promises" step 4.1, for one promise it owns.
fn notifyOne(global: *runtime.Instance, rejected: Rejected) void {
    const realm = global.ctx;
    // 4.1.1: If p.[[PromiseIsHandled]] is true, continue.
    if (isHandled(realm, rejected.promise.value)) return rejected.release();

    // 4.1.2: fire unhandledrejection, cancelable, with p and its result.
    const not_canceled = firePromiseRejectionEvent(global, "unhandledrejection", rejected, true);

    // 4.1.3: the user agent may report it to a developer console - its
    // Browser's, when its host shows one (dom.developer_console).
    if (not_canceled and !reportToDeveloperConsole(realm, rejected)) log.debug("unhandled promise rejection", .{});

    // And to the agent's inspector: Runtime.exceptionThrown, "Uncaught (in
    // promise)" (Blink's RejectedPromises::Message::Report ->
    // ThreadDebugger::PromiseRejected).
    var outstanding = rejected;
    if (not_canceled) outstanding.inspector_id = reportToInspector(inspectorRealm(global, rejected), rejected);
    // Its site has been reported (or never will be: canceled): the record
    // kept in the outstanding set does not hold it.
    outstanding.releaseSite();
    outstanding.site = null;

    // 4.1.4: If p.[[PromiseIsHandled]] is false, append p to the global's
    // outstanding rejected promises weak set - weakly: from here nothing of
    // Crane's keeps p or its reason alive.
    if (isHandled(realm, outstanding.promise.value)) return outstanding.release();
    const t = trackedFor(global, true) orelse return outstanding.release();
    t.outstanding.append(t.allocator, realm, outstanding);
}

/// The realm the inspector is told a rejection happened in: its world's
/// realm of `global` (an isolated world's script rejected it), else the
/// global's own.
fn inspectorRealm(global: *runtime.Instance, rejected: Rejected) runtime.Context {
    const any_world = @import("dom").event_dispatch.DispatchPath.any_world;
    if (rejected.world == any_world or rejected.world == engine.main_world) return global.ctx;
    return engine.worldRealmFor(global.ctx, rejected.world) orelse global.ctx;
}

/// An unhandled rejection, to the agent's inspector (engine section 4.2b
/// [inspector_protocol]): its id, 0 when none took it (no inspector, the
/// realm not registered, or no inspector protocol: -Dcdp=false).
fn reportToInspector(realm: runtime.Context, rejected: Rejected) u32 {
    if (engine.capabilities.inspector_protocol != .unsupported) {
        const reason = rejected.reasonValue() orelse runtime.JSValue.jsUndefined;
        return engine.inspectorExceptionThrown(realm, reason, &.{ .message = "Uncaught (in promise)", .stack = rejected.site });
    }
    return 0;
}

/// A rejection the inspector was told of got its handler:
/// Runtime.exceptionRevoked (Blink's ThreadDebugger::PromiseRejectionRevoked).
fn revokeAtInspector(realm: runtime.Context, rejected: Rejected) void {
    if (rejected.inspector_id == 0) return;
    if (engine.capabilities.inspector_protocol != .unsupported) {
        engine.inspectorExceptionRevoked(realm, rejected.inspector_id, "Handler added to rejected promise");
    }
}

/// Step 4.1.3's report to `realm`'s Browser's developer console, as DevTools
/// reports an unhandled rejection: "Uncaught (in promise) " and the reason's
/// message, at the source "extract error information" finds for it (V8's
/// message for the value: an Error's throw site). Whether one took it (none
/// is attached: the debug log has it, as before).
fn reportToDeveloperConsole(realm: runtime.Context, rejected: Rejected) bool {
    const developer_console = @import("dom").developer_console;
    if (!developer_console.isAttached(realm)) return false;
    const alloc = realm.allocator;
    const reason = rejected.reasonValue() orelse runtime.JSValue.jsUndefined;
    const info = engine.extractErrorInformation(realm, reason, alloc) catch return false;
    defer alloc.free(info.message);
    defer alloc.free(info.filename);
    // V8 words the message of a thrown value "Uncaught <value>"; DevTools
    // says where it was not caught.
    const uncaught = "Uncaught ";
    const rest = if (std.mem.startsWith(u8, info.message, uncaught)) info.message[uncaught.len..] else info.message;
    const text = std.mem.concat(alloc, u8, &.{ "Uncaught (in promise) ", rest }) catch return false;
    defer alloc.free(text);
    return developer_console.report(&.{
        .realm = realm,
        .kind = .rejection,
        .level = .@"error",
        .text = text,
        .location = .{ .url = info.filename, .line = info.lineno, .column = info.colno },
    });
}

/// Fire a PromiseRejectionEvent named `event_type` at `global`, with
/// the promise and its [[PromiseResult]] as the reason. Returns notCanceled.
fn firePromiseRejectionEvent(global: *runtime.Instance, event_type: []const u8, rejected: Rejected, cancelable: bool) bool {
    const init = dictionaries.PromiseRejectionEventInit{
        .base = .{ .bubbles = false, .cancelable = cancelable, .composed = false },
        // BORROWED: the event holds values of its own.
        .promise = rejected.promise.borrow(),
        .reason = rejected.reasonValue(),
    };
    const event = interfaces.PromiseRejectionEvent.call_constructor(
        global.ctx,
        runtime.DOMString.initInterned(event_type),
        init,
    ) catch |err| {
        log.debug("could not create PromiseRejectionEvent: {}", .{err});
        return true;
    };
    const generation = runtime.SlabAllocator.generationOf(event);
    // Fired by the user agent, so trusted (DOM 2.10) - at the listeners of
    // the rejecting realm's world only (`Rejected.world`).
    const not_canceled = @import("dom").fire_event.dispatchTrustedInWorld(global, event, rejected.world) catch true;
    event.releaseIfUnwrapped(generation);
    return not_canceled;
}
