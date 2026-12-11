//! How the devtools thread and a Browser's worker threads reach each other:
//! CDP worker targets (GH #87; tmp/plans/cdp-workers-design.md as ruled,
//! rulings cdpworker1-1..8).
//!
//! - A `WorkerDoor` is the remote end's side of one Browser's workers (one
//!   per browser context). The server makes it with the context; the
//!   context's BrowserSide installs it on the Browser's scope
//!   (html.worker_inspection.Slot) while it is installed. A worker opens its
//!   relay through it as its thread starts, and posts its news - created,
//!   started, run-if-waiting, destroyed - through it to the devtools thread.
//!   The DEVTOOLS thread closes it before anything a post names goes
//!   (Server.retireContext, Server.stop before the inbox's release): posts
//!   are made, and the hold is decided, under its mutex, so a worker either
//!   posts before the close or finds it closed and holds nothing.
//! - A `WorkerRelay` is one worker's line to DevTools, from its thread's
//!   start to its end. It carries the worker's inspector channel: a TaskSink
//!   every task of the worker's DevTools sessions goes through - attach,
//!   commands, detach, and the release of its hold - one channel, so they
//!   run in the order they were posted (lesson
//!   architecture-a-sessions-attach-messages-and-detach-share-one-channel).
//!   The worker's loop runs the channel at the top of every turn, and alone
//!   while the worker waits for the debugger (html WorkerEventLoop.
//!   waitForDebugger: Blink's WorkerThread::Pause).
//!
//! References. A door: its context's (the server's, until freeContext), the
//! BrowserSide's install on the scope's slot (until uninstall or the scope's
//! end), each relay's. A relay: the worker's (its WorkerHost's, until the
//! host's end), its target's (until removeTarget), each event in flight.
//! The last release frees either, on whichever thread: neither owns an
//! engine object.
//!
//! What crosses between the threads names a relay, retained, never a
//! BrowserSide or a Target: the devtools thread finds a target by its relay
//! (`Server.workerTargetOf`), and a retained relay's address cannot be
//! reused while the event lives.

const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const html = @import("html");
const inspection = html.worker_inspection;
const WorkerSession = @import("worker_session.zig").WorkerSession;
const worker_fetch_observer = @import("worker_fetch_observer.zig");
const fetch_interception = @import("fetch_interception.zig");
const fetch_domain = @import("domains/fetch.zig");
const ids = @import("ids.zig");
const AgentFetches = @import("fetch").algorithms.AgentFetches;

const log = std.log.scoped(.devtools);

/// What the devtools thread hears from a Browser's workers. Each carries a
/// relay reference, which its handler or its drop lets go.
pub const WorkerEvent = union(enum) {
    /// The worker's thread started: its target (Target.targetCreated).
    created: *WorkerRelay,
    /// Its script is about to run, at `url` (OWNED by the event): it
    /// auto-attaches; `held` - it waits for the debugger until every
    /// session told waitingForDebugger runs it (Runtime.
    /// runIfWaitingForDebugger), or until no session is.
    started: struct { relay: *WorkerRelay, url: []u8, held: bool },
    /// A worker session's Runtime.runIfWaitingForDebugger, answered on the
    /// worker's thread: that session is done waiting.
    run_if_waiting: struct { relay: *WorkerRelay, session_id: [32]u8 },
    /// The worker is ending: its sessions detach, its target goes.
    destroyed: *WorkerRelay,

    /// The event will not be handled (the server's inbox closed): what it
    /// carries goes. A hold no session took is released - a held worker
    /// would otherwise wait forever (ruling cdpworker1-4).
    pub fn drop(self: WorkerEvent, allocator: Allocator) void {
        switch (self) {
            .created => |relay| relay.release(),
            .started => |e| {
                if (e.held) e.relay.releaseHold();
                allocator.free(e.url);
                e.relay.release();
            },
            .run_if_waiting => |e| e.relay.release(),
            .destroyed => |relay| relay.release(),
        }
    }
};

/// Where a door posts: the server's inbox (Server.postWorkerEvent). `post`
/// takes the event whatever happens: a refused one is dropped
/// (`WorkerEvent.drop`).
pub const EventSink = struct {
    context: *anyopaque,
    post: *const fn (context: *anyopaque, event: WorkerEvent) void,
};

pub const WorkerDoor = struct {
    /// Thread-safe.
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    /// Its Browser's devtools token (BrowserSide.token, ids.zig): a dedicated
    /// worker's thread names the frame its held requests pause with by it
    /// (`ids.frameId(browser_token, relay.frame)`) - the script can pause
    /// before the devtools thread has made the worker's target. Fixed at
    /// `create`.
    browser_token: u64,
    /// The server's browser sessions' Fetch.enable, its one interception job
    /// counter and its token source (fetch_interception.BrowserFetch;
    /// [ruling cdp2-9]): the page's requests and every worker's take their
    /// jobs from it, so the ids run on across them and across browser
    /// contexts, as Chrome's process-wide counter does. A reference.
    browser_fetch: *fetch_interception.BrowserFetch,
    /// How many page sessions have Fetch enabled (`page_fetch`'s length),
    /// read without the lock: a fetch on the Browser's thread or a worker's
    /// takes no lock while none has (the fetch path's cost).
    page_fetch_count: std.atomic.Value(u32) = .init(0),
    /// Protects every field below.
    ///
    /// Lock order: this mutex, then a Table's (fetch_interception.Table,
    /// a relay's holds or the BrowserSide's interceptions) - a hold for a
    /// page session is put in its table with both held, so a removal of
    /// that session's entry (under this lock) followed by a letGo of its
    /// holds (under the table's) misses none. Nothing takes this mutex
    /// with a table's held.
    mutex: std.Io.Mutex = .init,
    /// Set by the devtools thread: nothing is posted from then on, and no
    /// worker is held.
    closed: bool = false,
    sink: EventSink,
    /// The page sessions with Fetch enabled, in the order they enabled it,
    /// each with its tab and patterns (ruling cdp2-2 (A)): the one copy, read
    /// by the Browser's thread for its pages' requests
    /// (fetch_interception.interceptRequest) and by its dedicated workers'
    /// threads for theirs (worker_fetch_observer.zig), written by a session's
    /// Fetch.enable, Fetch.disable and end. The list is this allocator's.
    page_fetch: std.ArrayListUnmanaged(fetch_interception.PageInterceptor) = .empty,
    /// The workers' relays while they run, each a reference: where a page or
    /// browser session's decision finds the worker that holds its request,
    /// and where its holds are let go when its entry goes - from whichever
    /// thread removes it (`relays` gives the relay back at its `ending`, or
    /// at `close`).
    relays: std.ArrayListUnmanaged(*WorkerRelay) = .empty,
    /// The next relay's id (`Relay.id`, what a nested worker names its
    /// owner by).
    next_id: u64 = 1,
    /// The sessions that will wait for a new worker of each kind
    /// (Target.setAutoAttach with waitForDebuggerOnStart), as the devtools
    /// thread last counted them (`setWaiters`): a dedicated worker's, per
    /// tab; shared and service workers' for the whole Browser.
    tab_waiters: std.AutoHashMapUnmanaged(u64, u32) = .empty,
    shared_waiters: u32 = 0,
    service_waiters: u32 = 0,
    /// The page sessions that will wait for a new service worker of an
    /// origin - their page's (Chrome's FrameAutoAttacher, ruling
    /// cdpworker1-14). Keys OWNED.
    origin_waiters: std.StringHashMapUnmanaged(u32) = .empty,

    /// A door that holds `browser_fetch` (retained).
    pub fn create(allocator: Allocator, sink: EventSink, browser_token: u64, browser_fetch: *fetch_interception.BrowserFetch) Allocator.Error!*WorkerDoor {
        const self = try allocator.create(WorkerDoor);
        self.* = .{ .allocator = allocator, .sink = sink, .browser_token = browser_token, .browser_fetch = browser_fetch.retain() };
        return self;
    }

    pub fn retain(self: *WorkerDoor) *WorkerDoor {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    pub fn release(self: *WorkerDoor) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        self.tab_waiters.deinit(self.allocator);
        self.clearOrigins();
        self.origin_waiters.deinit(self.allocator);
        // Each page session's entry went at its end, before the session
        // could go (fetch_interception.disablePage); none is left now.
        for (self.page_fetch.items) |e| fetch_domain.freePatterns(e.allocator, e.patterns);
        self.page_fetch.deinit(self.allocator);
        // A relay keeps its door: none is registered once the last
        // reference goes.
        invariant.assert(self.relays.items.len == 0, @src());
        self.relays.deinit(self.allocator);
        const browser_fetch = self.browser_fetch;
        self.allocator.destroy(self);
        browser_fetch.release();
    }

    pub fn lock(self: *WorkerDoor) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    pub fn unlock(self: *WorkerDoor) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }

    /// Devtools thread: no worker posts through the door from now on, and
    /// none is held. Before anything a post names goes: the context's
    /// BrowserSide, the server's inbox. The registered relays are given
    /// back: a relay that still runs holds its door, and its door no relay.
    pub fn close(self: *WorkerDoor) void {
        var relays: std.ArrayListUnmanaged(*WorkerRelay) = .empty;
        defer {
            for (relays.items) |relay| relay.release();
            relays.deinit(self.allocator);
        }
        self.lock();
        defer self.unlock();
        self.closed = true;
        self.tab_waiters.clearRetainingCapacity();
        self.shared_waiters = 0;
        self.service_waiters = 0;
        self.clearOrigins();
        relays = self.relays;
        self.relays = .empty;
    }

    /// Any thread: the dedicated relays of `tab` that run now, each retained
    /// for the caller, who gives them back with `freeTabRelays`.
    pub fn tabRelays(self: *WorkerDoor, tab: u64) Allocator.Error![]const *WorkerRelay {
        self.lock();
        defer self.unlock();
        var count: usize = 0;
        for (self.relays.items) |relay| {
            if (relay.tab == tab) count += 1;
        }
        if (count == 0) return &.{};
        const list = try self.allocator.alloc(*WorkerRelay, count);
        var at: usize = 0;
        for (self.relays.items) |relay| {
            if (relay.tab != tab) continue;
            list[at] = relay.retain();
            at += 1;
        }
        return list;
    }

    /// Any thread: every relay that runs now, each retained for the caller,
    /// who gives them back with `freeTabRelays`.
    pub fn allRelays(self: *WorkerDoor) Allocator.Error![]const *WorkerRelay {
        self.lock();
        defer self.unlock();
        if (self.relays.items.len == 0) return &.{};
        const list = try self.allocator.alloc(*WorkerRelay, self.relays.items.len);
        for (self.relays.items, list) |relay, *slot| slot.* = relay.retain();
        return list;
    }

    /// What `tabRelays` or `allRelays` returned, given back.
    pub fn freeTabRelays(self: *WorkerDoor, list: []const *WorkerRelay) void {
        for (list) |relay| relay.release();
        if (list.len > 0) self.allocator.free(list);
    }

    /// The worker's thread, at its relay's `ending`: the relay is no longer
    /// registered (nothing is held in it from now on).
    fn unregister(self: *WorkerDoor, relay: *WorkerRelay) void {
        var found = false;
        self.lock();
        for (self.relays.items, 0..) |r, i| if (r == relay) {
            _ = self.relays.swapRemove(i);
            found = true;
            break;
        };
        self.unlock();
        if (found) relay.release();
    }

    fn clearOrigins(self: *WorkerDoor) void {
        var it = self.origin_waiters.keyIterator();
        while (it.next()) |key| self.allocator.free(key.*);
        self.origin_waiters.clearRetainingCapacity();
    }

    /// Devtools thread: the sessions that will wait for new workers, as now
    /// counted. A tab missing from `tabs` has none.
    pub fn setWaiters(self: *WorkerDoor, tabs: []const TabWaiters, shared: u32, service: u32, origins: []const []const u8) void {
        self.lock();
        defer self.unlock();
        if (self.closed) return;
        self.clearOrigins();
        for (origins) |origin| {
            if (self.origin_waiters.getPtr(origin)) |count| {
                count.* += 1;
                continue;
            }
            // No memory: that origin's new service workers start unheld.
            const key = self.allocator.dupe(u8, origin) catch continue;
            self.origin_waiters.put(self.allocator, key, 1) catch self.allocator.free(key);
        }
        self.tab_waiters.clearRetainingCapacity();
        for (tabs) |t| {
            const entry = self.tab_waiters.getOrPut(self.allocator, t.tab) catch {
                // No memory: this tab's new workers start unheld - their
                // sessions are told waitingForDebugger false, as is true.
                continue;
            };
            entry.value_ptr.* = if (entry.found_existing) entry.value_ptr.* + t.count else t.count;
        }
        self.shared_waiters = shared;
        self.service_waiters = service;
    }

    pub const TabWaiters = struct { tab: u64, count: u32 };

    /// Whether a new worker of `kind` in `tab`, of `origin`, is held.
    /// Locked.
    fn wouldHold(self: *const WorkerDoor, kind: inspection.Kind, tab: u64, origin: ?[]const u8) bool {
        if (self.closed) return false;
        return switch (kind) {
            .dedicated => (self.tab_waiters.get(tab) orelse 0) > 0,
            .shared => self.shared_waiters > 0,
            .service => self.service_waiters > 0 or
                (if (origin) |o| (self.origin_waiters.get(o) orelse 0) > 0 else false),
        };
    }

    /// Post `event` unless the door is closed (then false: the caller lets
    /// go of what the event carries). Locked: a close waits for the post.
    fn postLocked(self: *WorkerDoor, event: WorkerEvent) bool {
        if (self.closed) return false;
        self.sink.post(self.sink.context, event);
        return true;
    }

    /// The door as the worker host reaches it.
    pub fn htmlDoor(self: *WorkerDoor) inspection.Door {
        return .{ .ptr = self, .vtable = &door_vtable };
    }

    /// The door of a context's first renderer, for the Profile the
    /// context's renderers share (lane conc1 B6a-1, [ruling conc1-47]): the
    /// shared workers the Profile hosts are no renderer's (html
    /// SharedWorkerManager.Home), their realms the Profile's scope's, so
    /// they open their relays through the door installed there - the first
    /// renderer's, which lives as long as the context - and are the
    /// context's targets once, whichever renderers' pages connect, as
    /// Chrome's DevTools lists the worker its StoragePartition's
    /// SharedWorkerServiceImpl runs. Any thread: the slot's lock.
    pub fn installOnProfile(self: *WorkerDoor, profile_scope: *runtime.BrowserScope) Allocator.Error!void {
        (try profile_scope.of(inspection.Slot)).install(self.htmlDoor());
    }

    /// The context retires: the Profile's workers that start from now on
    /// open nothing.
    pub fn uninstallFromProfile(profile_scope: *runtime.BrowserScope) void {
        if (profile_scope.existing(inspection.Slot)) |slot| slot.uninstall();
    }

    const door_vtable: inspection.Door.VTable = .{
        .retain = doorRetain,
        .release = doorRelease,
        .open = doorOpen,
    };

    fn doorRetain(ptr: *anyopaque) void {
        const self: *WorkerDoor = @ptrCast(@alignCast(ptr));
        _ = self.retain();
    }

    fn doorRelease(ptr: *anyopaque) void {
        const self: *WorkerDoor = @ptrCast(@alignCast(ptr));
        self.release();
    }

    /// The worker's thread, as it starts: its relay, its target made
    /// (`created` posted). Null when the door is closed or memory ran out:
    /// the worker runs as with no DevTools.
    fn doorOpen(ptr: *anyopaque, opening: inspection.Opening) ?inspection.Relay {
        const self: *WorkerDoor = @ptrCast(@alignCast(ptr));
        const relay = WorkerRelay.create(self, opening) catch {
            log.debug("out of memory opening a worker's DevTools relay", .{});
            return null;
        };
        self.lock();
        defer self.unlock();
        if (self.closed) {
            relay.release();
            return null;
        }
        relay.id = self.next_id;
        self.next_id += 1;
        // Its target's id, made here on its own thread: its first request can
        // pause before the devtools thread has made the target (lesson
        // architecture-a-workers-first-request-can-come-before-its-devtools-
        // target-exists), and addWorker adopts it.
        relay.target_id = self.browser_fetch.freshToken();
        // Chrome's factory rule: the browser sessions whose Fetch was enabled
        // before this opened reach its requests (fetch_interception.
        // BrowserFetch); noted under the list's lock (the door's, then the
        // list's: the lock order).
        self.browser_fetch.lock();
        relay.fetch_clock = self.browser_fetch.clockLocked();
        self.browser_fetch.unlock();
        // Its requests may be held for its page's sessions (F3c2b) or the
        // browser sessions (F3c2c): it is found here while it runs. No memory:
        // it holds none for them.
        if (self.relays.append(self.allocator, relay.retain())) |_| {
            relay.registered = true;
        } else |_| relay.release();
        // The worker's requests report to its sessions from now on, on this
        // thread (F3c1): its agent's own observer is the relay's.
        if (opening.fetches) |fetches| {
            relay.fetches = fetches;
            fetches.observer = worker_fetch_observer.observerFor(relay);
        }
        // "Terminate a worker", on whatever thread, lets go of what the
        // worker's thread waits in for its sessions (F3c2a): cleared at the
        // relay's end, or as it is freed - before the relay can go.
        opening.link.setTerminateListener(.{ .context = relay, .call = worker_fetch_observer.workerTerminated });
        // The event's reference, which the target keeps.
        _ = self.postLocked(.{ .created = relay.retain() });
        return relay.htmlRelay();
    }
};

pub const WorkerRelay = struct {
    /// Thread-safe.
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    /// A reference.
    door: *WorkerDoor,
    /// Set by the door as it opens the relay.
    id: u64 = 0,
    kind: inspection.Kind,
    tab: u64,
    /// A dedicated worker's frame (Chrome's parentFrameId), or a shared
    /// worker's creator's frame, which its script's held request names
    /// (worker_fetch_observer frameIdOf).
    frame: u64,
    parent: u64,
    /// The URL the worker was made with. OWNED.
    script_url: []u8,
    /// Protects `link`. Held for a few instructions, never across a task.
    link_lock: std.Io.Mutex = .init,
    /// The worker's link, until its end: a wake to its inbox follows every
    /// post to `channel`, and closeTarget ends a shared or service worker
    /// through it. A reference, given back at the worker's end (`ending`):
    /// the link is its Browser's memory, which a target that outlives the
    /// worker must not hold past the Browser's end.
    link: ?*html.WorkerLink,
    /// A shared worker's creator's loop (inspection.Opening.report_sink),
    /// where its main script's page events go (worker_fetch_observer
    /// PageExtraInfo): a reference, given back at the worker's end with the
    /// link. A sink is host memory, counted: it outlives its loop, closed,
    /// and a post to it then is dropped. The worker's thread only.
    report_sink: ?*runtime.TaskSink = null,
    /// Target.closeTarget ended the worker: the devtools thread tells its
    /// sessions Inspector.targetCrashed when it hears of the end
    /// (Server.handleWorkerEvent's `destroyed`), as Chrome's browser side
    /// does.
    closed_by_devtools: std.atomic.Value(bool) = .init(false),
    /// The worker's inspector channel. A reference (the relay made it).
    channel: *runtime.TaskSink,
    attached_changed: ?inspection.AttachedChanged,
    /// The worker's DevTools override record: its sessions' Network and
    /// Emulation commands write it (domains/worker_network.zig). The
    /// worker's thread only.
    overrides: ?inspection.Overrides,
    /// Its target's id (the frameId of its held requests' Fetch.requestPaused,
    /// as Chrome sends: result-chrome-5.txt), made by its door as it opens,
    /// before the worker's thread has the relay; the devtools thread's target
    /// takes it (Server.addWorker).
    target_id: ?ids.Token = null,
    /// Its sessions' Fetch patterns and held requests (F3c2a): any thread,
    /// under its table's lock (worker_fetch_observer.zig).
    holds: worker_fetch_observer.Holds = .{},
    /// Its door registered it as it opened (WorkerDoor.relays): only then are
    /// its requests held for its page's or the browser sessions, where a
    /// decision or a letGo can find them. Written before the worker's thread
    /// has the relay.
    registered: bool = false,
    /// The browser sessions' clock as it opened (fetch_interception.
    /// BrowserFetch): the entries enabled before it reach its requests.
    /// Written before the worker's thread has the relay, and - a dedicated
    /// worker's - again when a session on its page enables or disables Fetch
    /// (fetch_interception.remakeFactories, Chrome's DedicatedWorkerHosts-
    /// ForDocument::UpdateSubresourceLoaderFactories; probe11 D2): under the
    /// browser sessions' list's lock, which every read holds.
    fetch_clock: u64 = 0,

    // The worker's thread only.

    /// Its script waits for the debugger (`starting` answered true) until
    /// the release task runs.
    held: bool = false,
    /// Its DevTools sessions attached on its thread (worker_session.zig),
    /// each holding a reference of theirs.
    sessions: std.ArrayListUnmanaged(*WorkerSession) = .empty,
    /// Its main script has been evaluated (`loaded`): a session attached
    /// from now on hears Inspector.workerScriptLoaded at once.
    script_loaded: bool = false,
    /// Its end was reported (`ending`): what its channel held has run, and
    /// the channel is closed.
    ended: bool = false,
    /// Its worker agent's fetches, whose own observer (AgentFetches.observer)
    /// is this relay's while it stands (worker_fetch_observer.zig): set as
    /// the relay opens, cleared at `ending`. BORROWED.
    fetches: ?*AgentFetches = null,
    /// Its requests in flight, for its sessions' Network events
    /// (worker_fetch_observer.zig).
    net: worker_fetch_observer.State = .{},

    fn create(door: *WorkerDoor, opening: inspection.Opening) Allocator.Error!*WorkerRelay {
        const allocator = door.allocator;
        const url = try allocator.dupe(u8, opening.script_url);
        errdefer allocator.free(url);
        const channel = try runtime.TaskSink.create(allocator);
        errdefer channel.release();
        const self = try allocator.create(WorkerRelay);
        self.* = .{
            .allocator = allocator,
            .door = door.retain(),
            .kind = opening.kind,
            .tab = opening.tab,
            .frame = opening.frame,
            .parent = opening.parent,
            .script_url = url,
            .link = opening.link.retain(),
            .report_sink = if (opening.report_sink) |sink| sink.retain() else null,
            .channel = channel,
            .attached_changed = opening.attached_changed,
            .overrides = opening.overrides,
        };
        return self;
    }

    pub fn retain(self: *WorkerRelay) *WorkerRelay {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    /// Give a reference back; the last frees the relay - its channel closed
    /// (what it still holds dropped), on whichever thread.
    pub fn release(self: *WorkerRelay) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        invariant.assert(self.sessions.items.len == 0, @src());
        self.sessions.deinit(self.allocator);
        // Emptied at `ending`; a relay that never reached it made no request.
        self.net.deinit(self.allocator);
        self.holds.deinit(self.allocator);
        self.channel.release();
        if (self.link) |link| {
            // A relay that never reached `ending`: its listener goes with it.
            link.setTerminateListener(null);
            link.release();
        }
        if (self.report_sink) |sink| sink.release();
        self.allocator.free(self.script_url);
        const door = self.door;
        self.allocator.destroy(self);
        door.release();
    }

    /// Any thread: post `task` to the worker's inspector channel, then a
    /// wake to its inbox, in that order (WorkerEventLoop.waitForDebugger
    /// relies on it). The channel takes the task whatever happens: a closed
    /// one - the worker is ending - runs its `drop` here. Whether it was
    /// taken.
    pub fn postToWorker(self: *WorkerRelay, task: runtime.CrossThreadTask) bool {
        if (!self.channel.post(task)) return false;
        std.Io.Threaded.mutexLockUncancelable(&self.link_lock);
        defer std.Io.Threaded.mutexUnlock(&self.link_lock);
        if (self.link) |link| link.wake();
        return true;
    }

    /// The origin of the worker's script URL - a service worker's scope's
    /// (a scope is same-origin with its script) - as Chromium's
    /// GURL::DeprecatedGetOriginAsURL serializes it: "scheme://host[:port]".
    /// Null for a URL with no authority.
    pub fn origin(self: *const WorkerRelay) ?[]const u8 {
        return originOf(self.script_url);
    }

    /// Devtools thread (Target.closeTarget on a shared or service worker):
    /// end the worker, as Chrome's SharedWorkerDevToolsAgentHost::Close and
    /// ServiceWorkerDevToolsAgentHost::Close do; its sessions hear
    /// Inspector.targetCrashed when the devtools thread hears of its end
    /// (result-chrome-1.txt; Server.handleWorkerEvent).
    pub fn closeWorker(self: *WorkerRelay) void {
        self.closed_by_devtools.store(true, .release);
        std.Io.Threaded.mutexLockUncancelable(&self.link_lock);
        defer std.Io.Threaded.mutexUnlock(&self.link_lock);
        if (self.link) |link| _ = link.terminate();
    }

    fn noop(_: ?*anyopaque) void {}

    /// Any thread: the worker no longer waits for the debugger - every
    /// session told waitingForDebugger ran it or went, or none took the
    /// hold (a release task on its channel, after everything posted before).
    pub fn releaseHold(self: *WorkerRelay) void {
        _ = self.postToWorker(.{ .run = runRelease, .drop = noop, .data = self, .source = .internal });
    }

    /// The worker's thread (its channel's task): the relay is alive - the
    /// worker holds its reference until after its loop's end.
    fn runRelease(data: ?*anyopaque) void {
        const self: *WorkerRelay = @ptrCast(@alignCast(data.?));
        self.held = false;
    }

    /// The worker's thread: post `event` to the devtools thread, unless the
    /// door is closed (then what it carries goes, with no hold released:
    /// the closed door holds nothing). Whether it was posted.
    pub fn postEvent(self: *WorkerRelay, event: WorkerEvent) bool {
        self.door.lock();
        const posted = self.door.postLocked(event);
        self.door.unlock();
        if (!posted) {
            var dropped = event;
            switch (dropped) {
                .started => |*e| e.held = false,
                else => {},
            }
            dropped.drop(self.allocator);
        }
        return posted;
    }

    // ------------------------------------------------------------------
    // The worker host's side (html.worker_inspection.Relay)
    // ------------------------------------------------------------------

    pub fn htmlRelay(self: *WorkerRelay) inspection.Relay {
        return .{ .ptr = self, .vtable = &relay_vtable };
    }

    const relay_vtable: inspection.Relay.VTable = .{
        .release = relayRelease,
        .id = relayId,
        .channel = relayChannel,
        .starting = relayStarting,
        .holding = relayHolding,
        .loaded = relayLoaded,
        .ending = relayEnding,
    };

    fn of(ptr: *anyopaque) *WorkerRelay {
        return @ptrCast(@alignCast(ptr));
    }

    fn relayRelease(ptr: *anyopaque) void {
        of(ptr).release();
    }

    fn relayId(ptr: *anyopaque) u64 {
        return of(ptr).id;
    }

    fn relayChannel(ptr: *anyopaque) *runtime.TaskSink {
        return of(ptr).channel;
    }

    /// The worker's thread: its script is about to run at `url`. Held when
    /// a session will wait for it - decided under the door's lock, with the
    /// post that tells the devtools thread (ruling cdpworker1-5, option a).
    fn relayStarting(ptr: *anyopaque, url: []const u8) bool {
        const self = of(ptr);
        const owned = self.allocator.dupe(u8, url) catch return false;
        self.door.lock();
        const held = self.door.wouldHold(self.kind, self.tab, self.origin());
        const posted = self.door.postLocked(.{ .started = .{ .relay = self.retain(), .url = owned, .held = held } });
        self.door.unlock();
        if (!posted) {
            self.allocator.free(owned);
            self.release();
            return false;
        }
        self.held = held;
        return held;
    }

    fn relayHolding(ptr: *anyopaque) bool {
        return of(ptr).held;
    }

    /// The worker's thread: its main script has been evaluated - every
    /// attached session hears Inspector.workerScriptLoaded, as Chrome's
    /// worker sends it (result-chrome-1.txt, -3.txt; ruling cdpworker1-12).
    fn relayLoaded(ptr: *anyopaque) void {
        const self = of(ptr);
        self.script_loaded = true;
        for (self.sessions.items) |session| session.scriptLoaded();
    }

    /// The worker's thread, its closing flag set, before its realm ends:
    /// the channel closes - the tasks it holds are dropped here - its
    /// attached sessions detach, and the devtools thread hears of the end.
    fn relayEnding(ptr: *anyopaque) void {
        const self = of(ptr);
        if (self.ended) return;
        self.held = false;
        // What its sessions sent before its end runs, in order, its realm
        // still alive: an attach the worker had no turn for yet attaches,
        // and its commands are answered. Chrome 157 answers a worker's queued
        // commands before the detach (result-chrome-1.txt; ruling
        // cdpworker1-15). Marking the relay ended before this dropped such
        // an attach, and that session was never told targetCrashed (F3a
        // 16b). Anything posted after this take is dropped by the closed
        // channel.
        self.runPending();
        self.ended = true;
        // The worker's requests report to no one from here on: its agent's
        // fetches end after this (their own end and the realm's), and none of
        // their hooks may reach the relay's sessions or state (#114's rule:
        // the observer goes on the thread that reads it, first).
        if (self.fetches) |fetches| fetches.observer = null;
        self.fetches = null;
        self.net.deinit(self.allocator);
        // Nothing more is held, and what was held goes undecided: its
        // fetches end with the worker's agent (F3c2a) - its page sessions'
        // holds too (F3c2b), and no decision of theirs looks here again.
        worker_fetch_observer.workerEnded(self);
        if (self.registered) self.door.unregister(self);
        // Inspector.targetCrashed after Target.closeTarget is the devtools
        // thread's, to every session it reported attached, once it hears
        // `destroyed` below: the answers written here come first.
        self.channel.close();
        @import("worker_session.zig").detachAllOn(self);
        _ = self.postEvent(.{ .destroyed = self.retain() });
        // The link goes back now, on the worker's thread, before its
        // Browser can end: nothing posts to the closed channel any more.
        std.Io.Threaded.mutexLockUncancelable(&self.link_lock);
        const link = self.link;
        self.link = null;
        std.Io.Threaded.mutexUnlock(&self.link_lock);
        if (link) |l| {
            // Once this returns no terminate is calling the listener, and
            // none will (WorkerLink.setTerminateListener): the relay may go.
            l.setTerminateListener(null);
            l.release();
        }
        if (self.report_sink) |sink| sink.release();
        self.report_sink = null;
    }

    /// The worker's thread: run what the channel holds now, in order.
    fn runPending(self: *WorkerRelay) void {
        var pending: std.ArrayListUnmanaged(runtime.CrossThreadTask) = .empty;
        defer pending.deinit(self.allocator);
        self.channel.takeAll(&pending, self.allocator) catch return;
        for (pending.items) |task| task.run(task.data);
    }

    /// The worker's thread: a session attached (`attached`) or detached:
    /// a service worker hears when the first comes and the last goes.
    pub fn sessionsChanged(self: *WorkerRelay, before: usize) void {
        const cb = self.attached_changed orelse return;
        const now = self.sessions.items.len;
        if (before == 0 and now > 0) cb.call(cb.context, true);
        if (before > 0 and now == 0) cb.call(cb.context, false);
    }
};

/// "scheme://authority" of `url`, or null when it has none.
pub fn originOf(url: []const u8) ?[]const u8 {
    const colon = std.mem.indexOf(u8, url, "://") orelse return null;
    const rest = url[colon + 3 ..];
    const end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    if (end == 0) return null;
    return url[0 .. colon + 3 + end];
}

test "originOf: a URL's scheme and authority" {
    try std.testing.expectEqualStrings("http://127.0.0.1:8000", originOf("http://127.0.0.1:8000/sub/sw.js").?);
    try std.testing.expectEqualStrings("https://a.test", originOf("https://a.test").?);
    try std.testing.expect(originOf("about:blank") == null);
    try std.testing.expect(originOf("data:text/html,x") == null);
}

test "a door that is closed opens no relay and holds nothing" {
    const Sink = struct {
        posts: usize = 0,
        fn post(context: *anyopaque, event: WorkerEvent) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.posts += 1;
            event.drop(std.testing.allocator);
        }
    };
    var sink: Sink = .{};
    const browser_fetch = try fetch_interception.BrowserFetch.create(std.testing.allocator, 0xC0FFEE);
    defer browser_fetch.release();
    const door = try WorkerDoor.create(std.testing.allocator, .{ .context = &sink, .post = Sink.post }, 0xC0FFEE, browser_fetch);
    defer door.release();
    const owner = try runtime.TaskSink.create(std.testing.allocator);
    defer owner.release();
    const link = try html.WorkerLink.create(std.testing.allocator, owner);
    defer link.release();
    const tabs = [_]WorkerDoor.TabWaiters{.{ .tab = 7, .count = 1 }};
    door.setWaiters(&tabs, 0, 0, &.{});

    const opened = door.htmlDoor().vtable.open(door, .{ .kind = .dedicated, .script_url = "https://a.test/w.js", .tab = 7, .parent = 0, .link = link }).?;
    try std.testing.expectEqual(@as(usize, 1), sink.posts);
    // Held: a session of tab 7 waits.
    try std.testing.expect(opened.starting("https://a.test/w.js"));
    try std.testing.expectEqual(@as(usize, 2), sink.posts);
    // Registered while it runs (F3c2b): found by its tab, by no other.
    const found = try door.tabRelays(7);
    try std.testing.expectEqual(@as(usize, 1), found.len);
    door.freeTabRelays(found);
    try std.testing.expectEqual(@as(usize, 0), (try door.tabRelays(8)).len);
    opened.ending();
    try std.testing.expectEqual(@as(usize, 0), (try door.tabRelays(7)).len);
    opened.release();

    door.close();
    try std.testing.expect(door.htmlDoor().vtable.open(door, .{ .kind = .dedicated, .script_url = "https://a.test/w.js", .tab = 7, .parent = 0, .link = link }) == null);
    try std.testing.expectEqual(@as(usize, 3), sink.posts);
}

test "relays still running when their door closes are given back by the close, and their endings after find nothing to give back; each made its target id and noted the browser sessions' clock as it opened (F3c2b, F3c2c)" {
    const Sink = struct {
        fn post(_: *anyopaque, event: WorkerEvent) void {
            event.drop(std.testing.allocator);
        }
    };
    var sink: u8 = 0;
    const browser_fetch = try fetch_interception.BrowserFetch.create(std.testing.allocator, 0xC0FFEE);
    defer browser_fetch.release();
    const door = try WorkerDoor.create(std.testing.allocator, .{ .context = &sink, .post = Sink.post }, 0xC0FFEE, browser_fetch);
    defer door.release();
    const owner = try runtime.TaskSink.create(std.testing.allocator);
    defer owner.release();
    const link = try html.WorkerLink.create(std.testing.allocator, owner);
    defer link.release();
    const opened = door.htmlDoor().vtable.open(door, .{ .kind = .dedicated, .script_url = "https://a.test/w.js", .tab = 7, .parent = 0, .link = link }).?;
    // A browser session's enable between the two openings: it reaches the
    // second (fetch_interception.BrowserFetch's clock).
    browser_fetch.lock();
    browser_fetch.clock += 1;
    browser_fetch.unlock();
    const shared = door.htmlDoor().vtable.open(door, .{ .kind = .shared, .script_url = "https://a.test/s.js", .tab = 7, .parent = 0, .link = link }).?;
    const found = try door.tabRelays(7);
    try std.testing.expectEqual(@as(usize, 2), found.len);
    const first: *WorkerRelay = @ptrCast(@alignCast(opened.ptr));
    const second: *WorkerRelay = @ptrCast(@alignCast(shared.ptr));
    try std.testing.expect(first.fetch_clock < second.fetch_clock);
    try std.testing.expect(first.target_id != null and second.target_id != null);
    try std.testing.expect(!first.target_id.?.eql(second.target_id.?.slice()));
    door.freeTabRelays(found);
    const all = try door.allRelays();
    try std.testing.expectEqual(@as(usize, 2), all.len);
    door.freeTabRelays(all);

    door.close();
    try std.testing.expectEqual(@as(usize, 0), (try door.tabRelays(7)).len);
    try std.testing.expectEqual(@as(usize, 0), (try door.allRelays()).len);
    opened.ending();
    opened.release();
    shared.ending();
    shared.release();
}

test "terminating a worker - on another thread, as its owner or the Browser's end does - fails the request a blocking fetch waits in, so the worker's thread returns, and nothing is held after (F3c2a)" {
    const observer = @import("fetch").network.observer;
    const Sink = struct {
        fn post(_: *anyopaque, event: WorkerEvent) void {
            event.drop(std.testing.allocator);
        }
    };
    // A blocking fetch's hold, as BlockingHold makes it: its thread waits
    // for the decision, which may come from any thread.
    const Waiter = struct {
        decided: std.atomic.Value(u32) = .init(0),
        aborted: bool = false,

        fn resumed(context: *anyopaque, decision: *const observer.Decision) void {
            const self: *@This() = @ptrCast(@alignCast(context));
            self.aborted = switch (decision.*) {
                .fail => |reason| reason == .aborted,
                else => false,
            };
            self.decided.store(1, .release);
            futexIo().futexWake(u32, &self.decided.raw, 1);
        }

        fn wait(self: *@This()) void {
            while (self.decided.load(.acquire) == 0) futexIo().futexWaitTimeout(u32, &self.decided.raw, 0, .none) catch {};
        }

        fn futexIo() std.Io {
            return std.Io.Threaded.global_single_threaded.io();
        }
    };
    var sink: u8 = 0;
    const browser_fetch = try fetch_interception.BrowserFetch.create(std.testing.allocator, 0xC0FFEE);
    defer browser_fetch.release();
    const door = try WorkerDoor.create(std.testing.allocator, .{ .context = &sink, .post = Sink.post }, 0xC0FFEE, browser_fetch);
    defer door.release();
    const owner = try runtime.TaskSink.create(std.testing.allocator);
    defer owner.release();
    const link = try html.WorkerLink.create(std.testing.allocator, owner);
    defer link.release();
    const opened = door.htmlDoor().vtable.open(door, .{ .kind = .service, .script_url = "https://a.test/sw.js", .tab = 0, .parent = 0, .link = link }).?;
    const relay: *WorkerRelay = @ptrCast(@alignCast(opened.ptr));

    var waiter: Waiter = .{};
    relay.holds.table.lock();
    try std.testing.expect(relay.holds.table.putLocked(relay.allocator, 1, .{
        .interception = .{ .context = &waiter, .resume_fn = Waiter.resumed, .request_id = 7, .any_thread = true },
        .holder = relay,
        .hop = 0,
        .response_stage_requested = false,
    }));
    relay.holds.table.unlock();
    const worker_thread = try std.Thread.spawn(.{}, Waiter.wait, .{&waiter});
    // Not the devtools thread: nothing of DevTools asked for this.
    _ = link.terminate();
    worker_thread.join();
    try std.testing.expect(waiter.aborted);
    try std.testing.expect(relay.holds.closed);
    try std.testing.expectEqual(@as(usize, 0), relay.holds.table.paused.count());

    opened.ending();
    opened.release();
}

test "a hold its fetch drops as its worker closes - before the terminate listener noted the browser sessions' holds - is noted for its browser session: a later decision on it answers ok, whichever thread got there first (F3c2c Q2)" {
    const observer = @import("fetch").network.observer;
    const outbound = @import("outbound.zig");
    const Sink = struct {
        fn post(_: *anyopaque, event: WorkerEvent) void {
            event.drop(std.testing.allocator);
        }
    };
    const Never = struct {
        fn resumed(_: *anyopaque, _: *const observer.Decision) void {
            invariant.fail(@src(), "a hold its fetch dropped is never resumed");
        }
    };
    var sink: u8 = 0;
    const browser_fetch = try fetch_interception.BrowserFetch.create(std.testing.allocator, 0xC0FFEE);
    defer browser_fetch.release();
    const out = try outbound.Outbound.create(std.testing.allocator);
    defer out.release();
    const session_link = try outbound.SessionLink.create(std.testing.allocator, out, "");
    defer session_link.release();
    // The browser session: compared, never dereferenced here.
    var session: u8 = 0;
    fetch_interception.enableBrowser(browser_fetch, &session, session_link, std.testing.allocator, try std.testing.allocator.alloc(fetch_domain.Pattern, 0), false);
    defer fetch_interception.disableBrowser(browser_fetch, &.{}, &.{}, &session);
    const door = try WorkerDoor.create(std.testing.allocator, .{ .context = &sink, .post = Sink.post }, 0xC0FFEE, browser_fetch);
    defer door.release();
    const owner = try runtime.TaskSink.create(std.testing.allocator);
    defer owner.release();
    const link = try html.WorkerLink.create(std.testing.allocator, owner);
    defer link.release();
    const opened = door.htmlDoor().vtable.open(door, .{ .kind = .shared, .script_url = "https://a.test/shared.js", .tab = 0, .parent = 0, .link = link }).?;
    defer {
        opened.ending();
        opened.release();
    }
    const relay: *WorkerRelay = @ptrCast(@alignCast(opened.ptr));

    // Its script's request, held for the browser session as job 5.
    var held: u8 = 0;
    relay.holds.table.lock();
    try std.testing.expect(relay.holds.table.putLocked(relay.allocator, 5, .{
        .interception = .{ .context = &held, .resume_fn = Never.resumed, .request_id = 9, .any_thread = false },
        .holder = &session,
        .hop = 0,
        .response_stage_requested = false,
    }));
    relay.holds.table.unlock();
    // Target.closeTarget: WorkerLink.terminate sets the closing flag first.
    // The worker's thread sees it and cancels its script's fetch - the
    // network lets go of the hold - before the terminate listener runs.
    try std.testing.expect(link.requestClose());
    worker_fetch_observer.observerFor(relay).interception_dropped.?(relay, 9);
    try std.testing.expectEqual(@as(usize, 0), relay.holds.table.paused.count());

    // Chrome answers a later decision on it ok ([ruling cdp2-9] Q2).
    const doors = [_]*WorkerDoor{door};
    switch (fetch_interception.decideBrowser(browser_fetch, &doors, &.{}, &session, "interception-job-5.0", .{ .@"continue" = .{} }, null)) {
        .ok => {},
        .failed => |f| {
            std.debug.print("the decision on the dropped hold answered {d} '{s}', not ok\n", .{ @backingInt(f.code), f.message });
            return error.DecisionNotOk;
        },
    }
}
