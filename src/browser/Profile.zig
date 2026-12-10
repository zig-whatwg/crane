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
//! In memory only for now: a Profile with a profile directory would carry
//! the directory's lock, its stores and their writer (the storage
//! sequence), which ride one Browser's platform state and event loop today
//! (design appendix B1, edge 3) - Browser.init refuses to share a Profile
//! with one (error.SharedProfileWithDirectory). CDP's
//! Target.createBrowserContext contexts are in memory (off the record), as
//! Chrome's are.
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
const clear_site_data = @import("clear_site_data.zig");

pub const Profile = struct {
    /// The host's allocator, thread-safe: this record and its scope's.
    allocator: std.mem.Allocator,
    /// What the Profile owns, as a Browser's scope owns its supplements;
    /// its `allocator` is the Profile's heap's general allocator.
    scope: *runtime.BrowserScope,
    refs: std.atomic.Value(u32) = .init(1),

    pub const Options = struct {};

    /// A Profile held by its maker: `release` it when done; each Browser
    /// made with it holds it too, until that Browser's end.
    pub fn create(allocator: std.mem.Allocator, options: Options) !*Profile {
        _ = options;
        const self = try allocator.create(Profile);
        errdefer allocator.destroy(self);
        const scope = try allocator.create(runtime.BrowserScope);
        errdefer allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(allocator);
        errdefer scope.deinit();
        // Its own heap, with no Browser's platform state (its seed the
        // OS's, a test's in a test build), and its general allocator when
        // the platform selects Crane's pools and the reservation has them -
        // as Browser.init gives a Browser's; else the host's allocator.
        try scope.reserveHeap(platform, null);
        if (scope.heap) |reserved| if (platform.general_memory == .crane_pools and reserved.general_pools) {
            scope.useGeneralAllocator(runtime.heap.general.allocatorOf(try scope.heapEngine()));
        };
        // The store platform (lane conc1 B3): the platform state whose
        // stores keep the Profile's IndexedDB databases and Cache Storage
        // entries - in memory, as a shared Profile has no profile directory
        // until batch B5 - so every Browser of it reads and writes the same
        // data. Each Browser keeps its own platform state for its clock,
        // its seed and its platform events.
        const store_platform = try html.platform_state.createWith(scope, &.{}, no_events);
        try @import("profile_stores.zig").attachPlatform(scope, store_platform);
        // Its local storage, shared: every Browser of it reads and writes
        // the same maps, each under the storage's lock, and hears the
        // others' changes (storage.UserAgentStorage `shared`).
        (try scope.of(storage.UserAgentStorage)).shared = true;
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
        (try scope.of(fetch.network.NetworkContext)).shareIn(store_platform, clear_site_data.clearerForProfile(scope));
        self.* = .{ .allocator = allocator, .scope = scope };
        return self;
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
        self.scope.deinit();
        self.allocator.destroy(self.scope);
        self.allocator.destroy(self);
    }
};
