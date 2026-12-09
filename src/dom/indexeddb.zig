//! Non-IDL IndexedDB steps, installed once by their owning interfaces.
//!
//! lint-impls: hook for IDBFactory, IDBRequest, IDBOpenDBRequest, IDBDatabase, IDBTransaction, IDBObjectStore, IDBIndex, IDBCursor, IDBKeyRange, IDBRecord
const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const storage = @import("storage");
const engine = @import("engine");
const file = @import("file");
const Hook = @import("hook.zig").Hook;

pub const FactorySteps = struct {
    /// Run the factory's open requests that wait on an upgrade transaction
    /// of this agent finishing (its success/error task).
    wake_transactions: ?*const fn (*runtime.Instance) void = null,
};

/// The Browser's IndexedDB server (a BrowserScope supplement) for `realm`,
/// made on first use; null for a realm with no Browser scope.
pub fn serverOf(realm: runtime.Context) ?*storage.indexeddb.IDBServer {
    const scope = realm.browserScope() orelse return null;
    return scope.of(storage.indexeddb.IDBServer) catch null;
}

/// `realm`'s agent as a server record's endpoint: this thread, a reference
/// to the realm's task sink for notes from other threads, and the realm
/// itself, whose end closes its connections. Call on the realm's own
/// thread; the reference passes to the record.
pub fn endpointOf(realm: runtime.Context) storage.indexeddb.server.Endpoint {
    const sink: ?*runtime.TaskSink = if (realm.task_sink) |s| s.retain() else null;
    return .{ .thread = std.Thread.getCurrentId(), .sink = sink, .ops = if (sink != null) &sink_ops else null, .environment = realm };
}

/// IndexedDB's unloading document cleanup step (dom.unloading_cleanup): the
/// connections made in `environment` are closed (IndexedDB 2.? connection:
/// "If the execution context where the connection was created is destroyed
/// ... the connection is closed"). Its Browser's server only; one never
/// made has nothing to close.
pub fn environmentEnded(environment: runtime.Context) void {
    const scope = environment.browserScope() orelse return;
    const server = scope.existing(storage.indexeddb.IDBServer) orelse return;
    server.closeEnvironment(environment);
}

const sink_ops: storage.indexeddb.server.SinkOps = .{ .post = postToSink, .release = releaseSink };

fn postToSink(sink: *anyopaque, task: storage.indexeddb.server.Task) bool {
    const target: *runtime.TaskSink = @ptrCast(@alignCast(sink));
    return target.post(.{ .run = task.run, .drop = task.drop, .data = task.data, .source = .database_access });
}

fn releaseSink(sink: *anyopaque) void {
    const target: *runtime.TaskSink = @ptrCast(@alignCast(sink));
    target.release();
}
pub const RequestSteps = struct {
    set_pending: *const fn (*runtime.Instance) void,
    set_source: *const fn (*runtime.Instance, ?*runtime.Instance) void,
    complete_serialized: *const fn (*runtime.Instance, []const u8) anyerror!void,
    get_the_parent: *const fn (*runtime.Instance) ?*runtime.Instance,
    /// Set the done flag, result and error. The platform-object result is borrowed.
    complete: *const fn (*runtime.Instance, runtime.JSValue, ?*runtime.Instance) anyerror!void,
    set_transaction: *const fn (*runtime.Instance, ?*runtime.Instance) void,
};
pub const DatabaseSteps = struct {
    is_closing: *const fn (*runtime.Instance) bool,
    set_factory: *const fn (*runtime.Instance, *runtime.Instance) void,
    /// Transfer the backend connection to its wrapper.
    attach: *const fn (*runtime.Instance, *storage.indexeddb.IDBDatabase) anyerror!void,
    begin_upgrade: *const fn (*runtime.Instance) anyerror!*runtime.Instance,
    end_upgrade: *const fn (*runtime.Instance) void,
    transaction_finished: ?*const fn (*runtime.Instance) void = null,
};
pub const StoreSteps = struct {
    attach: *const fn (*runtime.Instance, *storage.indexeddb.IDBObjectStore, *runtime.Instance, bool) anyerror!void,
    execute: ?*const fn (*runtime.Instance, *runtime.Instance, *Operation) anyerror!void = null,
};
pub const IndexSteps = struct {
    attach: *const fn (*runtime.Instance, *storage.indexeddb.IDBIndex, *runtime.Instance) anyerror!void,
    execute: ?*const fn (*runtime.Instance, *runtime.Instance, *Operation) anyerror!void = null,
    populate: ?*const fn (*runtime.Instance) anyerror!void = null,
};
pub const CursorSteps = struct {
    attach: *const fn (*runtime.Instance, *storage.indexeddb.IDBCursor, *runtime.Instance, *runtime.Instance) anyerror!void,
    /// Native cursor state for the descendant's value getter, borrowed for call.
    state: *const fn (*runtime.Instance) ?*storage.indexeddb.IDBCursor,
    /// Target realm of the iteration that produced the visible value.
    value_realm: *const fn (*runtime.Instance) runtime.Context,
    execute: ?*const fn (*runtime.Instance, *runtime.Instance, *Operation) anyerror!void = null,
};

pub const KeyRangeSteps = struct {
    copy: *const fn (*runtime.Instance, std.mem.Allocator) anyerror!storage.indexeddb.IDBKeyRange,
};
pub const RecordSteps = struct {
    attach_snapshot: *const fn (*runtime.Instance, storage.indexeddb.IDBKey, storage.indexeddb.IDBKey, []const u8) anyerror!void,
};

// process-wide: hook table written once at process start by IDBRecord.installHooks (B0); comptime in B9
var records: Hook(?RecordSteps) = .init(null);

pub fn installRecords(steps: RecordSteps) void {
    records.install(steps);
}
pub fn attachRecordSnapshot(instance: *runtime.Instance, key: storage.indexeddb.IDBKey, primary_key: storage.indexeddb.IDBKey, bytes: []const u8) !void {
    try (records.get() orelse return error.NotSupported).attach_snapshot(instance, key, primary_key, bytes);
}
pub const TransactionSteps = struct {
    attach: *const fn (*runtime.Instance, *storage.indexeddb.IDBTransaction, *runtime.Instance) anyerror!void,
    associate_upgrade_request: *const fn (*runtime.Instance, *runtime.Instance) void,
    end_event: *const fn (*runtime.Instance, bool) anyerror!bool,
    finish: *const fn (*runtime.Instance, bool) anyerror!bool,
    get_the_parent: *const fn (*runtime.Instance) ?*runtime.Instance,
    /// Cleanup IndexedDB transactions step 2: deactivate and clear cleanup event loop.
    cleanup: *const fn (*runtime.Instance) void,
    enqueue: ?*const fn (*runtime.Instance, *runtime.Instance, Operation, ?*runtime.Instance) anyerror!*runtime.Instance = null,
    enqueue_internal: ?*const fn (*runtime.Instance, *runtime.Instance, Operation) anyerror!void = null,
    outcome: ?*const fn (*runtime.Instance) ?bool = null,
};

/// Owned arguments accepted by ED 5.6. Cursor writes hold native ownership
/// independently of their source wrapper; strings and keys are copied.
pub const OperationKind = enum { put, add, get, get_key, count, delete, clear, all_values, all_keys, all_records, open_cursor, open_key_cursor, iterate_cursor, populate_index };
pub const Operation = struct {
    allocator: std.mem.Allocator,
    kind: OperationKind,
    /// The targetRealm of ED 6.2/6.3/6.7: its request's realm, which
    /// IDBTransaction.enqueueRequest sets - not the current realm ED
    /// 4.5/4.6/4.9 name (a stated golden-rule-2 deviation, there); index
    /// population's, which has no request, is its source's.
    /// Borrowed and not a root: these tasks run only on their own agent's
    /// event loop, so the inert Context record outlives them (Q22 contract).
    /// A queued step must check hasEngine() before using this realm.
    target_realm: ?runtime.Context = null,
    key: ?storage.indexeddb.IDBKey = null,
    primary_key: ?storage.indexeddb.IDBKey = null,
    range: storage.indexeddb.IDBKeyRange = storage.indexeddb.IDBKeyRange.unbounded(),
    bytes: ?[]const u8 = null,
    /// Optional sidecar attachments (file-backed BlobData handles) carried
    /// from the synchronous clone step in `add`/`put`/`cursor.update` until
    /// `executeStorageWrite` materializes them into inline storage bytes.
    attachments: ?*runtime.SerializedAttachments = null,
    limit: ?u32 = null,
    direction: storage.indexeddb.IDBCursorDirection = .next,
    cursor: ?*runtime.Instance = null,
    cursor_write: ?storage.indexeddb.IDBCursor.WriteSource = null,
    advance: ?u32 = null,
    /// The traced source retains these handles, including any subsequently
    /// deleted index. Waiting transactions refresh each handle when started.
    indexes: ?[]*storage.indexeddb.IDBIndex = null,

    pub fn deinit(self: *Operation) void {
        if (self.key) |*key| key.deinit();
        if (self.primary_key) |*key| key.deinit();
        self.range.deinit();
        if (self.bytes) |bytes| self.allocator.free(bytes);
        if (self.attachments) |attachments| attachments.release();
        if (self.indexes) |handles| self.allocator.free(handles);
        if (self.cursor_write) |*source| source.deinit();
    }
};

/// Transfer the operation's native arguments on success only.
pub fn enqueueRequest(transaction: *runtime.Instance, source: *runtime.Instance, operation: Operation, request: ?*runtime.Instance) !*runtime.Instance {
    const enqueue = (transactions.get() orelse return error.NotSupported).enqueue orelse return error.NotSupported;
    return enqueue(transaction, source, operation, request);
}
/// Schema population occupies the same FIFO, without an observable request.
pub fn enqueueInternal(transaction: *runtime.Instance, source: *runtime.Instance, operation: Operation) !void {
    const enqueue = (transactions.get() orelse return error.NotSupported).enqueue_internal orelse return error.NotSupported;
    try enqueue(transaction, source, operation);
}
pub fn executeInternal(source: *runtime.Instance) !void {
    const populate = (indexes.get() orelse return error.NotSupported).populate orelse return error.NotSupported;
    try populate(source);
}
pub fn transactionOutcome(transaction: *runtime.Instance) ?bool {
    const outcome = (transactions.get() orelse return null).outcome orelse return null;
    return outcome(transaction);
}
pub fn databaseTransactionFinished(database: *runtime.Instance) void {
    const finished = (databases.get() orelse return).transaction_finished orelse return;
    finished(database);
}
pub fn wakeFactoryTransactions(factory: *runtime.Instance) void {
    const wake = (factories.get() orelse return).wake_transactions orelse return;
    wake(factory);
}
pub fn executeRequest(source: *runtime.Instance, request: *runtime.Instance, operation: *Operation) !void {
    if (operation.cursor_write) |write| {
        // ED 4.9 update 10 / delete 7: the accepted operation owns its store
        // and key. The cursor's realm may have retired since placement.
        const native = switch (operation.kind) {
            .put => try executeStorageWrite(operation.target_realm orelse request.ctx, write.store, operation),
            .delete => try write.store.delete(storage.indexeddb.IDBKeyRange.only(write.key)),
            else => return error.InvalidStateError,
        };
        defer native.allocator.destroy(native);
        defer native.deinit();
        return completeNativeRequest(request, native);
    }
    if (operation.cursor) |cursor| {
        const execute = (cursors.get() orelse return error.NotSupported).execute orelse return error.NotSupported;
        return execute(cursor, request, operation);
    }
    if (source.stateAs(interfaces.IDBObjectStore.State) != null) {
        const execute = (stores.get() orelse return error.NotSupported).execute orelse return error.NotSupported;
        return execute(source, request, operation);
    }
    if (source.stateAs(interfaces.IDBIndex.State) != null) {
        const execute = (indexes.get() orelse return error.NotSupported).execute orelse return error.NotSupported;
        return execute(source, request, operation);
    }
    return error.InvalidStateError;
}

/// Deliver a synchronous native operation's result before its borrowed data
/// can change. The request owner copies bytes or traces the produced value.
pub fn completeNativeRequest(request: *runtime.Instance, native: *storage.indexeddb.IDBRequest) !void {
    if (native.err) |err| return err;
    const result: storage.indexeddb.request.RequestResult = native.result orelse .{ .undefined = {} };
    switch (result) {
        .undefined => try completeRequest(request, .jsUndefined, null),
        .count => |count| try completeRequest(request, .{ .number = @floatFromInt(count) }, null),
        .value => |bytes| try completeSerializedRequest(request, bytes),
        .key => |key| {
            const value = try @import("indexeddb_keys.zig").toValue(request.ctx, key);
            defer value.release();
            try completeRequest(request, value.value, null);
        },
        else => return error.InvalidStateError,
    }
}

/// Snapshot the definitions that apply to an accepted write (ED 6.1 step 5).
/// A native handle survives logical deletion and is refreshed on transaction
/// start, so both schema ordering and waiting writers use the right records.
pub fn captureWriteIndexes(store: *storage.indexeddb.IDBObjectStore, operation: *Operation) !void {
    const names = try store.indexNames();
    defer store.allocator.free(names);
    const handles = try operation.allocator.alloc(*storage.indexeddb.IDBIndex, names.len);
    errdefer operation.allocator.free(handles);
    for (names, 0..) |name, i| handles[i] = try store.index(name);
    operation.indexes = handles;
}

pub fn storeKeyPath(store: *const storage.indexeddb.IDBObjectStore) ?storage.indexeddb.KeyPath {
    if (store.compound_key_path) |paths| return .{ .array = paths };
    if (store.key_path) |path| return .{ .single = path };
    return null;
}

/// IndexedDB 6.1 "store a record into an object store" step 4,
/// `! StructuredSerializeForStorage(value)`, for the clone's file-backed Blobs
/// and Files: "clone a value" (5.11 step 3) kept each as a handle in the
/// operation's sidecar (engine.structuredSerializeForStorageWithAttachments)
/// rather than reading its file at put(); its underlying byte sequence is
/// read here, into a sidecar of in-memory data at the same indices, so the
/// record is serialized inline with no I/O. Null when nothing was attached.
///
/// A file that cannot be read fails the request with "UnknownError": the
/// spec has no step for it (its "!" says the serialization cannot fail), and
/// its error table gives UnknownError to an operation that "failed for
/// transient reasons unrelated to the database itself or not covered by any
/// other error". Firefox and Safari fail the put request with UnknownError
/// and the transaction aborts with it (probe, lane blobsrc2, chat.local
/// 2026-11-29 2:33 PM UTC: Firefox 159.0.1, Safari 27.2; Gecko
/// ObjectStoreAddOrPutRequestOp::DoDatabaseWork maps a failed
/// CreateFileFromStream to NS_ERROR_DOM_INDEXEDDB_UNKNOWN_ERR,
/// dom/indexedDB/ActorsParent.cpp at firefox 46b47ff24a; WebKit
/// IDBTransaction::putOrAddOnServer, "Error preparing Blob/File data to be
/// stored in object store", Source/WebCore/Modules/indexeddb/IDBTransaction.cpp
/// at 7b383b2a63). Chrome 157 lets the request succeed and aborts the
/// transaction at commit with DataError (Transaction::BlobWriteComplete,
/// content/browser/indexed_db/instance/transaction.cc at chromium
/// 1fa7bf144c). Crane follows the Firefox + Safari majority (ruling
/// blobsrc2-3). A file changed since its selection is stored as it now is,
/// with no error (dom.blob_bytes.readModeFor(.indexeddb_store), the user's
/// ruling blobsrc2-9: the Firefox + Safari majority).
fn resolveAttachments(realm: runtime.Context, allocator: std.mem.Allocator, attachments: ?*runtime.SerializedAttachments) !?*runtime.SerializedAttachments {
    const source = attachments orelse return null;
    const resolved = try runtime.SerializedAttachments.create(allocator);
    errdefer resolved.release();
    for (source.items.items) |entry| {
        // Only file-backed Blob data is attached today (Blob's serialization
        // steps); any other attachment is one this step cannot store.
        if (entry.tag != runtime.SerializedAttachments.blob_tag) return error.DataCloneError;
        const data: *file.BlobData = @ptrCast(@alignCast(entry.ptr));
        // Its file as it now is (dom.blob_bytes.readModeFor, ruling
        // blobsrc2-9): a file changed since its selection is stored with its
        // new bytes; one that is gone fails.
        const bytes = data.readAll(allocator, @import("blob_bytes.zig").readModeFor(.indexeddb_store)) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            error.NotFoundError, error.NotReadableError => error.UnknownError,
        };
        defer allocator.free(bytes);
        const memory = try file.BlobData.initWithType(realm.allocator, bytes, data.getType());
        _ = resolved.append(entry.tag, memory, &releaseBlobData) catch |err| {
            memory.deinit();
            return err;
        };
    }
    return resolved;
}

fn releaseBlobData(ptr: *anyopaque) void {
    const data: *file.BlobData = @ptrCast(@alignCast(ptr));
    data.deinit();
}

/// ED 6.1 plus 5.6.5.4: finish all allocation and uniqueness checks before
/// publishing a record or any of its indexes. The native write is the last
/// fallible operation; index publication thereafter cannot fail.
pub fn executeStorageWrite(realm: runtime.Context, store: *storage.indexeddb.IDBObjectStore, operation: *Operation) anyerror!*storage.indexeddb.IDBRequest {
    // The clone's file-backed Blobs and Files, read now (`resolveAttachments`):
    // the record below is serialized inline, with no file left to read.
    const resolved = try resolveAttachments(realm, operation.allocator, operation.attachments);
    defer if (resolved) |attachments| attachments.release();
    const clone = try engine.structuredDeserializeWithOptions(realm, operation.bytes.?, .{ .attachments = resolved });
    defer clone.release();
    const supplied_key: ?storage.indexeddb.IDBKey = if (operation.cursor_write) |write| write.key else operation.key;
    const key = supplied_key orelse blk: {
        const number = store.getCurrentKeyGeneratorValue();
        if (number > 9007199254740992) return error.ConstraintError;
        break :blk storage.indexeddb.IDBKey.number(@floatFromInt(number));
    };
    // Step 1.1.3: inject only into the clone, before extracting index keys.
    if (supplied_key == null) if (storeKeyPath(store)) |path| {
        if (path != .single) return error.DataError;
        try @import("indexeddb_keys.zig").inject(realm, clone.value, key, path.single);
    };
    const bytes = try engine.structuredSerializeForStorage(realm, clone.value, operation.allocator);
    defer operation.allocator.free(bytes);
    const handles = operation.indexes orelse &.{};
    const staged = try operation.allocator.alloc(storage.indexeddb.IDBIndex.PreparedEntries, handles.len);
    var made: usize = 0;
    defer {
        for (staged[0..made]) |*entries| entries.deinit();
        operation.allocator.free(staged);
    }
    for (handles, 0..) |index, i| {
        var extracted = try extractIndexKey(realm, index, clone.value, operation.allocator);
        defer if (extracted) |*owned| owned.deinit();
        var single: [1]storage.indexeddb.IDBKey = undefined;
        const keys: []const storage.indexeddb.IDBKey = if (extracted) |owned| blk: {
            if (index.multi_entry and owned.key_type == .array) break :blk owned.value.array;
            single[0] = owned;
            break :blk &single;
        } else &.{};
        staged[i] = try index.prepareReplacementEntries(keys, key);
        made += 1;
    }
    const native = if (operation.kind == .add) try store.add(bytes, key) else try store.put(bytes, key);
    // Steps 3 and 5.5-5.6: old entries disappear even if extraction failed.
    // All of it is the transaction's write batch (storage.indexeddb.
    // backing_store): a failure here leaves the request failed, and an
    // abort drops every part.
    errdefer {
        native.deinit();
        native.allocator.destroy(native);
    }
    for (handles, staged) |index, *entries| {
        try index.removeEntriesForPrimaryKey(key);
        try entries.commit(index);
    }
    return native;
}

/// createIndex's asynchronous population runs at its own position in the
/// upgrade FIFO. A failure aborts the transaction; it fires no request event.
pub fn populateIndex(realm: runtime.Context, index: *storage.indexeddb.IDBIndex) anyerror!void {
    // Every record of the store, in key order, read from the backing store
    // one at a time: each step seeks past the last, since writing the
    // record's entries changes the batch a walk would read.
    const store = index.object_store;
    var after: ?storage.indexeddb.IDBKey = null;
    defer if (after) |*key| key.deinit();
    while (true) {
        const range: storage.indexeddb.IDBKeyRange = if (after) |key| .{ .lower = key, .upper = null, .lower_open = true, .upper_open = true, .allocator = null } else storage.indexeddb.IDBKeyRange.unbounded();
        const record = (try store.firstRecord(index.allocator, range)) orelse return;
        defer index.allocator.free(record.value);
        if (after) |*old| old.deinit();
        after = record.key;
        const value = try engine.structuredDeserialize(realm, record.value);
        defer value.release();
        var key = try extractIndexKey(realm, index, value.value, index.allocator) orelse continue;
        defer key.deinit();
        const keys: []const storage.indexeddb.IDBKey = if (index.multi_entry and key.key_type == .array) key.value.array else &.{key};
        var staged = try index.prepareEntries(keys, record.key);
        defer staged.deinit();
        try staged.commit(index);
    }
}

fn extractIndexKey(realm: runtime.Context, index: *storage.indexeddb.IDBIndex, value: runtime.JSValue, allocator: std.mem.Allocator) anyerror!?storage.indexeddb.IDBKey {
    const Extraction = struct {
        realm: runtime.Context,
        index: *storage.indexeddb.IDBIndex,
        value: runtime.JSValue,
        allocator: std.mem.Allocator,
        result: @import("indexeddb_keys.zig").Extraction = .failure,
        fn steps(data: ?*anyopaque) engine.Error!void {
            const self: *@This() = @ptrCast(@alignCast(data.?));
            const path = self.index.effectiveKeyPath() orelse return;
            self.result = @import("indexeddb_keys.zig").extract(self.realm, self.value, path, self.index.multi_entry, self.allocator) catch |err| switch (err) {
                error.ExceptionPending => return error.ExceptionPending,
                error.OutOfMemory => return error.OutOfMemory,
                else => return,
            };
        }
    };
    var extraction = Extraction{ .realm = realm, .index = index, .value = value, .allocator = allocator };
    // Step 5.2 consumes an abrupt completion; it must not remain pending.
    if (try engine.completionOf(realm, Extraction.steps, &extraction)) |thrown| {
        thrown.release();
        return null;
    }
    return if (extraction.result == .key) extraction.result.key else null;
}

/// ED 6.2/6.3 retrieval: native cursors already implement sorted direction
/// and duplicate selection, while the realm owns all returned values.
pub fn retrieve(source: *runtime.Instance, request: *runtime.Instance, native_source: storage.indexeddb.cursor.CursorSource, operation: *Operation) !void {
    const allocator = operation.allocator;
    const realm = operation.target_realm orelse request.ctx;
    const cursor = try allocator.create(storage.indexeddb.IDBCursor);
    cursor.* = (switch (native_source) {
        .object_store => |store| storage.indexeddb.IDBCursor.init(allocator, store, operation.range, operation.direction),
        .index => |index| storage.indexeddb.IDBCursor.initForIndex(allocator, index, operation.range, operation.direction),
    }) catch |err| {
        allocator.destroy(cursor);
        return err;
    };
    var transferred = false;
    defer if (!transferred) {
        cursor.deinit();
        allocator.destroy(cursor);
    };
    if (operation.kind == .open_cursor or operation.kind == .open_key_cursor) {
        if (!cursor.got_value) return completeRequest(request, .jsNull, null);
        cursor.key_only = operation.kind == .open_key_cursor;
        // ED 4.5/4.6 openCursor step 6: the platform cursor belongs to its
        // source. Step 7's targetRealm (the request's realm, see
        // IDBTransaction.enqueueRequest) deserializes the iteration's value,
        // initialized separately by attachCursor (integrator Q33/Q36).
        const cursor_realm = source.ctx;
        const wrapper = if (cursor.key_only) try interfaces.IDBCursor.init(cursor_realm.allocator, cursor_realm) else try interfaces.IDBCursorWithValue.init(cursor_realm.allocator, cursor_realm);
        errdefer if (!engine.hasWrapper(wrapper)) runtime.Instance.deinit(wrapper);
        try attachCursor(wrapper, cursor, source, request);
        transferred = true;
        return completeRequest(request, .{ .instance = wrapper }, null);
    }
    var values: std.ArrayList(runtime.JSValue) = .empty;
    defer {
        for (values.items) |value| (engine.Owned{ .value = value }).release();
        values.deinit(allocator);
    }
    const limit: usize = if (operation.limit) |count| if (count == 0) std.math.maxInt(usize) else count else std.math.maxInt(usize);
    while (cursor.got_value and values.items.len < limit) {
        const value = switch (operation.kind) {
            .all_keys => try @import("indexeddb_keys.zig").toValue(realm, cursor.primary_key.?),
            .all_values => try engine.structuredDeserialize(realm, cursor.value.?),
            .all_records => blk: {
                const record = try interfaces.IDBRecord.init(realm.allocator, realm);
                errdefer if (!engine.hasWrapper(record)) runtime.Instance.deinit(record);
                try attachRecordSnapshot(record, cursor.key.?, cursor.primary_key.?, cursor.value.?);
                break :blk try engine.retainValue(realm, .{ .instance = record });
            },
            else => return error.InvalidStateError,
        };
        values.append(allocator, value.value) catch |err| {
            value.release();
            return err;
        };
        try cursor.@"continue"(null);
    }
    const result = try engine.createSequenceOfValues(realm, values.items);
    defer result.release();
    try completeRequest(request, result.value, null);
}

// process-wide: hook table written once at process start by IDBFactory.installHooks (B0); comptime in B9
var factories: Hook(?FactorySteps) = .init(null);

// process-wide: hook table written once at process start by IDBRequest.installHooks (B0); comptime in B9
var requests: Hook(?RequestSteps) = .init(null);
// process-wide: hook table written once at process start by IDBDatabase.installHooks (B0); comptime in B9
var databases: Hook(?DatabaseSteps) = .init(null);
// process-wide: hook table written once at process start by IDBTransaction.installHooks (B0); comptime in B9
var transactions: Hook(?TransactionSteps) = .init(null);

// process-wide: hook table written once at process start by IDBObjectStore.installHooks (B0); comptime in B9
var stores: Hook(?StoreSteps) = .init(null);
// process-wide: hook table written once at process start by IDBIndex.installHooks (B0); comptime in B9
var indexes: Hook(?IndexSteps) = .init(null);
// process-wide: hook table written once at process start by IDBCursor.installHooks (B0); comptime in B9
var cursors: Hook(?CursorSteps) = .init(null);

pub fn installStores(steps: StoreSteps) void {
    stores.install(steps);
}
pub fn installIndexes(steps: IndexSteps) void {
    indexes.install(steps);
}
pub fn installCursors(steps: CursorSteps) void {
    cursors.install(steps);
}
pub fn attachStore(instance: *runtime.Instance, store: *storage.indexeddb.IDBObjectStore, transaction: *runtime.Instance, transfer: bool) !void {
    try (stores.get() orelse return error.NotSupported).attach(instance, store, transaction, transfer);
}
pub fn attachIndex(instance: *runtime.Instance, index: *storage.indexeddb.IDBIndex, store: *runtime.Instance) !void {
    try (indexes.get() orelse return error.NotSupported).attach(instance, index, store);
}
pub fn attachCursor(instance: *runtime.Instance, cursor: *storage.indexeddb.IDBCursor, source: *runtime.Instance, request: *runtime.Instance) !void {
    try (cursors.get() orelse return error.NotSupported).attach(instance, cursor, source, request);
}
pub fn cursorState(instance: *runtime.Instance) ?*storage.indexeddb.IDBCursor {
    return (cursors.get() orelse return null).state(instance);
}
/// Borrow the visible value's realm; check hasEngine() before using it.
pub fn cursorValueRealm(instance: *runtime.Instance) runtime.Context {
    return (cursors.get() orelse return instance.ctx).value_realm(instance);
}

pub fn installRequests(steps: RequestSteps) void {
    requests.install(steps);
}
pub fn installDatabases(steps: DatabaseSteps) void {
    databases.install(steps);
}
pub fn installTransactions(steps: TransactionSteps) void {
    transactions.install(steps);
}

pub fn completeRequest(instance: *runtime.Instance, result: runtime.JSValue, exception: ?*runtime.Instance) !void {
    return (requests.get() orelse return error.NotSupported).complete(instance, result, exception);
}
pub fn setRequestTransaction(instance: *runtime.Instance, transaction: ?*runtime.Instance) void {
    (requests.get() orelse return).set_transaction(instance, transaction);
}
pub fn attachDatabase(instance: *runtime.Instance, database: *storage.indexeddb.IDBDatabase) !void {
    try (databases.get() orelse return error.NotSupported).attach(instance, database);
}
pub fn cleanupTransaction(instance: *runtime.Instance) void {
    (transactions.get() orelse return).cleanup(instance);
}

/// Agent-owned transaction cleanup list (IndexedDB 2.7). Entries are borrowed;
/// the transaction removes itself before destruction.
pub const CleanupList = struct {
    allocator: std.mem.Allocator,
    entries: std.ArrayList(Entry) = .empty,

    const Entry = struct { instance: *runtime.Instance, realm: runtime.Context };

    pub fn init(allocator: std.mem.Allocator) CleanupList {
        return .{ .allocator = allocator };
    }
    pub fn deinit(self: *CleanupList) void {
        self.entries.deinit(self.allocator);
    }
    pub fn add(self: *CleanupList, transaction: *runtime.Instance) !void {
        for (self.entries.items) |entry| if (entry.instance == transaction) return;
        try self.entries.append(self.allocator, .{ .instance = transaction, .realm = transaction.ctx });
    }
    pub fn remove(self: *CleanupList, transaction: *runtime.Instance) void {
        for (self.entries.items, 0..) |entry, index| {
            if (entry.instance == transaction) {
                _ = self.entries.orderedRemove(index);
                return;
            }
        }
    }
    pub fn cleanup(self: *CleanupList) void {
        // Steps 1-2: consume each transaction before invoking its cleanup.
        // The owning hook can remove another entry without invalidating iteration.
        while (self.entries.items.len != 0) {
            const entry = self.entries.orderedRemove(0);
            // The owner normally unregisters at teardown. The saved Context
            // also prevents inspecting an Instance after its realm retired.
            if (entry.realm.hasEngine()) cleanupTransaction(entry.instance);
        }
    }
};

test "IndexedDB cleanup list owns storage but borrows unique transactions" {
    var realm = try runtime.ContextData.init(std.testing.allocator, .{});
    defer realm.deinit();
    var list = CleanupList.init(std.testing.allocator);
    defer list.deinit();
    var first: runtime.Instance = undefined;
    var second: runtime.Instance = undefined;
    first.ctx = &realm;
    second.ctx = &realm;
    try list.add(&first);
    try list.add(&first);
    try list.add(&second);
    try std.testing.expectEqual(@as(usize, 2), list.entries.items.len);
    list.remove(&first);
    try std.testing.expectEqual(&second, list.entries.items[0].instance);
    list.remove(&second);
    try std.testing.expectEqual(@as(usize, 0), list.entries.items.len);
}

/// The four IndexedDB get-the-parent algorithms (ED 2.7, 2.8).
pub fn getTheParent(target: *runtime.Instance) ?*runtime.Instance {
    if (target.stateAs(interfaces.IDBOpenDBRequest.State) != null) return null;
    if (target.stateAs(interfaces.IDBRequest.State) != null) {
        return (requests.get() orelse return null).get_the_parent(target);
    }
    if (target.stateAs(interfaces.IDBTransaction.State) != null) {
        return (transactions.get() orelse return null).get_the_parent(target);
    }
    // A connection, and every other non-IDB target, has no IDB parent.
    return null;
}

pub fn beginUpgrade(instance: *runtime.Instance) !*runtime.Instance {
    return (databases.get() orelse return error.NotSupported).begin_upgrade(instance);
}
pub fn endUpgrade(instance: *runtime.Instance) void {
    (databases.get() orelse return).end_upgrade(instance);
}
pub fn attachTransaction(instance: *runtime.Instance, transaction: *storage.indexeddb.IDBTransaction, database: *runtime.Instance) !void {
    try (transactions.get() orelse return error.NotSupported).attach(instance, transaction, database);
}
pub fn associateUpgradeRequest(transaction: *runtime.Instance, request: *runtime.Instance) void {
    (transactions.get() orelse return).associate_upgrade_request(transaction, request);
}
pub fn finishTransaction(instance: *runtime.Instance, abort: bool) !bool {
    return (transactions.get() orelse return error.NotSupported).finish(instance, abort);
}

/// ED 4.4 transaction() step 8 registers creation cleanup on the owning
/// agent's host, shared by that agent's window or worker realms.
pub fn agentCleanupList(realm: runtime.Context) ?*CleanupList {
    const host: *@import("html_core").agent_host.AgentHost = @import("agent_hosts.zig").ofOwnAgent(realm) orelse return null;
    return &host.indexeddb_cleanup;
}

/// ED 2.8 database-access tasks use the realm's host queue: its event loop -
/// a window's, or a worker's own (every worker runs its own loop on its own
/// thread, so the timer fallback workers once needed is gone). Ownership
/// transfers only on success; a failure never invokes the task. A closing
/// worker may call `drop` synchronously on the success path, before this
/// function returns. Callers must publish their queued state first and may
/// not touch an owned task after a successful call.
pub fn queueDatabaseTask(realm: runtime.Context, task: runtime.EventLoopTask) !DatabaseTaskHandle {
    const loop = realm.getOptionalEventLoop() orelse return error.NoTaskQueue;
    // IndexedDB queues its tasks on the database access task source - a
    // global task given the realm's global (runtime.global_tasks): a Window's
    // waits while its page is cached and is dropped with a removed frame. A
    // task with no `drop` can never be dropped, so it names no document.
    const drop = task.drop orelse {
        var queued = task;
        queued.source = .database_access;
        loop.queueTask(queued);
        return .{};
    };
    runtime.global_tasks.queueRealmGlobalTask(realm, .database_access, task.callback, task.context, drop) catch return error.NoTaskQueue;
    return .{};
}

/// Callers hold this handle without inspecting it. The event loop owns a
/// task until its callback or drop runs, so no source takes a queued task
/// back.
pub const DatabaseTaskHandle = struct {};

/// True would transfer payload ownership back to the source; a task on an
/// event loop is the loop's until its callback or drop, so never.
pub fn cancelDatabaseTask(handle: *DatabaseTaskHandle) bool {
    _ = handle;
    return false;
}

/// Called at callback/drop entry, before invoking anything reentrant.
pub fn databaseTaskStarted(handle: *DatabaseTaskHandle) void {
    handle.* = .{};
}

test "IndexedDB queue can drop a task before returning" {
    const Loop = struct {
        dropped: bool = false,

        fn queueTask(ptr: *anyopaque, task: runtime.EventLoopTask) void {
            const self: *@This() = @ptrCast(@alignCast(ptr));
            if (task.drop) |drop| drop(task.context);
            self.dropped = true;
        }
        fn queueMicrotask(_: *anyopaque, _: runtime.EventLoopMicrotask) void {}
        fn runMicrotasks(_: *anyopaque) void {}
        fn runOnce(_: *anyopaque) bool {
            return false;
        }
        fn promiseAllocator(_: *anyopaque) std.mem.Allocator {
            return std.testing.allocator;
        }
        const vtable: runtime.EventLoop.VTable = .{
            .queueTask = queueTask,
            .queueMicrotask = queueMicrotask,
            .runMicrotasks = runMicrotasks,
            .runOnce = runOnce,
            .promiseAllocator = promiseAllocator,
        };
    };
    var loop: Loop = .{};
    var realm = try runtime.ContextData.init(std.testing.allocator, .{
        .event_loop = .{ .ptr = &loop, .vtable = &Loop.vtable },
    });
    defer realm.deinit();
    var dropped = false;
    const Drop = struct {
        fn run(_: ?*anyopaque) void {
            @panic("the closing loop must drop rather than run");
        }
        fn drop(data: ?*anyopaque) void {
            const flag: *bool = @ptrCast(@alignCast(data.?));
            flag.* = true;
        }
    };
    _ = try queueDatabaseTask(&realm, .{ .callback = Drop.run, .context = &dropped, .drop = Drop.drop, .source = .database_access });
    try std.testing.expect(loop.dropped);
    try std.testing.expect(dropped);
}

test "IndexedDB queue absence does not run a task synchronously" {
    var realm = try runtime.ContextData.init(std.testing.allocator, .{});
    defer realm.deinit();
    var ran = false;
    const Callback = struct {
        fn run(data: ?*anyopaque) void {
            const flag: *bool = @ptrCast(@alignCast(data.?));
            flag.* = true;
        }
    };
    try std.testing.expectError(error.NoTaskQueue, queueDatabaseTask(&realm, .{ .callback = Callback.run, .context = &ran, .source = .database_access }));
    try std.testing.expect(!ran);
}

test "IndexedDB queues a database task on the event loop only, never on a timer" {
    // A realm with timers and no event loop was a shared worker's, before
    // every worker ran its own loop: no realm is one now, and its timers are
    // not a task queue.
    const Timer = struct {
        armed: usize = 0,
        fn set(data: *anyopaque, _: u64, _: runtime.TimerCallback, _: ?*anyopaque) runtime.TimerId {
            const self: *@This() = @ptrCast(@alignCast(data));
            self.armed += 1;
            return 1;
        }
        fn clear(_: *anyopaque, _: runtime.TimerId) bool {
            return false;
        }
        fn run(_: ?*anyopaque) void {
            @panic("the task must not run");
        }
    };
    var timer = Timer{};
    var realm = try runtime.ContextData.init(std.testing.allocator, .{ .timer = .{
        .ctx = &timer,
        .vtable = &.{ .setTimeout = Timer.set, .clearTimeout = Timer.clear },
    } });
    defer realm.deinit();
    try std.testing.expectError(error.NoTaskQueue, queueDatabaseTask(&realm, .{ .callback = Timer.run, .context = null, .source = .database_access }));
    try std.testing.expectEqual(@as(usize, 0), timer.armed);
    var handle: DatabaseTaskHandle = .{};
    try std.testing.expect(!cancelDatabaseTask(&handle));
}

pub fn setRequestPending(instance: *runtime.Instance) void {
    (requests.get() orelse return).set_pending(instance);
}

pub fn setRequestSource(instance: *runtime.Instance, source: ?*runtime.Instance) void {
    (requests.get() orelse return).set_source(instance, source);
}
pub fn completeSerializedRequest(instance: *runtime.Instance, bytes: []const u8) !void {
    try (requests.get() orelse return error.NotSupported).complete_serialized(instance, bytes);
}

pub fn installFactories(steps: FactorySteps) void {
    factories.install(steps);
}
pub fn setDatabaseFactory(connection: *runtime.Instance, factory: *runtime.Instance) void {
    (databases.get() orelse return).set_factory(connection, factory);
}

pub fn connectionIsClosing(connection: *runtime.Instance) bool {
    return (databases.get() orelse return true).is_closing(connection);
}
pub fn endTransactionEvent(transaction: *runtime.Instance, did_throw: bool) !bool {
    return (transactions.get() orelse return error.NotSupported).end_event(transaction, did_throw);
}

// process-wide: hook table written once at process start by IDBKeyRange.installHooks (B0); comptime in B9
var key_ranges: Hook(?KeyRangeSteps) = .init(null);
pub fn installKeyRanges(steps: KeyRangeSteps) void {
    key_ranges.install(steps);
}
pub fn copyKeyRange(instance: *runtime.Instance, allocator: std.mem.Allocator) !storage.indexeddb.IDBKeyRange {
    return (key_ranges.get() orelse return error.NotSupported).copy(instance, allocator);
}
