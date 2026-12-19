//! The HTTP cache of one Browser (RFC 9111; Fetch 2.8 "determine the HTTP
//! cache partition"): every partition's stored responses, in memory.
//!
//! Owned by the Browser's network context (`NetworkContext.http_cache`, made
//! by `configure` from BrowserConfig.http_cache) and so shared by every agent
//! and thread of that Browser and by no other Browser - Chromium's
//! network::NetworkContext owns its net::HttpCache the same way. A request
//! reaches it through the network context it carries.
//!
//! One stored response per key, the key being Fetch's network partition key
//! (the partition: "the unique HTTP cache associated with key"), the URL
//! without its fragment, and whether the request included credentials
//! (HTTP-network-or-cache fetch's includeCredentials, steps 8.3-8.4): a
//! response fetched with cookies never answers a request sent without them,
//! nor the reverse. Fetch keys the partition only; Chromium splits on
//! credentials (net::features::kSplitCacheByIncludeCredentials: HttpCache's
//! "_cn" key prefix when the request does not allow credentials) and
//! Firefox too (LOAD_ANONYMOUS: the "a," key prefix), Safari does not - the
//! majority (golden rule 2; html/cross-origin-embedder-policy/
//! credentialless/cache.window.js: C and F pass, S fails, wpt.fyi
//! cc74d2669f). GET only. Chrome 155, Firefox 158 and Safari 27 all
//! keep one response per URL: each fails fetch/http-cache/vary.any.html
//! "HTTP cache doesn't invalidate existing Vary response" (wpt.fyi
//! 23b0b89b1a), which needs two variants side by side - so a response that
//! varies replaces the one stored (golden rule 2: the browsers agree).
//!
//! Threads: one mutex guards the map, the LRU list and the byte count - no
//! allocation, copy or parse happens under it but the map insert. Stored
//! responses are immutable once published and reference-counted: `lookup`
//! hands out a reference taken under the lock, read outside it; a response
//! replaced or evicted while read stays alive until its reader releases it.
//!
//! The core is reference-counted too: the network context holds one
//! reference and each body writer still collecting a body (transaction.zig)
//! one more, so a writer that ends after the Browser's network did (a body
//! pipe can outlive its fetch while script holds the Response) finds the
//! cache closed and drops its response - no teardown order is assumed.
//!
//! Limits (Config): `max_bytes` (default 50 MiB, Chromium's in-memory
//! backend's cap - MemBackendImpl, kMaxMemoryCacheSize; Firefox's automatic
//! memory capacity caps at 32 MiB) and an entry cap of an eighth of it
//! (Chromium MemBackendImpl::MaxFileSize, max_size_ / 8; Gecko's
//! EntryIsTooBig derives the same eighth). Least recently used responses go
//! first, down to 90% of the cap (MemBackendImpl::EvictIfNeeded: "Evict 10%
//! more than necessary to avoid evicting on every insertion").
//!
//! Responses on their way (GitHub #570, [ruling hc1-1]): a GET the network
//! is answering registers an `InFlight` record for its key while its request
//! is out, until its response is stored or never will be. A later request
//! for that key waits for it rather than asking the network again, and then
//! looks again (transaction.zig `Begin.wait`): RFC 9111 4 lets a cache
//! "collapse requests" - "use a response that is stored or storable to
//! satisfy multiple requests". The records are in a map of their own beside
//! the stored responses, under the same mutex; each is counted, its waiters
//! and its writer each holding a reference, and read without the lock.
//!
//! Keys whose responses are not worth waiting for (GitHub #583, [ruling
//! hc2-1]): a waiter cannot know before its writer's headers whether the
//! response will answer it, so the first pair of requests for a key waits
//! that long - Chrome and Firefox too. When the headers say the response
//! could not answer the request that waited (not stored, stale on arrival,
//! no-cache, Vary: *, too big), the cache remembers the key (`ReuseMemo`):
//! its next writers register nothing, so later requests for it overlap
//! rather than queueing behind each other's headers every round, until a
//! response of the key that can be reused forgets it. The three browsers,
//! measured with Promise.all of two fetch()es of one URL whose headers come
//! after 1 s, with no freshness and no validators (Chrome 159.0.8154.60,
//! Firefox 161.0.1, Safari 27.3, 2026-12-17; lane hc2's probe):
//! - Chrome: 2016 ms, the second request sent when the first's headers came
//!   (+1010 ms) - every round: the cache lock holds each transaction behind
//!   the entry's headers transaction (net/http/http_cache.cc
//!   AddTransactionToEntry, DoneWithResponseHeaders, ProcessDoneHeadersQueue;
//!   20 s bound, http_cache_transaction.cc AddCacheLockTimeoutHandler, at
//!   159.0.8154.60), and an uncacheable response leaves no trace of itself.
//! - Firefox: 2056 ms, the same order: no consumer gets an entry being
//!   written before its metadata are (netwerk/cache2/CacheEntry.cpp
//!   InvokeCallback, "callback bypassed"), and a body that is not resumable
//!   is waited for to its end (nsHttpChannel::OnCacheEntryCheck,
//!   RECHECK_AFTER_WRITE_FINISHED; FIREFOX_161_0_1_RELEASE).
//! - Safari: 1006 ms, both at once: WebKit's cache never waits
//!   (Source/WebKit/NetworkProcess/cache/NetworkCache.cpp Cache::retrieve,
//!   WebKit c43a27df7998), and so never collapses a cacheable pair either.
//! Crane keeps the wait (a cacheable pair costs one request, as in Chrome
//! and Firefox) and adds the memo: a pair of polls of one uncacheable URL -
//! two tabs of an app long-polling, two components fetching one API at
//! once - pays the first round's wait only, not every round's (up to the
//! 20 s bound in Chrome). RFC 9111 4 makes collapsing a MAY, so neither
//! choice departs from it. A key wrongly remembered (a tag collision, or a
//! key whose responses became cacheable) costs one request more than a
//! collapse, never a wrong answer.
//!
//! A response that needs validation but carries a validator (an ETag, a
//! Last-Modified) is not waited for in vain (GitHub #588): its waiters wait
//! for its write to end, then revalidate what was stored - a conditional
//! request a 304 answers, the body not sent twice - as Firefox 161 does;
//! Chrome 159 sends the conditional request at the headers and joins the
//! writer (transaction.zig `Transaction.store` says why Crane does not).
//! The key is remembered all the same: the next pair of requests for it
//! both find the stored response and revalidate side by side, where Chrome
//! and Firefox hold the second behind the first one's 304 and then
//! revalidate again (Safari 27.3 sends both at once).
//!
//! Every GET write that may be stored is registered, whether requests may
//! wait for it or not (`InFlight.waitable`): the records of one key form a
//! list, newest first, and an unsafe request's invalidation (RFC 9111 4.4)
//! dooms each of them (GitHub #571) - a doomed write stores nothing, and its
//! waiters ask the network at once. Chromium dooms the active entry from
//! the unsafe transaction's invalidation (net/http/http_cache.cc
//! DoomActiveEntry, at 159.0.8154.60), and its queued transactions restart.

const std = @import("std");
const Allocator = std.mem.Allocator;
const StoredResponse = @import("stored_response.zig").StoredResponse;
const platform = @import("platform");
const storage = @import("storage");
const Persistence = @import("persistence.zig").Persistence;
const invariant = @import("invariant");
const request_client = @import("../internal/request_client.zig");

pub const Config = struct {
    /// The cap on everything stored, in bytes. 0: no HTTP cache at all.
    max_bytes: usize = 50 * 1024 * 1024,
    /// The cap on one stored response; null: max_bytes / 8.
    max_entry_bytes: ?usize = null,
    /// How long, in all, a request may wait for a response of its key that
    /// another fetch is bringing (`InFlight`) before it asks the network
    /// itself, in milliseconds; 0: requests never wait (each asks the
    /// network, as WebKit's cache has them). 20 s is Chromium's cache lock
    /// (net/http/http_cache_transaction.cc AddCacheLockTimeoutHandler,
    /// timeout_milliseconds) and Gecko's backstop
    /// (network.cache.entry_wait_timeout_ms, nsHttpChannel::
    /// OnCacheWaitTimeout).
    in_flight_wait_ms: u32 = 20 * std.time.ms_per_s,
    /// Once that response's headers are in, how long its body may go without
    /// a byte before its waiters stop waiting, in milliseconds. A body whose
    /// own reader stopped reading pauses its transfer (body_pipe.zig's
    /// high-water mark) and would hold them the whole `in_flight_wait_ms`.
    /// 5 s is Gecko's suspended writer (network.cache.suspended_writer_
    /// delay_ms, nsHttpChannel::OnSuspendTimeout -> SetBypassWriterLock).
    in_flight_stall_ms: u32 = 5 * std.time.ms_per_s,
};

/// A response on its way from the network for one cache key (GitHub #570,
/// [ruling hc1-1]): registered by the fetch whose request is out (its
/// writer: transaction.zig `Transaction.requestSent`), and settled once its
/// response is stored or never will be. A request for that key that the
/// cache cannot answer waits for it to settle and then looks again.
///
/// Counted: the cache's map holds a reference while the record is
/// registered, its writer one until it settles it, and each waiter one.
/// Read on any thread without the cache's lock - every field the waiters
/// read is atomic or fixed at creation - and never points back at the cache,
/// so a waiter outlives it safely. Freed by its last holder, with the
/// allocator it was made with (the cache's).
pub const InFlight = struct {
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    /// Its response was stored, or will not be: its waiters look again.
    settled: std.atomic.Value(bool) = .init(false),
    /// Its response's headers are in: its body is arriving.
    headed: std.atomic.Value(bool) = .init(false),
    /// Bumped with its headers and with each chunk of its body (relaxed): a
    /// waiter that sees it unchanged for `stall_ms` stops waiting.
    progress: std.atomic.Value(u32) = .init(0),
    /// A request waited for it (`noteWaiter`): if its response turns out
    /// not to be reusable, its key is remembered (`HttpCache.ReuseMemo`).
    waited: std.atomic.Value(bool) = .init(false),
    /// An unsafe request to its URL succeeded while it was on its way
    /// (`HttpCache.invalidate`; GitHub #571): what it brings is not stored.
    /// Set and read under the cache's mutex, where it decides; atomic for
    /// the waiters' reads without it.
    doomed: std.atomic.Value(bool) = .init(false),
    /// Requests for its key may wait for it: false for a key the cache
    /// remembers (`HttpCache.ReuseMemo`) or when waits are off. Fixed
    /// before the record is registered.
    waitable: bool = true,
    /// Under the cache's mutex: the next older record of its key, while
    /// both are registered (`HttpCache.in_flight`).
    next_writer: ?*InFlight = null,
    /// Who registered it (its request's address): a fetch never waits for
    /// its own response - a 401's or a 421's retry runs the cache step
    /// again with the same request.
    owner: usize,
    /// The cache's `Config.in_flight_wait_ms` and `in_flight_stall_ms` when
    /// it was registered.
    wait_ms: u32,
    stall_ms: u32,
    /// The key. OWNED: the record outlives its writer's request.
    partition: []u8,
    url: []u8,
    credentialed: bool,

    fn create(allocator: Allocator, partition: []const u8, url: []const u8, credentialed: bool, owner: usize, config: Config) Allocator.Error!*InFlight {
        const self = try allocator.create(InFlight);
        errdefer allocator.destroy(self);
        const own_partition = try allocator.dupe(u8, partition);
        errdefer allocator.free(own_partition);
        self.* = .{
            .allocator = allocator,
            .owner = owner,
            .wait_ms = config.in_flight_wait_ms,
            .stall_ms = config.in_flight_stall_ms,
            .partition = own_partition,
            .url = try allocator.dupe(u8, url),
            .credentialed = credentialed,
        };
        return self;
    }

    pub fn retain(self: *InFlight) void {
        _ = self.refs.fetchAdd(1, .monotonic);
    }

    pub fn release(self: *InFlight) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        const allocator = self.allocator;
        allocator.free(self.partition);
        allocator.free(self.url);
        allocator.destroy(self);
    }

    /// Whether its response was stored or never will be. Its writer
    /// published a stored response before settling, so a look after this
    /// finds it.
    pub fn isSettled(self: *const InFlight) bool {
        return self.settled.load(.acquire);
    }

    pub fn isDoomed(self: *const InFlight) bool {
        return self.doomed.load(.acquire);
    }

    pub fn hasHead(self: *const InFlight) bool {
        return self.headed.load(.acquire);
    }

    pub fn progressCount(self: *const InFlight) u32 {
        return self.progress.load(.monotonic);
    }

    /// The writer: the response's headers are in, its body arriving.
    pub fn noteHead(self: *InFlight) void {
        _ = self.progress.fetchAdd(1, .monotonic);
        self.headed.store(true, .release);
    }

    /// The writer: more of the body arrived.
    pub fn noteData(self: *InFlight) void {
        _ = self.progress.fetchAdd(1, .monotonic);
    }

    /// A request waits for it (transaction.zig `Begin.wait`).
    pub fn noteWaiter(self: *InFlight) void {
        self.waited.store(true, .release);
    }

    fn settle(self: *InFlight) void {
        self.settled.store(true, .release);
    }

    fn key(self: *const InFlight) HttpCache.Key {
        return .{ .partition = self.partition, .url = self.url, .credentialed = self.credentialed };
    }
};

/// The cache key's URL: the URL with its fragment removed (a fragment is
/// never sent; RFC 9111 4's "target URI").
pub fn keyUrl(url: []const u8) []const u8 {
    return url[0 .. std.mem.indexOfScalar(u8, url, '#') orelse url.len];
}

/// How a write of a key ended, for its waiters' sake (`HttpCache.endWriteAs`).
pub const WriteOutcome = enum {
    /// A response stored that a request may use without validation.
    reusable,
    /// A response came that a request could not use without validation, or
    /// not at all: not stored, stale on arrival, no-cache, Vary: *, too big.
    not_reusable,
    /// No response, or one that says nothing of the key's next one: a
    /// network error, the request terminated, a body that failed.
    unknown,
};

pub const HttpCache = struct {
    allocator: Allocator,
    config: Config,
    refs: std.atomic.Value(u32) = .init(1),
    mutex: std.Io.Mutex = .init,
    /// Under `mutex`: the owner closed it.
    closed: bool = false,
    map: std.HashMapUnmanaged(Key, *Node, KeyContext, 80) = .empty,
    /// Under `mutex`: bounds `map`'s tombstones. At its byte cap the cache
    /// takes each response at a URL it never saw and evicts the coldest,
    /// so std's map never grows and kept every eviction's tombstone: its
    /// free slots ran out and every lookup that missed walked the table
    /// (src/infra/tombstones.zig). The map holds `*Node`, and the LRU list
    /// runs through the nodes, never through the map's values, so a rehash
    /// moves nothing anyone holds; nothing walks the map.
    guard: @import("infra").tombstones.TombstoneGuard = .{},
    /// Most recently used first.
    lru_head: ?*Node = null,
    lru_tail: ?*Node = null,
    /// Under `mutex`: the sizes of the stored responses.
    bytes: usize = 0,
    /// How many responses are stored: read without the lock, so a lookup in
    /// an empty cache takes none.
    count: std.atomic.Value(usize) = .init(0),
    /// Under `mutex`: the responses on their way, a list per key, newest
    /// first (`beginWrite`, through `InFlight.next_writer`). The list holds
    /// a reference to each record; a key's strings are its newest record's.
    in_flight: std.HashMapUnmanaged(Key, *InFlight, KeyContext, 80) = .empty,
    /// Under `mutex`: `in_flight`'s tombstones (`guard`'s reason: every
    /// write that settles is a removal).
    in_flight_guard: @import("infra").tombstones.TombstoneGuard = .{},
    /// How many are registered: read without the lock, so a lookup while
    /// nothing is on its way probes nothing more.
    in_flight_count: std.atomic.Value(usize) = .init(0),
    /// Under `mutex` (its count read without): the keys whose last response
    /// could not answer a request that waited for it - their writers
    /// register nothing (the module's comment; GitHub #583).
    reuse_memo: ReuseMemo = .{},
    /// The second level under this one in the Browser's profile directory,
    /// when it has one (`attachProfile`; persistence.zig). Set once at
    /// Browser.init, before any request; called after `mutex` is released,
    /// never under it. Null: the cache is in memory alone.
    persistence: ?*Persistence = null,

    /// A fixed set of key tags (`KeyContext.hash`), the oldest replaced
    /// when it is full: no allocation, no strings kept. A tag shared by two
    /// keys makes the other one remembered too - which costs a collapse,
    /// never a wrong answer. The cache calls it under its mutex.
    pub const ReuseMemo = struct {
        /// Tag 0 marks an empty slot (`tagOf` never answers 0).
        slots: [len]u64 = @splat(0),
        /// The slot the next new tag takes: the oldest.
        next: usize = 0,
        /// How many slots hold a tag: read without the cache's lock, so a
        /// cache that remembers nothing takes none for it.
        count: std.atomic.Value(usize) = .init(0),

        /// 64 keys: the ones that had requests waiting on each other with
        /// nothing to show for it - few on any page.
        pub const len = 64;

        pub fn tagOf(partition: []const u8, url: []const u8, credentialed: bool) u64 {
            const h = KeyContext.hash(.{}, .{ .partition = partition, .url = url, .credentialed = credentialed });
            return if (h == 0) 1 else h;
        }

        pub fn contains(self: *const ReuseMemo, tag: u64) bool {
            return std.mem.indexOfScalar(u64, &self.slots, tag) != null;
        }

        pub fn remember(self: *ReuseMemo, tag: u64) void {
            if (self.contains(tag)) return;
            if (self.slots[self.next] == 0) _ = self.count.fetchAdd(1, .release);
            self.slots[self.next] = tag;
            self.next = (self.next + 1) % len;
        }

        pub fn forget(self: *ReuseMemo, tag: u64) void {
            const i = std.mem.indexOfScalar(u64, &self.slots, tag) orelse return;
            self.slots[i] = 0;
            _ = self.count.fetchSub(1, .release);
        }
    };

    const Key = struct {
        partition: []const u8,
        url: []const u8,
        /// The request included credentials.
        credentialed: bool,

        fn of(entry: *const StoredResponse) Key {
            return .{ .partition = entry.partition, .url = entry.url, .credentialed = entry.credentialed };
        }
    };

    const KeyContext = struct {
        pub fn hash(_: KeyContext, key: Key) u64 {
            var h = std.hash.Wyhash.init(0);
            std.hash.autoHash(&h, key.partition.len);
            h.update(key.partition);
            h.update(key.url);
            std.hash.autoHash(&h, key.credentialed);
            return h.final();
        }
        pub fn eql(_: KeyContext, a: Key, b: Key) bool {
            return a.credentialed == b.credentialed and std.mem.eql(u8, a.partition, b.partition) and std.mem.eql(u8, a.url, b.url);
        }
    };

    const Node = struct {
        entry: *StoredResponse,
        prev: ?*Node = null,
        next: ?*Node = null,
    };

    pub fn create(allocator: Allocator, config: Config) Allocator.Error!*HttpCache {
        const self = try allocator.create(HttpCache);
        self.* = .{ .allocator = allocator, .config = config };
        return self;
    }

    /// One more holder of the core (a body writer).
    pub fn retain(self: *HttpCache) void {
        _ = self.refs.fetchAdd(1, .monotonic);
    }

    /// A holder is done; the last frees the core.
    pub fn release(self: *HttpCache) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        std.debug.assert(self.map.count() == 0);
        invariant.assert(self.in_flight.count() == 0, @src());
        self.map.deinit(self.allocator);
        self.in_flight.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// The Browser has a profile directory (D6, the user's ruling
    /// 2026-11-21): its HTTP cache keeps a disk level in `browser`'s store
    /// "http_cache" (persistence.zig), capped from `available`, the free
    /// bytes of the profile's volume (null: unknown), committing on `timer`
    /// and writing on `sequence`, the Browser's storage sequence (lane
    /// prof2). Browser.init's (src/browser/profile_stores.zig), before any
    /// request.
    pub fn attachProfile(self: *HttpCache, browser: *platform.BrowserPlatform, timer: ?storage.profile.CommitTimer, sequence: *storage.StorageSequence, available: ?u64) Allocator.Error!void {
        std.debug.assert(self.persistence == null);
        self.persistence = try Persistence.create(self.allocator, browser, timer, sequence, available);
    }

    /// Hand what the disk level has queued to the storage sequence now: the
    /// Browser's end, before the sequence stops and its loop and its
    /// platform state end.
    /// The disk level that keeps `partition`'s responses: the profile's
    /// (`persistence`), except for an opaque top-level origin's partition,
    /// which lives in memory alone (GitHub #627, [ruling opq1-a]).
    ///
    /// Fetch 2.8 gives such a partition "the unique HTTP cache associated
    /// with key", the key being the opaque origin itself (2.7 step 4, HTML
    /// "obtain a site" step 1): a cache no other page reaches. It is cached -
    /// its own reloads of a resource are hits - but never written to disk,
    /// because its key names an origin that dies with its document and never
    /// recurs (the nonce in it is the Browser's own,
    /// fetch.internal.request_client.writeOpaqueTopLevelSite): a disk entry
    /// could never be read again, only take room from entries that can.
    /// The browsers split three ways: Chromium caches nothing for a
    /// transient key (net/http/http_cache.cc HttpCache::GenerateCacheKey
    /// returns nullopt for a transient NetworkIsolationKey: "Transient keys
    /// have no persistent string representation"), so a sandboxed page
    /// refetches everything; Gecko gives the null principal a partition of
    /// its own (caps/OriginAttributes.cpp PopulateTopLevelInfoFromURI: its
    /// partitionKey is "<uuid>.mozilla"), as the spec does; WebKit puts
    /// every opaque top-level origin in one partition (page/SecurityOrigin.cpp
    /// domainForCachePartition returns "" for an opaque origin), which lets
    /// two sandboxed pages see each other's entries - the cache probe that
    /// partitioning by top-level site exists to close (Van Goethem et al.,
    /// "Understanding Cross-site Leaks and Defenses", SecWeb 2021). Measured 2026-12-19 (wpt-results/lanes/opq1/probes): Chrome
    /// 159 refetched both fetches of a sandboxed page, Firefox 161 answered
    /// the second from the page's own partition and the other pages' first
    /// from none, Safari 27.3 answered a second sandboxed page from the
    /// first's. Crane: the spec's own partition (Firefox), in memory only.
    fn persistenceFor(self: *const HttpCache, partition: []const u8) ?*Persistence {
        if (request_client.isOpaqueTopLevelSite(partition)) return null;
        return self.persistence;
    }

    pub fn flushProfile(self: *HttpCache) void {
        if (self.persistence) |persistence| persistence.flush();
    }

    /// The owner's end: every stored response goes, nothing is stored from
    /// here, and the owner's reference is dropped. The disk level keeps what
    /// it wrote (the Browser flushed it first) and writes nothing here.
    pub fn close(self: *HttpCache) void {
        var gone: ?*Node = null;
        var flights: ?*InFlight = null;
        {
            lock(self);
            defer unlock(self);
            self.closed = true;
            gone = self.lru_head;
            self.lru_head = null;
            self.lru_tail = null;
            self.map.clearRetainingCapacity();
            self.guard.reset();
            self.bytes = 0;
            self.count.store(0, .release);
            // The responses on their way: nothing is stored from here, so
            // each settles (below, after the lock) - a waiter looks again and
            // finds no cache to wait on. Their lists are joined into one;
            // no one else reads a record's `next_writer` once its key is out
            // of the map (`unlink` finds nothing).
            var lists = self.in_flight.valueIterator();
            while (lists.next()) |head| {
                var last = head.*;
                while (last.next_writer) |older| last = older;
                last.next_writer = flights;
                flights = head.*;
            }
            self.in_flight.clearRetainingCapacity();
            self.in_flight_guard.reset();
            self.in_flight_count.store(0, .release);
        }
        freeNodes(self.allocator, gone);
        while (flights) |record| {
            flights = record.next_writer;
            record.next_writer = null;
            record.settle();
            record.release();
        }
        if (self.persistence) |persistence| persistence.destroy();
        self.persistence = null;
        self.release();
    }

    pub fn maxEntryBytes(self: *const HttpCache) usize {
        return self.config.max_entry_bytes orelse self.config.max_bytes / 8;
    }

    pub fn entryCount(self: *const HttpCache) usize {
        return self.count.load(.acquire);
    }

    pub fn byteCount(self: *HttpCache) usize {
        lock(self);
        defer unlock(self);
        return self.bytes;
    }

    /// The response stored for (`partition`, `url`, `credentialed`) - the
    /// URL as `keyUrl` gives it, `credentialed` the request's
    /// includeCredentials - with a reference the caller releases; null when
    /// there is none. Marks it most recently used. Allocates nothing.
    pub fn lookup(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool) ?*StoredResponse {
        return self.select(partition, url, credentialed, false).stored;
    }

    /// What the cache has for a key (`lookup`'s arguments): the stored
    /// response, if any, and - `with_in_flight` - the response on its way
    /// for it, if one is registered (`beginWrite`). Each with a reference the
    /// caller releases. Both are read under one lock, so a writer that
    /// publishes and then settles (`endWrite`) is seen with one or the other,
    /// never with neither. Allocates nothing (a disk level's load aside).
    pub fn select(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool, with_in_flight: bool) Selected {
        var found = self.selectMemory(partition, url, credentialed, with_in_flight);
        if (found.stored != null) {
            if (self.persistenceFor(partition)) |persistence| persistence.recordUse(partition, url, credentialed);
            return found;
        }
        // A miss here: the disk level's, if the Browser has a profile - the
        // response read from it is kept in memory from now on.
        const persistence = self.persistenceFor(partition) orelse return found;
        const loaded = persistence.load(self.allocator, partition, url, credentialed) orelse return found;
        loaded.retain();
        _ = self.insert(loaded, null, null);
        found.stored = loaded;
        return found;
    }

    /// `select`'s answer. Each reference is the caller's.
    pub const Selected = struct {
        stored: ?*StoredResponse = null,
        in_flight: ?*InFlight = null,
    };

    fn selectMemory(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool, with_in_flight: bool) Selected {
        // The records first: a writer publishes before it settles, so a
        // count of none here and a stored count read after cannot both miss
        // a response that was stored in between.
        const flying = with_in_flight and self.in_flight_count.load(.acquire) != 0;
        const stored = self.entryCount() != 0;
        if (!flying and !stored) return .{};
        lock(self);
        defer unlock(self);
        const key: Key = .{ .partition = partition, .url = url, .credentialed = credentialed };
        var found: Selected = .{};
        if (stored) if (self.map.get(key)) |node| {
            self.moveToFront(node);
            node.entry.retain();
            found.stored = node.entry;
        };
        // The waiter's reference is taken under the lock that removes the
        // map's (`endWrite`), and the map's is let go only after the removal
        // (docs/lessons/architecture-a-hold-is-put-under-the-lock-that-
        // removes-its-holder-and-let-go-after-the-removal.md).
        // The newest write is the one to wait for - unless no request may
        // wait for it, or it already said it will answer none.
        if (flying) if (self.in_flight.get(key)) |record| if (record.waitable and !record.isSettled()) {
            record.retain();
            found.in_flight = record;
        };
        return found;
    }

    /// The request of `owner` (its address) for the key is out to the
    /// network, and its response may be stored: register it, newest first
    /// in its key's list, so that an unsafe request's invalidation dooms it
    /// (`invalidate`) and - when it is `waitable` - a request for the key
    /// meanwhile waits for it (transaction.zig `Begin.wait`). Requests wait
    /// only for the newest. Not waitable: waits are off
    /// (`Config.in_flight_wait_ms` 0), or the key's last response could not
    /// answer a request that waited for it (`ReuseMemo`). Returns the
    /// writer's reference, which `endWrite` settles - or null when the
    /// cache is closed or there is no memory for the record.
    pub fn beginWrite(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool, owner: usize) ?*InFlight {
        const record = InFlight.create(self.allocator, partition, url, credentialed, owner, self.config) catch return null;
        const remembering = self.reuse_memo.count.load(.acquire) != 0;
        lock(self);
        defer unlock(self);
        if (self.closed) {
            record.release();
            return null;
        }
        record.waitable = self.config.in_flight_wait_ms != 0 and
            !(remembering and self.reuse_memo.contains(ReuseMemo.tagOf(partition, url, credentialed)));
        self.in_flight_guard.beforeInsert(&self.in_flight);
        const slot = self.in_flight.getOrPut(self.allocator, record.key()) catch {
            record.release();
            return null;
        };
        if (slot.found_existing) {
            record.next_writer = slot.value_ptr.*;
        } else {
            _ = self.in_flight_count.fetchAdd(1, .release);
        }
        // The key's strings are the newest record's.
        slot.key_ptr.* = record.key();
        slot.value_ptr.* = record;
        // The list's reference; the one it was made with is the writer's.
        record.retain();
        return record;
    }

    /// The writer of `record` is done with it: its response was stored -
    /// published before this - or never will be. It leaves its key's list,
    /// then settles (its waiters look again), and the writer's reference
    /// goes with it.
    pub fn endWrite(self: *HttpCache, record: *InFlight) void {
        var removed = false;
        {
            lock(self);
            defer unlock(self);
            removed = self.unlinkWrite(record);
        }
        record.settle();
        if (removed) record.release();
        record.release();
    }

    /// `settleWrite`, then `endWrite`.
    pub fn endWriteAs(self: *HttpCache, record: *InFlight, outcome: WriteOutcome) void {
        self.settleWrite(record, outcome);
        self.endWrite(record);
    }

    /// The writer of `record` knows how its write ends (`outcome`) - at its
    /// headers, when its response cannot answer a request, while its body
    /// still arrives to be stored - and its waiters look again now; the
    /// record stays registered until `endWrite`, so an invalidation still
    /// dooms it. A response that could not be reused, which a request
    /// waited for, has its key remembered (the `ReuseMemo`: the key's next
    /// writers are not waited for); a reusable one has it forgotten.
    pub fn settleWrite(self: *HttpCache, record: *InFlight, outcome: WriteOutcome) void {
        const memo = self.memoChange(outcome, record.waited.load(.acquire));
        if (memo != .none) {
            lock(self);
            defer unlock(self);
            self.changeMemo(memo, ReuseMemo.tagOf(record.partition, record.url, record.credentialed));
        }
        record.settle();
    }

    /// Under `mutex`: take `record` out of its key's list, if it is in it -
    /// a closed cache has emptied the lists. Whether it was.
    fn unlinkWrite(self: *HttpCache, record: *InFlight) bool {
        const slot = self.in_flight.getEntry(record.key()) orelse return false;
        if (slot.value_ptr.* == record) {
            if (record.next_writer) |older| {
                // The key's strings become the next record's.
                slot.key_ptr.* = older.key();
                slot.value_ptr.* = older;
            } else {
                self.in_flight.removeByPtr(slot.key_ptr);
                self.in_flight_guard.noteRemoval(&self.in_flight);
                _ = self.in_flight_count.fetchSub(1, .release);
            }
            record.next_writer = null;
            return true;
        }
        var previous = slot.value_ptr.*;
        while (previous.next_writer) |current| : (previous = current) {
            if (current != record) continue;
            previous.next_writer = record.next_writer;
            record.next_writer = null;
            return true;
        }
        return false;
    }

    /// Whether the key is remembered as one whose writers make no one wait.
    pub fn remembersNotReusable(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool) bool {
        lock(self);
        defer unlock(self);
        return self.reuse_memo.contains(ReuseMemo.tagOf(partition, url, credentialed));
    }

    const MemoChange = enum { none, remember, forget };

    /// What a write's `outcome` does to the memo: a response that could not
    /// be reused is remembered only if a request `waited` for it (a key
    /// nobody waits on costs nothing to register); a reusable one is
    /// forgotten - when anything is remembered at all (read without the
    /// lock: a key remembered meanwhile is forgotten by its next reusable
    /// response).
    fn memoChange(self: *const HttpCache, outcome: WriteOutcome, waited: bool) MemoChange {
        return switch (outcome) {
            .not_reusable => if (waited) .remember else .none,
            .reusable => if (self.reuse_memo.count.load(.acquire) != 0) .forget else .none,
            .unknown => .none,
        };
    }

    /// Under `mutex`.
    fn changeMemo(self: *HttpCache, change: MemoChange, tag: u64) void {
        switch (change) {
            .remember => self.reuse_memo.remember(tag),
            .forget => self.reuse_memo.forget(tag),
            .none => {},
        }
    }

    /// Store `entry` (its one reference taken), replacing what its key has,
    /// then evict the least recently used responses past the cap. A response
    /// over the entry cap, or a cache closed, keeps nothing.
    pub fn publish(self: *HttpCache, entry: *StoredResponse) void {
        self.insertAndPersist(entry, null, null);
    }

    /// `publish`, for the write `record` registered (`beginWrite`; null:
    /// none): nothing is stored if an invalidation doomed it - decided under
    /// the lock `invalidate` dooms it under, so the two never cross.
    pub fn publishWrite(self: *HttpCache, entry: *StoredResponse, record: ?*const InFlight) void {
        self.insertAndPersist(entry, null, record);
    }

    /// RFC 9111 4.3.4: `updated`, a 304's freshening of `old`, takes `old`'s
    /// place - if `old` is still the response its key has. Another stored
    /// since is newer, and is kept. (`updated`'s reference is taken.)
    pub fn replace(self: *HttpCache, old: *const StoredResponse, updated: *StoredResponse) void {
        self.insertAndPersist(updated, old, null);
    }

    /// `replace`, for the revalidation `record` registered (null: none):
    /// nothing is stored if an invalidation doomed it.
    pub fn replaceWrite(self: *HttpCache, old: *const StoredResponse, updated: *StoredResponse, record: ?*const InFlight) void {
        self.insertAndPersist(updated, old, record);
    }

    /// `insert`, and what it stored queued for the disk level.
    fn insertAndPersist(self: *HttpCache, entry: *StoredResponse, only_if: ?*const StoredResponse, write: ?*const InFlight) void {
        const persistence = self.persistenceFor(entry.partition) orelse {
            _ = self.insert(entry, only_if, write);
            return;
        };
        // A reference for the disk level, taken while the entry is surely
        // alive: once stored, another thread may evict and release it.
        entry.retain();
        if (self.insert(entry, only_if, write)) {
            persistence.recordPut(entry);
        } else entry.release();
    }

    /// Store `entry`, taking its reference: whether it was stored. Not when
    /// `write`, the write that brought it, was doomed (`invalidate`).
    fn insert(self: *HttpCache, entry: *StoredResponse, only_if: ?*const StoredResponse, write: ?*const InFlight) bool {
        if (entry.size > self.maxEntryBytes() or entry.size > self.config.max_bytes) {
            entry.release();
            return false;
        }
        const node = self.allocator.create(Node) catch {
            entry.release();
            return false;
        };
        node.* = .{ .entry = entry };
        var replaced: ?*StoredResponse = null;
        var evicted: ?*Node = null;
        defer {
            if (replaced) |r| r.release();
            freeNodes(self.allocator, evicted);
        }
        lock(self);
        defer unlock(self);
        if (self.closed or (write != null and write.?.isDoomed())) {
            self.allocator.destroy(node);
            entry.release();
            return false;
        }
        const key = Key.of(entry);
        if (self.map.get(key)) |existing| {
            if (only_if) |old| if (existing.entry != old) {
                self.allocator.destroy(node);
                entry.release();
                return false;
            };
            // The node stays; its entry - and the key's strings - are the
            // new one's.
            self.allocator.destroy(node);
            replaced = existing.entry;
            self.bytes -= existing.entry.size;
            existing.entry = entry;
            self.map.getKeyPtr(key).?.* = key;
            self.bytes += entry.size;
            self.moveToFront(existing);
        } else {
            self.guard.beforeInsert(&self.map);
            self.map.put(self.allocator, key, node) catch {
                self.allocator.destroy(node);
                entry.release();
                return false;
            };
            self.pushFront(node);
            self.bytes += entry.size;
            _ = self.count.fetchAdd(1, .release);
        }
        if (self.bytes > self.config.max_bytes) evicted = self.evictTo(self.config.max_bytes - self.config.max_bytes / 10);
        return true;
    }

    /// RFC 9111 4.4: remove what the partition stores for `url` - "the
    /// target URI", so the responses of credentialed and uncredentialed
    /// requests both.
    ///
    /// The responses on their way for the URL (`in_flight`) are doomed
    /// too (GitHub #571): each would otherwise be stored when its body
    /// ends, after this. Chromium dooms the active entry from the unsafe
    /// transaction's invalidation (net/http/http_cache.cc DoomActiveEntry,
    /// at 159.0.8154.60). A doomed write stores nothing (`publishWrite`,
    /// `replaceWrite`), and its waiters look again at once - and ask the
    /// network.
    pub fn invalidate(self: *HttpCache, partition: []const u8, url: []const u8) void {
        // The disk level's copies go too (after the lock, as every call to it).
        defer if (self.persistenceFor(partition)) |persistence| {
            persistence.recordDelete(partition, url, true);
            persistence.recordDelete(partition, url, false);
        };
        if (self.entryCount() == 0 and self.in_flight_count.load(.acquire) == 0) return;
        var gone: ?*Node = null;
        {
            lock(self);
            defer unlock(self);
            for ([_]bool{ true, false }) |credentialed| {
                var record = self.in_flight.get(.{ .partition = partition, .url = url, .credentialed = credentialed });
                while (record) |r| : (record = r.next_writer) {
                    r.doomed.store(true, .release);
                    r.settle();
                }
                if (self.map.fetchRemove(.{ .partition = partition, .url = url, .credentialed = credentialed })) |kv| {
                    self.guard.noteRemoval(&self.map);
                    self.unlink(kv.value);
                    kv.value.next = gone;
                    gone = kv.value;
                }
            }
        }
        freeNodes(self.allocator, gone);
    }

    /// Remove every response, in every partition, whose URL's origin is the
    /// serialized `origin` (Clear Site Data's "cache" type; its caller says
    /// whose rule).
    pub fn clearOrigin(self: *HttpCache, origin: []const u8) void {
        defer if (self.persistence) |persistence| persistence.deleteMatching(origin, struct {
            fn matches(serialized_origin: []const u8, url: []const u8) bool {
                return sameOrigin(url, serialized_origin);
            }
        }.matches);
        if (self.entryCount() == 0) return;
        var gone: ?*Node = null;
        {
            lock(self);
            defer unlock(self);
            var node = self.lru_head;
            while (node) |n| {
                node = n.next;
                if (!sameOrigin(n.entry.url, origin)) continue;
                if (self.map.remove(Key.of(n.entry))) self.guard.noteRemoval(&self.map);
                self.unlink(n);
                n.next = gone;
                gone = n;
            }
        }
        freeNodes(self.allocator, gone);
    }

    /// Memory pressure at `level`, answered as Chrome's in-memory HTTP cache
    /// answers it (net/disk_cache/memory/mem_backend_impl.cc,
    /// MemBackendImpl::OnReleaseMemory; read, not copied): the least recently
    /// used responses leave until half the cap is left at the moderate level
    /// - the platform's `warning` - and a tenth at critical. A disk level
    /// (`persistence`) keeps what it has. Any thread (a Profile's thread,
    /// lane conc1 B5c-1).
    pub fn releaseMemory(self: *HttpCache, level: platform.MemoryPressureLevel) void {
        const target = switch (level) {
            .normal => return,
            .warning => self.config.max_bytes / 2,
            .critical => self.config.max_bytes / 10,
        };
        var gone: ?*Node = null;
        {
            lock(self);
            defer unlock(self);
            if (self.closed) return;
            gone = self.evictTo(target);
        }
        freeNodes(self.allocator, gone);
    }

    /// Under the lock: unlink from the cold end until `target` bytes remain;
    /// the nodes come back chained through `next`, freed after the unlock.
    fn evictTo(self: *HttpCache, target: usize) ?*Node {
        var gone: ?*Node = null;
        while (self.bytes > target) {
            const node = self.lru_tail orelse break;
            if (self.map.remove(Key.of(node.entry))) self.guard.noteRemoval(&self.map);
            self.unlink(node);
            node.next = gone;
            gone = node;
        }
        return gone;
    }

    fn unlink(self: *HttpCache, node: *Node) void {
        if (node.prev) |p| p.next = node.next else self.lru_head = node.next;
        if (node.next) |n| n.prev = node.prev else self.lru_tail = node.prev;
        node.prev = null;
        node.next = null;
        self.bytes -= node.entry.size;
        _ = self.count.fetchSub(1, .release);
    }

    fn pushFront(self: *HttpCache, node: *Node) void {
        node.prev = null;
        node.next = self.lru_head;
        if (self.lru_head) |h| h.prev = node;
        self.lru_head = node;
        if (self.lru_tail == null) self.lru_tail = node;
    }

    fn moveToFront(self: *HttpCache, node: *Node) void {
        if (self.lru_head == node) return;
        if (node.prev) |p| p.next = node.next;
        if (node.next) |n| n.prev = node.prev else self.lru_tail = node.prev;
        self.pushFront(node);
    }

    /// Free a chain of nodes (through `next`) and release their responses.
    fn freeNodes(allocator: Allocator, first: ?*Node) void {
        var node = first;
        while (node) |n| {
            node = n.next;
            n.entry.release();
            allocator.destroy(n);
        }
    }

    fn lock(self: *HttpCache) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    fn unlock(self: *HttpCache) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }
};

/// Whether the serialized `url`'s origin is the serialized `origin`: scheme,
/// host and port, a default port (80 for http, 443 for https) equal to none.
fn sameOrigin(url: []const u8, origin: []const u8) bool {
    const a = originParts(url) orelse return false;
    const b = originParts(origin) orelse return false;
    return std.ascii.eqlIgnoreCase(a.scheme, b.scheme) and std.ascii.eqlIgnoreCase(a.host, b.host) and a.port == b.port;
}

const OriginParts = struct { scheme: []const u8, host: []const u8, port: u16 };

fn originParts(url: []const u8) ?OriginParts {
    const sep = std.mem.indexOf(u8, url, "://") orelse return null;
    const scheme = url[0..sep];
    const rest = url[sep + 3 ..];
    const end = std.mem.indexOfAny(u8, rest, "/?#") orelse rest.len;
    var authority = rest[0..end];
    if (std.mem.lastIndexOfScalar(u8, authority, '@')) |at| authority = authority[at + 1 ..];
    var host = authority;
    var port: u16 = if (std.ascii.eqlIgnoreCase(scheme, "https")) 443 else if (std.ascii.eqlIgnoreCase(scheme, "http")) 80 else 0;
    // A port follows the last colon that is past an IPv6 literal's bracket.
    if (std.mem.lastIndexOfScalar(u8, authority, ':')) |colon| {
        const bracket = std.mem.lastIndexOfScalar(u8, authority, ']');
        if (bracket == null or colon > bracket.?) {
            host = authority[0..colon];
            port = std.fmt.parseInt(u16, authority[colon + 1 ..], 10) catch return null;
        }
    }
    return .{ .scheme = scheme, .host = host, .port = port };
}

test "HttpCache: a long-lived cache at its byte cap keeps half its map's unused slots free while it evicts" {
    // Lane hashmaps1: a Browser's cache, at its cap, takes a response at a
    // URL it never saw and evicts the coldest - a removal, which std's map
    // turns into a tombstone it never clears while puts and removes
    // balance (src/infra/tombstones.zig). The map holds *Node, its own
    // allocation, and the LRU list runs through the nodes, never through
    // the map's values, so a rehash moves nothing anyone holds.
    const tombstones = @import("infra").tombstones;
    const allocator = std.testing.allocator;
    const store = try HttpCache.create(allocator, .{ .max_bytes = 64 * 1024 });
    defer store.close();
    var url_buf: [64]u8 = undefined;
    var starved: usize = 0;
    var worst: usize = 0;
    for (0..20_000) |i| {
        const url = try std.fmt.bufPrint(&url_buf, "https://cache.test/r/{d}", .{i});
        store.publish(try StoredResponse.create(allocator, .{
            .partition = "https://top.test",
            .url = url,
            .status = 200,
            .headers = &.{.{ .name = "Cache-Control", .value = "max-age=60" }},
            .body = &@as([512:0]u8, @splat('x')),
            .request_time = 1000,
            .response_time = 1001,
        }));
        // A lookup that misses, as most of a runner's are.
        try std.testing.expect(store.lookup("https://top.test", "https://cache.test/absent", true) == null);
        if (i % 100 == 99) {
            HttpCache.lock(store);
            defer HttpCache.unlock(store);
            if (!tombstones.slotCounts(&store.map).halfOfUnusedFree()) starved += 1;
            worst = @max(worst, tombstones.meanMissProbe(&store.map));
        }
    }
    if (starved != 0 or worst > 8) {
        const counts = tombstones.slotCounts(&store.map);
        std.debug.print("HttpCache.map: {d} of 200 samples starved; worst mean miss {d} (capacity {d}, live {d}, free {d})\n", .{ starved, worst, counts.capacity, counts.live, counts.free });
        return error.TombstonesFilledTheMap;
    }
}

fn ignorePlatformEvent(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
    _ = .{ context, event };
}

test "HttpCache: an opaque top-level site's partition is kept in memory, never in the profile's store" {
    // GitHub #627, [ruling opq1-a]: an opaque top-level origin's partition
    // is its own (Fetch 2.8) and lives as long as its Browser: its key
    // names an origin that never recurs, so the disk level neither keeps
    // nor reads it. A tuple site's partition, beside it, is kept as before.
    const testing = std.testing;
    const request_client = @import("../internal/request_client.zig");
    var opaque_buf: [request_client.opaque_top_level_site_len]u8 = undefined;
    const opaque_site = request_client.writeOpaqueTopLevelSite(&opaque_buf, 0x5eed_0000_0000_0000_0000_0000_0000_0001);
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const directory = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(directory);
    const no_events: platform.EventSink = .{ .context = null, .post = ignorePlatformEvent };
    const make = struct {
        fn response(partition: []const u8, body: []const u8) !*StoredResponse {
            return StoredResponse.create(testing.allocator, .{
                .partition = partition,
                .url = "https://a.test/r",
                .status = 200,
                .headers = &.{.{ .name = "Cache-Control", .value = "max-age=600" }},
                .body = body,
                .request_time = 1,
                .response_time = 2,
            });
        }
    };
    {
        const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
        defer platform.destroyBrowserPlatform(browser);
        const cache = try HttpCache.create(testing.allocator, .{});
        var sequence = storage.StorageSequence.init(testing.allocator);
        defer sequence.deinit();
        try sequence.start();
        try cache.attachProfile(browser, null, &sequence, null);
        cache.publish(try make.response(opaque_site, "opaque"));
        cache.publish(try make.response("https://top.test", "tuple"));
        // The memory level answers the opaque partition while it lives.
        const live = cache.lookup(opaque_site, "https://a.test/r", true) orelse return error.TestExpectedHit;
        try testing.expectEqualStrings("opaque", live.body.bytes);
        live.release();
        cache.flushProfile();
        sequence.stop();
        cache.close();
    }
    const browser = try platform.createBrowserPlatform(testing.allocator, &.{ .profile_dir = platform.Str.from(directory) }, no_events);
    defer platform.destroyBrowserPlatform(browser);
    const cache = try HttpCache.create(testing.allocator, .{});
    defer cache.close();
    var sequence = storage.StorageSequence.init(testing.allocator);
    defer sequence.deinit();
    try sequence.start();
    try cache.attachProfile(browser, null, &sequence, null);
    const kept = cache.lookup("https://top.test", "https://a.test/r", true) orelse return error.TestExpectedHit;
    defer kept.release();
    try testing.expectEqualStrings("tuple", kept.body.bytes);
    if (cache.lookup(opaque_site, "https://a.test/r", true)) |found| {
        found.release();
        return error.TestUnexpectedResult;
    }
}
