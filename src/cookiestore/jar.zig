//! Cookie Jar - Collection and Storage Management
//!
//! WHATWG Cookie Store Standard: https://cookiestore.spec.whatwg.org/
//! RFC 6265bis: https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis
//!
//! This module implements the CookieJar which manages a collection of cookies
//! with proper domain/path matching, expiration, and access control.

const std = @import("std");
const invariant = @import("invariant");
const Cookie = @import("cookie.zig").Cookie;
const SameSite = @import("cookie.zig").SameSite;
const PartitionKey = @import("cookie.zig").PartitionKey;
const Priority = @import("cookie.zig").Priority;
const SourceScheme = @import("cookie.zig").SourceScheme;
const domain_matching = @import("domain_matching.zig");
const clock = @import("clock");
const ChangeType = @import("change_observer.zig").ChangeType;
const platform = @import("platform");
const storage = @import("storage");
const CookiePersistence = @import("storage_integration.zig").CookiePersistence;
const persistence_log = std.log.scoped(.cookie_persistence);

fn nowMillis() i64 {
    // TODO(platform R1): platform.wallMillis() once the retained old platform
    // root is retired (step 15); codex-cookies Q17.
    return clock.wallMillis();
}

/// Who hears about the store's cookie changes (Cookie Store "process cookie
/// changes"): a cookie inserted or replaced is `changed`, one removed -
/// expired, evicted, or replaced by an expired one - is `deleted`. The
/// cookie is borrowed for the call.
pub const ChangeHook = struct {
    callback: *const fn (context: ?*anyopaque, change_type: ChangeType, cookie: *const Cookie) void,
    context: ?*anyopaque = null,
};

/// One of several who hear the jar's changes (`CookieJar.hear`): a
/// Browser's CookieStore listeners each, when the jar is a Profile's and
/// several Browsers - each on threads of its own - share it (lane conc1
/// B1b, GH #208; tmp/plans/conc1-design.md 4.2). Intrusive, so hearing
/// allocates nothing; the hearer outlives its `stopHearing`.
pub const Hearer = struct {
    hook: ChangeHook,
    /// The jar's list (under its `hearers_mutex`).
    next: ?*Hearer = null,
    /// Calls of `hook` under way, on any thread: `stopHearing` returns once
    /// none is, so a hearer is never called after it stopped.
    calls: std.atomic.Value(u32) = .init(0),
};

/// Maximum cookies per domain (per RFC 6265bis recommendations)
pub const MAX_COOKIES_PER_DOMAIN: usize = 50;

/// Maximum total cookies in the jar
pub const MAX_TOTAL_COOKIES: usize = 3000;

/// The same-site mode a retrieval runs in (layered cookies "Retrieve
/// Cookies" sameSite; Fetch "determine the same-site mode"): which
/// SameSite cookies it may return.
pub const SameSiteMode = enum {
    /// Every cookie: Strict, Lax, unset and None.
    strict_or_less,
    /// All but SameSite=Strict.
    lax_or_less,
    /// Neither Strict nor Lax: unset and None.
    unset_or_less,
    /// Cross-site unsafe top-level navigation: only Default cookies no
    /// older than two minutes, plus None (RFC 6265bis 5.6.7.2).
    lax_allowing_unsafe,
    /// SameSite=None only.
    none,
};

/// Options for retrieving cookies
pub const RetrieveOptions = struct {
    /// The request URL's host
    host: []const u8,
    /// The request URL's path
    path: []const u8 = "/",
    /// httpOnlyAllowed: an HTTP request, not a "non-HTTP" API such as
    /// document.cookie - only it sees HttpOnly cookies.
    is_http: bool = false,
    /// isSecure: the request URL is deemed secure - potentially trustworthy,
    /// loopback http included (http_integration.RequestUrl.secure).
    is_secure: bool = false,
    /// The same-site mode of the retrieval.
    same_site: SameSiteMode = .strict_or_less,
    /// Partition key for CHIPS (null for unpartitioned access)
    partition_key: ?PartitionKey = null,
    /// Filter by cookie name (null for all)
    name: ?[]const u8 = null,
    /// What the copies and their list are made with - the caller frees
    /// them with it: the calling Browser's cache of the jar's heap when the
    /// jar is its Profile's (dom.browser_state.profileMemoryOf; GH #413,
    /// lane conc1), lock-free on its thread. Null: the jar's own allocator.
    memory: ?std.mem.Allocator = null,
};

/// Cookie Jar - manages a collection of cookies
///
/// One jar serves every thread of a Browser - its window agent's and each
/// worker's (docs/instances.md): a worker's fetch stores and retrieves cookies
/// on the worker's thread. Whoever reaches it while another thread can - the
/// entry points in http_integration.zig and algorithms.zig - holds `lock()`
/// across its whole check-and-store or retrieve, and every read of `cookies`
/// outside this file is under it. The methods themselves do not lock (they
/// are what the lock holder calls); a single-threaded caller (a unit test)
/// may call them unlocked.
pub const CookieJar = struct {
    /// A Browser's jar is its Profile's when the Browser shares one
    /// (runtime.BrowserScope.ScopeOwner; lane conc1 B1b): every Browser of a
    /// browser context reads and writes one jar, below the network too.
    pub const scope_owner = .profile;

    /// All cookies stored by a composite key
    cookies: std.ArrayListUnmanaged(Cookie),

    /// Allocator for the jar
    allocator: std.mem.Allocator,

    /// Told of every change (see `ChangeHook`); null for none. A single
    /// owner's hook (a unit test's); a Browser's CookieStore listeners hear
    /// through `hearers`.
    on_change: ?ChangeHook = null,

    /// Every `Hearer` told of every change (`hear`, `stopHearing`): one
    /// Browser's listeners for its own jar, each attached Browser's for a
    /// Profile's. Guarded by `hearers_mutex`, which is never held across a
    /// hook - a hook runs script, which can change the jar again.
    hearers: ?*Hearer = null,
    hearers_mutex: std.Io.Mutex = .init,

    /// Protects `cookies`, `pending` and `held` (and so every method here)
    /// for whoever holds it through `lock`/`unlock`; never held across a
    /// change hook - those wait in `pending` until `unlock`.
    mutex: std.Io.Mutex = .init,

    /// Whether the jar is locked: a change raised meanwhile waits in
    /// `pending` for `unlock`, so a hook that reaches the jar again cannot
    /// deadlock on it.
    held: bool = false,

    /// The memory of the thread holding the jar (`lockFor`): what a call
    /// under that hold makes and frees - a cookie it stores, a change it
    /// keeps for the hooks - on that thread. A Profile's jar is many
    /// Browsers', and each passes its own cache of the Profile's heap, which
    /// takes no lock on its thread (GH #413, lane conc1, [ruling conc1-58]);
    /// a cookie made with it may be freed anywhere, through the shared path.
    /// Set only while held, read only under the hold (`heldMemory`), cleared
    /// by `unlock`. Null: the jar's own allocator.
    memory: ?std.mem.Allocator = null,

    /// Changes raised while locked: each cookie OWNED (a clone), handed to
    /// the hook by `unlock` after releasing the lock.
    pending: std.ArrayListUnmanaged(PendingChange) = .empty,

    /// The jar's persistence in its Browser's profile directory, when it
    /// has one (`attachProfile`; storage_integration.zig): every change to
    /// `cookies` is recorded there. Null: the jar is in memory alone.
    persistence: ?*CookiePersistence = null,

    const PendingChange = struct {
        change_type: ChangeType,
        cookie: Cookie,
    };

    const Self = @This();

    /// Create a new cookie jar
    pub fn init(allocator: std.mem.Allocator) Self {
        return Self{
            .cookies = .empty,
            .allocator = allocator,
        };
    }

    /// Take the jar for a check-and-store or a retrieve that other threads
    /// must not interleave with. Not re-entrant.
    pub fn lock(self: *Self) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        self.held = true;
    }

    /// `lock`, the holder's `memory` (null: the jar's own) made what the
    /// calls under this hold make and free (`memory`, GH #413).
    pub fn lockFor(self: *Self, memory: ?std.mem.Allocator) void {
        self.lock();
        self.memory = memory;
    }

    /// The memory of the call under way: the holder's (`lockFor`) while the
    /// jar is held, else the jar's own. `memory` is never set unheld.
    fn heldMemory(self: *const Self) std.mem.Allocator {
        const memory = self.memory orelse return self.allocator;
        invariant.assert(self.held, @src());
        return memory;
    }

    /// Release the jar, then tell the change hook what changed while it was
    /// held - outside the lock, each cookie borrowed for its call.
    pub fn unlock(self: *Self) void {
        var pending = self.pending;
        self.pending = .empty;
        // The pending list is the holder's memory, as each of its cookies
        // is (`notify`): freed below, on this thread, with it.
        const memory = self.heldMemory();
        self.memory = null;
        self.held = false;
        std.Io.Threaded.mutexUnlock(&self.mutex);
        defer pending.deinit(memory);
        for (pending.items) |*change| {
            defer change.cookie.deinit();
            self.tell(change.change_type, &change.cookie);
        }
    }

    /// `hearer` is told of every change from now until `stopHearing`.
    pub fn hear(self: *Self, hearer: *Hearer) void {
        std.Io.Threaded.mutexLockUncancelable(&self.hearers_mutex);
        defer std.Io.Threaded.mutexUnlock(&self.hearers_mutex);
        hearer.next = self.hearers;
        self.hearers = hearer;
    }

    /// `hearer` hears nothing more: once this returns, no call to its hook
    /// is under way or will start. Never from inside its own hook.
    pub fn stopHearing(self: *Self, hearer: *Hearer) void {
        {
            std.Io.Threaded.mutexLockUncancelable(&self.hearers_mutex);
            defer std.Io.Threaded.mutexUnlock(&self.hearers_mutex);
            var link = &self.hearers;
            while (link.*) |current| : (link = &current.next) {
                if (current == hearer) {
                    link.* = current.next;
                    break;
                }
            }
            hearer.next = null;
        }
        // A call another thread began before the unlink ends first.
        while (hearer.calls.load(.acquire) != 0) std.Thread.yield() catch {};
    }

    fn hasHearers(self: *Self) bool {
        if (self.on_change != null) return true;
        std.Io.Threaded.mutexLockUncancelable(&self.hearers_mutex);
        defer std.Io.Threaded.mutexUnlock(&self.hearers_mutex);
        return self.hearers != null;
    }

    /// The most hearers told of one change: one per Browser attached to a
    /// Profile, which its renderer pool caps far below this
    /// (tmp/plans/conc1-design.md 4.1).
    const max_hearers = 64;

    /// Tell `on_change` and every hearer of a change, `cookie` borrowed for
    /// each call - outside every lock of the jar.
    fn tell(self: *Self, change_type: ChangeType, cookie: *const Cookie) void {
        if (self.on_change) |hook| hook.callback(hook.context, change_type, cookie);
        var told: [max_hearers]*Hearer = undefined;
        var told_count: usize = 0;
        {
            std.Io.Threaded.mutexLockUncancelable(&self.hearers_mutex);
            defer std.Io.Threaded.mutexUnlock(&self.hearers_mutex);
            var next = self.hearers;
            while (next) |hearer| : (next = hearer.next) {
                if (told_count == told.len) {
                    std.log.scoped(.cookie_jar).warn("a cookie change reaches only the first {d} hearers of a jar", .{told.len});
                    break;
                }
                _ = hearer.calls.fetchAdd(1, .acq_rel);
                told[told_count] = hearer;
                told_count += 1;
            }
        }
        for (told[0..told_count]) |hearer| {
            hearer.hook.callback(hearer.hook.context, change_type, cookie);
            _ = hearer.calls.fetchSub(1, .acq_rel);
        }
    }

    fn notify(self: *Self, change_type: ChangeType, cookie: *const Cookie) void {
        if (!self.hasHearers()) return;
        if (!self.held) return self.tell(change_type, cookie);
        // Locked: the hook hears it at `unlock`, about a copy - the cookie
        // may be gone from the store by then. Out of memory, it hears nothing.
        const memory = self.heldMemory();
        var copy = cookie.clone(memory) catch return;
        self.pending.append(memory, .{ .change_type = change_type, .cookie = copy }) catch copy.deinit();
    }

    /// Free all resources. Nothing is written to the profile here: the
    /// Browser flushed (`flush`) while its platform state lived.
    pub fn deinit(self: *Self) void {
        for (self.cookies.items) |*cookie| {
            cookie.deinit();
        }
        self.cookies.deinit(self.allocator);
        for (self.pending.items) |*change| change.cookie.deinit();
        self.pending.deinit(self.allocator);
        if (self.persistence) |persistence| persistence.destroy();
        self.persistence = null;
    }

    /// The Browser has a profile directory (D6, the user's ruling
    /// 2026-11-21): the jar's persistent cookies are read from `browser`'s
    /// store "cookies" now, and its changes committed to it from here on
    /// (storage_integration.zig), arming commits on `timer` and writing them
    /// on `sequence`, the Browser's storage sequence (lane prof2).
    /// Browser.init's (src/browser/profile_stores.zig), before any realm;
    /// the jar is empty. A store that cannot be read leaves the jar with
    /// what was read, and is logged; the jar still persists what changes.
    pub fn attachProfile(self: *Self, browser: *platform.BrowserPlatform, timer: ?storage.profile.CommitTimer, sequence: *storage.StorageSequence) std.mem.Allocator.Error!void {
        invariant.assert(self.persistence == null and self.cookies.items.len == 0, @src());
        const persistence = try CookiePersistence.create(self.allocator, browser, timer, sequence, self);
        self.persistence = persistence;
        persistence.load() catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            else => persistence_log.err("the profile's cookies could not be read ({s}); the jar starts with what was read", .{@errorName(err)}),
        };
    }

    /// Hand what the jar has queued for its profile to the storage sequence
    /// now: the Browser's end, before the sequence stops and its loop and
    /// its platform state end. Nothing without a profile. Never under the
    /// jar's lock.
    pub fn flush(self: *Self) void {
        if (self.persistence) |persistence| persistence.flush();
    }

    /// Store a cookie, replacing any existing cookie with the same identity
    /// (and keeping its creation-time), then garbage collect the cookie's
    /// host - which drops the cookie at once if it has already expired, so
    /// storing an expired cookie deletes the one it replaces.
    ///
    /// No policy is applied: layered cookies "Store a Cookie"
    /// (http_integration.storeCookie) decides whether a cookie may be stored
    /// and calls this.
    pub fn store(self: *Self, cookie: Cookie) !void {
        const old = self.findIdentity(cookie);
        if (cookie.isExpired()) {
            // Inserted and at once collected: the change is the old
            // cookie's removal, if there was one.
            if (old) |index| {
                self.removeAt(index);
                self.notify(.deleted, &cookie);
            }
        } else {
            // The holder's memory (`lockFor`): a Profile's cookie made with a
            // Browser's cache, which frees it anywhere it is replaced.
            var owned_cookie = try cookie.clone(self.heldMemory());
            errdefer owned_cookie.deinit();
            if (old) |index| {
                // RFC 6265bis 5.7 step 23: preserve creation-time. Keep
                // its position too, so a millisecond tie preserves the
                // original insertion order under the stable sort below.
                owned_cookie.creation_time = self.cookies.items[index].creation_time;
                self.cookies.items[index].deinit();
                self.cookies.items[index] = owned_cookie;
                if (self.persistence) |persistence| persistence.recordStored(&self.cookies.items[index]);
                self.notify(.changed, &self.cookies.items[index]);
            } else {
                try self.cookies.append(self.allocator, owned_cookie);
                if (self.persistence) |persistence| persistence.recordStored(&self.cookies.items[self.cookies.items.len - 1]);
                self.notify(.changed, &self.cookies.items[self.cookies.items.len - 1]);
            }
        }
        self.garbageCollect(cookie.domain orelse "");
    }

    /// The index of the cookie with `cookie`'s identity - its name, host
    /// (host-equal), host-only flag, path and partition key - if any.
    pub fn findIdentity(self: *const Self, cookie: Cookie) ?usize {
        for (self.cookies.items, 0..) |existing, index| {
            if (existing.hasSameIdentity(cookie)) return index;
        }
        return null;
    }

    /// A replacement no page observes ("Store a Cookie" step 18.2: the
    /// same value and web-visible attributes): the stored cookie takes the
    /// new cookie's priority and source - what no page reads - and no
    /// change is told (Chromium: CookieMonster's kNotWebObservable
    /// overwrite).
    pub fn updateUnobservable(self: *Self, index: usize, priority: Priority, source_scheme: SourceScheme, source_port: i32) void {
        const stored = &self.cookies.items[index];
        if (stored.priority == priority and stored.source_scheme == source_scheme and stored.source_port == source_port) return;
        stored.priority = priority;
        stored.source_scheme = source_scheme;
        stored.source_port = source_port;
        if (self.persistence) |persistence| persistence.recordStored(stored);
    }

    /// Delete the cookie at `index` from the store, telling the change hook
    /// it is `deleted` - an explicit deletion (a DevTools client's), as
    /// Chromium's CookieMonster::DeleteCanonicalCookie dispatches one.
    pub fn deleteAt(self: *Self, index: usize) void {
        self.collectAt(index);
    }

    /// Delete every cookie, telling the change hook of each (Chromium's
    /// CookieManager::DeleteCookies with an empty filter: each deletion is
    /// dispatched).
    pub fn deleteAll(self: *Self) void {
        while (self.cookies.items.len > 0) self.collectAt(self.cookies.items.len - 1);
    }

    /// Every cookie in the store, expired ones collected first, sorted as
    /// retrieval sorts (`sortCookies`) - copies, the list the caller's (with
    /// the jar's allocator). No last-access-time moves: this is no
    /// retrieval for a request (Chromium's CookieMonster::GetAllCookies,
    /// "called to scrape the cookie list for management UI or similar",
    /// sorts with its CookieSorter and touches none).
    pub fn snapshot(self: *Self) !std.ArrayListUnmanaged(Cookie) {
        var result: std.ArrayListUnmanaged(Cookie) = .empty;
        errdefer {
            for (result.items) |*c| c.deinit();
            result.deinit(self.allocator);
        }
        self.removeExpired();
        try result.ensureTotalCapacity(self.allocator, self.cookies.items.len);
        for (self.cookies.items) |cookie| result.appendAssumeCapacity(try cookie.clone(self.allocator));
        sortCookies(result.items);
        return result;
    }

    /// Remove and free the cookie at `index`.
    pub fn removeAt(self: *Self, index: usize) void {
        var removed = self.cookies.orderedRemove(index);
        if (self.persistence) |persistence| persistence.recordRemoved(&removed);
        removed.deinit();
    }

    /// Remove the cookie at `index` from the store - expired or evicted -
    /// telling the change hook it is `deleted`.
    fn collectAt(self: *Self, index: usize) void {
        var removed = self.cookies.orderedRemove(index);
        defer removed.deinit();
        if (self.persistence) |persistence| persistence.recordRemoved(&removed);
        self.notify(.deleted, &removed);
    }

    /// Retrieve cookies matching the given options
    /// (layered cookies "Retrieve Cookies"), sorted, their last-access-time
    /// updated. The list and its cookies are the caller's.
    pub fn retrieve(self: *Self, options: RetrieveOptions) !std.ArrayListUnmanaged(Cookie) {
        // The caller's memory for the copies and the list (`options.memory`).
        const memory = options.memory orelse self.allocator;
        var result: std.ArrayListUnmanaged(Cookie) = .empty;
        errdefer {
            for (result.items) |*c| c.deinit();
            result.deinit(memory);
        }

        // An expired cookie is no longer in the store.
        self.removeExpired();

        // 2. The cookies that meet the conditions.
        for (self.cookies.items) |*cookie| {
            if (cookieMatches(cookie, options)) {
                // 4. Set the last-access-time of each cookie to now.
                cookie.touch();
                if (self.persistence) |persistence| persistence.recordAccess(cookie);
                var cloned = try cookie.clone(memory);
                errdefer cloned.deinit();
                try result.append(memory, cloned);
            }
        }

        // 3. Sort them.
        sortCookies(result.items);

        return result;
    }

    pub fn delete(self: *Self, name: []const u8, domain: ?[]const u8, path: []const u8) usize {
        var deleted: usize = 0;
        var i: usize = 0;

        while (i < self.cookies.items.len) {
            const cookie = &self.cookies.items[i];

            const name_match = std.mem.eql(u8, cookie.name, name);
            const domain_match = if (domain) |d|
                if (cookie.domain) |cd| std.ascii.eqlIgnoreCase(cd, d) else false
            else
                true;
            const path_match = std.mem.eql(u8, cookie.path, path);

            if (name_match and domain_match and path_match) {
                self.removeAt(i);
                deleted += 1;
            } else {
                i += 1;
            }
        }

        return deleted;
    }

    /// Clear all cookies
    pub fn clear(self: *Self) void {
        for (self.cookies.items) |*cookie| {
            cookie.deinit();
        }
        self.cookies.clearRetainingCapacity();
        if (self.persistence) |persistence| persistence.recordCleared();
    }

    /// Get the number of cookies
    pub fn count(self: Self) usize {
        return self.cookies.items.len;
    }

    /// Set the expiry time of every cookie matching `options` in the past and
    /// remove them (WebDriver "delete cookies": the change hook hears each as
    /// `deleted`). Returns how many went.
    pub fn expireMatching(self: *Self, options: RetrieveOptions) usize {
        const past = nowMillis() - 1000;
        var expired: usize = 0;
        for (self.cookies.items) |*cookie| {
            if (!cookieMatches(cookie, options)) continue;
            cookie.expiry_time = past;
            expired += 1;
        }
        if (expired > 0) self.removeExpired();
        return expired;
    }

    /// Remove all expired cookies (layered cookies "Remove Expired Cookies").
    pub fn removeExpired(self: *Self) void {
        var i: usize = 0;
        while (i < self.cookies.items.len) {
            if (self.cookies.items[i].isExpired()) {
                self.collectAt(i);
            } else {
                i += 1;
            }
        }
    }

    /// Layered cookies "Garbage Collect Cookies" given `host`: the expired
    /// cookies, then the host's excess, then the store's.
    pub fn garbageCollect(self: *Self, host: []const u8) void {
        self.removeExpired();
        self.removeExcessForHost(host);
        self.removeGlobalExcess();
    }

    /// Whether `cookie` matches the retrieve options (layered cookies
    /// "Retrieve Cookies" step 2) - also what makes a change observable for
    /// a URL (Cookie Store "observable changes").
    pub fn cookieMatches(cookie: *const Cookie, options: RetrieveOptions) bool {
        // Name filter
        if (options.name) |name| {
            if (!std.mem.eql(u8, cookie.name, name)) {
                return false;
            }
        }

        // A host-only cookie's host is host-equal to host; any other's is
        // one host Domain-Matches.
        const domain = cookie.domain orelse return false;
        if (cookie.host_only) {
            if (!std.ascii.eqlIgnoreCase(options.host, domain)) return false;
        } else {
            if (!domain_matching.domainMatches(options.host, domain)) return false;
        }

        // path Path-Matches cookie's path.
        if (!domain_matching.pathMatches(options.path, cookie.path)) {
            return false;
        }

        // A secure cookie goes only where isSecure.
        if (cookie.secure and !options.is_secure) {
            return false;
        }

        // An HttpOnly cookie only where httpOnlyAllowed.
        if (cookie.http_only and !options.is_http) {
            return false;
        }

        // RFC 6265bis 5.8.3: the mode selects the allowed SameSite flags.
        // 5.6.7.2's unsafe-navigation grace applies only to recent Default
        // cookies; an explicit Lax cookie never gets that exception.
        const allowed = switch (cookie.same_site) {
            .strict => options.same_site == .strict_or_less,
            .lax => options.same_site == .strict_or_less or options.same_site == .lax_or_less,
            .unset => switch (options.same_site) {
                .none => false,
                .lax_allowing_unsafe => nowMillis() -| cookie.creation_time <= 120_000,
                else => true,
            },
            .none => true,
        };
        if (!allowed) return false;

        // Partitioned cookie isolation (CHIPS)
        if (cookie.partition_key) |pk| {
            if (options.partition_key) |req_pk| {
                if (!pk.eql(req_pk)) {
                    return false;
                }
            } else {
                // Partitioned cookie but no partition key in request
                return false;
            }
        }

        return true;
    }

    /// RFC 6265bis 5.8.3 step 4: longer paths first, then earlier creation
    /// time. This is serialized byte length, not the layered draft's URL
    /// path-list size: Chromium CookieMonster::CookieSorter and all three
    /// browsers' cookies/ordering tests use the former.
    /// RFC 6265bis 5.8.3 step 2 (layered cookies "Retrieve Cookies" step 3):
    /// "Cookies with longer paths are listed before cookies with shorter
    /// paths. Among cookies that have equal-length path fields, cookies with
    /// earlier creation-times are listed before cookies with later
    /// creation-times." A tie in both keeps the jar's order: the sort is
    /// stable.
    fn retrievalLessThan(_: void, a: Cookie, b: Cookie) bool {
        const a_size = a.path.len;
        const b_size = b.path.len;
        if (a_size != b_size) return a_size > b_size;
        return a.creation_time < b.creation_time;
    }

    /// The longest list sorted by insertion (`sortCookies`).
    const insertion_sort_max: usize = 32;

    /// Sort `cookies` into the retrieval order (`retrievalLessThan`), stably.
    /// A short list - every document.cookie read of an ordinary page - is
    /// sorted in place by insertion: std.mem.sort (std.sort.block) declares
    /// a 512-element cache of `Cookie` as `undefined` before it looks at the
    /// length, and ReleaseSafe fills it with 0xAA on every call - 512 x
    /// @sizeOf(Cookie), about 100 KB, for a list of one cookie, half of a
    /// document.cookie set-and-read (lane cookiecost1, GitHub #301: it grew
    /// with every field Cookie gained). A longer list keeps the block sort,
    /// whose fill is then small beside the list's copies. Both sorts are
    /// stable with one comparator, so the order is the same at every length
    /// (tests/cookiestore/cookiecost1_retrieval_order_test.zig).
    fn sortCookies(cookies: []Cookie) void {
        if (cookies.len <= insertion_sort_max) {
            std.sort.insertion(Cookie, cookies, {}, retrievalLessThan);
        } else {
            std.mem.sort(Cookie, cookies, {}, retrievalLessThan);
        }
    }

    /// Layered cookies "Remove Excess Cookies for a Host": while the host
    /// has more than the per-host limit, drop its least recently accessed
    /// cookie - a non-secure one while there is one.
    fn removeExcessForHost(self: *Self, host: []const u8) void {
        while (true) {
            var host_count: usize = 0;
            var victim: ?usize = null;
            var victim_secure = true;
            var victim_time: i64 = std.math.maxInt(i64);
            for (self.cookies.items, 0..) |cookie, index| {
                const domain = cookie.domain orelse continue;
                if (!std.ascii.eqlIgnoreCase(domain, host)) continue;
                host_count += 1;
                // Insecure before secure; within each, earliest access.
                const better = if (cookie.secure != victim_secure)
                    !cookie.secure
                else
                    cookie.last_access_time < victim_time;
                if (victim == null or better) {
                    victim = index;
                    victim_secure = cookie.secure;
                    victim_time = cookie.last_access_time;
                }
            }
            if (host_count <= MAX_COOKIES_PER_DOMAIN) return;
            self.collectAt(victim.?);
        }
    }

    /// Layered cookies "Remove Global Excess Cookies": while the store has
    /// more than its limit, drop the least recently accessed cookie.
    fn removeGlobalExcess(self: *Self) void {
        while (self.cookies.items.len > MAX_TOTAL_COOKIES) {
            var oldest: usize = 0;
            for (self.cookies.items, 0..) |cookie, index| {
                if (cookie.last_access_time < self.cookies.items[oldest].last_access_time) oldest = index;
            }
            self.collectAt(oldest);
        }
    }
};

// ============================================================================
// Tests
// ============================================================================

test "CookieJar - basic store and retrieve" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Create and store a cookie
    var cookie = try Cookie.init(allocator, "session", "abc123");
    defer cookie.deinit();
    cookie.secure = false;
    try cookie.setDomain("example.com");

    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 1), jar.count());

    // Retrieve it
    var cookies = try jar.retrieve(.{
        .host = "example.com",
        .path = "/",
        .is_http = true,
    });
    defer {
        for (cookies.items) |*c| c.deinit();
        cookies.deinit(allocator);
    }

    try std.testing.expectEqual(@as(usize, 1), cookies.items.len);
    try std.testing.expectEqualStrings("session", cookies.items[0].name);
    try std.testing.expectEqualStrings("abc123", cookies.items[0].value);
}

test "CookieJar - deduplication" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store first cookie
    var cookie1 = try Cookie.init(allocator, "session", "value1");
    defer cookie1.deinit();
    try cookie1.setDomain("example.com");
    try jar.store(cookie1);

    // Store second cookie with same identity but different value
    var cookie2 = try Cookie.init(allocator, "session", "value2");
    defer cookie2.deinit();
    try cookie2.setDomain("example.com");
    try jar.store(cookie2);

    // Should still only have one cookie
    try std.testing.expectEqual(@as(usize, 1), jar.count());

    // Retrieve and verify it's the new value
    var cookies = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
    });
    defer {
        for (cookies.items) |*c| c.deinit();
        cookies.deinit(allocator);
    }

    try std.testing.expectEqualStrings("value2", cookies.items[0].value);
}

test "CookieJar - domain matching" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store a domain cookie
    var cookie = try Cookie.init(allocator, "token", "xyz");
    defer cookie.deinit();
    try cookie.setDomain("example.com");
    try jar.store(cookie);

    // Should match subdomain
    var cookies = try jar.retrieve(.{
        .host = "www.example.com",
        .is_http = true,
    });
    defer {
        for (cookies.items) |*c| c.deinit();
        cookies.deinit(allocator);
    }

    try std.testing.expectEqual(@as(usize, 1), cookies.items.len);
}

test "CookieJar - path matching" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store cookies with different paths
    var cookie1 = try Cookie.init(allocator, "root", "1");
    defer cookie1.deinit();
    try cookie1.setDomain("example.com");
    try cookie1.setPath("/");
    try jar.store(cookie1);

    var cookie2 = try Cookie.init(allocator, "app", "2");
    defer cookie2.deinit();
    try cookie2.setDomain("example.com");
    try cookie2.setPath("/app");
    try jar.store(cookie2);

    // Request to /app should get both
    var cookies1 = try jar.retrieve(.{
        .host = "example.com",
        .path = "/app/page",
        .is_http = true,
    });
    defer {
        for (cookies1.items) |*c| c.deinit();
        cookies1.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 2), cookies1.items.len);

    // Request to /other should only get root
    var cookies2 = try jar.retrieve(.{
        .host = "example.com",
        .path = "/other",
        .is_http = true,
    });
    defer {
        for (cookies2.items) |*c| c.deinit();
        cookies2.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 1), cookies2.items.len);
    try std.testing.expectEqualStrings("root", cookies2.items[0].name);
}

test "CookieJar - HttpOnly filtering" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store an HttpOnly cookie
    var cookie = try Cookie.init(allocator, "session", "secret");
    defer cookie.deinit();
    try cookie.setDomain("example.com");
    cookie.http_only = true;
    try jar.store(cookie);

    // HTTP request should see it
    var http_cookies = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
    });
    defer {
        for (http_cookies.items) |*c| c.deinit();
        http_cookies.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 1), http_cookies.items.len);

    // Non-HTTP (JavaScript) should not see it
    var js_cookies = try jar.retrieve(.{
        .host = "example.com",
        .is_http = false,
    });
    defer {
        for (js_cookies.items) |*c| c.deinit();
        js_cookies.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 0), js_cookies.items.len);
}

test "CookieJar - Secure filtering" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store a Secure cookie
    var cookie = try Cookie.init(allocator, "token", "secure123");
    defer cookie.deinit();
    try cookie.setDomain("example.com");
    cookie.secure = true;
    try jar.store(cookie);

    // HTTPS should see it
    var secure_cookies = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
        .is_secure = true,
    });
    defer {
        for (secure_cookies.items) |*c| c.deinit();
        secure_cookies.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 1), secure_cookies.items.len);

    // HTTP should not see it
    var insecure_cookies = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
        .is_secure = false,
    });
    defer {
        for (insecure_cookies.items) |*c| c.deinit();
        insecure_cookies.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 0), insecure_cookies.items.len);
}

test "CookieJar - SameSite filtering" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store cookies with different SameSite values
    var strict_cookie = try Cookie.init(allocator, "strict", "1");
    defer strict_cookie.deinit();
    try strict_cookie.setDomain("example.com");
    strict_cookie.same_site = .strict;
    try jar.store(strict_cookie);

    var lax_cookie = try Cookie.init(allocator, "lax", "2");
    defer lax_cookie.deinit();
    try lax_cookie.setDomain("example.com");
    lax_cookie.same_site = .lax;
    try jar.store(lax_cookie);

    // Same-site request should get both
    var same_site = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
        .same_site = .strict_or_less,
    });
    defer {
        for (same_site.items) |*c| c.deinit();
        same_site.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 2), same_site.items.len);

    // "lax-or-less" should only get lax
    var cross_safe = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
        .same_site = .lax_or_less,
    });
    defer {
        for (cross_safe.items) |*c| c.deinit();
        cross_safe.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 1), cross_safe.items.len);
    try std.testing.expectEqualStrings("lax", cross_safe.items[0].name);

    // "unset-or-less" should get neither
    var cross_unsafe = try jar.retrieve(.{
        .host = "example.com",
        .is_http = true,
        .same_site = .unset_or_less,
    });
    defer {
        for (cross_unsafe.items) |*c| c.deinit();
        cross_unsafe.deinit(allocator);
    }
    try std.testing.expectEqual(@as(usize, 0), cross_unsafe.items.len);

    // A cookie with no SameSite ("unset") goes in "unset-or-less" too, and
    // a SameSite=None one in every mode.
    var unset_cookie = try Cookie.init(allocator, "unset", "3");
    defer unset_cookie.deinit();
    try unset_cookie.setDomain("example.com");
    unset_cookie.same_site = .unset;
    try jar.store(unset_cookie);
    var none_cookie = try Cookie.init(allocator, "none", "4");
    defer none_cookie.deinit();
    try none_cookie.setDomain("example.com");
    none_cookie.same_site = .none;
    none_cookie.secure = true;
    try jar.store(none_cookie);
    const Case = struct { mode: SameSiteMode, count: usize };
    for ([_]Case{ .{ .mode = .strict_or_less, .count = 4 }, .{ .mode = .lax_or_less, .count = 3 }, .{ .mode = .unset_or_less, .count = 2 }, .{ .mode = .none, .count = 1 } }) |case| {
        var got = try jar.retrieve(.{ .host = "example.com", .is_http = true, .is_secure = true, .same_site = case.mode });
        defer {
            for (got.items) |*c| c.deinit();
            got.deinit(allocator);
        }
        try std.testing.expectEqual(case.count, got.items.len);
    }
}

test "CookieJar - delete" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store cookies
    var cookie1 = try Cookie.init(allocator, "a", "1");
    defer cookie1.deinit();
    try cookie1.setDomain("example.com");
    try jar.store(cookie1);

    var cookie2 = try Cookie.init(allocator, "b", "2");
    defer cookie2.deinit();
    try cookie2.setDomain("example.com");
    try jar.store(cookie2);

    try std.testing.expectEqual(@as(usize, 2), jar.count());

    // Delete one
    const deleted = jar.delete("a", "example.com", "/");
    try std.testing.expectEqual(@as(usize, 1), deleted);
    try std.testing.expectEqual(@as(usize, 1), jar.count());
}

test "CookieJar - expired cookies" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store an expired cookie (shouldn't be stored)
    var expired = try Cookie.init(allocator, "old", "data");
    defer expired.deinit();
    try expired.setDomain("example.com");
    expired.expiry_time = clock.wallMillis() - 1000; // In the past
    try jar.store(expired);

    // Should not be stored
    try std.testing.expectEqual(@as(usize, 0), jar.count());
}

test "CookieJar - sorting" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Store cookies with different paths (longer should come first)
    var short = try Cookie.init(allocator, "short", "1");
    defer short.deinit();
    try short.setDomain("example.com");
    try short.setPath("/a");
    try jar.store(short);

    // Create second cookie with manually different creation time
    var long = try Cookie.init(allocator, "long", "2");
    long.creation_time = short.creation_time + 1000; // Ensure different creation time
    defer long.deinit();
    try long.setDomain("example.com");
    try long.setPath("/a/b/c");
    try jar.store(long);

    var cookies = try jar.retrieve(.{
        .host = "example.com",
        .path = "/a/b/c/d",
        .is_http = true,
    });
    defer {
        for (cookies.items) |*c| c.deinit();
        cookies.deinit(allocator);
    }

    // Longer path should come first
    try std.testing.expectEqual(@as(usize, 2), cookies.items.len);
    try std.testing.expectEqualStrings("long", cookies.items[0].name);
    try std.testing.expectEqualStrings("short", cookies.items[1].name);
}

const HookLog = struct {
    changed: usize = 0,
    deleted: usize = 0,
    last_name: [16]u8 = undefined,
    last_len: usize = 0,

    fn record(context: ?*anyopaque, change_type: ChangeType, cookie: *const Cookie) void {
        const self: *HookLog = @ptrCast(@alignCast(context.?));
        switch (change_type) {
            .changed => self.changed += 1,
            .deleted => self.deleted += 1,
        }
        self.last_len = @min(cookie.name.len, self.last_name.len);
        @memcpy(self.last_name[0..self.last_len], cookie.name[0..self.last_len]);
    }
};

test "CookieJar - the change hook hears inserts, replacements and removals, once each" {
    const allocator = std.testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    var log: HookLog = .{};
    jar.on_change = .{ .callback = &HookLog.record, .context = &log };

    var cookie = try Cookie.init(allocator, "a", "1");
    defer cookie.deinit();
    try cookie.setDomain("example.com");
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 1), log.changed);

    // A replacement is one `changed`, never a delete plus an add.
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 2), log.changed);
    try std.testing.expectEqual(@as(usize, 0), log.deleted);

    // An expired cookie replacing it is its deletion.
    cookie.expiry_time = 0;
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 1), log.deleted);
    try std.testing.expectEqualStrings("a", log.last_name[0..log.last_len]);
    try std.testing.expectEqual(@as(usize, 0), jar.count());

    // An expired cookie with nothing to replace changes nothing.
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 1), log.deleted);
    try std.testing.expectEqual(@as(usize, 2), log.changed);

    // One that expires in the store is deleted when the store collects it.
    cookie.expiry_time = null;
    try jar.store(cookie);
    jar.cookies.items[0].expiry_time = 1;
    jar.removeExpired();
    try std.testing.expectEqual(@as(usize, 2), log.deleted);
}

test "CookieJar - every hearer hears every change; one that stopped hears no more" {
    const allocator = std.testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    // Two Browsers' listeners on one Profile's jar (lane conc1 B1b).
    var first_log: HookLog = .{};
    var second_log: HookLog = .{};
    var first: Hearer = .{ .hook = .{ .callback = &HookLog.record, .context = &first_log } };
    var second: Hearer = .{ .hook = .{ .callback = &HookLog.record, .context = &second_log } };
    jar.hear(&first);
    jar.hear(&second);

    var cookie = try Cookie.init(allocator, "a", "1");
    defer cookie.deinit();
    try cookie.setDomain("example.com");
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 1), first_log.changed);
    try std.testing.expectEqual(@as(usize, 1), second_log.changed);

    // Held: both hear it at unlock, once.
    jar.lock();
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 1), first_log.changed);
    jar.unlock();
    try std.testing.expectEqual(@as(usize, 2), first_log.changed);
    try std.testing.expectEqual(@as(usize, 2), second_log.changed);

    jar.stopHearing(&first);
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 2), first_log.changed);
    try std.testing.expectEqual(@as(usize, 3), second_log.changed);
    jar.stopHearing(&second);
    try jar.store(cookie);
    try std.testing.expectEqual(@as(usize, 3), second_log.changed);
}
