//! Web Storage API Implementation
//!
//! HTML Standard - Web storage
//! https://html.spec.whatwg.org/multipage/webstorage.html
//!
//! This module implements the Storage interface for localStorage and sessionStorage.
//!
//! ## Features
//!
//! - **Storage interface**: length, key(), getItem(), setItem(), removeItem(), clear()
//! - **localStorage**: Persistent storage keyed by storage key (origin, top-level site,
//!   has cross-site ancestor)
//! - **sessionStorage**: Session-scoped storage: the top-level traversable's shed, keyed by
//!   storage key
//! - **StorageEvent**: Cross-window notification of storage changes
//! - **Quota enforcement**: 5 MiB per origin per storage type
//!
//! ## Usage
//!
//! ```zig
//! const storage = @import("html").storage;
//!
//! // Get localStorage for an origin, in a Browser's user agent storage
//! // (the supplement of its scope every realm of it reaches)
//! var local = try storage.getLocalStorage(allocator, user_agent_storage, key);
//! defer local.deinit();
//!
//! // Store and retrieve values
//! try local.setItem("key", "value");
//! const value = local.getItem("key"); // "value"
//!
//! // Get sessionStorage in a top-level traversable's storage shed (its
//! // tab's: runtime.TabScope's session_storage slot)
//! var session = try storage.getSessionStorage(allocator, shed, key);
//! defer session.deinit();
//! ```
//!
//! ## Specification References
//!
//! - HTML Standard § 12.2.1: The Storage interface
//! - HTML Standard § 12.2.2: The sessionStorage getter
//! - HTML Standard § 12.2.3: The localStorage getter
//! - Storage Standard: https://storage.spec.whatwg.org/

const std = @import("std");
const invariant = @import("invariant");
const storage_standard = @import("storage");

/// Error types for Storage operations
pub const StorageError = error{
    /// The operation would exceed the storage quota
    QuotaExceededError,
    /// Access to storage was denied (opaque origin or policy violation)
    SecurityError,
    /// Out of memory
    OutOfMemory,
    /// Invalid key (null not allowed in some contexts)
    InvalidKey,
};

/// Storage type: local or session
pub const StorageType = enum {
    local,
    session,
};

/// Storage interface implementation
/// HTML Standard § 12.2.1
///
/// A Storage object provides access to a list of key/value pairs, which are
/// sometimes called items. Keys are strings. Any string (including the empty
/// string) is a valid key. Values are similarly strings.
pub const Storage = struct {
    /// Allocator for this storage instance
    allocator: std.mem.Allocator,

    /// The storage proxy map backing this storage
    map: storage_standard.StorageProxyMap,

    /// Storage type (local or session)
    storage_type: StorageType,

    /// Origin string for this storage
    origin: []const u8,

    /// Whether we own the origin string
    origin_owned: bool,

    /// Optional event broadcaster for cross-window notifications
    broadcaster: ?*StorageEventBroadcaster,

    /// Quota limit in bytes (default: 5 MiB)
    quota: u64,

    /// The Profile's shared area `map` is this Browser's cached copy of
    /// (GH #413, lane conc1 #413-5): writes go there first, under its lock -
    /// its quota and old value - and then to `map`; reads are `map`'s alone.
    /// Null: `map` is all there is (a Browser with no Profile, session
    /// storage).
    shared_map: ?storage_standard.StorageProxyMap = null,
    /// The cached area `map` reads, and the Browser's set of them, which
    /// this Storage holds a reference in until its `deinit`.
    cached: ?*storage_standard.CachedArea = null,
    cached_areas: ?*storage_standard.CachedAreas = null,
    /// The storage key of the Window this Storage is for (OWNED), kept from
    /// the getter so a write's broadcast parses none (GH #413, #413-5b).
    storage_key: ?storage_standard.StorageKey = null,
    /// This Browser's hearer of the Profile's shared storage (its
    /// dom.storage_events.Relay's), kept from the getter: a write tells
    /// every other hearer with no scope lookup (#413-5b). BORROWED: the
    /// Relay lives as long as its Browser.
    own_hearer: ?*const storage_standard.UserAgentStorage.Hearer = null,

    const Self = @This();

    /// Default quota per storage type (5 MiB per spec)
    pub const DEFAULT_QUOTA: u64 = 5 * 1024 * 1024;

    /// Create a new Storage object with the given backing map
    pub fn init(
        allocator: std.mem.Allocator,
        map: storage_standard.StorageProxyMap,
        storage_type: StorageType,
        origin: []const u8,
    ) !Self {
        const origin_copy = try allocator.dupe(u8, origin);
        return Self{
            .allocator = allocator,
            .map = map,
            .storage_type = storage_type,
            .origin = origin_copy,
            .origin_owned = true,
            .broadcaster = null,
            .quota = DEFAULT_QUOTA,
        };
    }

    /// Create with borrowed origin (caller maintains ownership)
    pub fn initBorrowed(
        allocator: std.mem.Allocator,
        map: storage_standard.StorageProxyMap,
        storage_type: StorageType,
        origin: []const u8,
    ) Self {
        return Self{
            .allocator = allocator,
            .map = map,
            .storage_type = storage_type,
            .origin = origin,
            .origin_owned = false,
            .broadcaster = null,
            .quota = DEFAULT_QUOTA,
        };
    }

    /// Clean up resources
    pub fn deinit(self: *Self) void {
        if (self.origin_owned) {
            self.allocator.free(self.origin);
        }
        if (self.cached) |area| self.cached_areas.?.release(area);
        self.cached = null;
        if (self.storage_key) |*storage_key| storage_key.deinit();
        self.storage_key = null;
    }

    /// Set the event broadcaster for cross-window notifications
    pub fn setBroadcaster(self: *Self, broadcaster: *StorageEventBroadcaster) void {
        self.broadcaster = broadcaster;
    }

    // ========================================================================
    // Storage interface methods (HTML Standard § 12.2.1)
    // ========================================================================

    /// Returns the number of key/value pairs.
    /// HTML Standard § 12.2.1 - length getter
    pub fn length(self: *const Self) usize {
        return self.map.count();
    }

    /// Returns the name of the nth key, or null if n is greater than or
    /// equal to the number of key/value pairs.
    /// HTML Standard § 12.2.1 - key(index) method
    pub fn key(self: *const Self, index: usize) ?[]const u8 {
        // Step 1: If index is >= size, return null
        if (index >= self.map.count()) {
            return null;
        }

        // Step 2-3: Get keys and return the one at index
        // Note: This requires iteration since we don't maintain insertion order
        var iter = self.map.backing_map.iterator();
        var i: usize = 0;
        while (iter.next()) |entry| : (i += 1) {
            if (i == index) {
                return entry.key_ptr.*;
            }
        }
        return null;
    }

    /// Returns the current value associated with the given key, or null
    /// if the given key does not exist.
    /// HTML Standard § 12.2.1 - getItem(key) method
    pub fn getItem(self: *const Self, key_name: []const u8) ?[]const u8 {
        // Step 1-2: Return value if exists, null otherwise
        return self.map.get(key_name);
    }

    /// Sets the value of the pair identified by key to value, creating a
    /// new key/value pair if none existed for key previously.
    /// HTML Standard § 12.2.1 - setItem(key, value) method
    ///
    /// Throws QuotaExceededError if the new value couldn't be set.
    /// Dispatches a storage event on Window objects with equivalent Storage.
    pub fn setItem(self: *Self, key_name: []const u8, value: []const u8) StorageError!void {
        // Step 1: Let oldValue be null
        const old_value = self.map.get(key_name);

        // Step 2: Let reorder be true
        var should_reorder = true;

        // Step 3: If key exists
        if (old_value) |old| {
            // Step 3.1: Set oldValue to existing value (already done)
            // Step 3.2: If oldValue is value, return
            if (std.mem.eql(u8, old, value)) {
                return;
            }
            // Step 3.3: Set reorder to false
            should_reorder = false;
        }

        // Step 4: Check quota
        try self.checkQuota(key_name, value, old_value);

        // Step 5: Set map[key] to value
        self.map.set(key_name, value) catch return error.OutOfMemory;

        // Step 6: If reorder is true, reorder this
        if (should_reorder) {
            self.reorder();
        }

        // Step 7: Broadcast with key, oldValue, and value
        self.broadcast(key_name, old_value, value);
    }

    /// Removes the key/value pair with the given key, if one exists.
    /// HTML Standard § 12.2.1 - removeItem(key) method
    ///
    /// Dispatches a storage event on Window objects with equivalent Storage.
    pub fn removeItem(self: *Self, key_name: []const u8) void {
        // Step 1: If key does not exist, return
        const old_value = self.map.get(key_name) orelse return;

        // Step 2: Set oldValue (already done)
        // We need to copy the old value before deletion for broadcast
        var old_value_copy: ?[]u8 = null;
        if (self.broadcaster != null) {
            old_value_copy = self.allocator.dupe(u8, old_value) catch null;
        }
        defer if (old_value_copy) |v| self.allocator.free(v);

        // Step 3: Remove map[key]
        _ = self.map.delete(key_name);

        // Step 4: Reorder this
        self.reorder();

        // Step 5: Broadcast with key, oldValue, and null
        if (old_value_copy) |old| {
            self.broadcast(key_name, old, null);
        } else {
            self.broadcast(key_name, null, null);
        }
    }

    /// Removes all key/value pairs, if there are any.
    /// HTML Standard § 12.2.1 - clear() method
    ///
    /// Dispatches a storage event on Window objects with equivalent Storage.
    pub fn clear(self: *Self) void {
        // Step 1: Clear map
        self.map.clear();

        // Step 2: Broadcast with null, null, and null
        self.broadcast(null, null, null);
    }

    // ========================================================================
    // Internal helper methods
    // ========================================================================

    /// Check if the new value would exceed the quota
    fn checkQuota(self: *const Self, key_name: []const u8, new_value: []const u8, old_value: ?[]const u8) StorageError!void {
        // Calculate current usage
        var current_usage: u64 = 0;
        var iter = self.map.backing_map.iterator();
        while (iter.next()) |entry| {
            current_usage += entry.key_ptr.len;
            current_usage += entry.value_ptr.len;
        }

        // Calculate the change in storage
        var new_usage = current_usage;

        // Remove old value contribution if replacing
        if (old_value) |old| {
            new_usage -= key_name.len;
            new_usage -= old.len;
        }

        // Add new value contribution
        new_usage += key_name.len;
        new_usage += new_value.len;

        // Check quota
        if (new_usage > self.quota) {
            return error.QuotaExceededError;
        }
    }

    /// Reorder the storage entries (implementation-defined)
    /// HTML Standard § 12.2.1 - reorder algorithm
    fn reorder(self: *Self) void {
        // The spec says reorder is implementation-defined.
        // We keep insertion order, so this is a no-op.
        _ = self;
    }

    /// Broadcast a storage event to other windows
    /// HTML Standard § 12.2.1 - broadcast algorithm
    fn broadcast(self: *Self, key_name: ?[]const u8, old_value: ?[]const u8, new_value: ?[]const u8) void {
        if (self.broadcaster) |b| {
            b.broadcast(StorageEventData{
                .key = key_name,
                .old_value = old_value,
                .new_value = new_value,
                .storage_type = self.storage_type,
                .origin = self.origin,
            });
        }
    }

    /// Get all keys (for supported property names)
    pub fn keys(self: *const Self, allocator: std.mem.Allocator) ![][]const u8 {
        const count = self.map.count();
        if (count == 0) return &[_][]const u8{};

        var result = try allocator.alloc([]const u8, count);
        errdefer allocator.free(result);

        var iter = self.map.backing_map.iterator();
        var i: usize = 0;
        while (iter.next()) |entry| : (i += 1) {
            result[i] = try allocator.dupe(u8, entry.key_ptr.*);
        }

        return result;
    }

    /// Free keys array allocated by keys()
    pub fn freeKeys(allocator: std.mem.Allocator, key_list: [][]const u8) void {
        for (key_list) |k| {
            allocator.free(k);
        }
        allocator.free(key_list);
    }
};

/// Data for a storage event
pub const StorageEventData = struct {
    /// The key that was changed (null for clear())
    key: ?[]const u8,
    /// The old value (null if new or clear)
    old_value: ?[]const u8,
    /// The new value (null if removed or clear)
    new_value: ?[]const u8,
    /// The storage type
    storage_type: StorageType,
    /// The origin
    origin: []const u8,
};

/// Interface for broadcasting storage events across windows
pub const StorageEventBroadcaster = struct {
    /// Context pointer for the broadcaster implementation
    context: *anyopaque,

    /// Function to broadcast an event
    broadcastFn: *const fn (context: *anyopaque, data: StorageEventData) void,

    /// Broadcast a storage event
    pub fn broadcast(self: *StorageEventBroadcaster, data: StorageEventData) void {
        self.broadcastFn(self.context, data);
    }
};

/// StorageEvent interface
/// HTML Standard § 12.2.4
///
/// The StorageEvent interface represents storage change events.
pub const StorageEvent = struct {
    /// The key of the storage item being changed
    key: ?[]const u8,
    /// The old value of the key
    old_value: ?[]const u8,
    /// The new value of the key
    new_value: ?[]const u8,
    /// The URL of the document whose storage changed
    url: []const u8,
    /// The Storage object that was affected (optional, as we can't always provide it)
    storage_area_type: ?StorageType,

    // Event base properties
    event_type: []const u8,
    bubbles: bool,
    cancelable: bool,

    allocator: ?std.mem.Allocator,

    const Self = @This();

    /// Create a new StorageEvent
    pub fn init(allocator: std.mem.Allocator, data: StorageEventData, url: []const u8) !Self {
        return Self{
            .key = if (data.key) |k| try allocator.dupe(u8, k) else null,
            .old_value = if (data.old_value) |v| try allocator.dupe(u8, v) else null,
            .new_value = if (data.new_value) |v| try allocator.dupe(u8, v) else null,
            .url = try allocator.dupe(u8, url),
            .storage_area_type = data.storage_type,
            .event_type = "storage",
            .bubbles = false,
            .cancelable = false,
            .allocator = allocator,
        };
    }

    /// Create with borrowed strings (no allocation)
    pub fn initBorrowed(data: StorageEventData, url: []const u8) Self {
        return Self{
            .key = data.key,
            .old_value = data.old_value,
            .new_value = data.new_value,
            .url = url,
            .storage_area_type = data.storage_type,
            .event_type = "storage",
            .bubbles = false,
            .cancelable = false,
            .allocator = null,
        };
    }

    /// Clean up resources
    pub fn deinit(self: *Self) void {
        if (self.allocator) |alloc| {
            if (self.key) |k| alloc.free(k);
            if (self.old_value) |v| alloc.free(v);
            if (self.new_value) |v| alloc.free(v);
            alloc.free(self.url);
        }
    }

    /// Legacy initStorageEvent method
    /// HTML Standard § 12.2.4
    pub fn initStorageEvent(
        self: *Self,
        event_type: []const u8,
        bubbles: bool,
        cancelable: bool,
        key: ?[]const u8,
        old_value: ?[]const u8,
        new_value: ?[]const u8,
        url: []const u8,
        storage_type: ?StorageType,
    ) void {
        self.event_type = event_type;
        self.bubbles = bubbles;
        self.cancelable = cancelable;
        self.key = key;
        self.old_value = old_value;
        self.new_value = new_value;
        self.url = url;
        self.storage_area_type = storage_type;
    }
};

// ============================================================================
// Storage getters (HTML Standard § 12.2.2, 12.2.3)
// ============================================================================

/// Get localStorage for a storage key
/// HTML Standard § 12.2.3 - localStorage getter
///
/// `user_agent_storage` is the user agent's storage shed - the Browser's
/// the realm belongs to (storage.UserAgentStorage, a supplement of its
/// scope), never another Browser's. `key` is the Window's relevant settings
/// object's storage key for non-storage purposes
/// (dom.global_settings.storageKeyForNonStoragePurposesOf); the area is its
/// shelf's, so one origin embedded under two top-level sites has two.
pub fn getLocalStorage(
    allocator: std.mem.Allocator,
    user_agent_storage: *storage_standard.UserAgentStorage,
    key: storage_standard.StorageKey,
) StorageError!Storage {
    // Step 2: "obtain a local storage bottle map" - failure, a
    // SecurityError, when "obtain a storage key" fails: an opaque origin, or
    // an opaque top-level site (storage_standard.obtainStorageKey).
    const proxy_map_result = storage_standard.obtainLocalStorageBottleMap(
        user_agent_storage,
        key,
        .localStorage,
    ) catch return error.OutOfMemory;

    const proxy_map = proxy_map_result orelse return error.SecurityError;

    // Step 4-5: Create and return Storage object
    var key_copy = key.clone(allocator) catch return error.OutOfMemory;
    errdefer key_copy.deinit();
    var storage = try Storage.init(allocator, proxy_map, .local, key.origin);
    storage.storage_key = key_copy;
    return storage;
}

/// localStorage for a Browser of a Profile (GH #413, lane conc1 #413-5):
/// a Storage over the Browser's cached copy of the Profile's shared area
/// (`areas`, its own; storage.cached_area), its writes made to the shared
/// area first (`shared_map`). HTML 12.2.3's steps as `getLocalStorage`'s.
pub fn getLocalStorageCached(
    allocator: std.mem.Allocator,
    user_agent_storage: *storage_standard.UserAgentStorage,
    areas: *storage_standard.CachedAreas,
    key: storage_standard.StorageKey,
) StorageError!Storage {
    const shared_map = (storage_standard.obtainLocalStorageBottleMap(user_agent_storage, key, .localStorage) catch return error.OutOfMemory) orelse return error.SecurityError;
    const area = (areas.acquire(user_agent_storage, key) catch return error.OutOfMemory) orelse return error.SecurityError;
    errdefer areas.release(area);
    var key_copy = key.clone(allocator) catch return error.OutOfMemory;
    errdefer key_copy.deinit();
    var storage = try Storage.init(allocator, area.proxy(areas.allocator), .local, key.origin);
    storage.shared_map = shared_map;
    storage.cached = area;
    storage.cached_areas = areas;
    storage.storage_key = key_copy;
    return storage;
}

/// Get sessionStorage for a storage key, in a top-level traversable's
/// session storage shed
/// HTML Standard § 12.2.2 - sessionStorage getter
///
/// `shed` is the top-level traversable's (Storage 4.3: every traversable
/// navigable has one) - its tab's (runtime.TabScope); `key` picks the shelf
/// in it, as `getLocalStorage`'s does.
pub fn getSessionStorage(
    allocator: std.mem.Allocator,
    shed: *storage_standard.StorageShed,
    key: storage_standard.StorageKey,
) StorageError!Storage {
    const proxy_map_result = storage_standard.obtainSessionStorageBottleMap(
        shed,
        key,
        .sessionStorage,
    ) catch return error.OutOfMemory;

    const proxy_map = proxy_map_result orelse return error.SecurityError;

    // The Storage object reports the origin, not the key.
    var key_copy = key.clone(allocator) catch return error.OutOfMemory;
    errdefer key_copy.deinit();
    var storage = try Storage.init(allocator, proxy_map, .session, key.origin);
    storage.storage_key = key_copy;
    return storage;
}

/// Storage "legacy-clone a traversable storage shed", steps 1.1-1.3: the
/// opener's top-level traversable's session storage shed, `source`, copied
/// into `target`, the NEW traversable's - empty: made for its tab before it
/// has script or storage proxies.
///
/// Every shelf is copied under its own storage key - origin, top-level site,
/// ancestor bit - so a document of the popup reads a copy only where its own
/// key is equal: under the opener's top-level site, a same-site popup has
/// the opener's data, and an origin framed under another top-level site
/// starts empty (webstorage/sessionStorage-basic-partitioned.sub.html, all
/// three browsers 1/1; Chromium's SessionStorageNamespace clone copies every
/// area by its StorageKey alike). Nothing is published until every
/// allocation succeeds; no storage event is generated. The copied shed owns
/// every string independently.
pub fn cloneSessionStorage(source: *const storage_standard.StorageShed, target: *storage_standard.StorageShed) std.mem.Allocator.Error!void {
    invariant.assert(source != target, @src());
    const allocator = target.allocator;
    // HTML's caller supplies an empty new traversable. Reusing a named
    // popup never enters this algorithm or replaces a live shed.
    invariant.assert(target.shelves.count() == 0, @src());

    var copy = storage_standard.StorageShed.init(allocator, .session);
    errdefer copy.deinit();
    try copy.shelves.ensureTotalCapacity(source.shelves.count());
    var source_shelves = source.shelves.iterator();
    while (source_shelves.next()) |entry| {
        const bucket = entry.value_ptr.getDefaultBucket() orelse continue;
        const bottle = bucket.getBottle(.sessionStorage) orelse continue;
        var key = try entry.key_ptr.clone(allocator);
        errdefer key.deinit();
        var shelf = try cloneSessionShelf(allocator, bottle);
        errdefer shelf.deinit();
        copy.shelves.putAssumeCapacityNoClobber(key, shelf);
    }

    // Nothing failed: the copy is the new traversable's. Its shelves stay in
    // their own allocation.
    target.deinit();
    target.* = copy;
}

fn cloneSessionShelf(allocator: std.mem.Allocator, source: *const storage_standard.StorageBottle) std.mem.Allocator.Error!storage_standard.StorageShelf {
    // Construct the new session shelf with scoped cleanup at each ownership
    // transfer. The legacy generic shelf constructors lack these errdefers.
    var shelf: storage_standard.StorageShelf = .{ .allocator = allocator, .bucket_map = std.StringHashMap(storage_standard.StorageBucket).init(allocator) };
    errdefer shelf.deinit();
    var bucket: storage_standard.StorageBucket = .{
        .allocator = allocator,
        .bottle_map = std.AutoHashMap(storage_standard.StorageIdentifier, storage_standard.StorageBottle).init(allocator),
        .storage_type = .session,
        .mode = .best_effort,
    };
    errdefer bucket.deinit();
    var bottle = storage_standard.StorageBottle.init(allocator, source.quota);
    errdefer bottle.deinit();
    try bottle.map.ensureTotalCapacity(source.map.count());
    var entries = source.map.iterator();
    while (entries.next()) |entry| {
        const key = try allocator.dupe(u8, entry.key_ptr.*);
        errdefer allocator.free(key);
        const value = try allocator.dupe(u8, entry.value_ptr.*);
        bottle.map.putAssumeCapacityNoClobber(key, value);
    }
    // Reserve the two remaining containers before either takes ownership.
    try bucket.bottle_map.ensureUnusedCapacity(1);
    try shelf.bucket_map.ensureUnusedCapacity(1);
    bucket.bottle_map.putAssumeCapacityNoClobber(.sessionStorage, bottle);
    shelf.bucket_map.putAssumeCapacityNoClobber("default", bucket);
    return shelf;
}
