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

const std = @import("std");
const Allocator = std.mem.Allocator;
const StoredResponse = @import("stored_response.zig").StoredResponse;
const platform = @import("platform");
const storage = @import("storage");
const Persistence = @import("persistence.zig").Persistence;
const invariant = @import("invariant");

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
    /// Under `mutex`: the responses on their way, one registered per key -
    /// the newest writer's (`beginWrite`). Each value holds a reference; the
    /// keys are the records' own strings.
    in_flight: std.HashMapUnmanaged(Key, *InFlight, KeyContext, 80) = .empty,
    /// Under `mutex`: `in_flight`'s tombstones (`guard`'s reason: every
    /// write that settles is a removal).
    in_flight_guard: @import("infra").tombstones.TombstoneGuard = .{},
    /// How many are registered: read without the lock, so a lookup while
    /// nothing is on its way probes nothing more.
    in_flight_count: std.atomic.Value(usize) = .init(0),
    /// The second level under this one in the Browser's profile directory,
    /// when it has one (`attachProfile`; persistence.zig). Set once at
    /// Browser.init, before any request; called after `mutex` is released,
    /// never under it. Null: the cache is in memory alone.
    persistence: ?*Persistence = null,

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
    pub fn flushProfile(self: *HttpCache) void {
        if (self.persistence) |persistence| persistence.flush();
    }

    /// The owner's end: every stored response goes, nothing is stored from
    /// here, and the owner's reference is dropped. The disk level keeps what
    /// it wrote (the Browser flushed it first) and writes nothing here.
    pub fn close(self: *HttpCache) void {
        var gone: ?*Node = null;
        var flights: @FieldType(HttpCache, "in_flight") = .empty;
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
            // finds no cache to wait on.
            flights = self.in_flight;
            self.in_flight = .empty;
            self.in_flight_guard.reset();
            self.in_flight_count.store(0, .release);
        }
        freeNodes(self.allocator, gone);
        var records = flights.valueIterator();
        while (records.next()) |record| {
            record.*.settle();
            record.*.release();
        }
        flights.deinit(self.allocator);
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
            if (self.persistence) |persistence| persistence.recordUse(partition, url, credentialed);
            return found;
        }
        // A miss here: the disk level's, if the Browser has a profile - the
        // response read from it is kept in memory from now on.
        const persistence = self.persistence orelse return found;
        const loaded = persistence.load(self.allocator, partition, url, credentialed) orelse return found;
        loaded.retain();
        _ = self.insert(loaded, null);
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
        if (flying) if (self.in_flight.get(key)) |record| {
            record.retain();
            found.in_flight = record;
        };
        return found;
    }

    /// The request of `owner` (its address) for the key is out to the
    /// network, and its response may be stored: register it, so that a
    /// request for the key meanwhile waits for it (transaction.zig
    /// `Begin.wait`). The newest registration is the one later requests
    /// wait for; one it replaces stays with its writer and its waiters until
    /// its writer settles it. Returns the writer's reference, which
    /// `endWrite` settles - or null, when no one is to wait: waits are off
    /// (`Config.in_flight_wait_ms` 0), the cache is closed, or there is no
    /// memory for the record.
    pub fn beginWrite(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool, owner: usize) ?*InFlight {
        if (self.config.in_flight_wait_ms == 0) return null;
        const record = InFlight.create(self.allocator, partition, url, credentialed, owner, self.config) catch return null;
        var replaced: ?*InFlight = null;
        defer if (replaced) |old| old.release();
        lock(self);
        defer unlock(self);
        if (self.closed) {
            record.release();
            return null;
        }
        self.in_flight_guard.beforeInsert(&self.in_flight);
        const slot = self.in_flight.getOrPut(self.allocator, record.key()) catch {
            record.release();
            return null;
        };
        if (slot.found_existing) {
            replaced = slot.value_ptr.*;
        } else {
            _ = self.in_flight_count.fetchAdd(1, .release);
        }
        // The key's strings are the record's own, whichever was there.
        slot.key_ptr.* = record.key();
        slot.value_ptr.* = record;
        // The map's reference; the one it was made with is the writer's.
        record.retain();
        return record;
    }

    /// The writer of `record` is done with it: its response was stored -
    /// published before this - or never will be. Its registration goes, if
    /// it is still its key's, then it settles (its waiters look again), and
    /// the writer's reference goes with it.
    pub fn endWrite(self: *HttpCache, record: *InFlight) void {
        var removed = false;
        {
            lock(self);
            defer unlock(self);
            if (self.in_flight.get(record.key())) |current| if (current == record) {
                _ = self.in_flight.remove(record.key());
                self.in_flight_guard.noteRemoval(&self.in_flight);
                _ = self.in_flight_count.fetchSub(1, .release);
                removed = true;
            };
        }
        record.settle();
        if (removed) record.release();
        record.release();
    }

    /// Store `entry` (its one reference taken), replacing what its key has,
    /// then evict the least recently used responses past the cap. A response
    /// over the entry cap, or a cache closed, keeps nothing.
    pub fn publish(self: *HttpCache, entry: *StoredResponse) void {
        self.insertAndPersist(entry, null);
    }

    /// RFC 9111 4.3.4: `updated`, a 304's freshening of `old`, takes `old`'s
    /// place - if `old` is still the response its key has. Another stored
    /// since is newer, and is kept. (`updated`'s reference is taken.)
    pub fn replace(self: *HttpCache, old: *const StoredResponse, updated: *StoredResponse) void {
        self.insertAndPersist(updated, old);
    }

    /// `insert`, and what it stored queued for the disk level.
    fn insertAndPersist(self: *HttpCache, entry: *StoredResponse, only_if: ?*const StoredResponse) void {
        const persistence = self.persistence orelse {
            _ = self.insert(entry, only_if);
            return;
        };
        // A reference for the disk level, taken while the entry is surely
        // alive: once stored, another thread may evict and release it.
        entry.retain();
        if (self.insert(entry, only_if)) {
            persistence.recordPut(entry);
        } else entry.release();
    }

    /// Store `entry`, taking its reference: whether it was stored.
    fn insert(self: *HttpCache, entry: *StoredResponse, only_if: ?*const StoredResponse) bool {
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
        if (self.closed) {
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
    /// A response on its way for the URL (`in_flight`) is not doomed here:
    /// it is still stored when its body ends, as before the records came
    /// (Chromium dooms the active entry, HttpCache::DoomActiveEntry: GitHub
    /// #571).
    pub fn invalidate(self: *HttpCache, partition: []const u8, url: []const u8) void {
        // The disk level's copies go too (after the lock, as every call to it).
        defer if (self.persistence) |persistence| {
            persistence.recordDelete(partition, url, true);
            persistence.recordDelete(partition, url, false);
        };
        if (self.entryCount() == 0) return;
        var gone: ?*Node = null;
        {
            lock(self);
            defer unlock(self);
            for ([_]bool{ true, false }) |credentialed| {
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
