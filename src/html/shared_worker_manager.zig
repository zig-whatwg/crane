//! HTML's shared worker manager (§ 10.2.6.4): every shared worker a Browser
//! runs, as a supplement of its scope (runtime.BrowserScope, docs/instances.md
//! rule 2) - "a user agent has an associated shared worker manager". A
//! Browser with no Profile is one user agent: two such Browsers share no
//! shared worker. The Browsers of one Profile share ONE manager - its
//! Profile's (`scope_owner`; lane conc1 B6a-1, [ruling conc1-43]) - so a page
//! of each, of one origin, connects to one worker of one URL and name, as
//! Chrome's SharedWorkerServiceImpl is its StoragePartition's, not a
//! renderer's (content/browser/worker_host/shared_worker_service_impl.h,
//! one per StoragePartitionImpl; Chromium, BSD-3: the design, not the code).
//! Such a worker lives in the Profile (`home`): its memory, its realm's
//! scope and its end are the Profile's, and it outlives the Browser whose
//! page made it while another Browser's page owns it.
//!
//! An entry is one SharedWorkerGlobalScope as the SharedWorker constructor's
//! steps look for it: its constructor storage key, constructor URL and name
//! (the key, step 11.2), its type and credentials (step 11.4), and its owner
//! set (§ 10.2.3, "the worker's lifetime") - the Documents that made or
//! connected to it ("run a worker" step 9, the manager's step 11.5.8). The
//! worker itself runs on a thread of its own (html.WorkerThread); the entry
//! holds its link, through which the manager reads its closing flag and
//! closes it.
//!
//! "Closing orphan workers" ("run a worker" onComplete step 7): a worker's
//! closing flag is set "no sooner than it stops being protected, and no
//! later than it stops being permissible". A shared worker without extended
//! lifetime is protected while it is actively needed - while a Document in
//! its owner set is fully active - and permissible while its owner set is not
//! empty, or has been empty for no more than the between-loads shared worker
//! timeout while some navigable's document is still loading. Crane closes it
//! at the earliest point the spec allows: when its owner set empties (a
//! Document leaves the owner set when it is destroyed - "destroy a document"
//! step 8). The between-loads timeout only widens what is permissible, and
//! the spec says implementations "are not required to keep shared workers
//! alive for that duration"; Chromium does the same (SharedWorkerHost
//! destructs when its last client goes). A worker that is not actively needed
//! and keeps executing may be terminated ("terminate a worker", § 10.2.4) -
//! so the close aborts a script that is running, as Chromium's does.
//!
//! A worker made with extendedLifetime true is "in extended lifetime" while
//! its owner set has been empty for less than the extended lifetime shared
//! worker timeout - and so actively needed and protected: it closes only
//! once that timeout has passed with its owner set still empty
//! (`closeIfStillOrphaned`; the caller arms the timer, on its Browser's
//! window loop).
//!
//! "Suspending workers" ("run a worker" step 8): a worker that is
//! "suspendable" - not actively needed, but permissible - has its script
//! suspended until it stops being suspendable. A shared worker is actively
//! needed while some Document of its owner set is fully active; a Document
//! the back/forward cache keeps is not (it stays in the owner set until it is
//! destroyed). So each owner here carries whether its Document is fully
//! active (`ownerInactive` at the cache's store, `ownerActive` at its
//! restore, a new owner active), and a worker whose owner set holds none
//! that is is suspended - with the workers it owns (WorkerRegistry.
//! markSubtree) - and resumed as soon as one is again. One made with
//! extendedLifetime is still "in extended lifetime" for the extended
//! lifetime shared worker timeout after its last owner stopped being fully
//! active ("in extended lifetime" step 5), so actively needed: it is
//! suspended once that timeout has passed with no owner fully active
//! (`suspendIfStillInactive`; the caller arms the timer). Chrome does the
//! same (SharedWorkerHost::OnClientStateChanged, under kFreezeSharedWorker:
//! Freeze() when no client is active - after kSharedWorkerDestructionDelay
//! for an extended lifetime - and Resume() when one is), and so does Firefox
//! (SharedWorkerManager::UpdateFrozen freezes the worker when every actor is
//! frozen); back-forward-cache/eligibility/shared-worker.html and
//! shared-worker-active-client.window.js pass in Chrome, Firefox and Safari
//! on wpt.fyi.
//!
//! The manager's steps run on its Browser's window thread (SharedWorker is
//! [Exposed=Window]) - a Profile's on the window thread of each of its
//! Browsers; a realm's end on ANY thread asks it to drop that realm from
//! every owner set (a worker realm owns no shared worker, and finds
//! nothing), so a mutex guards the entries. It is never held across a post to
//! a sink or a link's terminate.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const html_core = @import("html_core");
const workers = html_core.workers;
const WorkerLink = @import("worker_link.zig").WorkerLink;
const WorkerRegistry = @import("worker_registry.zig").WorkerRegistry;

pub const SharedWorkerManager = struct {
    /// A Profile's when its Browser shares one (runtime.BrowserScope
    /// .ScopeOwner): every Browser of the Profile connects to the same
    /// workers.
    pub const scope_owner = .profile;

    allocator: Allocator,
    /// Where the workers live when they are no one Browser's: the
    /// Profile's (`Home`, set by Profile.create before any Browser). Null:
    /// a Browser's own manager - each worker lives in its creator's
    /// Browser, its end reaching its creator's loop, its extended lifetime
    /// timed there.
    home: ?Home = null,
    /// Protects `entries` and every entry's `owners`. Never held across a
    /// link's terminate or a post.
    mutex: std.Io.Mutex = .init,
    entries: std.ArrayListUnmanaged(*Entry) = .empty,
    /// The armed timers of extended lifetimes (`ExtendedTimer`) - an
    /// orphan's close and a cached owner set's suspension - under `mutex`:
    /// what `closeOrphansNow` clears.
    extended_timers: std.ArrayListUnmanaged(ExtendedTimer) = .empty,

    /// A Profile's part in its workers (lane conc1 B6a-1): the worker's
    /// realm is the Profile's scope's - its heap, its WorkerRegistry (which
    /// the Profile's end terminates and joins), its stores - and its link's
    /// owner sink is the Profile's thread's loop, which joins it at its end;
    /// an extended lifetime's timeout runs there too. Chrome's
    /// SharedWorkerHost is the browser process's, its lifetime its
    /// StoragePartition's, each client connected from any renderer.
    pub const Home = struct {
        /// The Profile's scope. BORROWED: the Profile outlives its manager.
        scope: *runtime.BrowserScope,
        /// The Profile thread's loop. BORROWED; each link retains it.
        sink: *runtime.TaskSink,
        timers: Timers,
    };

    /// Timers of the home's thread (the Profile thread's: browser
    /// .ProfileThread), from any thread.
    pub const Timers = struct {
        context: *anyopaque,
        /// Run `run(data)` after `ms`, on the home's thread, or `drop(data)`
        /// if it never will. 0: nothing armed (the caller keeps `data`).
        arm: *const fn (context: *anyopaque, ms: u64, run: *const fn (?*anyopaque) void, data: ?*anyopaque, drop: *const fn (?*anyopaque) void) u64,
        /// True only when the timer `id` will never run: its data is the
        /// caller's again.
        cancel: *const fn (context: *anyopaque, id: u64) bool,
    };

    /// What a SharedWorker constructor's steps match a worker against.
    /// Every slice BORROWED.
    pub const Key = struct {
        /// The constructor storage key: "obtain a storage key for
        /// non-storage purposes" given the outside settings - its origin,
        /// serialized (Crane partitions no storage).
        storage_key: []const u8,
        /// The constructor URL, serialized.
        url: []const u8,
        /// options["name"].
        name: []const u8,
    };

    /// HTML's extended lifetime shared worker timeout: "how long the user
    /// agent allows shared workers which the web developer has requested be
    /// given an extended lifetime, to survive and perform work after all of
    /// their owners have disappeared" - implementation-defined, "anywhere
    /// from 10 seconds to 5 minutes"; the lower end, so an orphan of a test
    /// page does not outlive the next ones by long.
    pub const extended_lifetime_timeout_ms: u64 = 10_000;

    /// A worker whose owner set emptied with an extended lifetime: closed
    /// once the timeout passes, unless an owner joined since (`epoch`).
    pub const Orphan = struct {
        /// A reference, the caller's to release.
        link: *WorkerLink,
        epoch: u64,
    };

    /// A timer an extended lifetime armed on its owner's loop (or the home's
    /// thread), noted here
    /// (`noteExtendedTimer`) so that closing the worker before it fires
    /// clears it (`closeOrphansNow`): the worker host's ExtendedOrphan - its
    /// owner set emptied, it closes when the timeout passes - and its
    /// ExtendedInactive - its every owner went into the back/forward cache,
    /// it is suspended when the timeout passes ("in extended lifetime" step
    /// 5; lane smallrt1 added it: closed with its owners evicted, the worker
    /// left that timer armed for its 10 s).
    pub const ExtendedTimer = struct {
        /// The worker's link, BORROWED: the timer's record holds a
        /// reference until it is freed.
        link: *WorkerLink,
        /// Where the timer is armed - the ending owner realm's loop (its
        /// Browser's window loop), or the home's thread - and its id there.
        armed_on: ArmedOn,
        id: u64,
        /// The timer's record, which clearing the timer hands back: `free`
        /// frees it and releases its link reference.
        record: *anyopaque,
        free: *const fn (record: ?*anyopaque) void,
    };

    /// Where an extended lifetime's timer is armed (`ExtendedTimer`).
    pub const ArmedOn = union(enum) {
        /// The ending owner realm's loop: a Browser with no Profile. Its
        /// thread only.
        loop: runtime.TimerInterface,
        /// The home's thread: any thread.
        home: Timers,

        /// Clear the timer `id`: true only when it will never fire (its
        /// record is the caller's again).
        pub fn clear(self: ArmedOn, id: u64) bool {
            return switch (self) {
                .loop => |timer| timer.clearTimeout(id),
                .home => |timers| timers.cancel(timers.context, id),
            };
        }
    };

    /// One SharedWorkerGlobalScope the manager knows.
    pub const Entry = struct {
        /// The key, OWNED.
        storage_key: []u8,
        url: []u8,
        name: []u8,
        worker_type: workers.WorkerType,
        credentials: workers.RequestCredentials,
        /// The global scope's extended lifetime: options["extendedLifetime"].
        extended_lifetime: bool = false,
        /// Bumped whenever the owner set empties: an extended lifetime's
        /// timer armed for an earlier emptying finds another epoch.
        orphan_epoch: u64 = 0,
        /// The worker's link (a reference): its closing flag, its sink, its
        /// termination.
        link: *WorkerLink,
        /// The worker's start, opaque to the manager: what a `connect` posted
        /// to the worker's loop finds there (the worker host's thread host).
        /// Dereferenced only on the worker's thread, by tasks of its loop.
        host: *anyopaque,
        /// The owner set: the realms of the Documents that own the worker,
        /// each once, with whether each Document is fully active.
        owners: std.ArrayListUnmanaged(Owner) = .empty,
        /// Bumped whenever its owner set stops holding a fully active
        /// Document, or holds one again: a suspension timer armed for an
        /// extended lifetime (`suspendIfStillInactive`) finds another epoch.
        inactive_epoch: u64 = 0,

        fn matches(self: *const Entry, key: Key) bool {
            return std.mem.eql(u8, self.storage_key, key.storage_key) and
                std.mem.eql(u8, self.url, key.url) and
                std.mem.eql(u8, self.name, key.name);
        }

        fn indexOfOwner(self: *const Entry, owner: *const anyopaque) ?usize {
            for (self.owners.items, 0..) |item, index| {
                if (item.realm == owner) return index;
            }
            return null;
        }

        fn hasOwner(self: *const Entry, owner: *const anyopaque) bool {
            return self.indexOfOwner(owner) != null;
        }

        /// "Actively needed" from its owners (HTML 10.2.3 step 2): an
        /// owner set with a fully active Document.
        fn hasActiveOwner(self: *const Entry) bool {
            for (self.owners.items) |item| {
                if (item.active) return true;
            }
            return false;
        }
    };

    /// One Document of an owner set: its realm - compared, never
    /// dereferenced - and whether it is fully active (false while the
    /// back/forward cache keeps it).
    pub const Owner = struct {
        realm: *const anyopaque,
        active: bool = true,
        /// The owner's Browser - its scope and its window loop's sink -
        /// where a lock contention dooms and evicts the owner's page
        /// (`doomForLockContention`): the Browsers of a Profile share a
        /// manager, each its own back/forward cache. The sink is a
        /// reference while the owner is in the set; the scope is the
        /// Browser's, whose end removes its owners first
        /// (`removeOwnersIn`). Null for an owner given without them (a unit
        /// test's): the caller's.
        scope: ?*runtime.BrowserScope = null,
        sink: ?*runtime.TaskSink = null,

        /// The set's copy: its sink retained.
        fn held(self: Owner) Owner {
            if (self.sink) |sink| _ = sink.retain();
            return self;
        }

        /// It leaves the set.
        fn leave(self: Owner) void {
            if (self.sink) |sink| sink.release();
        }
    };

    /// A shared worker in extended lifetime whose owners are all cached: it
    /// is suspended once the extended lifetime shared worker timeout passes
    /// unless an owner is fully active again by then (`epoch`). The link is a
    /// reference, the caller's to release.
    pub const Inactive = struct {
        link: *WorkerLink,
        epoch: u64,
    };

    pub fn init(allocator: Allocator) SharedWorkerManager {
        return .{ .allocator = allocator };
    }

    /// The scope's end, after every worker thread was joined: an entry still
    /// here is let go.
    pub fn deinit(self: *SharedWorkerManager) void {
        for (self.entries.items) |entry| self.destroyEntry(entry);
        self.entries.deinit(self.allocator);
        // Each timer's record was dropped with its loop, which forgot it.
        self.extended_timers.deinit(self.allocator);
    }

    /// The manager of the Browser `realm` belongs to; null for a realm with
    /// none (a test realm).
    pub fn of(realm: runtime.Context) ?*SharedWorkerManager {
        const scope = realm.browser_scope orelse return null;
        return scope.of(SharedWorkerManager) catch null;
    }

    /// The manager of `realm`'s Browser if one was made; never makes one.
    pub fn existingOf(realm: runtime.Context) ?*SharedWorkerManager {
        const scope = realm.browser_scope orelse return null;
        return scope.existing(SharedWorkerManager);
    }

    /// What a constructor asks for beyond the key: options["type"],
    /// ["credentials"] and ["extendedLifetime"] (step 11.4).
    pub const Options = struct {
        worker_type: workers.WorkerType,
        credentials: workers.RequestCredentials,
        extended_lifetime: bool = false,
    };

    /// The SharedWorker constructor's steps 11.1-11.2: the worker whose
    /// constructor storage key, constructor URL and name are `key`'s and
    /// whose closing flag is false - and, when there is one, `owner` joins
    /// its owner set (step 11.5.8). Step 11.4 is checked here too, through
    /// `options`: a mismatch is no owner. The worker's link (retained - the
    /// caller releases it), its thread host and whether its type,
    /// credentials and extended lifetime matched; null when no worker
    /// matches.
    pub fn connect(self: *SharedWorkerManager, key: Key, options: Options, owner: Owner) Allocator.Error!?Found {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        const entry = self.findRunning(key) orelse return null;
        const matched = entry.worker_type == options.worker_type and
            entry.credentials == options.credentials and
            entry.extended_lifetime == options.extended_lifetime;
        var resumes = false;
        if (matched) {
            // The constructor runs in a fully active Document: the worker is
            // actively needed again if its owners were all cached.
            resumes = !entry.hasActiveOwner();
            if (entry.indexOfOwner(owner.realm)) |index| {
                entry.owners.items[index].active = true;
            } else {
                try entry.owners.ensureUnusedCapacity(self.allocator, 1);
                entry.owners.appendAssumeCapacity(owner.held());
            }
            if (resumes) entry.inactive_epoch +%= 1;
        }
        return .{ .link = entry.link.retain(), .host = entry.host, .matched = matched, .resumes = resumes };
    }

    pub const Found = struct {
        link: *WorkerLink,
        host: *anyopaque,
        matched: bool,
        /// The worker's owner set had no fully active Document before this
        /// owner joined: it was suspended (or about to be), and the caller
        /// resumes it - with the workers it owns - before it connects.
        resumes: bool = false,
    };

    /// "Run a worker" for a shared worker, the manager's part: the new
    /// worker's entry, its owner set `owner` alone (step 9). Takes a
    /// reference to `link`. From now on a constructor with the same key
    /// finds it.
    pub fn add(
        self: *SharedWorkerManager,
        key: Key,
        options: Options,
        link: *WorkerLink,
        host: *anyopaque,
        owner: Owner,
    ) Allocator.Error!void {
        const entry = try self.allocator.create(Entry);
        errdefer self.allocator.destroy(entry);
        const storage_key = try self.allocator.dupe(u8, key.storage_key);
        errdefer self.allocator.free(storage_key);
        const url = try self.allocator.dupe(u8, key.url);
        errdefer self.allocator.free(url);
        const name = try self.allocator.dupe(u8, key.name);
        errdefer self.allocator.free(name);
        entry.* = .{
            .storage_key = storage_key,
            .url = url,
            .name = name,
            .worker_type = options.worker_type,
            .credentials = options.credentials,
            .extended_lifetime = options.extended_lifetime,
            .link = link,
            .host = host,
        };
        errdefer entry.owners.deinit(self.allocator);
        try entry.owners.ensureUnusedCapacity(self.allocator, 1);

        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        try self.entries.append(self.allocator, entry);
        entry.owners.appendAssumeCapacity(owner.held());
        _ = link.retain();
    }

    /// The worker whose link is `link` has ended (its thread is joined):
    /// forget it.
    pub fn remove(self: *SharedWorkerManager, link: *WorkerLink) void {
        const entry = blk: {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            for (self.entries.items, 0..) |entry, i| {
                if (entry.link == link) break :blk self.entries.swapRemove(i);
            }
            return;
        };
        self.destroyEntry(entry);
    }

    /// "Destroy a document" step 8 for the Document whose realm is `owner`:
    /// it leaves every owner set it is in, and each worker whose owner set
    /// it empties is closed (see the file's header: closing orphan workers) -
    /// now, or, for a worker with an extended lifetime, once the timeout has
    /// passed: those are appended to `extended` (each link retained) for the
    /// caller to arm (`closeIfStillOrphaned` when it fires); with no list,
    /// or no room in it, they are closed now. How many workers were closed
    /// now.
    ///
    /// A worker it leaves with owners none of which is fully active - the
    /// last one shown went, the others are cached - is suspendable now:
    /// suspended (`Transitions`, with `registry`'s nested workers).
    pub fn removeOwner(self: *SharedWorkerManager, owner: *const anyopaque, extended: ?*std.ArrayListUnmanaged(Orphan), transitions: ?*Transitions) usize {
        var orphans: std.ArrayListUnmanaged(*WorkerLink) = .empty;
        defer orphans.deinit(self.allocator);
        {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            for (self.entries.items) |entry| {
                const index = entry.indexOfOwner(owner) orelse continue;
                const was_active = entry.hasActiveOwner();
                entry.owners.swapRemove(index).leave();
                if (entry.owners.items.len != 0) {
                    if (was_active and !entry.hasActiveOwner()) self.becameInactive(entry, transitions);
                    continue;
                }
                // Freed when the owner set empties, as every container here.
                // A suspended worker stays suspended until it closes: Chrome,
                // the one engine shipping extendedLifetime, keeps a frozen
                // worker frozen when its last client goes
                // (SharedWorkerHost::OnClientConnectionLost re-evaluates the
                // freeze only while clients remain).
                entry.owners.clearAndFree(self.allocator);
                entry.orphan_epoch +%= 1;
                if (entry.extended_lifetime) {
                    if (extended) |list| {
                        if (list.append(self.allocator, .{ .link = entry.link.retain(), .epoch = entry.orphan_epoch })) |_| {
                            continue;
                        } else |_| entry.link.release();
                    }
                }
                // No memory to note it: close it under the lock (a link's
                // terminate takes only its own lock, which no path holds
                // while taking this one).
                orphans.append(self.allocator, entry.link.retain()) catch {
                    _ = entry.link.terminate();
                    entry.link.release();
                };
            }
        }
        for (orphans.items) |link| {
            _ = link.terminate();
            link.release();
        }
        return orphans.items.len;
    }

    // ------------------------------------------------------------------------
    // Suspending workers (see the file's header)
    // ------------------------------------------------------------------------

    /// What a change to owners' activity asks of the caller, done outside
    /// the manager's lock: workers to suspend and to resume - each with the
    /// workers it owns (WorkerRegistry.markSubtree) - and the extended
    /// lifetime workers whose suspension waits for the timeout (the caller
    /// arms `suspendIfStillInactive`). Every link retained; `apply` then
    /// `deinit`.
    pub const Transitions = struct {
        allocator: Allocator,
        suspend_now: std.ArrayListUnmanaged(*WorkerLink) = .empty,
        resume_now: std.ArrayListUnmanaged(*WorkerLink) = .empty,
        /// Null: an extended lifetime worker is suspended now too (a caller
        /// with no timer to arm).
        delayed: ?std.ArrayListUnmanaged(Inactive) = null,

        pub fn init(allocator: Allocator, with_delays: bool) Transitions {
            return .{ .allocator = allocator, .delayed = if (with_delays) .empty else null };
        }

        /// Suspend and resume the links (and their nested workers, when
        /// `registry` knows them). The delayed ones are the caller's.
        pub fn apply(self: *Transitions, registry: ?*WorkerRegistry) void {
            for (self.suspend_now.items) |link| {
                if (registry) |r| _ = r.markSubtree(link, true) else _ = link.suspendExecution();
            }
            for (self.resume_now.items) |link| {
                if (registry) |r| _ = r.markSubtree(link, false) else _ = link.resumeFromSuspension();
            }
        }

        pub fn deinit(self: *Transitions) void {
            for (self.suspend_now.items) |link| link.release();
            for (self.resume_now.items) |link| link.release();
            self.suspend_now.deinit(self.allocator);
            self.resume_now.deinit(self.allocator);
            if (self.delayed) |*list| {
                for (list.items) |item| item.link.release();
                list.deinit(self.allocator);
            }
        }

        /// Under the manager's lock: `link` is to be suspended now. With no
        /// memory to note it, it is suspended here - the link alone (its
        /// flag; no registry lock is taken under the manager's).
        fn suspendLink(self: *Transitions, link: *WorkerLink) void {
            self.suspend_now.append(self.allocator, link.retain()) catch {
                link.release();
                _ = link.suspendExecution();
            };
        }

        fn resumeLink(self: *Transitions, link: *WorkerLink) void {
            self.resume_now.append(self.allocator, link.retain()) catch {
                link.release();
                _ = link.resumeFromSuspension();
            };
        }
    };

    /// The Document whose realm is `owner` is no longer fully active - the
    /// back/forward cache keeps it (its unload's store step): in each owner
    /// set it is in, it stops counting, and a worker left with no fully
    /// active owner is suspendable.
    pub fn ownerInactive(self: *SharedWorkerManager, owner: *const anyopaque, transitions: *Transitions) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.entries.items) |entry| {
            const index = entry.indexOfOwner(owner) orelse continue;
            if (!entry.owners.items[index].active) continue;
            entry.owners.items[index].active = false;
            if (!entry.hasActiveOwner()) self.becameInactive(entry, transitions);
        }
    }

    /// The Document whose realm is `owner` is fully active again (the
    /// back/forward cache restored it): each worker it owns is actively
    /// needed again, and resumes if it was suspended.
    pub fn ownerActive(self: *SharedWorkerManager, owner: *const anyopaque, transitions: *Transitions) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.entries.items) |entry| {
            const index = entry.indexOfOwner(owner) orelse continue;
            if (entry.owners.items[index].active) continue;
            const had_active = entry.hasActiveOwner();
            entry.owners.items[index].active = true;
            if (had_active) continue;
            entry.inactive_epoch +%= 1;
            transitions.resumeLink(entry.link);
        }
    }

    /// Under the lock: `entry`'s owner set, not empty, just lost its last
    /// fully active Document. Suspended now - or, in extended lifetime, once
    /// the timeout passes (`suspendIfStillInactive`).
    fn becameInactive(self: *SharedWorkerManager, entry: *Entry, transitions: ?*Transitions) void {
        _ = self;
        entry.inactive_epoch +%= 1;
        const list = transitions orelse {
            _ = entry.link.suspendExecution();
            return;
        };
        if (entry.extended_lifetime) {
            if (list.delayed) |*delayed| {
                if (delayed.append(list.allocator, .{ .link = entry.link.retain(), .epoch = entry.inactive_epoch })) |_| {
                    return;
                } else |_| entry.link.release();
            }
        }
        list.suspendLink(entry.link);
    }

    /// The extended lifetime shared worker timeout has passed since the
    /// worker whose link is `link` lost its last fully active owner (its
    /// `epoch`): suspended now - with its nested workers, through `registry`
    /// - if none of its owners is fully active again and it still has
    /// owners (an emptied owner set closes it instead). Whether it was.
    pub fn suspendIfStillInactive(self: *SharedWorkerManager, link: *WorkerLink, epoch: u64, registry: ?*WorkerRegistry) bool {
        const still = blk: {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            for (self.entries.items) |entry| {
                if (entry.link != link) continue;
                break :blk entry.owners.items.len != 0 and !entry.hasActiveOwner() and entry.inactive_epoch == epoch;
            }
            break :blk false;
        };
        if (!still) return false;
        if (registry) |r| _ = r.markSubtree(link, true) else _ = link.suspendExecution();
        return true;
    }

    /// Whether the worker whose link is `link` has a fully active Document
    /// in its owner set.
    pub fn hasActiveOwnerOf(self: *SharedWorkerManager, link: *const WorkerLink) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.entries.items) |entry| {
            if (entry.link == link) return entry.hasActiveOwner();
        }
        return false;
    }

    /// What `doomForLockContention` found.
    pub const Doom = union(enum) {
        /// `link` is no shared worker's here.
        not_shared,
        /// An owner's Document is fully active, or an owner's page is not one
        /// the cache can doom (being restored): the worker is kept.
        kept,
        /// Every owner's page is doomed and the worker is closing: the owner
        /// realms, one group per owner Browser (`DoomedPages.freeAll`),
        /// OWNED by the `allocator` passed.
        doomed: []DoomedPages,
    };

    /// The doomed pages of one Browser's owners (`Doom.doomed`): that
    /// Browser's cache evicts them, from a task of its window loop.
    pub const DoomedPages = struct {
        /// The owners' Browser and its window loop's sink - a reference -
        /// or null for owners given without them (a unit test's): the
        /// caller's.
        scope: ?*runtime.BrowserScope,
        sink: ?*runtime.TaskSink,
        /// Compared only. OWNED.
        realms: []*const anyopaque,

        pub fn freeAll(groups: []DoomedPages, allocator: Allocator) void {
            for (groups) |group| group.free(allocator);
            allocator.free(groups);
        }

        fn free(self: DoomedPages, allocator: Allocator) void {
            if (self.sink) |sink| sink.release();
            allocator.free(self.realms);
        }
    };

    /// Lock contention for a lock the shared worker whose link is `link`
    /// holds (Chrome's SharedWorkerHost::OnLockContention: nothing while a
    /// client is active; otherwise every client - each one cached - is
    /// evicted, and with them goes the worker). Under the lock: when no
    /// Document of its owner set is fully active, `doom` dooms every owner's
    /// kept page - each Browser's in its own cache (dom.bfcache.doomRealms,
    /// all or none of that Browser's), the Browsers of a Profile one after
    /// the other - and the worker's closing flag is set, so no SharedWorker
    /// constructor matches it any more - a page connecting meanwhile starts
    /// a new worker instead of resuming one whose lock was broken. The
    /// caller wakes it (its termination) and evicts the pages. Any thread.
    /// The same steps end a suspended shared worker whose held tasks passed
    /// its hold budget (GitHub #633; worker_host `evictOwnerPages`, saying
    /// "masked"): its pages could not be shown again without replaying them.
    ///
    /// A Browser whose cache refuses (a page of it is being restored) keeps
    /// the worker; the pages another Browser doomed before it stay doomed,
    /// never shown again - Chrome evicts every cached client before it
    /// answers, whatever the others do.
    pub fn doomForLockContention(
        self: *SharedWorkerManager,
        link: *WorkerLink,
        allocator: Allocator,
        context: *anyopaque,
        doom: *const fn (context: *anyopaque, scope: ?*runtime.BrowserScope, realms: []const *const anyopaque) bool,
    ) Doom {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        const entry = for (self.entries.items) |entry| {
            if (entry.link == link) break entry;
        } else return .not_shared;
        if (entry.owners.items.len == 0 or entry.hasActiveOwner()) return .kept;
        const groups = groupByBrowser(entry, allocator) catch return .kept;
        for (groups) |group| {
            if (doom(context, group.scope, group.realms)) continue;
            DoomedPages.freeAll(groups, allocator);
            return .kept;
        }
        _ = entry.link.requestClose();
        return .{ .doomed = groups };
    }

    /// `entry`'s owners, one group per Browser, in the order each Browser
    /// first appears. Under the lock.
    fn groupByBrowser(entry: *const Entry, allocator: Allocator) Allocator.Error![]DoomedPages {
        var groups: std.ArrayListUnmanaged(DoomedPages) = .empty;
        errdefer {
            for (groups.items) |group| group.free(allocator);
            groups.deinit(allocator);
        }
        const owners = entry.owners.items;
        for (owners, 0..) |owner, index| {
            const grouped = for (owners[0..index]) |earlier| {
                if (earlier.scope == owner.scope) break true;
            } else false;
            if (grouped) continue;
            var in_group: usize = 0;
            for (owners[index..]) |other| {
                if (other.scope == owner.scope) in_group += 1;
            }
            const realms = try allocator.alloc(*const anyopaque, in_group);
            var filled: usize = 0;
            for (owners[index..]) |other| {
                if (other.scope != owner.scope) continue;
                realms[filled] = other.realm;
                filled += 1;
            }
            groups.append(allocator, .{ .scope = owner.scope, .sink = if (owner.sink) |sink| sink.retain() else null, .realms = realms }) catch |err| {
                if (owner.sink) |sink| sink.release();
                allocator.free(realms);
                return err;
            };
        }
        return groups.toOwnedSlice(allocator);
    }

    /// A Browser of the Profile is ending (Browser.deinit, after its pages
    /// and before its loop): every owner of its - `scope` - leaves every
    /// owner set, and a worker whose owner set this empties is closed now.
    /// Each of its Documents left already at its realm's end ("destroy a
    /// document" step 8, `removeOwner`); this makes sure no set keeps the
    /// scope and the sink of a Browser that is gone. How many owners left.
    pub fn removeOwnersIn(self: *SharedWorkerManager, scope: *runtime.BrowserScope) usize {
        var orphans: std.ArrayListUnmanaged(*WorkerLink) = .empty;
        defer orphans.deinit(self.allocator);
        var removed: usize = 0;
        {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            for (self.entries.items) |entry| {
                const was_active = entry.hasActiveOwner();
                var index: usize = entry.owners.items.len;
                var left: usize = 0;
                while (index > 0) {
                    index -= 1;
                    if (entry.owners.items[index].scope != scope) continue;
                    entry.owners.swapRemove(index).leave();
                    left += 1;
                }
                if (left == 0) continue;
                removed += left;
                if (entry.owners.items.len != 0) {
                    if (was_active and !entry.hasActiveOwner()) self.becameInactive(entry, null);
                    continue;
                }
                entry.owners.clearAndFree(self.allocator);
                entry.orphan_epoch +%= 1;
                orphans.append(self.allocator, entry.link.retain()) catch {
                    _ = entry.link.terminate();
                    entry.link.release();
                };
            }
        }
        for (orphans.items) |link| {
            _ = link.terminate();
            link.release();
        }
        return removed;
    }

    /// Note a timer an extended lifetime armed (the worker host's
    /// ExtendedOrphan.arm and ExtendedInactive.arm), for `closeOrphansNow`.
    /// Unnoted when there is no memory for it: the timer then simply fires.
    pub fn noteExtendedTimer(self: *SharedWorkerManager, timer: ExtendedTimer) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.extended_timers.append(self.allocator, timer) catch {};
    }

    /// The timer whose record is `record` fired, or was dropped with its
    /// loop: no longer armed.
    pub fn forgetExtendedTimer(self: *SharedWorkerManager, record: *const anyopaque) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.extended_timers.items, 0..) |timer, index| {
            if (timer.record != record) continue;
            _ = self.extended_timers.swapRemove(index);
            return;
        }
    }

    /// Close every worker whose owner set is empty now - one in its
    /// extended lifetime too, before its timers fire, which are cleared
    /// (their records freed): the orphan's close and the suspension armed
    /// while its owners were cached - and say how many. Its epoch moves on, so nothing
    /// armed for the emptying that made it an orphan closes it again.
    ///
    /// TEST HARNESS ONLY - the WPT runner's bug-finding settle (tests/
    /// wpt_runner/wpt_browser.zig settleForHandleGate) ends a closed page's
    /// shared workers before it reads V8's live handles, as Chromium's
    /// web-test harness, test-only code too, terminates every shared worker
    /// before its leak detector counts: content/web_test/browser/
    /// web_test_control_host.cc OnTestFinished -> TerminateAllSharedWorkers
    /// (content/test/storage_partition_test_helpers.cc) ->
    /// TestSharedWorkerServiceImpl::TerminateAllWorkers (chromium/src
    /// 1fc0d8a8496083c28bf3116fba4600c14226591d). At that point every
    /// shared worker of the Browser is an orphan: its page is gone. No
    /// production step calls it.
    pub fn closeOrphansNow(self: *SharedWorkerManager) usize {
        var closing: std.ArrayListUnmanaged(*WorkerLink) = .empty;
        defer closing.deinit(self.allocator);
        var timers: std.ArrayListUnmanaged(ExtendedTimer) = .empty;
        defer timers.deinit(self.allocator);
        {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            closing.ensureTotalCapacity(self.allocator, self.entries.items.len) catch return 0;
            timers.ensureTotalCapacity(self.allocator, self.extended_timers.items.len) catch return 0;
            for (self.entries.items) |entry| {
                if (entry.owners.items.len != 0) continue;
                entry.orphan_epoch +%= 1;
                closing.appendAssumeCapacity(entry.link.retain());
            }
            var index: usize = 0;
            while (index < self.extended_timers.items.len) {
                const timer = self.extended_timers.items[index];
                const closes = for (closing.items) |link| {
                    if (link == timer.link) break true;
                } else false;
                if (!closes) {
                    index += 1;
                    continue;
                }
                timers.appendAssumeCapacity(self.extended_timers.swapRemove(index));
            }
        }
        // Outside the lock: clearing hands each record back, and its free
        // releases a link reference.
        for (timers.items) |timer| {
            if (timer.armed_on.clear(timer.id)) timer.free(timer.record);
        }
        for (closing.items) |link| {
            _ = link.terminate();
            link.release();
        }
        return closing.items.len;
    }

    /// The extended lifetime shared worker timeout has passed since the owner
    /// set of the worker whose link is `link` emptied (its `epoch`): closed
    /// now if its owner set is still empty - no Document connected since.
    /// Whether it was.
    pub fn closeIfStillOrphaned(self: *SharedWorkerManager, link: *WorkerLink, epoch: u64) bool {
        const orphaned = blk: {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            for (self.entries.items) |entry| {
                if (entry.link != link) continue;
                break :blk entry.owners.items.len == 0 and entry.orphan_epoch == epoch;
            }
            break :blk false;
        };
        if (orphaned) _ = link.terminate();
        return orphaned;
    }

    /// Whether `owner` - a Document's realm - is in the owner set of a
    /// shared worker. A snapshot: the set may change as soon as the lock
    /// drops.
    pub fn hasOwner(self: *SharedWorkerManager, owner: *const anyopaque) bool {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.entries.items) |entry| {
            if (entry.hasOwner(owner)) return true;
        }
        return false;
    }

    /// How many workers the manager knows (closing ones included).
    pub fn count(self: *SharedWorkerManager) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        return self.entries.items.len;
    }

    /// How many owners the worker whose link is `link` has.
    pub fn ownerCount(self: *SharedWorkerManager, link: *WorkerLink) usize {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.entries.items) |entry| {
            if (entry.link == link) return entry.owners.items.len;
        }
        return 0;
    }

    /// Step 11.2's match: same key, closing flag false. Under the lock.
    fn findRunning(self: *SharedWorkerManager, key: Key) ?*Entry {
        for (self.entries.items) |entry| {
            if (!entry.link.runsTasks()) continue;
            if (entry.matches(key)) return entry;
        }
        return null;
    }

    fn destroyEntry(self: *SharedWorkerManager, entry: *Entry) void {
        entry.link.release();
        for (entry.owners.items) |owner| owner.leave();
        entry.owners.deinit(self.allocator);
        self.allocator.free(entry.storage_key);
        self.allocator.free(entry.url);
        self.allocator.free(entry.name);
        self.allocator.destroy(entry);
    }
};
