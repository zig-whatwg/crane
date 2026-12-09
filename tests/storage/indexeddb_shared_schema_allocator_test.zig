//! What a connection writes into its database's shared schema is the
//! server's, never the connection's (lane conc1 B1a, GH #208).
//!
//! An IndexedDB connection is made with its realm's allocator (IDBFactory:
//! the Browser's heap), and its database's durable schema - every object
//! store's and index's definition, which every connection to the database
//! sees - with the server's (src/storage/indexeddb/server.zig
//! openConnection). Today both are one Browser's heap, so a definition one
//! allocated and the other freed went unnoticed. Once the server is shared
//! by several Browsers (tmp/plans/conc1-design.md, the Profile), a
//! connection's allocator ends with its Browser while the schema lives on:
//! each definition must be allocated, grown, swapped in by a rollback and
//! freed with the server's allocator. Each test here gives the connection a
//! leak-checking allocator of its own (`Renderer`), apart from the
//! server's (std.testing.allocator), and checks that ending it leaves
//! nothing behind while the schema still answers.
//!
//! tests/storage is one executable: nothing here assumes it runs first.

const std = @import("std");
const idb = @import("storage").indexeddb;
const server_mod = idb.server;
const FakeAgent = @import("idb_fake_agent.zig").FakeAgent;
const Signal = @import("idb_fake_agent.zig").Signal;

/// A connection's allocator apart from the server's: a Browser that ends
/// before the schema its connection wrote. The test runner's poisoning
/// DebugAllocator (tests/test_runner/poisoning.zig): a read after a free
/// fails too.
const Renderer = @import("root").poisoning.DebugAllocator(.{});

fn key() server_mod.StorageKey {
    return server_mod.firstPartyKey("https://schema.example");
}

/// A connection to `name` at `version`, opened through the server with
/// `allocator`, its versionchange transaction running (ED 5.1 steps 10-11).
const Upgrade = struct {
    server: *idb.IDBServer,
    database: *server_mod.UniqueIDBDatabase,
    queued: server_mod.Id,
    connection: *idb.IDBDatabase,
    transaction: *idb.IDBTransaction,
    allocator: std.mem.Allocator,

    fn begin(server: *idb.IDBServer, agent: *FakeAgent, name: []const u8, version: u64, allocator: std.mem.Allocator) !Upgrade {
        const database = try server.uniqueDatabase(key(), name);
        errdefer server.release(database);
        var signal: Signal = .{};
        const queued = try server.enqueue(database, agent.endpoint(), signal.client());
        try std.testing.expect(queued.head);
        const start = try server.start(database, queued.id, version, false, allocator);
        allocator.free(start.proceed.local);
        try std.testing.expect(server.awaitAcknowledgements(database, queued.id));
        try std.testing.expect(server.awaitCloses(database, queued.id));
        const opened = try server.openConnection(database, version, true, allocator, agent.endpoint());
        const transaction = try allocator.create(idb.IDBTransaction);
        transaction.* = idb.IDBTransaction.init(allocator, opened.connection, &.{}, .versionchange);
        try transaction.register();
        opened.connection.version_change_transaction = transaction;
        return .{ .server = server, .database = database, .queued = queued.id, .connection = opened.connection, .transaction = transaction, .allocator = allocator };
    }

    /// Commit or abort the upgrade, then close the connection and let go of
    /// everything it holds.
    fn end(self: *Upgrade, outcome: enum { commit, abort }) !void {
        switch (outcome) {
            .commit => try self.transaction.commit(),
            .abort => try self.transaction.abort(),
        }
        self.connection.version_change_transaction = null;
        self.transaction.releaseHeapOwnership();
        self.server.dequeue(self.database, self.queued);
        self.connection.releaseHeapOwnership();
        self.server.release(self.database);
    }

    /// A handle createObjectStore returned: the caller's, let go before the
    /// upgrade ends (its definition stays in the schema).
    fn drop(self: *Upgrade, store: *idb.IDBObjectStore) void {
        store.deinit();
        self.allocator.destroy(store);
    }
};

/// The schema as a later connection with `allocator` sees it: its object
/// store names, and the index names of `store`.
fn expectSchema(server: *idb.IDBServer, agent: *FakeAgent, name: []const u8, stores: []const []const u8, store: ?[]const u8, indexes: []const []const u8) !void {
    const allocator = std.testing.allocator;
    var upgrade = try Upgrade.begin(server, agent, name, 100, allocator);
    const names = try upgrade.connection.objectStoreNames();
    defer allocator.free(names);
    std.mem.sort([]const u8, names, {}, lessThan);
    try std.testing.expectEqual(stores.len, names.len);
    for (stores, names) |want, got| try std.testing.expectEqualStrings(want, got);
    if (store) |store_name| {
        const handle = try upgrade.transaction.objectStore(store_name);
        const index_names = try handle.indexNames();
        defer allocator.free(index_names);
        std.mem.sort([]const u8, index_names, {}, lessThan);
        try std.testing.expectEqual(indexes.len, index_names.len);
        for (indexes, index_names) |want, got| try std.testing.expectEqualStrings(want, got);
    }
    try upgrade.end(.abort);
}

fn lessThan(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}

test "IndexedDB a store and an index a connection made outlive the connection's allocator" {
    var server = idb.IDBServer.init(std.testing.allocator);
    defer server.deinit();
    var agent = FakeAgent.init(std.testing.allocator);
    defer agent.deinit();

    var renderer: Renderer = .init;
    {
        var upgrade = try Upgrade.begin(&server, &agent, "outlives", 1, renderer.allocator());
        const store = try upgrade.connection.createObjectStore("books", .{ .key_path = "isbn" });
        _ = try store.createIndex("by-title", "title", .{});
        _ = try store.createIndex("by-author", "author", .{ .multi_entry = true });
        upgrade.drop(store);
        try upgrade.end(.commit);
    }
    // The connection's Browser has ended: nothing of its allocator is left
    // in the schema.
    try std.testing.expectEqual(std.heap.Check.ok, renderer.deinit());
    try expectSchema(&server, &agent, "outlives", &.{"books"}, "books", &.{ "by-author", "by-title" });
}

test "IndexedDB renames a connection made outlive the connection's allocator" {
    var server = idb.IDBServer.init(std.testing.allocator);
    defer server.deinit();
    var agent = FakeAgent.init(std.testing.allocator);
    defer agent.deinit();

    {
        var made = try Upgrade.begin(&server, &agent, "renamed", 1, std.testing.allocator);
        const store = try made.connection.createObjectStore("before", .{});
        _ = try store.createIndex("index-before", "k", .{});
        made.drop(store);
        try made.end(.commit);
    }
    var renderer: Renderer = .init;
    {
        var upgrade = try Upgrade.begin(&server, &agent, "renamed", 2, renderer.allocator());
        const store = try upgrade.transaction.objectStore("before");
        const index = try store.index("index-before");
        try store.rename("after");
        try index.rename("index-after");
        try upgrade.end(.commit);
    }
    try std.testing.expectEqual(std.heap.Check.ok, renderer.deinit());
    try expectSchema(&server, &agent, "renamed", &.{"after"}, "after", &.{"index-after"});
}

test "IndexedDB an aborted upgrade's rollback leaves the schema the server's" {
    var server = idb.IDBServer.init(std.testing.allocator);
    defer server.deinit();
    var agent = FakeAgent.init(std.testing.allocator);
    defer agent.deinit();

    {
        var made = try Upgrade.begin(&server, &agent, "rolled-back", 1, std.testing.allocator);
        const store = try made.connection.createObjectStore("kept", .{ .key_path = "id" });
        _ = try store.createIndex("kept-index", "n", .{});
        made.drop(store);
        try made.end(.commit);
    }
    var renderer: Renderer = .init;
    {
        // An upgrade from another Browser changes every kind of definition,
        // then aborts: the rollback restores the snapshot it took.
        var upgrade = try Upgrade.begin(&server, &agent, "rolled-back", 2, renderer.allocator());
        const kept = try upgrade.transaction.objectStore("kept");
        _ = try kept.createIndex("added-index", "m", .{});
        try kept.deleteIndex("kept-index");
        upgrade.drop(try upgrade.connection.createObjectStore("added", .{}));
        try upgrade.end(.abort);
    }
    try std.testing.expectEqual(std.heap.Check.ok, renderer.deinit());
    try expectSchema(&server, &agent, "rolled-back", &.{"kept"}, "kept", &.{"kept-index"});
}

test "IndexedDB a store deleted by another connection is freed with the server's allocator" {
    var server = idb.IDBServer.init(std.testing.allocator);
    defer server.deinit();
    var agent = FakeAgent.init(std.testing.allocator);
    defer agent.deinit();

    {
        var made = try Upgrade.begin(&server, &agent, "deleted", 1, std.testing.allocator);
        const doomed = try made.connection.createObjectStore("doomed", .{});
        _ = try doomed.createIndex("doomed-index", "x", .{});
        made.drop(doomed);
        made.drop(try made.connection.createObjectStore("stays", .{}));
        try made.end(.commit);
    }
    var renderer: Renderer = .init;
    {
        var upgrade = try Upgrade.begin(&server, &agent, "deleted", 2, renderer.allocator());
        try upgrade.connection.deleteObjectStore("doomed");
        try upgrade.end(.commit);
    }
    try std.testing.expectEqual(std.heap.Check.ok, renderer.deinit());
    try expectSchema(&server, &agent, "deleted", &.{"stays"}, null, &.{});
}
