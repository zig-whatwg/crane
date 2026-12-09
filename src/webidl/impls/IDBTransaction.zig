//! Implementation for IDBTransaction interface
//!
//! Connects WebIDL interface to IndexedDB backend at src/storage/indexeddb/transaction.zig
//!
//! Spec: https://w3c.github.io/IndexedDB/#idbtransaction
//!
//! IDBTransaction represents a transaction on a database. It provides methods to:
//! - Access object stores within the transaction scope
//! - Commit or abort the transaction

const std = @import("std");
const invariant = @import("invariant");
const dom = @import("dom");
const engine = @import("engine");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const IDBTransactionInterface = interfaces.IDBTransaction;

// Backend imports
const storage = @import("storage");
const BackendTransaction = storage.indexeddb.IDBTransaction;
const BackendTransactionMode = storage.indexeddb.IDBTransactionMode;

pub const State = IDBTransactionInterface.State;

pub const ImplError = error{
    InvalidState,
    OutOfMemory,
    NotFound,
    TransactionInactiveError,
    InvalidAccessError,
};

/// Internal state for IDBTransaction
pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// Backend transaction (set by IDBDatabase.transaction())
    transaction: ?*BackendTransaction,

    /// Parent database instance
    database: ?*runtime.Instance,
    database_realm: ?runtime.Context = null,
    cleanup_list: ?*dom.indexeddb.CleanupList = null,
    aborted: bool = false,
    finish_event_fired: bool = false,
    exception: ?*runtime.Instance = null,
    exception_realm: ?runtime.Context = null,
    upgrade_request: ?*runtime.Instance = null,
    upgrade_request_realm: ?runtime.Context = null,
    store_wrappers: std.ArrayListUnmanaged(StoreWrapper) = .empty,
    task: ?*TransactionTask = null,

    /// Event handlers
    onabort: typedefs.EventHandler,
    oncomplete: typedefs.EventHandler,
    onerror: typedefs.EventHandler,

    const StoreWrapper = struct {
        store: *storage.indexeddb.IDBObjectStore,
        instance: *runtime.Instance,
        slot: []const u8,
    };

    pub fn deinit(self: *InternalState, allocator: std.mem.Allocator) void {
        if (self.task) |task| task.cancel();
        if (self.transaction) |txn| {
            txn.releaseHeapOwnership();
        }
        for (self.store_wrappers.items) |wrapper| allocator.free(wrapper.slot);
        self.store_wrappers.deinit(allocator);
        allocator.destroy(self);
    }
};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    const instance = try interfaces.EventTarget.initWithState(allocator, StateType, vtable, ctx);
    errdefer runtime.Instance.deinit(instance);

    const state = instance.getState(StateType);

    // Create internal state
    state.own._internal = try allocator.create(InternalState);
    errdefer allocator.destroy(state.own._internal.?);

    const internal = state.own._internal.?;
    internal.allocator = allocator;
    internal.database = null;
    internal.database_realm = null;
    internal.cleanup_list = null;
    internal.aborted = false;
    internal.finish_event_fired = false;
    internal.exception = null;
    internal.exception_realm = null;
    internal.upgrade_request = null;
    internal.upgrade_request_realm = null;
    internal.store_wrappers = .empty;
    internal.task = null;

    // Transaction pointer is set by IDBDatabase.transaction() - start as null
    internal.transaction = null;

    // Initialize event handlers
    internal.onabort = null;
    internal.oncomplete = null;
    internal.onerror = null;

    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        if (internal.cleanup_list) |list| list.remove(instance);
        engine.forgetTracedChild(instance, .{ .name = "idb.error" });
        engine.forgetTracedChild(instance, .{ .name = "idb.database" });
        engine.forgetTracedChild(instance, .{ .name = "idb.upgradeRequest" });
        for (internal.store_wrappers.items) |wrapper|
            engine.forgetTracedChild(instance, .{ .name = wrapper.slot });
        internal.deinit(internal.allocator);
        state.own._internal = null;
    }
    interfaces.EventTarget.deinit(instance);
}

/// Getter for objectStoreNames
///
/// Returns a DOMStringList of object store names in this transaction's scope.
pub fn get_objectStoreNames(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const txn = internal.transaction orelse return error.InvalidState;

    // Upgrade scope tracks stores in its connection; every returned list is new.
    if (txn.mode == .versionchange) {
        const names = try txn.db.objectStoreNames();
        defer txn.allocator.free(names);
        return dom.string_lists.create(instance.ctx, names);
    }
    const names = try internal.allocator.dupe([]const u8, txn.scope);
    defer internal.allocator.free(names);
    std.mem.sort([]const u8, names, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return storage.indexeddb.key.compareStrings(a, b) < 0;
        }
    }.lessThan);
    return dom.string_lists.create(instance.ctx, names);
}

/// Getter for mode
///
/// Returns the mode of the transaction (readonly, readwrite, or versionchange).
pub fn get_mode(instance: *runtime.Instance) anyerror!enums.IDBTransactionMode {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const txn = internal.transaction orelse return error.InvalidState;

    return switch (txn.mode) {
        .readonly => ._readonly_,
        .readwrite => ._readwrite_,
        .versionchange => ._versionchange_,
    };
}

/// Getter for durability
///
/// Returns the durability hint for the transaction.
pub fn get_durability(instance: *runtime.Instance) anyerror!enums.IDBTransactionDurability {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const txn = internal.transaction orelse return error.InvalidState;

    return switch (txn.durability) {
        .default => ._default_,
        .strict => ._strict_,
        .relaxed => ._relaxed_,
    };
}

/// Getter for db
///
/// Returns the database this transaction belongs to.
pub fn get_db(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;

    if (!(internal.database_realm orelse return error.InvalidState).hasEngine()) return error.InvalidState;
    return internal.database orelse error.InvalidState;
}

/// Getter for error
///
/// Returns the error that caused the transaction to abort, if any.
pub fn get_error(instance: *runtime.Instance) anyerror!?*runtime.Instance {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    const realm = internal.exception_realm orelse return null;
    // Deviation (integrator Q25/Q26, 2026-10-03): this typed getter cannot
    // return a severed wrapper. Until CROSS-REALM INSTANCE LIFETIME lands,
    // return null for an exception whose separately saved realm retired.
    return if (realm.hasEngine()) internal.exception else null;
}

/// Operation: objectStore
///
/// Returns an object store in the transaction's scope.
///
/// Spec: https://w3c.github.io/IndexedDB/#dom-idbtransaction-objectstore
pub fn call_objectStore(instance: *runtime.Instance, name: runtime.DOMString) anyerror!*runtime.Instance {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const txn = internal.transaction orelse return error.InvalidState;

    const name_slice = name.asSlice();

    // objectStore steps 1-2: the native handle validates finished state and scope.
    const store = try txn.objectStore(name_slice);
    // Step 3: one handle per store and transaction, kept by a traced edge.
    for (internal.store_wrappers.items) |wrapper|
        if (wrapper.store == store) return wrapper.instance;
    try internal.store_wrappers.ensureUnusedCapacity(internal.allocator, 1);
    const slot = try std.fmt.allocPrint(internal.allocator, "idb.store.{d}", .{internal.store_wrappers.items.len});
    errdefer internal.allocator.free(slot);
    const store_instance = try interfaces.IDBObjectStore.init(internal.allocator, instance.ctx);
    errdefer runtime.Instance.deinit(store_instance);
    try dom.indexeddb.attachStore(store_instance, store, instance, false);
    // Kept, then listed (lane traceerr1): a failed edge leaves the store
    // unwrapped for the errdefers above, and nothing names it.
    try engine.traceChildChecked(instance, store_instance, .{ .name = slot });
    internal.store_wrappers.appendAssumeCapacity(.{ .store = store, .instance = store_instance, .slot = slot });
    return store_instance;
}

/// Operation: commit
///
/// Commits the transaction.
///
/// Spec: https://w3c.github.io/IndexedDB/#dom-idbtransaction-commit
pub fn call_commit(instance: *runtime.Instance) anyerror!void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const txn = internal.transaction orelse return error.InvalidState;

    // IDL commit step 1: only active; outstanding requests finish asynchronously.
    if (txn.state != .active) return error.InvalidStateError;
    txn.state = .committing;
    if (internal.task) |task| task.schedule() catch task.failScheduling();
}

/// Operation: abort
///
/// Aborts the transaction.
///
/// Spec: https://w3c.github.io/IndexedDB/#dom-idbtransaction-abort
pub fn call_abort(instance: *runtime.Instance) anyerror!void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const txn = internal.transaction orelse return error.InvalidState;

    if (txn.state == .committing or txn.state == .finished) return error.InvalidStateError;
    try txn.abort();
    internal.aborted = true;
    // Aborting with null leaves transaction.error null.
    txn.err = null;
    if (internal.task) |task| task.schedule() catch task.failScheduling();
}

pub fn installHooks() void {
    dom.indexeddb.installTransactions(.{ .end_event = endEvent, .attach = attachTransaction, .associate_upgrade_request = associateUpgradeRequest, .finish = finishNow, .get_the_parent = getParent, .cleanup = cleanupTransaction, .enqueue = enqueueRequest, .enqueue_internal = enqueueInternal, .outcome = transactionOutcome });
}
fn associateUpgradeRequest(instance: *runtime.Instance, request: *runtime.Instance) void {
    const internal = instance.getState(State).own._internal orelse return;
    invariant.assert(internal.upgrade_request == null, @src());
    // A request the transaction could not keep is not its request (lane
    // traceerr1): it would read one a collection freed; it reads null.
    engine.traceChildChecked(instance, request, .{ .name = "idb.upgradeRequest" }) catch return;
    internal.upgrade_request = request;
    internal.upgrade_request_realm = request.ctx;
}
fn getParent(instance: *runtime.Instance) ?*runtime.Instance {
    const internal = instance.getState(State).own._internal orelse return null;
    if (!(internal.database_realm orelse return null).hasEngine()) return null;
    return internal.database;
}
fn cleanupTransaction(instance: *runtime.Instance) void {
    const internal = instance.getState(State).own._internal orelse return;
    // IndexedDB 2.7 cleanup step 2: active -> inactive, and clear cleanup loop.
    if (internal.transaction) |transaction| transaction.setInactive();
    internal.cleanup_list = null;
    if (internal.task) |task| task.schedule() catch task.failScheduling();
}

fn attachTransaction(instance: *runtime.Instance, transaction: *BackendTransaction, database: *runtime.Instance) !void {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    invariant.assert(internal.transaction == null, @src());
    // ED 4.4 transaction() step 8 registers creation cleanup. An upgrade
    // has no cleanup event loop (2.7.1); its dispatch steps deactivate it
    // after observing whether listeners threw, not at their checkpoint.
    const cleanup_list = if (transaction.mode == .versionchange) null else dom.indexeddb.agentCleanupList(instance.ctx);
    if (cleanup_list) |list| try list.add(instance);
    errdefer if (cleanup_list) |list| list.remove(instance);
    // The database edge before the task is queued (lane traceerr1): nothing
    // after schedule() may fail.
    try engine.traceChildChecked(instance, database, .{ .name = "idb.database" });
    errdefer engine.forgetTracedChild(instance, .{ .name = "idb.database" });
    const task = try TransactionTask.create(instance, transaction);
    // The task is the transaction's before it is queued: a closing worker's
    // loop drops it inside schedule(), and the drop's cancel unlinks it from
    // here and frees it. A queue failure calls neither run nor drop, so the
    // task is still this call's to free. After schedule() it is not touched.
    internal.task = task;
    errdefer {
        internal.task = null;
        task.destroy();
    }
    try task.schedule();
    internal.cleanup_list = cleanup_list;
    internal.transaction = transaction;
    internal.database = database;
    internal.database_realm = database.ctx;
}
/// The finish hook (dom.indexeddb.finishTransaction): the steps below, which
/// cannot wait for a commit the storage sequence is still writing.
fn finishNow(instance: *runtime.Instance, abort: bool) !bool {
    return (try finishTransaction(instance, abort)) orelse error.InvalidStateError;
}

/// ED 5.4 commit / 5.5 abort, then the complete or abort event. Null: the
/// commit is being written on the Browser's storage sequence (a profile
/// directory; lane prof2) - the transaction stays committing, and the job
/// wakes its task when the write is done (IDBTransaction.startCommit), as
/// Chromium posts complete only once its backing store's commit finished.
fn finishTransaction(instance: *runtime.Instance, abort: bool) !?bool {
    const realm = instance.ctx;
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    const transaction = internal.transaction orelse return error.InvalidStateError;
    // Aborting an upgrade 5.8 and committing 5.4: dispatch after state is finished.
    var aborted = abort or internal.aborted or transaction.err != null;
    internal.aborted = aborted;
    if (internal.finish_event_fired) return !aborted;
    if (transaction.state != .finished) {
        if (aborted) try transaction.abortForError(transaction.err orelse error.AbortError) else {
            // This agent's endpoint, told when the write is done - made only
            // when the commit goes to the sequence, so a Browser with no
            // profile directory makes none.
            const notify = if (transaction.commitsOnSequence()) dom.indexeddb.endpointOf(realm) else null;
            switch (try transaction.startCommit(notify)) {
                .writing => return null,
                .done => {},
            }
            // ED 5.4 step 3.1: writing the changes failed, so the commit
            // aborted the transaction instead - it fires "abort", and (5.5
            // step 3) the transaction's error is that DOMException: an
            // UnknownError, or a QuotaExceededError for a full store.
            if (transaction.err) |err| {
                aborted = true;
                internal.aborted = true;
                if (internal.exception == null) {
                    const exception = try makeException(instance, @errorName(err));
                    keepException(instance, internal, exception, realm) catch |keep_err| {
                        runtime.gc.releaseOwned(exception);
                        return keep_err;
                    };
                }
            }
        }
    }
    if (transaction.mode == .versionchange) dom.indexeddb.endUpgrade(internal.database.?);
    internal.finish_event_fired = true;
    const event = try interfaces.Event.call_constructor(instance.ctx, runtime.DOMString.initInterned(if (aborted) "abort" else "complete"), @import("webidl").Opt(dictionaries.EventInit).passed(.{ .bubbles = aborted }));
    const root = try engine.retainValue(instance.ctx, .{ .instance = event });
    defer root.release();
    // ED 5.4 step 2.5.2 has finished the upgrade, releasing 5.7 step 11's
    // wait. Reserve the opening algorithm's final database task before a
    // complete listener can queue requests in a new ordinary transaction.
    // Its result still runs in a later task, after this dispatch/checkpoint.
    if (transaction.mode == .versionchange) dom.indexeddb.databaseTransactionFinished(internal.database.?);
    var did_throw = false;
    const running_task = internal.task;
    _ = try dom.fire_event.dispatchTrustedWithThrows(instance, event, &did_throw);
    if (running_task) |task| if (task.cancelled) return !aborted;
    if (!realm.hasEngine()) return !aborted;
    if (internal.upgrade_request) |request| {
        const request_realm = internal.upgrade_request_realm.?;
        internal.upgrade_request = null;
        internal.upgrade_request_realm = null;
        defer engine.forgetTracedChild(instance, .{ .name = "idb.upgradeRequest" });
        if (request_realm.hasEngine()) {
            // ED 5.4 step 2.5.4 / 5.5 step 7.3: clear AFTER dispatch and
            // its callback checkpoints, in this same task. WebKit's
            // IDBTransaction::dispatchEvent finishes the open request here.
            dom.indexeddb.setRequestTransaction(request, null);
            if (aborted) {
                // 5.5 step 7.3: withdraw the intermediate result and done
                // state. ConnectionTask still holds the unprocessed open
                // operation, whose later database task will report error.
                try dom.indexeddb.completeRequest(request, .jsUndefined, null);
                dom.indexeddb.setRequestPending(request);
            }
        }
    }
    return !aborted;
}

fn endEvent(instance: *runtime.Instance, did_throw: bool) !bool {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    const transaction = internal.transaction orelse return error.InvalidStateError;
    // 5.7 step 10.6: only an active transaction is deactivated/aborted.
    if (transaction.state == .active) {
        transaction.setInactive();
        if (did_throw) {
            const exception = try interfaces.DOMException.call_constructor(instance.ctx, @import("webidl").Opt(runtime.DOMString).passed(runtime.DOMString.initInterned("An upgrade listener threw")), @import("webidl").Opt(runtime.DOMString).passed(runtime.DOMString.initInterned("AbortError")));
            keepException(instance, internal, exception, instance.ctx) catch |err| {
                runtime.gc.releaseOwned(exception);
                return err;
            };
            internal.aborted = true;
            try transaction.abort();
        }
    }
    if (internal.task) |task| task.schedule() catch task.failScheduling();
    return internal.aborted;
}

fn transactionOutcome(instance: *runtime.Instance) ?bool {
    const internal = instance.getState(State).own._internal orelse return false;
    return if (internal.finish_event_fired) !internal.aborted else null;
}

fn enqueueRequest(instance: *runtime.Instance, source: *runtime.Instance, operation: dom.indexeddb.Operation, reused: ?*runtime.Instance) !*runtime.Instance {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    const transaction = internal.transaction orelse return error.InvalidStateError;
    // ED 5.6 steps 1-4: accept now, even if scheduling prevents execution yet.
    if (transaction.state != .active) return error.TransactionInactiveError;
    const task = internal.task orelse return error.InvalidStateError;
    try task.pending.ensureUnusedCapacity(task.allocator, 1);
    // Deviation, golden rule 2 (all three browsers aligned against old spec
    // text). ED 5.6 step 3 makes "a new request" - in the current realm, by
    // WebIDL's default - and ED 4.5/4.6 (get, getAll, getAllRecords,
    // openCursor) and 4.9 (continue, advance, continuePrimaryKey) pass "the
    // current Realm record" to 6.2/6.3/6.7 as targetRealm. That wording came
    // with w3c/IndexedDB 4ccf4371e3 (2017-01-19), an editorial move to the
    // StructuredClone() hook; no WPT asserts it and no engine ships it.
    // Chrome 157, Firefox 161 and Safari 27.0 (probed 2026-12-09) make the
    // request in its SOURCE's realm (the receiver of get/put/openCursor) and
    // its value in the request's realm, whichever realm a borrowed method
    // came from: a live frame's, a removed frame's, or one removed while the
    // iteration runs. Gecko: IDBRequest::Create takes the database's global
    // and IDBRequest::SetResult deserializes in the request's relevant global
    // (dom/indexedDB/IDBRequest.cpp, .h). Blink: IDBRequest::result and
    // IDBCursor::value convert with their getter's ScriptState
    // (modules/indexeddb/idb_request.cc, idb_cursor.cc). WebKit:
    // JSIDBRequest::result deserializes with the getter's lexical global
    // (bindings/js/JSIDBRequestCustom.cpp). w3c/IndexedDB#391 proposes
    // deserializing in those getters; none uses the method's realm. So the
    // request is made in the source's realm - a removed frame's method still
    // makes a request whose listeners run (IndexedDB/idb{index,objectstore}-
    // cross-realm-methods.html, 7/7 and 11/11 in all three) - and the
    // operation's targetRealm is the request's realm: a new one's source's,
    // or for an iteration the realm openCursor made the reused request in.
    // Pinned by crane/idb-result-realm.html and its siblings. Known
    // remaining difference, tracked separately: when a getter of another
    // realm reads a value first, the browsers make it in that getter's realm
    // (cursor.value in all three, request.result in Chrome and Safari).
    const request = reused orelse try interfaces.IDBRequest.init(source.ctx.allocator, source.ctx);
    errdefer if (reused == null and !engine.hasWrapper(request)) runtime.Instance.deinit(request);
    var captured = operation;
    captured.target_realm = request.ctx;
    const root = try engine.retainValue(instance.ctx, .{ .instance = request });
    errdefer root.release();
    const cursor_root = if (operation.cursor) |cursor| try engine.retainValue(instance.ctx, .{ .instance = cursor }) else null;
    errdefer if (cursor_root) |held| held.release();
    // The request is set up while this call still roots it: once the task is
    // queued, the work below - and its root - may already be gone.
    dom.indexeddb.setRequestTransaction(request, instance);
    dom.indexeddb.setRequestSource(request, source);
    dom.indexeddb.setRequestPending(request);
    // The work is the task's before the task is handed to its queue: a
    // closing worker's loop drops the task inside schedule(), and the drop
    // frees it with its pending work. A queue failure calls neither run nor
    // drop, so the work is taken back and the caller keeps every native
    // argument. After a successful schedule() the task is not touched.
    task.pending.appendAssumeCapacity(.{ .source = source, .source_realm = source.ctx, .request = request, .request_realm = request.ctx, .cursor_realm = if (operation.cursor) |cursor| cursor.ctx else null, .root = root, .cursor_root = cursor_root, .operation = captured });
    task.schedule() catch |err| {
        _ = task.pending.pop();
        return err;
    };
    return request;
}

fn enqueueInternal(instance: *runtime.Instance, source: *runtime.Instance, operation: dom.indexeddb.Operation) !void {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    const transaction = internal.transaction orelse return error.InvalidStateError;
    if (transaction.state != .active) return error.TransactionInactiveError;
    const task = internal.task orelse return error.InvalidStateError;
    try task.pending.ensureUnusedCapacity(task.allocator, 1);
    const root = try engine.retainValue(instance.ctx, .{ .instance = source });
    errdefer root.release();
    var captured = operation;
    // Index population has no script result; its clone uses the source realm.
    captured.target_realm = source.ctx;
    // The task's before it is queued, and taken back on a queue failure, as
    // in enqueueRequest: after a successful schedule() the task is not touched.
    task.pending.appendAssumeCapacity(.{ .source = source, .source_realm = source.ctx, .request = null, .root = root, .operation = captured });
    task.schedule() catch |err| {
        _ = task.pending.pop();
        return err;
    };
}

/// Pending activity roots last through the task's microtask checkpoint. They
/// never store a request result; script results belong to traced owner slots.
const TransactionTask = struct {
    allocator: std.mem.Allocator,
    instance: *runtime.Instance,
    realm: runtime.Context,
    backend: *BackendTransaction,
    root: ?engine.Owned,
    pending: std.ArrayList(Work) = .empty,
    current: ?Work = null,
    queued: bool = false,
    queued_task: dom.indexeddb.DatabaseTaskHandle = .{},
    running: bool = false,
    cancelled: bool = false,
    finished: bool = false,

    const Work = struct {
        source: *runtime.Instance,
        source_realm: runtime.Context,
        request: ?*runtime.Instance,
        // Retirement may destroy the request wrapper even while its task is
        // rooted. Inspect the inert Context before dereferencing that wrapper.
        request_realm: ?runtime.Context = null,
        cursor_realm: ?runtime.Context = null,
        root: engine.Owned,
        cursor_root: ?engine.Owned = null,
        operation: dom.indexeddb.Operation,
        fn deinit(self: *Work) void {
            self.operation.deinit();
            if (self.cursor_root) |root| root.release();
            self.root.release();
        }
    };

    fn create(instance: *runtime.Instance, backend: *BackendTransaction) !*TransactionTask {
        const allocator = instance.ctx.allocator;
        const task = try allocator.create(TransactionTask);
        errdefer allocator.destroy(task);
        const root = try engine.retainValue(instance.ctx, .{ .instance = instance });
        backend.retain();
        task.* = .{ .allocator = allocator, .instance = instance, .realm = instance.ctx, .backend = backend, .root = root };
        // ED 2.7.2: the Browser's server tells the transaction when it may
        // start - an earlier one finished, in any agent, on any thread.
        backend.wake_hook = .{ .context = task, .call = wake };
        return task;
    }
    /// The server's wake, on this thread: try to start.
    fn wake(context: *anyopaque) void {
        const self: *TransactionTask = @ptrCast(@alignCast(context));
        self.schedule() catch self.failScheduling();
    }
    fn schedule(self: *TransactionTask) !void {
        if (self.queued or self.running or self.cancelled or self.finished) return;
        if (self.backend.state != .finished and !self.backend.canStart()) return;
        // Its commit is being written on the storage sequence: the job's
        // task wakes this one when it is done (no task meanwhile).
        if (self.backend.commitWriting()) return;
        if (!self.realm.hasEngine()) return;
        // A closing worker's loop drops a task before queueTask returns
        // (WorkerEventLoop.queueTask), and the drop's cancel can free this
        // task inside the call. Give the queue ownership first, and never
        // touch self once it has it: callers do their work on the task
        // before calling this (lesson
        // architecture-a-queue-handoff-may-drop-the-task-before-return).
        self.queued = true;
        _ = dom.indexeddb.queueDatabaseTask(self.realm, .{ .callback = run, .context = self, .drop = drop, .source = .database_access }) catch |err| {
            // A queue error never calls run or drop: self is still ours.
            self.queued = false;
            return err;
        };
    }
    fn run(data: ?*anyopaque) void {
        const self: *TransactionTask = @ptrCast(@alignCast(data.?));
        dom.indexeddb.databaseTaskStarted(&self.queued_task);
        self.queued = false;
        if (self.cancelled) return self.destroy();
        if (!self.realm.hasEngine()) return self.cancel();
        self.running = true;
        // ED 5.6 step 5.6: the database task belongs to the transaction's
        // queue. The request's realm supplies its request and result (see
        // enqueueRequest), not the task's document (integrator Q32; WebKit's
        // task ownership).
        var ran = true;
        engine.runTaskInRealm(self.realm, steps, self) catch {
            // The realm runs no task again - a destroyed document's (HTML
            // "destroy a document" step 7). The transaction can never run its
            // requests or finish: it aborts (its connection was closed with
            // the context, IndexedDB 2.?), rather than being queued again for
            // ever while every other agent's transaction waits on it.
            ran = false;
        };
        // A listener or its microtasks may have retired the realm and cancelled
        // this task. Never inspect the wrapper after that cancellation.
        if (self.current) |work| {
            self.current = null;
            var completed = work;
            completed.deinit();
        }
        self.running = false;
        if (self.cancelled) return self.destroy();
        if (!ran or !self.realm.hasEngine()) return self.cancel();
        if (self.finished) {
            if (self.instance.getState(State).own._internal) |internal| {
                internal.task = null;
                dom.indexeddb.databaseTransactionFinished(internal.database.?);
            }
            return self.destroy();
        }
        if (self.pending.items.len != 0 or self.backend.state != .active) self.schedule() catch self.failScheduling();
    }
    fn failScheduling(self: *TransactionTask) void {
        // Q28: queue failure aborts; it must not run the queued steps on the
        // caller's stack or leave requests in the pending state indefinitely.
        if (self.realm.hasEngine()) {
            self.abortWithName("UnknownError") catch {};
            if (self.instance.getState(State).own._internal) |internal| {
                internal.aborted = true;
                internal.finish_event_fired = true;
            }
            for (self.pending.items) |work| {
                const request_realm = work.request_realm orelse continue;
                if (!request_realm.hasEngine()) continue;
                const request = work.request orelse continue;
                const exception = makeException(request, "AbortError") catch null;
                dom.indexeddb.completeRequest(request, .jsUndefined, exception) catch {};
            }
        }
        self.cancel();
    }
    fn steps(data: ?*anyopaque) void {
        const self: *TransactionTask = @ptrCast(@alignCast(data.?));
        self.perform() catch |err| {
            if (!self.cancelled and self.realm.hasEngine()) self.abortWithName(@errorName(err)) catch {};
        };
    }
    fn perform(self: *TransactionTask) !void {
        if (self.backend.state != .finished and !self.backend.canStart()) return;
        const internal = self.instance.getState(State).own._internal orelse return error.InvalidStateError;
        if (self.pending.items.len == 0) {
            if (self.backend.state == .active) return;
            // Null: the commit is being written; its job wakes this task.
            _ = (try finishTransaction(self.instance, internal.aborted)) orelse return;
            if (!self.cancelled) self.finished = true;
            return;
        }
        // ED 5.6.5: execute FIFO; remove the request before dispatch so a cursor
        // can place the same request again from its success event.
        self.current = self.pending.orderedRemove(0);
        const work = &self.current.?;
        // Retired request globals run no script. The task still releases the
        // operation and its roots after this queued step returns.
        if (work.request_realm) |request_realm| if (!request_realm.hasEngine()) return;
        if (internal.aborted) {
            const request = work.request orelse return;
            const exception = try makeException(request, "AbortError");
            try dom.indexeddb.completeRequest(request, .jsUndefined, exception);
            try self.dispatch(request, true);
            return;
        }
        if (!work.operation.target_realm.?.hasEngine()) {
            // No value is made in a realm that has ended (ED 6.2 / 6.7 use
            // ! StructuredDeserialize and define no failure branch). The
            // target realm is the request's (checked above) or, for index
            // population, the source's (checked below): this restates both.
            return;
        }
        // Cursor writes own their native source and never inspect the
        // cursor wrapper. Other sources share the transaction's live realm;
        // iteration additionally keeps the reused cursor's realm separately.
        if (work.operation.cursor_write == null and !work.source_realm.hasEngine()) return;
        if (work.cursor_realm) |cursor_realm| if (!cursor_realm.hasEngine()) return;
        try self.backend.beginRequestExecution();
        const execution = if (work.request) |request| dom.indexeddb.executeRequest(work.source, request, &work.operation) else dom.indexeddb.executeInternal(work.source);
        self.backend.endRequestExecution();
        execution catch |err| {
            const request = work.request orelse return self.abortWithName(@errorName(err));
            // 5.6.5.3: an error after explicit commit aborts, regardless of an
            // error listener's eventual preventDefault().
            if (self.backend.state == .committing) try self.abortWithName(@errorName(err));
            const exception = try makeException(request, if (internal.aborted) "AbortError" else @errorName(err));
            try dom.indexeddb.completeRequest(request, .jsUndefined, exception);
            try self.dispatch(request, true);
            return;
        };
        if (work.request) |request| try self.dispatch(request, false);
    }
    fn dispatch(self: *TransactionTask, request: *runtime.Instance, is_error: bool) !void {
        const realm = self.current.?.request_realm.?;
        if (!realm.hasEngine()) return;
        // ED 5.9/5.10 steps 1-7: only inactive transactions become active.
        const event = try interfaces.Event.call_constructor(realm, runtime.DOMString.initInterned(if (is_error) "error" else "success"), @import("webidl").Opt(dictionaries.EventInit).passed(.{ .bubbles = is_error, .cancelable = is_error }));
        const root = try engine.retainValue(realm, .{ .instance = event });
        defer root.release();
        if (self.backend.state == .inactive) self.backend.state = .active;
        var did_throw = false;
        const uncancelled = try dom.fire_event.dispatchTrustedWithThrows(request, event, &did_throw);
        if (self.cancelled or !self.realm.hasEngine()) return;
        if (self.backend.state == .active) {
            self.backend.setInactive();
            if (!realm.hasEngine()) return;
            // Steps 8.2-4: exceptions take precedence over request errors.
            if (did_throw) return self.abortWithName("AbortError");
            if (is_error and uncancelled) {
                const exception = try interfaces.IDBRequest.get_error(request);
                const internal = self.instance.getState(State).own._internal.?;
                if (exception) |child| {
                    try keepException(self.instance, internal, child, child.ctx);
                } else {
                    internal.exception = null;
                    internal.exception_realm = null;
                }
                internal.aborted = true;
                try self.backend.abortForError(error.AbortError);
            }
            if (self.backend.state != .finished and self.pending.items.len == 0) self.backend.state = .committing;
        }
    }
    fn abortWithName(self: *TransactionTask, name: []const u8) !void {
        const internal = self.instance.getState(State).own._internal orelse return;
        if (self.backend.state == .finished) return;
        const exception = try makeException(self.instance, name);
        keepException(self.instance, internal, exception, self.realm) catch |err| {
            runtime.gc.releaseOwned(exception);
            return err;
        };
        internal.aborted = true;
        try self.backend.abortForError(error.AbortError);
    }
    fn drop(data: ?*anyopaque) void {
        const self: *TransactionTask = @ptrCast(@alignCast(data.?));
        dom.indexeddb.databaseTaskStarted(&self.queued_task);
        self.queued = false;
        self.cancel();
    }
    fn cancel(self: *TransactionTask) void {
        const was_running = self.running;
        self.running = true;
        if (self.queued and dom.indexeddb.cancelDatabaseTask(&self.queued_task)) self.queued = false;
        if (!self.cancelled) {
            self.cancelled = true;
            if (self.realm.hasEngine()) if (self.instance.getState(State).own._internal) |internal| {
                if (internal.task == self) internal.task = null;
            };
            if (self.backend.state != .finished) self.backend.abortForError(error.AbortError) catch {};
            const root = self.root;
            self.root = null;
            if (root) |held| held.release();
        }
        self.running = was_running;
        if (!self.queued and !self.running) self.destroy();
    }
    fn destroy(self: *TransactionTask) void {
        // Releasing pending roots can synchronously destroy wrappers. This
        // task is detached before that starts and remains its own last holder.
        self.running = true;
        for (self.pending.items) |*work| work.deinit();
        self.pending.deinit(self.allocator);
        if (self.current) |*work| work.deinit();
        if (self.root) |root| root.release();
        if (self.backend.wake_hook) |hook| if (hook.context == @as(*anyopaque, self)) {
            self.backend.wake_hook = null;
        };
        self.backend.deinit();
        self.allocator.destroy(self);
    }
};

/// The transaction's error is `exception`, kept by an edge first (lane
/// traceerr1): fails, naming none, when the edge could not be drawn.
fn keepException(instance: *runtime.Instance, internal: *InternalState, exception: *runtime.Instance, realm: ?runtime.Context) engine.Error!void {
    try engine.traceChildChecked(instance, exception, .{ .name = "idb.error" });
    internal.exception = exception;
    internal.exception_realm = realm;
}

fn makeException(instance: *runtime.Instance, name: []const u8) !*runtime.Instance {
    return interfaces.DOMException.call_constructor(instance.ctx, @import("webidl").Opt(runtime.DOMString).passed(runtime.DOMString.initInterned(name)), @import("webidl").Opt(runtime.DOMString).passed(runtime.DOMString.initInterned(name)));
}
