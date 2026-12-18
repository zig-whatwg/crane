//! A Browser's back/forward cache (HTML 7.4.1, the "bfcache" note; lane
//! bfcache-b, tmp/plans/bfcache-design.md phase B): the pages a top-level
//! traversable's navigations left that its unload kept, for a traversal back
//! to their session history entries to show again without a fetch.
//!
//! Per Browser - a supplement of its scope - never per process: two Browsers
//! on two threads each keep their own pages. A page is kept as it was left:
//! its Document, its Window and its realm, never detached (its global stays
//! attached to its own WindowProxy), its timers suspended and its tasks
//! waiting in their group on the Browser's event loop. How many, and for how
//! long, is the Browser's configuration: `back_forward_cache_size` (8,
//! Firefox's desktop cap - see `default_size`) and
//! `back_forward_cache_ttl_seconds` (600, Blink's
//! BackForwardCacheImpl::GetTimeToLiveInBackForwardCache). The oldest page
//! leaves first.
//!
//! Phase B keeps only pages of a top-level traversable Crane made (a
//! window.open() popup); the host's own page is never unloaded by a
//! navigation (Browser.navigate replaces its Context), so it is never kept -
//! whether it should be, as an embedder would want, is a later phase's
//! question (the design doc).
//!
//! Leaving the cache - by size, by age, because something was delivered to
//! the page that it cannot answer, because its traversable closed, or because
//! the page that opened it ends - is "eviction": the navigation code's steps
//! (dom.bfcache.PageSteps.evict) destroy the document and end its realm. It
//! runs from a task of the Browser's loop, never inside the collector, and
//! never after the loop: Browser.deinit and Browser.navigate evict every page
//! before the page that opened them ends - the realms are children of the
//! opener's realm, which would end them otherwise - and before the loop goes
//! (the lesson "A step deferred to a loop dies with the loop").
//!
//! Every eviction a traversal could come back to says why (GitHub #592,
//! [ruling nrr1-1]): the step that decides it records its reason - for the
//! document of the page it concerns - before the eviction's task runs, into
//! the not restored reasons of the page's own session history entry
//! (`recordReason`, dom.bfcache.PageSteps.record_reason), so the document a
//! traversal loads in its place reports it. The first reason wins.
//!
//! Memory pressure gives pages back (GitHub #590, [ruling bfm1-1]): the
//! cache keeps the Browser's last memory-pressure level - the platform's
//! `memory_pressure` event, or an embedder's or a remote end's
//! (Browser.notifyMemoryPressure) - and holds itself below a cap while the
//! level lasts (`pressureChanged`, `moderate_pressure_size`).
//!
//! This module installs dom.bfcache's Cache (`installHooks`, at process
//! start); the navigation code reaches it only through dom.bfcache.
const std = @import("std");
const invariant = @import("invariant");
const Allocator = std.mem.Allocator;
const platform = @import("platform");
const runtime = @import("runtime");
const dom = @import("dom");
const EventLoop = @import("event_loop.zig").EventLoop;

const KeptPage = dom.bfcache.KeptPage;
const Reason = dom.bfcache.Reason;

/// The default number of pages a Browser keeps (BrowserConfig): 8, for the
/// whole Browser - Firefox's desktop behaviour (lane nav2 batch 6, the
/// integrator's ruling, 2026-10-30). HTML leaves the cache to the user agent,
/// so this is golden rule 2 mechanism by mechanism:
/// - scope: one cache for the whole Browser, as Firefox
///   (nsSHistory::GloballyEvictDocumentViewers over every session history,
///   browser.sessionhistory.max_total_viewers) and WebKit (one
///   WebBackForwardCache per process pool) keep it; Chrome keeps one per tab
///   (BackForwardCacheImpl is made per WebContents,
///   content/browser/back_forward_cache/back_forward_cache_impl.h: "the
///   maximum number of entries the BackForwardCache can hold per tab");
/// - capacity: enough for several popups' pages at once, as Chrome (6 per
///   tab: back_forward_cache_impl.cc kBackForwardCacheSize "cache_size" 6)
///   and Firefox (nsSHistory::CalcMaxTotalViewers: "caps the max at 8", 8
///   from 1 GB of RAM) do; WebKit keeps 2 (Source/WebKit/Shared/
///   CacheModel.cpp, PrimaryWebBrowser: backForwardCacheCapacity = 2 from
///   512 MB), the default here until then.
/// With 2, fetch/fetch-later/send-on-deactivate.https.window.js lost about
/// half of its three BFCache subtests on every run: they run in parallel,
/// each in a noopener popup, so up to six pages are kept at once, and an
/// evicted page reloaded fresh on history.back() (crane/
/// nav2b6-bfcache-three-popups.window.js).
/// Not modelled: Firefox's per-tab window (nsSHistory::VIEWER_WINDOW, 3) -
/// it evicts a tab's pages more than 3 entries from its current one.
pub const default_size: usize = 8;
/// The default time a page stays in the cache, in seconds (BrowserConfig).
pub const default_ttl_seconds: u64 = 600;

/// How many pages a Browser keeps while its memory pressure is at the
/// platform's `warning` level (Chrome's moderate): 3, or its configured size
/// when that is smaller. At `critical` it keeps none; at `normal`, its size.
/// HTML leaves the cache to the user agent; golden rule 2, [ruling bfm1-1],
/// read 2026-12-17:
/// - Chrome holds its cache at a pressure target while the level lasts:
///   moderate 3 for a visible tab and 1 for a hidden one, critical 0, pruned
///   when the level changes and lifted when it drops (chromium 4548f8fffaaf,
///   content/browser/back_forward_cache/back_forward_cache_impl.cc
///   GetConfiguredPressureLimit, GetTargetCacheSize, OnReleaseMemory;
///   stateful memory pressure, base/memory_coordinator/
///   memory_coordinator_features.cc kStatefulMemoryPressure, on by default
///   on Windows, macOS and Linux). Memory.simulatePressureNotification sets
///   that level too (base/memory_coordinator/memory_pressure_source.cc).
/// - WebKit empties its cache at critical pressure and keeps nothing while
///   it lasts (WebKit a1929a7c61ef, Source/WebCore/page/MemoryRelease.cpp
///   releaseCriticalMemory: pruneToSizeNow(0); Source/WebCore/history/
///   BackForwardCache.cpp canCache: not while isUnderMemoryPressure(),
///   which Source/WTF/wtf/MemoryPressureHandler.h makes critical only); a
///   warning prunes nothing.
/// - Firefox evicts every cached page at each low-memory notification
///   (firefox cd555a874a30, docshell/shistory/nsSHistory.cpp
///   nsSHistoryObserver::Observe "memory-pressure" ->
///   GloballyEvictAllDocumentViewers), which it sends at critical pressure
///   and again at every polling interval while it lasts
///   (xpcom/base/AvailableMemoryWatcherMac.cpp); a warning prunes nothing.
/// All three keep the cache down while critical pressure lasts, so Crane
/// keeps the level as state rather than pruning once: the platform's
/// observers post a level only when it changes, and a single prune would
/// let the cache fill again under the same pressure. At a warning only
/// Chrome prunes; Crane does too (GitHub #590), to Chrome's figure for a
/// visible tab - a headless Crane's tabs are visible, and its cache is one
/// per Browser, so 3 for the Browser is at most what Chrome keeps for one
/// visible tab (and the reach of Firefox's per-tab VIEWER_WINDOW, 3 entries
/// around the current one).
pub const moderate_pressure_size: usize = 3;

/// A Browser's cache: a supplement of its scope (runtime.BrowserScope.of).
pub const BackForwardCache = struct {
    allocator: Allocator,
    /// How many pages it keeps; 0 keeps none.
    size: usize = default_size,
    /// The Browser's memory-pressure level, as last heard
    /// (`pressureChanged`): while it is above normal the cache keeps fewer
    /// pages than `size` (`effectiveSize`).
    pressure: platform.MemoryPressureLevel = .normal,
    /// How long a page stays, in milliseconds.
    ttl_ms: u64 = default_ttl_seconds * std.time.ms_per_s,
    /// The pages, oldest first.
    entries: std.ArrayListUnmanaged(Entry) = .empty,
    /// The Browser's event loop, which the pages' tasks wait on and whose
    /// timers age them. Set by `configure`; null keeps nothing.
    loop: ?*EventLoop = null,
    /// The timer that ages the oldest page out, while one is armed.
    ttl_timer: runtime.TimerId = 0,
    /// Evictions queued as tasks and not yet run: Browser.deinit and the
    /// opener page's end run them first.
    queued: std.ArrayListUnmanaged(*EvictionTask) = .empty,
    /// Protects the `entries` list - its length, its buffer and its items'
    /// places - and each entry's `doomed`. The window thread changes the
    /// list only under it, and reads it without; `doomRealms`, from any
    /// thread (a Web Lock contention), reads it under it. So a page is
    /// either doomed before a traversal takes it, and the take refuses it,
    /// or taken first, and the doom finds no page. A leaf lock: nothing is
    /// called while it is held.
    mutex: std.Io.Mutex = .init,

    const Entry = struct {
        page: KeptPage,
        /// platform.monotonicMillis when it was stored.
        stored_at_ms: i64,
        /// Its eviction is queued: it stays in `entries` - its documents
        /// still read as cached, inactive, until then - but cannot be
        /// restored, and does not count toward `size`.
        evicting: bool = false,
        /// Another context contends for a Web Lock the page holds, and the
        /// lock was broken (`doomRealms`): it is never restored, and its
        /// eviction is on its way. Under `mutex`.
        doomed: bool = false,
        /// The frame of the page whose realm was doomed first - an index
        /// into `page.frames` - or null for the page's own: where a `take`
        /// that finds it doomed records the reason. Under `mutex`.
        doomed_frame: ?usize = null,
        /// Its eviction's reason has been recorded (`recordReason`): the
        /// first one wins, as Chrome keeps the first
        /// (render_frame_host_impl.cc
        /// EvictFromBackForwardCacheWithFlattenedAndTreeReasons returns when
        /// is_evicted_from_back_forward_cache_).
        reason_recorded: bool = false,
    };

    /// A new, empty cache (BrowserScope.of): it keeps nothing until
    /// `configure`.
    pub fn init(allocator: Allocator) BackForwardCache {
        return .{ .allocator = allocator };
    }

    /// The scope's end. Every page was evicted before the Browser's loop
    /// ended (`evictAll`); what is left - a page whose realm already ended -
    /// is only bookkeeping.
    pub fn deinit(self: *BackForwardCache) void {
        invariant.assert(self.queued.items.len == 0, @src());
        self.entries.deinit(self.allocator);
        self.queued.deinit(self.allocator);
    }

    fn lockList(self: *BackForwardCache) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    fn unlockList(self: *BackForwardCache) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }

    /// The Browser's configuration (Browser.init).
    pub fn configure(self: *BackForwardCache, loop: *EventLoop, size: usize, ttl_seconds: u64) void {
        self.loop = loop;
        self.size = size;
        self.ttl_ms = ttl_seconds * std.time.ms_per_s;
    }

    /// How many pages it holds, those queued for eviction included.
    pub fn count(self: *const BackForwardCache) usize {
        return self.entries.items.len;
    }

    /// How many pages it keeps at the memory-pressure level it last heard:
    /// its size, at most `moderate_pressure_size` at a warning, none while
    /// critical.
    pub fn effectiveSize(self: *const BackForwardCache) usize {
        return switch (self.pressure) {
            .normal => self.size,
            .warning => @min(self.size, moderate_pressure_size),
            .critical => 0,
        };
    }

    fn keptCount(self: *const BackForwardCache) usize {
        var n: usize = 0;
        for (self.entries.items) |entry| {
            if (!entry.evicting) n += 1;
        }
        return n;
    }

    fn indexOfObject(self: *const BackForwardCache, object: *const anyopaque) ?usize {
        for (self.entries.items, 0..) |*entry, index| {
            if (entry.page.has(object)) return index;
        }
        return null;
    }

    /// Keep `page`, its tasks and timers suspended. The oldest pages beyond
    /// the size it keeps now (`effectiveSize`) are queued for eviction.
    /// False when nothing was kept.
    pub fn store(self: *BackForwardCache, page: KeptPage) bool {
        const loop = self.loop orelse return false;
        if (self.effectiveSize() == 0) return false;
        {
            self.lockList();
            defer self.unlockList();
            self.entries.ensureUnusedCapacity(self.allocator, 1) catch return false;
        }
        // Its tasks wait in a group of their own; its timers stop. So do each
        // of its frames' (phase C): a frame's document stays its navigable's
        // active one, so only the cache knows it is not shown.
        loop.suspendDocument(page.document, page.document_generation, page.window, page.window_generation) catch return false;
        for (page.frames, 0..) |frame, index| {
            loop.suspendDocument(frame.document, frame.document_generation, frame.window, frame.window_generation) catch {
                // Not kept after all: the groups made so far go with their
                // tasks, as the page's destruction would drop them.
                loop.discardDocument(page.document, page.document_generation);
                for (page.frames[0..index]) |made| loop.discardDocument(made.document, made.document_generation);
                return false;
            };
        }
        dom.window_documents.suspendTimers(page.realm);
        for (page.frames) |frame| {
            if (frame.realm.hasEngine()) dom.window_documents.suspendTimers(frame.realm);
        }
        {
            self.lockList();
            defer self.unlockList();
            self.entries.appendAssumeCapacity(.{ .page = page, .stored_at_ms = platform.monotonicMillis() });
        }
        // Oldest first: the ones beyond the size go - "masked", as Chrome
        // reports kCacheLimit (back_forward_cache_can_store_document_result.cc
        // NotRestoredReasonToReportString, chromium 5e51fcf5dd82; Chrome 159
        // measured, wpt-results/lanes/nrr1/measurements).
        var over = self.keptCount() -| self.effectiveSize();
        for (self.entries.items) |*entry| {
            if (over == 0) break;
            if (entry.evicting) continue;
            self.recordReason(entry, null, .masked);
            self.queueEviction(entry);
            over -= 1;
        }
        self.armTtl();
        return true;
    }

    /// Take the page of `traversable` showing `document` out of the cache
    /// for a restore: its tasks and timers stay suspended until the restore
    /// resumes them (`resumePage`). Null for a page it does not hold, one
    /// leaving it, or one doomed (`doomRealms`) - whose eviction is queued
    /// here if it is not yet. Chrome likewise never restores a page it
    /// evicted for lock contention: a traversal to it loads it again.
    pub fn take(self: *BackForwardCache, traversable: *anyopaque, document: *const anyopaque) ?KeptPage {
        const index = self.indexOfPage(traversable, document) orelse return null;
        const entry = &self.entries.items[index];
        if (entry.evicting) return null;
        // A page whose realm ended with its opener's is no page.
        if (!entry.page.realm.hasEngine()) return null;
        if (runtime.SlabAllocator.generationOf(entry.page.document) != entry.page.document_generation) return null;
        // ... and the Window the restore makes its navigable's active one
        // again (lane winslot1, kind 8).
        if (runtime.SlabAllocator.generationOf(entry.page.window) != entry.page.window_generation) return null;
        // Doomed, or taken: decided under the lock `doomRealms` takes.
        var doomed_frame: ?usize = null;
        const page = blk: {
            self.lockList();
            defer self.unlockList();
            if (entry.doomed) {
                doomed_frame = entry.doomed_frame;
                break :blk null;
            }
            break :blk self.entries.orderedRemove(index).page;
        } orelse {
            // Its lock was broken: it leaves, if its eviction is not queued
            // yet (the doom's own task may not have run), and says why - a
            // doom is always a Web Lock contention's (`doomRealms`) - in case
            // that task finds its eviction queued already.
            self.recordReason(entry, doomed_frame, .weblocks_contention);
            self.queueEviction(entry);
            return null;
        };
        self.armTtl();
        return page;
    }

    fn indexOfPage(self: *const BackForwardCache, traversable: *anyopaque, document: *const anyopaque) ?usize {
        for (self.entries.items, 0..) |entry, index| {
            if (entry.page.traversable != traversable) continue;
            if (@as(*const anyopaque, @ptrCast(entry.page.document)) != document) continue;
            return index;
        }
        return null;
    }

    /// Doom the pages holding `realms` (dom.bfcache.Cache.doom_realms): all
    /// of them, or none when one of `realms` is no page's here. Any thread.
    /// A page leaving already (`evicting`) is doomed too: it is never
    /// restored either way.
    pub fn doomRealms(self: *BackForwardCache, realms: []const *const anyopaque) bool {
        self.lockList();
        defer self.unlockList();
        for (realms) |realm| {
            if (self.indexOfRealmLocked(realm) == null) return false;
        }
        for (realms) |realm| {
            const entry = &self.entries.items[self.indexOfRealmLocked(realm).?];
            if (!entry.doomed) entry.doomed_frame = frameOfRealm(&entry.page, realm);
            entry.doomed = true;
        }
        return true;
    }

    fn indexOfRealmLocked(self: *const BackForwardCache, realm: *const anyopaque) ?usize {
        for (self.entries.items, 0..) |*entry, index| {
            if (pageHasRealm(&entry.page, realm)) return index;
        }
        return null;
    }

    /// A restored page's tasks run again - first, at the loop's next drain -
    /// and its timers wait what they had left (HTML "reactivate" step 2).
    pub fn resumePage(self: *BackForwardCache, page: *const KeptPage) void {
        if (self.loop) |loop| {
            loop.resumeDocument(page.document, page.document_generation);
            for (page.frames) |frame| loop.resumeDocument(frame.document, frame.document_generation);
        }
        dom.window_documents.resumeTimers(page.realm);
        for (page.frames) |frame| {
            if (frame.realm.hasEngine()) dom.window_documents.resumeTimers(frame.realm);
        }
    }

    /// Whether `object` (a Window or a Document) is a page this cache holds.
    pub fn holds(self: *const BackForwardCache, object: *const anyopaque) bool {
        return self.indexOfObject(object) != null;
    }

    /// The page holding `object` leaves at a queued task, `reason` recorded
    /// first for the document `object` belongs to - the page's, or the frame's
    /// whose Window or Document it is - and "masked" when it is null: HTML
    /// "destroy a document and its descendants" step 1.1, no user-agent
    /// specific reason applying (a service worker's delivery, an IndexedDB
    /// versionchange).
    pub fn evictHolding(self: *BackForwardCache, object: *const anyopaque, reason: ?Reason) void {
        const index = self.indexOfObject(object) orelse return;
        const entry = &self.entries.items[index];
        if (entry.evicting) return;
        self.recordReason(entry, frameHolding(&entry.page, object), reason orelse .masked);
        self.queueEviction(entry);
    }

    /// The page whose realm, or one of whose frames' realms, is `realm`
    /// (compared only) leaves at a queued task, `reason` ("masked" when null)
    /// recorded first for the document of that realm. A page whose eviction
    /// is queued already - a `take` found it doomed - still gets the reason
    /// if none was recorded.
    pub fn evictRealm(self: *BackForwardCache, realm: *const anyopaque, reason: ?Reason) void {
        for (self.entries.items) |*entry| {
            if (!pageHasRealm(&entry.page, realm)) continue;
            self.recordReason(entry, frameOfRealm(&entry.page, realm), reason orelse .masked);
            if (entry.evicting) return;
            self.queueEviction(entry);
            return;
        }
    }

    /// The index in `page.frames` of the frame whose Window or Document is
    /// `object`; null for the page's own (or none of the page's).
    fn frameHolding(page: *const KeptPage, object: *const anyopaque) ?usize {
        for (page.frames, 0..) |frame, i| {
            if (sameObject(object, frame.window, frame.window_generation)) return i;
            if (sameObject(object, frame.document, frame.document_generation)) return i;
        }
        return null;
    }

    /// Whether `object` is `instance`, its slot not reissued since it was
    /// kept (as KeptPage.has compares).
    fn sameObject(object: *const anyopaque, instance: *runtime.Instance, generation: u64) bool {
        if (object != @as(*const anyopaque, @ptrCast(instance))) return false;
        return runtime.SlabAllocator.generationOf(instance) == generation;
    }

    /// The index in `page.frames` of the frame whose realm is `realm`
    /// (compared only); null for the page's own (or none of the page's).
    fn frameOfRealm(page: *const KeptPage, realm: *const anyopaque) ?usize {
        for (page.frames, 0..) |frame, i| {
            if (@as(*const anyopaque, frame.realm) == realm) return i;
        }
        return null;
    }

    /// The page of `entry` will not be restored, for `reason`, which
    /// concerns its document - `frame`'s (an index into its frames), or its
    /// own for null: HTML "destroy a document and its descendants" step 1 -
    /// "make document unsalvageable" given that document and the reason,
    /// then the not restored reasons of the page's session history entry
    /// (dom.bfcache.PageSteps.record_reason: the reason on that document's
    /// node, or "masked" on the root for a frame not exposed to the page).
    /// Once per page: the first reason wins. Decided here, when the
    /// eviction is, and not in its task: a traversal back that starts in
    /// between already finds it.
    fn recordReason(self: *BackForwardCache, entry: *Entry, frame: ?usize, reason: Reason) void {
        _ = self;
        if (entry.reason_recorded) return;
        entry.reason_recorded = true;
        const page = &entry.page;
        if (frame) |i| {
            const kept = page.frames[i];
            if (runtime.SlabAllocator.generationOf(kept.document) == kept.document_generation) dom.bfcache.makeUnsalvageable(kept.document, reason);
        } else if (runtime.SlabAllocator.generationOf(page.document) == page.document_generation) {
            dom.bfcache.makeUnsalvageable(page.document, reason);
        }
        page.steps.record_reason(page, if (frame) |i| page.frames[i].reasons_node else 0, reason);
    }

    fn pageHasRealm(page: *const KeptPage, realm: *const anyopaque) bool {
        if (@as(*const anyopaque, page.realm) == realm) return true;
        for (page.frames) |frame| {
            if (@as(*const anyopaque, frame.realm) == realm) return true;
        }
        return false;
    }

    /// Every page of `traversable` leaves now (its traversable is closing),
    /// queued evictions of them included.
    pub fn evictTraversable(self: *BackForwardCache, traversable: *anyopaque) void {
        var index: usize = 0;
        while (index < self.entries.items.len) {
            if (self.entries.items[index].page.traversable != traversable) {
                index += 1;
                continue;
            }
            self.evictAt(index);
            // `evictAt` removed it; the next one moved into its place. An
            // eviction's steps run no script, so nothing else moved.
        }
        self.armTtl();
    }

    /// Every page of `traversable` whose session history entry is gone -
    /// a push cleared the forward history - leaves now: HTML "clear the
    /// forward session history" destroys each removed entry's document.
    pub fn prune(self: *BackForwardCache, traversable: *anyopaque, context: *anyopaque, has_state: *const fn (context: *anyopaque, document_state: u64) bool) void {
        var index: usize = 0;
        while (index < self.entries.items.len) {
            const page = self.entries.items[index].page;
            if (page.traversable != traversable or has_state(context, page.document_state)) {
                index += 1;
                continue;
            }
            self.evictAt(index);
        }
        self.armTtl();
    }

    /// Every page leaves now: the page that opened them, or the Browser, is
    /// ending. Queued evictions run here too, and their tasks then find
    /// nothing.
    pub fn evictAll(self: *BackForwardCache) void {
        while (self.entries.items.len > 0) self.evictAt(0);
        self.cancelTtl();
    }

    /// The Browser's memory-pressure level is `level` now (its platform's
    /// `memory_pressure` event, platform_events.zig - a task of the loop,
    /// posted before the collection the event asks for, so that the
    /// collection frees the evicted pages' realms). The oldest pages leave
    /// at once until no more than the level allows remain - every one at
    /// `critical` - and while the level lasts no more than that are kept
    /// (`store`; at critical the navigation code keeps none: `hookEnabled`).
    /// A page already leaving goes now too. `normal` lifts the cap.
    pub fn pressureChanged(self: *BackForwardCache, level: platform.MemoryPressureLevel) void {
        self.pressure = level;
        self.pruneTo(self.effectiveSize());
    }

    /// Evict now, oldest first, until at most `limit` pages are kept; the
    /// pages whose eviction is queued go now as well. Each one pruned says
    /// "masked", as Chrome reports kCacheLimitPrunedOnModerateMemoryPressure
    /// and kCacheLimitPrunedOnCriticalMemoryPressure
    /// (back_forward_cache_can_store_document_result.cc
    /// NotRestoredReasonToReportString, chromium 5e51fcf5dd82).
    fn pruneTo(self: *BackForwardCache, limit: usize) void {
        var over = self.keptCount() -| limit;
        var index: usize = 0;
        // `evictAt` removes the page at `index`, and the next one moves into
        // its place; an eviction's steps run no script, so nothing else moves.
        while (index < self.entries.items.len) {
            if (self.entries.items[index].evicting) {
                self.evictAt(index);
                continue;
            }
            if (over > 0) {
                over -= 1;
                self.recordReason(&self.entries.items[index], null, .masked);
                self.evictAt(index);
                continue;
            }
            index += 1;
        }
        self.armTtl();
    }

    /// Evict the page at `index` now: out of the list, its tasks dropped,
    /// then the navigation code's steps.
    fn evictAt(self: *BackForwardCache, index: usize) void {
        const entry = blk: {
            self.lockList();
            defer self.unlockList();
            break :blk self.entries.orderedRemove(index);
        };
        self.forgetQueued(entry.page.document);
        self.runEviction(entry.page);
    }

    fn runEviction(self: *BackForwardCache, page: KeptPage) void {
        // "Destroy a document" step 5: its tasks are removed without running -
        // its frames' too.
        if (self.loop) |loop| {
            loop.discardDocument(page.document, page.document_generation);
            for (page.frames) |frame| loop.discardDocument(frame.document, frame.document_generation);
        }
        page.steps.evict(&page);
    }

    /// Queue the eviction of `entry` as a task of the loop: never inside the
    /// step that asked (a store, a delivery), never inside the collector.
    fn queueEviction(self: *BackForwardCache, entry: *Entry) void {
        entry.evicting = true;
        const loop = self.loop orelse return;
        self.queued.ensureUnusedCapacity(self.allocator, 1) catch {
            // The task cannot be tracked: it stays queued by its flag, for
            // the next eviction that runs (evictAll at the latest).
            return;
        };
        const task = self.allocator.create(EvictionTask) catch return;
        task.* = .{ .cache = self, .document = entry.page.document, .generation = entry.page.document_generation };
        self.queued.appendAssumeCapacity(task);
        loop.eventLoop().queueTask(.{ .callback = &EvictionTask.run, .context = task, .drop = &EvictionTask.drop, .source = .internal });
    }

    /// The queued eviction of `document`'s page has been run by other means.
    fn forgetQueued(self: *BackForwardCache, document: *const anyopaque) void {
        for (self.queued.items) |task| {
            if (task.document == document) task.done = true;
        }
    }

    fn removeQueued(self: *BackForwardCache, task: *EvictionTask) void {
        for (self.queued.items, 0..) |queued, index| {
            if (queued == task) {
                _ = self.queued.swapRemove(index);
                return;
            }
        }
    }

    // ------------------------------------------------------------------------
    // Ageing
    // ------------------------------------------------------------------------

    /// Arm the timer for the oldest page still kept, or disarm it when there
    /// is none.
    fn armTtl(self: *BackForwardCache) void {
        self.cancelTtl();
        const loop = self.loop orelse return;
        const timer = loop.timerInterface() orelse return;
        var oldest: ?i64 = null;
        for (self.entries.items) |entry| {
            if (entry.evicting) continue;
            oldest = if (oldest) |o| @min(o, entry.stored_at_ms) else entry.stored_at_ms;
        }
        const stored = oldest orelse return;
        const due = stored + @as(i64, @intCast(self.ttl_ms));
        const wait: u64 = @intCast(@max(0, due - platform.monotonicMillis()));
        // An UNREFERENCED timer (runtime.timer setUnreferencedTimeout, lane
        // idle3): an armed one is no pending work, so a Browser with pages
        // cached is idle for an embedder that runs its loop until idle (a
        // tab the host made keeps its pages since GitHub #534) - yet a loop
        // that waits still wakes at the deadline and gives the pages' memory
        // back on time ([ruling bfh1-16]). The cache owns `self`: the timer
        // drops nothing.
        self.ttl_timer = timer.setUnreferencedTimeout(wait, &ttlFired, self, &keepCache);
    }

    /// The time-to-live timer's drop: the cache is its owner's, not the
    /// timer's, so a timer manager that ends with the timer armed frees
    /// nothing.
    fn keepCache(_: ?*anyopaque) void {}

    fn cancelTtl(self: *BackForwardCache) void {
        if (self.ttl_timer == 0) return;
        if (self.loop) |loop| if (loop.timerInterface()) |timer| {
            _ = timer.clearTimeout(self.ttl_timer);
        };
        self.ttl_timer = 0;
    }

    /// The ageing timer: a task of the loop. Every page older than the time
    /// to live leaves, saying "masked" (a page leaving already said why), as
    /// Chrome reports kTimeout (back_forward_cache_can_store_document_result.cc
    /// NotRestoredReasonToReportString, chromium 5e51fcf5dd82; Chrome 159
    /// measured, wpt-results/lanes/nrr1/measurements).
    fn ttlFired(data: ?*anyopaque) void {
        const self: *BackForwardCache = @ptrCast(@alignCast(data orelse return));
        self.ttl_timer = 0;
        const now = platform.monotonicMillis();
        var index: usize = 0;
        while (index < self.entries.items.len) {
            const entry = &self.entries.items[index];
            if (now - entry.stored_at_ms >= @as(i64, @intCast(self.ttl_ms))) {
                self.recordReason(entry, null, .masked);
                self.evictAt(index);
            } else index += 1;
        }
        self.armTtl();
    }
};

/// A queued eviction (`queueEviction`): a task of the Browser's loop.
const EvictionTask = struct {
    cache: *BackForwardCache,
    document: *const anyopaque,
    generation: u64,
    /// Its page left by other means first (evictAll, a closing traversable).
    done: bool = false,

    fn run(data: ?*anyopaque) void {
        const self: *EvictionTask = @ptrCast(@alignCast(data orelse return));
        const cache = self.cache;
        defer cache.allocator.destroy(self);
        cache.removeQueued(self);
        if (self.done) return;
        const index = cache.indexOfObject(self.document) orelse return;
        cache.evictAt(index);
        cache.armTtl();
    }

    /// Never run: the loop ended. Browser.deinit evicted every page before
    /// (`evictAll`), so nothing is left to do but free the record.
    fn drop(data: ?*anyopaque) void {
        const self: *EvictionTask = @ptrCast(@alignCast(data orelse return));
        self.cache.removeQueued(self);
        self.cache.allocator.destroy(self);
    }
};

// ============================================================================
// dom.bfcache's Cache
// ============================================================================

/// The cache of the Browser `realm` belongs to, if it was made.
fn cacheOfRealm(realm: runtime.Context) ?*BackForwardCache {
    const scope = realm.browserScope() orelse return null;
    return scope.existing(BackForwardCache);
}

/// The cache of the Browser `object` (a Window or a Document) belongs to.
fn cacheOfObject(object: *const anyopaque) ?*BackForwardCache {
    const instance: *const runtime.Instance = @ptrCast(@alignCast(object));
    return cacheOfRealm(instance.ctx);
}

fn hookEnabled(realm: runtime.Context) bool {
    const cache = cacheOfRealm(realm) orelse return false;
    // Under critical memory pressure it keeps nothing: the navigable's check
    // then says so before the page is unloaded - pagehide persisted false,
    // not restored reasons "masked" (HTMLIFrameElement mayKeepInBfcache), as
    // WebKit refuses a page while critical (BackForwardCache::canCache)
    // rather than keeping it to evict it at once.
    return cache.loop != null and cache.effectiveSize() > 0;
}

fn hookStore(page: KeptPage) bool {
    const cache = cacheOfRealm(page.realm) orelse return false;
    return cache.store(page);
}

fn hookTake(traversable: *anyopaque, document: *const anyopaque) ?KeptPage {
    const cache = cacheOfObject(document) orelse return null;
    return cache.take(traversable, document);
}

fn hookResume(page: *const KeptPage) void {
    const cache = cacheOfRealm(page.realm) orelse return;
    cache.resumePage(page);
}

fn hookEvictTaken(page: *const KeptPage) void {
    const cache = cacheOfRealm(page.realm) orelse return page.steps.evict(page);
    cache.runEviction(page.*);
}

fn hookHolds(object: *const anyopaque) bool {
    // The fast answer, with no lock: every page the cache holds has its
    // task group on its Browser's loop (`store`), so a loop with none
    // holds no page. Asked on the hot paths - a timer's run, a frame.
    const instance: *const runtime.Instance = @ptrCast(@alignCast(object));
    if (EventLoop.of(instance.ctx)) |loop| {
        if (loop.suspended.items.len == 0) return false;
    }
    const cache = cacheOfObject(object) orelse return false;
    return cache.holds(object);
}

fn hookEvict(object: *const anyopaque, reason: ?Reason) void {
    const cache = cacheOfObject(object) orelse return;
    cache.evictHolding(object, reason);
}

fn hookEvictRealm(scope: *runtime.BrowserScope, realm: *const anyopaque, reason: ?Reason) void {
    const cache = scope.existing(BackForwardCache) orelse return;
    cache.evictRealm(realm, reason);
}

fn hookDoomRealms(scope: *runtime.BrowserScope, realms: []const *const anyopaque) bool {
    const cache = scope.existing(BackForwardCache) orelse return false;
    return cache.doomRealms(realms);
}

fn hookEvictTraversable(realm: runtime.Context, traversable: *anyopaque) void {
    const cache = cacheOfRealm(realm) orelse return;
    cache.evictTraversable(traversable);
}

fn hookPrune(realm: runtime.Context, traversable: *anyopaque, context: *anyopaque, has_state: *const fn (context: *anyopaque, document_state: u64) bool) void {
    const cache = cacheOfRealm(realm) orelse return;
    cache.prune(traversable, context, has_state);
}

/// dom.bfcache's Cache, installed once at process start (Context.installHooks).
pub fn installHooks() void {
    dom.bfcache.installCache(.{
        .enabled = &hookEnabled,
        .store = &hookStore,
        .take = &hookTake,
        .resume_page = &hookResume,
        .evict_taken = &hookEvictTaken,
        .holds = &hookHolds,
        .evict = &hookEvict,
        .evict_realm = &hookEvictRealm,
        .doom_realms = &hookDoomRealms,
        .evict_traversable = &hookEvictTraversable,
        .prune = &hookPrune,
    });
}

/// The Browser whose scope is `scope` heard memory pressure at `level`
/// (platform_events.zig, a task of its window loop): its cache gives pages
/// back and keeps fewer while the level lasts (`pressureChanged`).
pub fn pressureChangedIn(scope: *runtime.BrowserScope, level: platform.MemoryPressureLevel) void {
    const cache = scope.existing(BackForwardCache) orelse return;
    cache.pressureChanged(level);
}

/// Every page the Browser whose scope is `scope` keeps leaves now: the page
/// that opened them is about to end (Browser.navigate), or the Browser is
/// (Browser.deinit), while the loop and their opener's realm still live.
pub fn evictAllIn(scope: *runtime.BrowserScope) void {
    const cache = scope.existing(BackForwardCache) orelse return;
    cache.evictAll();
}
