//! IndexedDB Database Implementation
//!
//! Implements IDBDatabase per W3C IndexedDB 3.0 specification.
//! https://w3c.github.io/IndexedDB/#idbdatabase
//!
//! ## Properties
//!
//! - `name` - Database name
//! - `version` - Database version
//! - `objectStoreNames` - List of object store names
//!
//! ## Methods
//!
//! - `transaction(storeNames, mode, options)` - Create a transaction
//! - `createObjectStore(name, options)` - Create an object store
//! - `deleteObjectStore(name)` - Delete an object store
//! - `close()` - Close the database connection
//!
//! ## Spec Reference
//!
//! https://w3c.github.io/IndexedDB/#idbdatabase

const std = @import("std");
const invariant = @import("invariant");
const IDBTransaction = @import("transaction.zig").IDBTransaction;
const IDBTransactionMode = @import("transaction.zig").IDBTransactionMode;
const IDBTransactionDurability = @import("transaction.zig").IDBTransactionDurability;
const IDBObjectStore = @import("object_store.zig").IDBObjectStore;
const RecordData = @import("object_store.zig").RecordData;
const IDBError = @import("errors.zig").IDBError;
const key_path_mod = @import("key_path.zig");
const server_mod = @import("server.zig");
const backing_store = @import("backing_store.zig");
const platform = @import("platform");

/// Options for createObjectStore
pub const IDBObjectStoreParameters = struct {
    /// Key path for the object store
    key_path: ?[]const u8 = null,
    compound_key_path: ?[]const []const u8 = null,
    /// Whether to auto-increment keys
    auto_increment: bool = false,
};

/// Options for transaction
pub const IDBTransactionOptions = struct {
    durability: IDBTransactionDurability = .default,
};

/// Object store metadata
pub const ObjectStoreMetadata = struct {
    record_data: *RecordData,
    name: []const u8,
    key_path: ?[]const u8,
    compound_key_path: ?[]const []const u8 = null,
    auto_increment: bool,
    /// Current auto-increment key value
    key_generator: u64,
    /// Index names
    index_names: std.ArrayListUnmanaged([]const u8),

    fn clone(self: *const ObjectStoreMetadata, allocator: std.mem.Allocator) !ObjectStoreMetadata {
        const name = try allocator.dupe(u8, self.name);
        errdefer allocator.free(name);
        const path = if (self.key_path) |value| try allocator.dupe(u8, value) else null;
        errdefer if (path) |value| allocator.free(value);
        const compound = if (self.compound_key_path) |paths| try key_path_mod.copyPathList(allocator, paths) else null;
        errdefer if (compound) |paths| key_path_mod.freePathList(allocator, paths);
        const data = try self.record_data.clone();
        errdefer data.release();
        var names: std.ArrayListUnmanaged([]const u8) = .empty;
        errdefer {
            for (names.items) |value| allocator.free(value);
            names.deinit(allocator);
        }
        try names.ensureTotalCapacity(allocator, self.index_names.items.len);
        for (self.index_names.items) |value| names.appendAssumeCapacity(try allocator.dupe(u8, value));
        return .{ .name = name, .key_path = path, .compound_key_path = compound, .auto_increment = self.auto_increment, .key_generator = self.key_generator, .index_names = names, .record_data = data };
    }

    fn deinit(self: *ObjectStoreMetadata, allocator: std.mem.Allocator) void {
        if (self.compound_key_path) |paths| key_path_mod.freePathList(allocator, paths);
        self.record_data.release();
        allocator.free(self.name);
        if (self.key_path) |kp| {
            allocator.free(kp);
        }
        for (self.index_names.items) |name| {
            allocator.free(name);
        }
        self.index_names.deinit(allocator);
    }
};

/// IDBDatabase interface
/// https://w3c.github.io/IndexedDB/#idbdatabase
///
/// Represents a connection to a database.
pub const IDBDatabase = struct {
    const Self = @This();
    pub const Schema = std.StringHashMap(ObjectStoreMetadata);
    pub const NameSet = std.StringHashMapUnmanaged(void);

    allocator: std.mem.Allocator,

    // Native transactions hold a lease independent of wrapper GC order.
    // Atomic: a durable database is held by connections on several threads.
    backing: ?*Self = null,
    references: std.atomic.Value(usize) = .init(1),
    destroy_on_release: bool = false,
    owned_name: ?[]u8 = null,

    /// A durable database's: its server's lock, which guards the schema map
    /// (server.zig, THE LOCK). Null for a standalone database.
    schema_mutex: ?*std.Io.Mutex = null,
    /// A connection's: the server record of its database, held until this
    /// connection's end, and its connection record's id. Null for a
    /// standalone database, whose transactions schedule among themselves.
    server_database: ?*server_mod.UniqueIDBDatabase = null,
    connection_id: server_mod.Id = 0,
    /// A standalone database's (a native caller's, with no server): a
    /// Browser platform state and backing store of its own, made on first
    /// use, so its transactions run on the same engine as every other
    /// (kit/memory_store) - there is no second in-memory record list.
    private_store: ?*PrivateStore = null,
    /// A connection's: fires versionchange at its platform object, on its
    /// thread (`serverNote`). Set by the owner of that object while it lives.
    version_change_hook: ?VersionChangeHook = null,

    /// Database name
    name: []const u8,

    /// Database version
    version: u64,

    /// Object stores in this database
    object_stores: std.StringHashMap(ObjectStoreMetadata),
    /// ED 2.1.1: the connection's object-store set remains observable after
    /// close, independently of subsequent upgrades through other connections.
    connection_names: NameSet = .empty,

    /// Whether the database connection is closed
    closed: bool,

    /// Active transactions
    transactions: std.ArrayListUnmanaged(*IDBTransaction),
    /// ED 2.7.2 creation order across every connection to the same database.
    /// Borrowed entries are removed by their transaction's final native lease.
    scheduled_transactions: std.ArrayListUnmanaged(*IDBTransaction) = .empty,
    next_store_id: u64 = 1,

    /// Version change transaction (if any)
    version_change_transaction: ?*IDBTransaction,

    /// Event handlers
    onabort: ?*const fn (*Self) void,
    onclose: ?*const fn (*Self) void,
    onerror: ?*const fn (*Self) void,
    onversionchange: ?*const fn (*Self, u64, ?u64) void,

    pub const VersionChangeHook = struct {
        context: *anyopaque,
        /// `posted`: told by a task of its own (enter the realm); otherwise
        /// within the requester's database task on this thread.
        call: *const fn (context: *anyopaque, old_version: u64, new_version: ?u64, posted: bool) void,
    };

    /// The server's note for this connection (its record's client).
    pub fn serverNote(context: *anyopaque, note: server_mod.Note) void {
        const self: *Self = @ptrCast(@alignCast(context));
        switch (note) {
            .versionchange => |change| if (self.version_change_hook) |hook| hook.call(hook.context, change.old_version, change.new_version, change.posted),
            else => {},
        }
    }

    pub const PrivateStore = struct {
        browser: *platform.BrowserPlatform,
        backing: backing_store.BackingStore,

        fn ignore(context: ?*anyopaque, event: *const platform.PlatformEvent) callconv(.c) void {
            _ = .{ context, event };
        }
    };

    /// The backing store this database's records are in: its server's, or
    /// a standalone database's own (made now). Null only when it cannot be
    /// made.
    pub fn backingStore(self: *Self) IDBError!*backing_store.BackingStore {
        if (self.server_database) |database| return database.server.backingStore() orelse IDBError.InvalidStateError;
        if (self.backing) |durable| return durable.backingStore();
        if (self.private_store) |private| return &private.backing;
        const private = try self.allocator.create(PrivateStore);
        errdefer self.allocator.destroy(private);
        // Out of memory stays OutOfMemory (backing_store.idbError), as the
        // store's own init below: the allocation-failure walks expect it.
        const browser = platform.createBrowserPlatform(self.allocator, &.{}, .{ .context = null, .post = PrivateStore.ignore }) catch |err| return backing_store.idbError(err);
        errdefer platform.destroyBrowserPlatform(browser);
        private.* = .{ .browser = browser, .backing = backing_store.BackingStore.init(self.allocator, browser) catch |err| return backing_store.idbError(err) };
        self.private_store = private;
        return &private.backing;
    }

    /// The database's id in its backing store (a standalone database's
    /// store holds it alone: 1).
    pub fn databaseId(self: *const Self) u64 {
        if (self.server_database) |database| return database.id;
        if (self.backing) |durable| return durable.databaseId();
        return 1;
    }

    /// The server this connection's database belongs to.
    pub fn server(self: *const Self) ?*server_mod.IDBServer {
        const database = self.server_database orelse return null;
        return database.server;
    }

    /// ED 5.2 step 1: set this connection's close pending flag in its
    /// server. Idempotent; a standalone database has nothing to tell.
    pub fn closePending(self: *Self) void {
        const database = self.server_database orelse return;
        database.server.closePending(database, self.connection_id);
    }

    /// The lock that guards the schema map this connection reads: its
    /// durable database's server's. Taken around every read or change of the
    /// map that may race another thread (a readwrite abort swaps entries).
    pub fn lockSchema(self: *const Self) void {
        if (self.schemaMutex()) |mutex| std.Io.Threaded.mutexLockUncancelable(mutex);
    }
    pub fn unlockSchema(self: *const Self) void {
        if (self.schemaMutex()) |mutex| std.Io.Threaded.mutexUnlock(mutex);
    }
    fn schemaMutex(self: *const Self) ?*std.Io.Mutex {
        return if (self.backing) |database| database.schema_mutex else self.schema_mutex;
    }

    /// Whether every name in `names` is an object store (transaction()
    /// steps 4-5), read under the schema lock.
    pub fn hasObjectStores(self: *Self, names: []const []const u8) bool {
        self.lockSchema();
        defer self.unlockSchema();
        for (names) |name| if (!self.schema().contains(name)) return false;
        return true;
    }

    /// Initialize a new IDBDatabase
    pub fn init(allocator: std.mem.Allocator, name: []const u8, version: u64) Self {
        return Self{
            .allocator = allocator,
            .name = name,
            .version = version,
            .object_stores = std.StringHashMap(ObjectStoreMetadata).init(allocator),
            .closed = false,
            .transactions = .empty,
            .version_change_transaction = null,
            .onabort = null,
            .onclose = null,
            .onerror = null,
            .onversionchange = null,
        };
    }

    /// Clean up resources
    pub fn deinitSchema(schema_map: *Schema, allocator: std.mem.Allocator) void {
        var iterator = schema_map.valueIterator();
        while (iterator.next()) |metadata| metadata.deinit(allocator);
        schema_map.deinit();
    }

    pub fn cloneSchema(self: *Self) !Schema {
        return self.cloneSchemaOf(null);
    }

    /// A copy of the definitions named in `scope`, or of every definition
    /// when `scope` is null. A readwrite transaction's rollback snapshot
    /// copies only its scope: another store's records may be another
    /// transaction's - on another thread - while this one runs.
    /// The copy is the schema's (`schemaAllocator`): a versionchange
    /// transaction's abort swaps it in for the live one.
    pub fn cloneSchemaOf(self: *Self, scope: ?[]const []const u8) !Schema {
        const allocator = self.schemaAllocator();
        var copy = Schema.init(allocator);
        errdefer deinitSchema(&copy, allocator);
        if (scope) |names| {
            for (names) |name| {
                const metadata = self.schema().getPtr(name) orelse continue;
                var cloned = try metadata.clone(allocator);
                errdefer cloned.deinit(allocator);
                try copy.put(cloned.name, cloned);
            }
            return copy;
        }
        var iterator = self.schema().valueIterator();
        while (iterator.next()) |metadata| {
            var cloned = try metadata.clone(allocator);
            errdefer cloned.deinit(allocator);
            try copy.put(cloned.name, cloned);
        }
        return copy;
    }

    pub fn deinitNames(allocator: std.mem.Allocator, names: *NameSet) void {
        var keys = names.keyIterator();
        while (keys.next()) |name| allocator.free(name.*);
        names.deinit(allocator);
    }

    pub fn copyConnectionNames(self: *Self) !void {
        invariant.assert(self.connection_names.count() == 0, @src());
        try self.connection_names.ensureTotalCapacity(self.allocator, self.schema().count());
        var definitions = self.schema().valueIterator();
        while (definitions.next()) |metadata| {
            const name = try self.allocator.dupe(u8, metadata.name);
            self.connection_names.putAssumeCapacity(name, {});
        }
    }

    pub fn cloneConnectionNames(self: *Self) !NameSet {
        var names: NameSet = .empty;
        errdefer deinitNames(self.allocator, &names);
        try names.ensureTotalCapacity(self.allocator, self.connection_names.count());
        var keys = self.connection_names.keyIterator();
        while (keys.next()) |key| {
            const name = try self.allocator.dupe(u8, key.*);
            names.putAssumeCapacity(name, {});
        }
        return names;
    }

    pub fn schema(self: *Self) *std.StringHashMap(ObjectStoreMetadata) {
        return if (self.backing) |database| database.schema() else &self.object_stores;
    }

    /// What every definition in `schema()` is made and freed with - each
    /// object store's and index's, a rollback snapshot of them: the durable
    /// database's allocator (its server's) for a connection, this
    /// database's own for a standalone one. A connection's own `allocator`
    /// is its realm's, and the schema is shared by every connection and
    /// outlives each (lane conc1 B1a; tmp/plans/conc1-design.md, appendix
    /// B1): a definition a connection made with its own allocator would be
    /// freed with another's, or with it after its Browser ended.
    pub fn schemaAllocator(self: *const Self) std.mem.Allocator {
        return if (self.backing) |database| database.allocator else self.allocator;
    }

    pub fn transactionQueue(self: *Self) *std.ArrayListUnmanaged(*IDBTransaction) {
        return if (self.backing) |database| database.transactionQueue() else &self.scheduled_transactions;
    }

    pub fn allocateStoreId(self: *Self) u64 {
        if (self.backing) |database| return database.allocateStoreId();
        const id = self.next_store_id;
        self.next_store_id += 1;
        return id;
    }

    pub fn publishVersion(self: *Self) void {
        const database = self.backing orelse return;
        self.lockSchema();
        defer self.unlockSchema();
        database.version = self.version;
    }

    pub fn retain(self: *Self) void {
        const before = self.references.fetchAdd(1, .monotonic);
        invariant.assert(before > 0, @src());
    }

    /// Release a heap-allocated wrapper's owner lease. The final transaction
    /// releases the allocation if the wrapper was collected first.
    pub fn releaseHeapOwnership(self: *Self) void {
        self.destroy_on_release = true;
        self.deinit();
    }

    pub fn deinit(self: *Self) void {
        const before = self.references.fetchSub(1, .acq_rel);
        invariant.assert(before > 0, @src());
        if (before != 1) return;
        // A connection's end closes it in its server, if nothing did yet,
        // and lets go of its database record.
        if (self.server_database) |database| {
            database.server.closePending(database, self.connection_id);
            database.server.release(database);
        }
        var it = self.object_stores.iterator();
        while (it.next()) |entry| {
            entry.value_ptr.deinit(self.allocator);
        }
        self.object_stores.deinit();
        deinitNames(self.allocator, &self.connection_names);
        self.transactions.deinit(self.allocator);
        self.scheduled_transactions.deinit(self.allocator);
        if (self.backing) |database| database.deinit();
        if (self.private_store) |private| {
            platform.destroyBrowserPlatform(private.browser);
            self.allocator.destroy(private);
        }
        if (self.owned_name) |name| self.allocator.free(name);
        if (self.destroy_on_release) self.allocator.destroy(self);
    }

    /// Get object store names
    /// https://w3c.github.io/IndexedDB/#dom-idbdatabase-objectstorenames
    pub fn objectStoreNames(self: *Self) ![][]const u8 {
        const names = try self.allocator.alloc([]const u8, self.connection_names.count());
        errdefer self.allocator.free(names);

        var idx: usize = 0;
        var it = self.connection_names.keyIterator();
        while (it.next()) |entry| {
            names[idx] = entry.*;
            idx += 1;
        }

        // Sort in ascending order per spec
        std.mem.sort([]const u8, names, {}, struct {
            fn lessThan(_: void, a: []const u8, b: []const u8) bool {
                return @import("key.zig").compareStrings(a, b) < 0;
            }
        }.lessThan);

        return names;
    }

    /// Create a transaction
    /// https://w3c.github.io/IndexedDB/#dom-idbdatabase-transaction
    ///
    /// Steps:
    /// 1. If connection is closing/closed, throw InvalidStateError
    /// 2. If storeNames is empty, throw InvalidAccessError
    /// 3. If mode is not valid, throw TypeError
    /// 4. Create and return transaction
    pub fn transaction(
        self: *Self,
        store_names: []const []const u8,
        mode: IDBTransactionMode,
        options: IDBTransactionOptions,
    ) IDBError!*IDBTransaction {
        // Step 1: Check if closed
        if (self.closed) {
            return IDBError.InvalidStateError;
        }

        // Step 2: Check if storeNames is empty
        if (store_names.len == 0) {
            return IDBError.InvalidAccessError;
        }

        // Verify all store names exist
        if (!self.hasObjectStores(store_names)) return IDBError.NotFoundError;

        // Step 4: Create transaction
        const txn = try self.allocator.create(IDBTransaction);
        errdefer self.allocator.destroy(txn);

        txn.* = IDBTransaction.init(self.allocator, self, &.{}, mode);
        errdefer txn.deinit();
        try txn.copyScope(store_names);
        txn.durability = options.durability;

        // Publish neither borrowed entry until every reservation succeeds:
        // the server's scheduler record last (ED 2.7.2 creation order).
        try self.transactions.ensureUnusedCapacity(self.allocator, 1);
        if (self.server_database == null) try self.transactionQueue().ensureUnusedCapacity(self.allocator, 1);
        try txn.register();
        self.transactions.appendAssumeCapacity(txn);
        if (self.server_database == null) self.transactionQueue().appendAssumeCapacity(txn);

        return txn;
    }

    /// Create an object store
    /// https://w3c.github.io/IndexedDB/#dom-idbdatabase-createobjectstore
    ///
    /// Can only be called during a versionchange transaction.
    ///
    /// Steps:
    /// 1-2. Get the database's upgrade transaction, or throw InvalidStateError.
    /// 3. If transaction is not active, throw TransactionInactiveError.
    /// 4-5. Validate the key path.
    /// 6. If name already exists, throw ConstraintError.
    /// 7-8. Check the key generator restrictions.
    /// 9-10. Create the object store and return its handle.
    pub fn createObjectStore(
        self: *Self,
        name: []const u8,
        options: IDBObjectStoreParameters,
    ) IDBError!*IDBObjectStore {
        // Step 1-2: Check for versionchange transaction
        const txn = self.version_change_transaction orelse {
            return IDBError.InvalidStateError;
        };

        // Step 3: Check transaction is active
        if (txn.state != .active) {
            return IDBError.TransactionInactiveError;
        }

        // 4.4 createObjectStore steps 4-6: validate the path before the name.
        if (options.key_path) |path| if (!key_path_mod.isValidKeyPath(path)) return IDBError.InvalidKeyPathError;
        if (options.compound_key_path) |paths| {
            // ED 2.5: a list key path must contain at least one string.
            if (paths.len == 0) return IDBError.InvalidKeyPathError;
            for (paths) |path| {
                if (!key_path_mod.isValidKeyPath(path)) return IDBError.InvalidKeyPathError;
            }
        }
        if (self.schema().contains(name)) {
            return IDBError.ConstraintError;
        }
        // Step 8: a generator cannot inject through an empty or compound path.
        if (options.auto_increment and (options.compound_key_path != null or
            (options.key_path != null and options.key_path.?.len == 0))) return IDBError.InvalidAccessError;

        try txn.ensureRollbackSnapshot();

        // Steps 9-10: create the object store and its handle. The
        // definition is the schema's (`schemaAllocator`); the visible name
        // and the handle are this connection's.
        const definitions = self.schemaAllocator();
        const name_copy = try definitions.dupe(u8, name);
        errdefer definitions.free(name_copy);
        const visible_name = try self.allocator.dupe(u8, name);
        errdefer self.allocator.free(visible_name);
        try self.connection_names.ensureUnusedCapacity(self.allocator, 1);

        var key_path_copy: ?[]const u8 = null;
        if (options.key_path) |kp| {
            key_path_copy = try definitions.dupe(u8, kp);
        }
        errdefer if (key_path_copy) |kp| definitions.free(kp);
        const compound = if (options.compound_key_path) |paths| try key_path_mod.copyPathList(definitions, paths) else null;
        errdefer if (compound) |paths| key_path_mod.freePathList(definitions, paths);

        const data = try definitions.create(RecordData);
        data.* = .{ .allocator = definitions, .definition_id = self.allocateStoreId() };
        errdefer data.release();
        const metadata = ObjectStoreMetadata{
            .record_data = data,
            .name = name_copy,
            .key_path = key_path_copy,
            .compound_key_path = compound,
            .auto_increment = options.auto_increment,
            .key_generator = 1, // Start at 1 per spec
            .index_names = .empty,
        };

        // Allocate the handle before transferring metadata to the map.
        // No fallible operation may run after the transfer while its errdefers own it.
        // Create IDBObjectStore handle
        const store = try self.allocator.create(IDBObjectStore);
        errdefer self.allocator.destroy(store);

        store.* = IDBObjectStore.init(self.allocator, name_copy, txn);
        errdefer store.deinit();
        try store.copyDefinition(name_copy, key_path_copy);
        if (compound) |paths| try store.copyCompoundKeyPath(paths);
        store.auto_increment = options.auto_increment;
        try self.schema().put(name_copy, metadata);
        self.connection_names.putAssumeCapacity(visible_name, {});
        store.attachRecords(data);

        return store;
    }

    /// Delete an object store
    /// https://w3c.github.io/IndexedDB/#dom-idbdatabase-deleteobjectstore
    ///
    /// Can only be called during a versionchange transaction.
    pub fn deleteObjectStore(self: *Self, name: []const u8) IDBError!void {
        // Check for versionchange transaction
        const txn = self.version_change_transaction orelse {
            return IDBError.InvalidStateError;
        };

        // Check transaction is active
        if (txn.state != .active) {
            return IDBError.TransactionInactiveError;
        }

        // Step 4: validate the name before allocating any rollback storage.
        if (!self.schema().contains(name)) return IDBError.NotFoundError;
        try txn.ensureRollbackSnapshot();
        // Reserve the retirement slot before publishing deletion. The handle
        // remains allocated for existing wrappers, but a recreation gets a new one.
        if (txn.object_stores.get(name)) |handle| {
            try txn.retired_stores.ensureUnusedCapacity(txn.allocator, 1);
            try handle.preserveSchemaForRollback();
        }
        // ED 5.? deleteObjectStore step 6: the store's records and index
        // entries go with it - range deletions of the upgrade's batch, made
        // when it is written (IDBTransaction.dropped: a request accepted
        // before this still reads them).
        try txn.dropStoreData(self.schema().getPtr(name).?.record_data.definition_id);
        var metadata = self.schema().fetchRemove(name).?.value;
        // Steps 5-7: invalidate every handle sharing this definition.
        metadata.record_data.markDeleted(true);
        if (txn.object_stores.fetchRemove(name)) |entry| {
            // Step 6 changes this handle's set, including after commit. Older
            // finished handles keep their independent index sets unchanged.
            entry.value.clearIndexNames();
            txn.retired_stores.appendAssumeCapacity(entry.value);
        }
        if (self.connection_names.fetchRemove(name)) |entry| self.allocator.free(entry.key);
        // The definition was the schema's, whichever connection made it.
        metadata.deinit(self.schemaAllocator());
    }

    /// Close the database connection
    /// https://w3c.github.io/IndexedDB/#dom-idbdatabase-close
    pub fn close(self: *Self) void {
        if (self.closed) return;

        self.closed = true;

        // Closing a connection, steps 1-2: accepted transactions keep running.
        // Its owner waits for their completion before releasing the connection.

    }
};

// ============================================================================
// Tests
// ============================================================================

test "IDBDatabase - init and deinit" {
    const allocator = std.testing.allocator;

    var db = IDBDatabase.init(allocator, "testdb", 1);
    defer db.deinit();

    try std.testing.expectEqualStrings("testdb", db.name);
    try std.testing.expectEqual(@as(u64, 1), db.version);
    try std.testing.expect(!db.closed);
}

test "IDBDatabase - close" {
    const allocator = std.testing.allocator;

    var db = IDBDatabase.init(allocator, "testdb", 1);
    defer db.deinit();

    try std.testing.expect(!db.closed);
    db.close();
    try std.testing.expect(db.closed);
}

test "IDBDatabase - transaction requires stores" {
    const allocator = std.testing.allocator;

    var db = IDBDatabase.init(allocator, "testdb", 1);
    defer db.deinit();

    // Empty store names should fail
    const result = db.transaction(&[_][]const u8{}, .readonly, .{});
    try std.testing.expectError(IDBError.InvalidAccessError, result);
}

test "IDBDatabase - transaction on closed db fails" {
    const allocator = std.testing.allocator;

    var db = IDBDatabase.init(allocator, "testdb", 1);
    defer db.deinit();

    db.close();

    const result = db.transaction(&[_][]const u8{"store"}, .readonly, .{});
    try std.testing.expectError(IDBError.InvalidStateError, result);
}

test "IDBDatabase - createObjectStore requires versionchange" {
    const allocator = std.testing.allocator;

    var db = IDBDatabase.init(allocator, "testdb", 1);
    defer db.deinit();

    // Without versionchange transaction, should fail
    const result = db.createObjectStore("store", .{});
    try std.testing.expectError(IDBError.InvalidStateError, result);
}

test "IDBDatabase - objectStoreNames" {
    const allocator = std.testing.allocator;

    var db = IDBDatabase.init(allocator, "testdb", 1);
    defer db.deinit();

    // Empty initially
    const names = try db.objectStoreNames();
    defer allocator.free(names);

    try std.testing.expectEqual(@as(usize, 0), names.len);
}
