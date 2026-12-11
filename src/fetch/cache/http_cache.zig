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

const std = @import("std");
const Allocator = std.mem.Allocator;
const StoredResponse = @import("stored_response.zig").StoredResponse;
const platform = @import("platform");
const storage = @import("storage");
const Persistence = @import("persistence.zig").Persistence;

pub const Config = struct {
    /// The cap on everything stored, in bytes. 0: no HTTP cache at all.
    max_bytes: usize = 50 * 1024 * 1024,
    /// The cap on one stored response; null: max_bytes / 8.
    max_entry_bytes: ?usize = null,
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
        self.map.deinit(self.allocator);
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
        }
        freeNodes(self.allocator, gone);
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
        if (self.lookupMemory(partition, url, credentialed)) |entry| {
            if (self.persistence) |persistence| persistence.recordUse(partition, url, credentialed);
            return entry;
        }
        // A miss here: the disk level's, if the Browser has a profile - the
        // response read from it is kept in memory from now on.
        const persistence = self.persistence orelse return null;
        const loaded = persistence.load(self.allocator, partition, url, credentialed) orelse return null;
        loaded.retain();
        _ = self.insert(loaded, null);
        return loaded;
    }

    fn lookupMemory(self: *HttpCache, partition: []const u8, url: []const u8, credentialed: bool) ?*StoredResponse {
        if (self.entryCount() == 0) return null;
        lock(self);
        defer unlock(self);
        const node = self.map.get(.{ .partition = partition, .url = url, .credentialed = credentialed }) orelse return null;
        self.moveToFront(node);
        node.entry.retain();
        return node.entry;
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
