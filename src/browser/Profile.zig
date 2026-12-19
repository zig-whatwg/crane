//! A Profile: the web state every tab of a browser context shares, kept
//! apart from any one Browser (lane conc1 B1b, GH #208;
//! tmp/plans/conc1-design.md 4.2) - Chrome's BrowserContext, in the browser
//! process beside its renderer processes (content/browser/
//! browser_context.h; a RenderProcessHost serves one BrowserContext). Here
//! a renderer is a Browser - its thread, isolate, heap and event loop - and
//! several Browsers made with one Profile (BrowserConfig.profile) read and
//! write one copy of what the Profile owns: the supplement types that
//! declare `pub const scope_owner = .profile` (runtime.BrowserScope.
//! ScopeOwner), which every attached Browser's scope reaches through the
//! Profile's scope (`BrowserScope.of`). B1b's one such type is the cookie
//! jar; the rest of the shared state moves in later batches, each with its
//! cross-Browser path (the design's B2, B3).
//!
//! Its memory is a heap of its own - its general allocator, the objects and
//! bytes partitions of allocator hardening, as a Browser's - shared by
//! every thread of every attached Browser through the heap's locked path:
//! it outlives each Browser, so nothing it keeps may be a Browser's.
//!
//! In memory, or with a profile directory (`Options.profile_dir`; lane
//! conc1 B5c-1, [ruling conc1-35]): the directory's lock, its stores, their
//! writer (the storage sequence) and the commit timers (the Profile's
//! thread, profile_thread.zig) are the Profile's, made here before any
//! Browser and ended at its last release - as Chrome's browser process
//! keeps a BrowserContext's stores, never one of its renderers. A Browser of
//! the Profile writes nothing of them at its end; the last release writes
//! everything still pending. CDP's Target.createBrowserContext contexts are
//! in memory (off the record), as Chrome's are.
//!
//! Counted: its maker's reference, and one per Browser made with it, let
//! go at that Browser's end (after its scope ended). The last ends it.

const std = @import("std");
const invariant = @import("invariant");
const runtime = @import("runtime");
const platform = @import("platform");
const html = @import("html");
const storage = @import("storage");
const dom = @import("dom");
const fetch = @import("fetch");
const cookiestore = @import("cookiestore");
const service_worker = @import("service_worker");
const clear_site_data = @import("clear_site_data.zig");
const profile_thread = @import("profile_thread.zig");
const log = std.log.scoped(.profile);

pub const Profile = struct {
    /// The host's allocator, thread-safe: this record and its scope's.
    allocator: std.mem.Allocator,
    /// What the Profile owns, as a Browser's scope owns its supplements;
    /// its `allocator` is the Profile's heap's general allocator.
    scope: *runtime.BrowserScope,
    refs: std.atomic.Value(u32) = .init(1),
    /// Its profile directory (`Options.profile_dir`), OWNED by `allocator`;
    /// null: in memory.
    profile_dir: ?[]u8 = null,

    pub const Options = struct {
        /// Where the Profile's stores live (BrowserOptions.profile_dir: the
        /// platform locks it, error.ProfileInUse when another holds it).
        /// Null: in memory. Copied.
        profile_dir: ?[]const u8 = null,
        /// Whether the realms the Profile hosts - its shared and service
        /// workers, which serve every Browser of it - expose the testing
        /// APIs (BrowserConfig.enable_test_utils, GitHub #601). Its Browsers
        /// ask for the same, or Browser.init refuses them
        /// (error.ProfileTestUtilsDiffers), as with `profile_dir`.
        enable_test_utils: bool = false,
    };

    /// A Profile held by its maker: `release` it when done; each Browser
    /// made with it holds it too, until that Browser's end.
    pub fn create(allocator: std.mem.Allocator, options: Options) !*Profile {
        const self = try allocator.create(Profile);
        errdefer allocator.destroy(self);
        const profile_dir: ?[]u8 = if (options.profile_dir) |dir| try allocator.dupe(u8, dir) else null;
        errdefer if (profile_dir) |dir| allocator.free(dir);
        const scope = try allocator.create(runtime.BrowserScope);
        errdefer allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(allocator);
        errdefer scope.deinit();
        // The testing APIs of the realms it hosts (GitHub #601): set before
        // any, and its Browsers ask for the same (Browser.init).
        scope.test_utils = options.enable_test_utils;
        // Its own heap, with no Browser's platform state (its seed the
        // OS's, a test's in a test build), and its general allocator when
        // the platform selects Crane's pools and the reservation has them -
        // as Browser.init gives a Browser's; else the host's allocator.
        // A general heap (GH #413, #413-4): a Profile's state goes through
        // the general allocator, its workers' realms come later
        // (heap.Engine.hostRealms), and it makes no node - the buckets it
        // does not use are neither committed nor written.
        scope.general_heap = true;
        try scope.reserveHeap(platform, null);
        if (scope.heap) |reserved| if (platform.general_memory == .crane_pools and reserved.general_pools) {
            scope.useGeneralAllocator(runtime.heap.general.allocatorOf(try scope.heapEngine()));
        };
        // The store platform (lane conc1 B3): the platform state whose
        // stores keep the Profile's IndexedDB databases and Cache Storage
        // entries - in its profile directory when it has one (B5c-1; the
        // platform locks it), else in memory - so every Browser of it reads
        // and writes the same data. Each Browser keeps its own platform
        // state for its clock, its seed and its platform events.
        const store_platform = html.platform_state.createWith(scope, &.{ .profile_dir = if (profile_dir) |dir| platform.Str.from(dir) else null }, no_events) catch |err| return switch (err) {
            // Another live Profile (or Browser) holds the profile directory.
            error.Busy => error.ProfileInUse,
            else => err,
        };
        try @import("profile_stores.zig").attachPlatform(scope, store_platform);
        // Its local storage, shared: every Browser of it reads and writes
        // the same maps, each under the storage's lock, and hears the
        // others' changes (storage.UserAgentStorage `shared`).
        (try scope.of(storage.UserAgentStorage)).shared = true;
        // Its thread (B5c-1): the profile directory's commit timers and the
        // answer to memory pressure, apart from any Browser. Its HTTP cache
        // gives memory back there (`releaseMemory`), and the Profile heap's
        // pressure hook reports there.
        const thread = try scope.of(profile_thread.ProfileThread);
        thread.on_pressure = .{ .context = scope, .call = releaseMemory };
        try thread.start(allocator);
        if (scope.existingHeapEngine()) |heap| heap.pressure_hook = .{ .context = thread, .call = profile_thread.ProfileThread.heapPressure };
        // Its shared workers (lane conc1 B6a-1, [ruling conc1-43]): one
        // manager for every Browser of it, as Chrome's
        // SharedWorkerServiceImpl is its StoragePartition's - a page of each
        // Browser, of one origin, connects to one worker of one URL and
        // name. Each worker lives here: its realm is this scope's (its heap,
        // its WorkerRegistry, which the last release terminates and joins),
        // its end reaches this thread's loop, and its extended lifetime is
        // timed there - so it outlives the Browser whose page made it while
        // another Browser's page owns it.
        const timers = thread.commitTimer();
        (try scope.of(html.worker_host.SharedWorkerManager)).home = .{
            .scope = scope,
            .sink = thread.taskSink().?,
            .timers = .{ .context = timers.context, .arm = timers.arm, .cancel = timers.cancel },
        };
        // Its profile directory's stores, once, before any Browser: the
        // storage sequence starts, localStorage, the cookie jar, IndexedDB
        // and Cache Storage attach (profile_stores.attachWith), their
        // commits armed on the Profile's thread.
        if (profile_dir) |dir| try @import("profile_stores.zig").attachWith(scope, store_platform, thread.commitTimer(), dir);
        // Its service workers (lane conc1 B6a-2, [ruling conc1-51]): one
        // manager for every Browser of it - one registration map, one job
        // queue, one set of running workers - as Chrome's
        // ServiceWorkerContextCore is its StoragePartition's. Its job thread
        // and workers run in this scope (its WorkerRegistry, which the last
        // release terminates and joins; its heap; the DevTools door its
        // context installs here), and it hears the Profile's jar through
        // listeners of the Profile's own, so a cookie any Browser changes
        // reaches the registrations. The jar, then its listeners, then the
        // manager: supplements end in reverse, the manager stops hearing
        // before the listeners go, and they before the jar.
        const jar = try scope.of(cookiestore.CookieJar);
        const listeners = try scope.of(dom.cookie_change_listeners.CookieChangeListeners);
        listeners.hearJar(jar);
        (try scope.of(service_worker.Manager)).adoptScope(scope, listeners);
        // Its blob URL store, shared: a blob URL one Browser's page makes
        // resolves in another's of the same storage key, and its entry keeps
        // the Profile's copy of the blob's data (file.BlobURLStore `shared`;
        // lane conc1 B5a).
        (try scope.of(dom.browser_state.BlobURLStore)).shared = true;
        // Its network (lane conc1 B5b, [rulings conc1-31, conc1-33]): one
        // context for every Browser of it - its connections, its HTTP cache,
        // its configuration (the first Browser's, NetworkContext
        // .configureShared) - its trust store reading the store platform,
        // and a response's Clear-Site-Data clearing for every Browser of it
        // (clear_site_data.ProfileBrowsers, the Browsers' list, made first:
        // supplements end in reverse, the context before the list).
        _ = try scope.of(clear_site_data.ProfileBrowsers);
        // With a profile directory its HTTP cache keeps a disk level there,
        // attached when the first Browser's configuration makes the cache.
        (try scope.of(fetch.network.NetworkContext)).shareIn(store_platform, clear_site_data.clearerForProfile(scope), if (profile_dir != null) .{ .context = self, .attach = attachHttpCache } else null);
        self.* = .{ .allocator = allocator, .scope = scope, .profile_dir = profile_dir };
        return self;
    }

    /// Whether `dir` names this Profile's own profile directory: a Browser
    /// made with the Profile may name it, or none (Browser.init).
    pub fn hasDirectory(self: *const Profile, dir: []const u8) bool {
        const own = self.profile_dir orelse return false;
        return std.mem.eql(u8, own, dir);
    }

    /// The Profile's thread under memory pressure: its HTTP cache gives
    /// memory back (HttpCache.releaseMemory, Chrome's
    /// MemBackendImpl::OnReleaseMemory).
    fn releaseMemory(context: *anyopaque, level: platform.MemoryPressureLevel) void {
        const scope: *runtime.BrowserScope = @ptrCast(@alignCast(context));
        const network = scope.existing(fetch.network.NetworkContext) orelse return;
        if (network.http_cache) |cache| cache.releaseMemory(level);
    }

    /// NetworkContext.configureShared made the HTTP cache: its disk level in
    /// the profile directory, its commits on the Profile's thread.
    fn attachHttpCache(context: *anyopaque, cache: *fetch.network.NetworkContext.HttpCache) void {
        const self: *Profile = @ptrCast(@alignCast(context));
        const scope = self.scope;
        const dir = self.profile_dir orelse return;
        const state = scope.existing(html.platform_state.PlatformState) orelse return;
        const store_platform = state.browser orelse return;
        const thread = scope.existing(profile_thread.ProfileThread) orelse return;
        const sequence = scope.existing(storage.StorageSequence) orelse return;
        @import("profile_stores.zig").attachHttpCache(cache, store_platform, thread.commitTimer(), sequence, dir) catch |err| {
            log.err("the Profile's HTTP cache keeps no disk level ({s})", .{@errorName(err)});
        };
    }

    /// The store platform's sink: a Profile has no event loop, and nothing
    /// it stores observes platform events (memory pressure goes to each
    /// Browser's own platform state).
    fn ignoreEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
        _ = .{ context, event };
    }
    const no_events: platform.EventSink = .{ .context = null, .post = ignoreEvent };

    /// One more holder: a Browser made with this Profile (Browser.init).
    pub fn retain(self: *Profile) void {
        const before = self.refs.fetchAdd(1, .monotonic);
        invariant.assert(before > 0, @src());
    }

    /// A holder lets go. The last ends the Profile: what it owns ends with
    /// its scope - no Browser reaches it any more.
    pub fn release(self: *Profile) void {
        const before = self.refs.fetchSub(1, .acq_rel);
        invariant.assert(before > 0, @src());
        if (before != 1) return;
        // The workers it hosts end first - terminated, then joined - while
        // its thread still hears their ends (SharedWorkerManager.Home): no
        // Browser is left to own one, and the scope's memory must outlive
        // every worker thread, as a Browser's end joins its own (workers
        // design 2.4).
        if (self.scope.existing(html.WorkerRegistry)) |registry| {
            registry.terminateAll();
            registry.joinAll();
        }
        // Its thread next: no commit runs from here, and a timer still
        // armed is dropped - the flush below writes what it would have - and
        // so is a worker's end it had not run yet.
        if (self.scope.existing(profile_thread.ProfileThread)) |thread| thread.stop();
        // What its profile directory's stores still have pending is written,
        // and the storage sequence runs it all and stops, before the scope
        // ends the stores and lets the directory go.
        @import("profile_stores.zig").flush(self.scope);
        self.scope.deinit();
        self.allocator.destroy(self.scope);
        if (self.profile_dir) |dir| self.allocator.free(dir);
        self.allocator.destroy(self);
    }
};
