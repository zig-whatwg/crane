//! Implementation for Storage interface
//!
//! Connects WebIDL Storage interface to Web Storage backend at src/html/web_storage/
//!
//! Spec: https://html.spec.whatwg.org/multipage/webstorage.html#storage-2
//!
//! The Storage interface provides access to localStorage and sessionStorage,
//! allowing key-value pair storage partitioned by origin.

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const engine = @import("engine");
const dom = @import("dom");
const storage_standard = @import("storage");
const StorageInterface = interfaces.Storage;

// Backend import - the actual Storage implementation
const html_core = @import("html_core");
const WebStorage = html_core.web_storage.Storage;
const WebStorageType = html_core.web_storage.StorageType;
const WebStorageError = html_core.web_storage.StorageError;

pub const State = StorageInterface.State;

pub const ImplError = error{
    NotImplemented,
    SecurityError,
    QuotaExceededError,
    InvalidState,
    OutOfMemory,
};

/// Internal state for Storage implementation
///
/// Stores the backend web_storage.Storage instance that manages all storage operations.
pub const InternalState = struct {
    allocator: std.mem.Allocator,

    /// Backend storage instance
    storage: *WebStorage,

    /// Whether we own the storage and should deinit it
    owns_storage: bool,

    pub fn deinit(self: *InternalState, allocator: std.mem.Allocator) void {
        if (self.owns_storage) {
            self.storage.deinit();
            allocator.destroy(self.storage);
        }
        allocator.destroy(self);
    }
};

/// The facts a Storage is made with (`interfaces.Storage.initWith`): its
/// storage area's backend (`storage`, a `*web_storage.Storage`) and whether
/// the Storage owns it (`owns_storage`) - Window.get_localStorage() and
/// get_sessionStorage() make one over the backend the Window keeps. A
/// Storage made without them has no area: every member answers
/// InvalidState.
pub const construction_args = .{ "storage", "owns_storage" };

/// Storage's own construction steps (it has no parent interface).
pub fn initOwn(instance: *runtime.Instance, allocator: std.mem.Allocator, comptime StateType: type, args: anytype) !void {
    _ = StateType;
    if (!@hasField(@TypeOf(args), "storage")) return;
    const internal = try allocator.create(InternalState);
    internal.* = .{
        .allocator = allocator,
        .storage = args.storage,
        .owns_storage = if (@hasField(@TypeOf(args), "owns_storage")) args.owns_storage else false,
    };
    instance.getState(State).own._internal = internal;
}

/// Storage's own teardown - clean up owned resources only
pub fn deinitOwn(instance: *runtime.Instance) void {
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.deinit(internal.allocator);
        state.own._internal = null;
    }
    // NOTE: Do NOT call runtime.Instance.deinit() - GC handles slab freeing
}

/// Getter for length
/// Returns the number of key/value pairs in the storage.
pub fn get_length(instance: *runtime.Instance) anyerror!u32 {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    // A Browser of a Profile reads its own copy of the shared area (GH
    // #413, lane conc1 #413-5): no lock, as with no Profile.
    return @intCast(internal.storage.length());
}

/// Operation: removeItem
/// HTML 12.2.1: "1. If this's map[key] does not exist, then return. 2. Set
/// oldValue to this's map[key]. 3. Remove this's map[key]. 4. Reorder this.
/// 5. Broadcast this with key, oldValue, and null."
pub fn call_removeItem(instance: *runtime.Instance, key: runtime.DOMString) anyerror!void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const allocator = internal.allocator;
    if (internal.storage.shared_map) |shared_map| {
        // Steps 1-4 on the Profile's shared area, under its lock (lane conc1
        // B3): another Browser's write cannot come between the read and the
        // removal; "this's map" is the shared area's. Then the Browser's own
        // copy (GH #413, #413-5), read at once by its documents.
        const shared = shared_map.shared.?;
        const old_value = blk: {
            shared.lockFor(dom.browser_state.profileMemoryOf(instance.ctx));
            defer shared.unlock();
            const old = try allocator.dupe(u8, shared_map.get(key.asSlice()) orelse {
                // Gone from the shared area already (another Browser's
                // removal whose notice has not run yet): the copy follows.
                _ = internal.storage.map.delete(key.asSlice());
                return;
            });
            _ = shared_map.delete(key.asSlice());
            break :blk old;
        };
        defer allocator.free(old_value);
        _ = internal.storage.map.delete(key.asSlice());
        broadcast(instance, key.asSlice(), old_value, null);
        return;
    }
    // Steps 1-2, copied: the map frees the value it removes.
    const old_value = try allocator.dupe(u8, internal.storage.getItem(key.asSlice()) orelse return);
    defer allocator.free(old_value);
    internal.storage.removeItem(key.asSlice());
    broadcast(instance, key.asSlice(), old_value, null);
}

/// Operation: clear
/// HTML 12.2.1 steps 1-3: return if the map is empty; otherwise clear it and
/// broadcast with null key, oldValue and newValue.
pub fn call_clear(instance: *runtime.Instance) anyerror!void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    if (internal.storage.shared_map) |shared_map| {
        // The shared area under its lock, then the Browser's copy (#413-5).
        const shared = shared_map.shared.?;
        const was_empty = empty: {
            shared.lockFor(dom.browser_state.profileMemoryOf(instance.ctx));
            defer shared.unlock();
            if (shared_map.count() == 0) break :empty true;
            shared_map.clear();
            break :empty false;
        };
        internal.storage.map.clear();
        if (was_empty) return;
        broadcast(instance, null, null, null);
        return;
    }

    if (internal.storage.length() == 0) return;
    internal.storage.clear();
    broadcast(instance, null, null, null);
}

/// Operation: key
/// Returns the name of the nth key, or null if n >= length.
pub fn call_key(instance: *runtime.Instance, index: u32) anyerror!?runtime.DOMString {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const key_name = internal.storage.key(@intCast(index)) orelse return null;
    return runtime.DOMString.initInterned(key_name);
}

/// HTML 12.2.1: "The supported property names on a Storage object storage
/// are the result of running get the keys on storage's map" - in the order
/// key() numbers them. WebIDL 2.5.6.2 makes them Storage's named properties
/// (`localStorage.k`, `localStorage[k] = v`), through the generated
/// interface's getSupportedPropertyNames. The slice and every name are
/// allocated with `allocator`; the caller frees them.
pub fn getSupportedPropertyNames(instance: *runtime.Instance, allocator: std.mem.Allocator) ![]runtime.DOMString {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return &.{};
    const keys = try internal.storage.keys(allocator);
    // An empty map answers a static empty slice: nothing to free.
    if (keys.len == 0) return &.{};
    errdefer WebStorage.freeKeys(allocator, keys);
    const names = try allocator.alloc(runtime.DOMString, keys.len);
    // Each key is a copy keys() made with `allocator`: the name owns it.
    for (keys, names) |key_name, *name| name.* = runtime.DOMString.initOwned(@constCast(key_name));
    allocator.free(keys);
    return names;
}

/// WebIDL 3.9.7 "named property visibility" step 1 for one name: whether
/// `name` is a supported property name - a key of storage's map (HTML
/// 12.2.1) - answered with one lookup, not the list
/// `getSupportedPropertyNames` builds, which the binding would otherwise
/// search for every name script reads (`localStorage.setItem`,
/// `localStorage.k`). Chrome's named getter asks the renderer's map the same
/// way (blink cached_storage_area.cc, CachedStorageArea::GetItem). A shared
/// area is looked up under its lock: another Browser's write may change the
/// map (GH #413, lane conc1).
pub fn isSupportedPropertyName(instance: *runtime.Instance, name: runtime.DOMString) anyerror!bool {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return false;
    return internal.storage.getItem(name.asSlice()) != null;
}

/// Operation: getItem
/// Returns the current value associated with the given key, or null if not found.
pub fn call_getItem(instance: *runtime.Instance, key: runtime.DOMString) anyerror!?runtime.DOMString {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    // A Browser of a Profile reads its own copy (#413-5): borrowed, as with
    // no Profile - only this thread writes the copy.
    const value = internal.storage.getItem(key.asSlice()) orelse return null;
    return runtime.DOMString.initInterned(value);
}

/// Operation: setItem
/// Sets the value of the pair identified by key to value.
/// Throws QuotaExceededError if the new value couldn't be set.
///
/// HTML 12.2.1: "1. Let oldValue be null. ... 3. If this's map[key] exists:
/// set oldValue to this's map[key]; if oldValue is value, then return. ...
/// 7. Broadcast this with key, oldValue, and value." The backend runs steps
/// 2-6; the old value is copied first, since the map frees it when it is
/// replaced.
pub fn call_setItem(instance: *runtime.Instance, key: runtime.DOMString, value: runtime.DOMString) anyerror!void {
    const state = instance.getState(State);
    const internal = state.own._internal orelse return error.InvalidState;
    const allocator = internal.allocator;
    if (internal.storage.shared_map) |shared_map| return setShared(instance, internal, shared_map, key.asSlice(), value.asSlice());

    const old_value: ?[]u8 = if (internal.storage.getItem(key.asSlice())) |v| try allocator.dupe(u8, v) else null;
    defer if (old_value) |v| allocator.free(v);
    // Step 3.2: nothing changes, and nothing is broadcast.
    if (old_value) |v| {
        if (std.mem.eql(u8, v, value.asSlice())) return;
    }

    internal.storage.setItem(key.asSlice(), value.asSlice()) catch |err| {
        return switch (err) {
            WebStorageError.QuotaExceededError => error.QuotaExceededError,
            WebStorageError.SecurityError => error.SecurityError,
            WebStorageError.OutOfMemory => error.OutOfMemory,
            else => error.InvalidState,
        };
    };
    broadcast(instance, key.asSlice(), old_value, value.asSlice());
}

/// setItem on an area several Browsers share (lane conc1 B3): HTML 12.2.1
/// steps 1-6 - the old value, the quota check and the write - under the
/// area's lock, so another Browser's setItem comes wholly before or after
/// this one (the quota is the shared map's, whoever wrote it); step 7, the
/// broadcast, after it.
fn setShared(instance: *runtime.Instance, internal: *InternalState, shared_map: storage_standard.StorageProxyMap, key: []const u8, value: []const u8) anyerror!void {
    const allocator = internal.allocator;
    const shared = shared_map.shared.?;
    const old_value: ?[]u8 = blk: {
        // The values this write makes and frees: this Browser's cache of the
        // Profile's heap, lock-free here (GH #413).
        shared.lockFor(dom.browser_state.profileMemoryOf(instance.ctx));
        defer shared.unlock();
        const old: ?[]u8 = if (shared_map.get(key)) |v| try allocator.dupe(u8, v) else null;
        errdefer if (old) |v| allocator.free(v);
        // Step 3.2: nothing changes, and nothing is broadcast.
        if (old) |v| if (std.mem.eql(u8, v, value)) {
            allocator.free(v);
            return;
        };
        // Steps 4-6 on the shared area: its quota, whoever filled it.
        var area = WebStorage.initBorrowed(allocator, shared_map, .local, internal.storage.origin);
        area.setItem(key, value) catch |err| return switch (err) {
            WebStorageError.QuotaExceededError => error.QuotaExceededError,
            WebStorageError.SecurityError => error.SecurityError,
            WebStorageError.OutOfMemory => error.OutOfMemory,
            else => error.InvalidState,
        };
        break :blk old;
    };
    defer if (old_value) |v| allocator.free(v);
    // The Browser's own copy (GH #413, #413-5): what the shared area now
    // holds, read at once by its documents.
    try internal.storage.map.set(key, value);
    broadcast(instance, key, old_value, value);
}

// ============================================================================
// HTML 12.2.1 "broadcast" and the storage event
// ============================================================================

/// `instance`'s relevant global object, when it is a Window.
fn relevantWindow(instance: *runtime.Instance) ?*runtime.Instance {
    const record = instance.ctx.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return global;
}

/// HTML "broadcast" `storage` with `key`, `old_value` and `new_value` (each
/// BORROWED).
///
/// "3. Let remoteStorages be all Storage objects excluding storage whose type
/// is storage's type, [whose] relevant settings object's origin is same
/// origin with storage's relevant settings object's origin, and, if type is
/// "session", whose relevant settings object's associated Document's node
/// navigable's traversable navigable is thisDocument's node navigable's
/// traversable navigable."
///
/// Same STORAGE KEY, not only same origin: Crane partitions storage areas by
/// storage key as every browser does (storage.StorageKey says why), so a
/// window of the origin under another top-level site has another area, and
/// hears nothing of this one - Chromium's StorageArea dispatches only to the
/// frames whose storage key is the area's, Gecko's to the same partitioned
/// principal. The keys are the windows' own, computed once each
/// (dom.global_settings.storageKeyForNonStoragePurposesOf).
///
/// Deviation, stated, matching every browser: the event goes to every other
/// fully active Window that has - or, reading it now, would have - such a
/// Storage object, not only to those whose script has already read
/// `localStorage` (Blink's StorageArea::DispatchLocalStorageEvent takes each
/// same-origin window's storage area as it dispatches, making it if need be).
/// WPT's PrefixedLocalStorage listens in a window that never touched
/// storage. Each window's Storage object is taken in its own task.
fn broadcast(storage: *runtime.Instance, key: ?[]const u8, old_value: ?[]const u8, new_value: ?[]const u8) void {
    const internal = storage.getState(State).own._internal orelse return;
    const kind = internal.storage.storage_type;
    // "1. Let thisDocument be storage's relevant global object's associated
    // Document. 2. Let url be the serialization of thisDocument's URL."
    const window = relevantWindow(storage) orelse return;
    const document = interfaces.Window.get_document(window) catch return;
    const url = interfaces.Document.get_URL(document) catch return;
    defer document.ctx.allocator.free(url);
    // The storage key whose area changed - the one the getter kept (GH #413,
    // #413-5b: no parse per write). An opaque origin has no storage: its
    // getters threw before any change.
    const storage_key = internal.storage.storage_key orelse ((dom.global_settings.storageKeyOf(window) catch return) orelse return);
    const source_context = dom.browser_state.browsingContextOf(window);
    // The windows of this storage's Browser: its storage shed is theirs, and
    // no other Browser's window hears of a change to it.
    const navigables = dom.browser_state.navigablesOf(window.ctx) orelse return;
    for (navigables.contexts()) |context| {
        if (context.orphaned or context.is_closed) continue;
        const remote: *runtime.Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse continue));
        if (remote == window) continue;
        if (remote.stateAs(interfaces.Window.State) == null) continue;
        if (kind == .session) {
            const source = source_context orelse continue;
            if (context.getTop() != source.getTop()) continue;
        }
        const remote_key = (dom.global_settings.storageKeyOf(remote) catch continue) orelse continue;
        if (!remote_key.equals(storage_key)) continue;
        // "4. For each remoteStorage of remoteStorages: queue a global task
        // on the DOM manipulation task source given remoteStorage's relevant
        // global object to fire an event named storage at remoteStorage's
        // relevant global object, using StorageEvent."
        queueStorageEvent(remote, kind, key, old_value, new_value, url);
    }
    // A shared area's remoteStorages are every Browser's of the Profile
    // (step 3: all Storage objects): each other Browser hears the change on
    // its own window thread (`fireRemote`). Session storage is a tab's,
    // never shared.
    if (kind == .local) {
        if (internal.storage.shared_map) |shared_map| {
            const change: storage_standard.UserAgentStorage.Change = .{ .key = key, .old_value = old_value, .new_value = new_value, .url = url, .storage_key = storage_key };
            dom.storage_events.tellOthersFrom(shared_map.shared.?, internal.storage.own_hearer, &change);
        }
    }
}

/// Process start: the step another Browser's change to a shared area runs
/// on this Browser's window thread (dom.storage_events).
pub fn installHooks() void {
    dom.storage_events.installFire(&fireRemote);
}

/// HTML 12.2.1 broadcast steps 3-4 for a change another Browser of the
/// Profile made to a shared local storage area (lane conc1 B3): every
/// Window of `scope`'s Browser whose storage key is the area's - each by a
/// global task on the DOM manipulation task source at that Window
/// (`queueStorageEvent`), as for this Browser's own changes. On the
/// Browser's window thread; `change` BORROWED.
fn fireRemote(scope: *runtime.BrowserScope, change: *const dom.storage_events.Change) void {
    // First this Browser's copy of the area, if it holds one (GH #413, lane
    // conc1 #413-5): the key's CURRENT value in the shared area read again
    // (every entry for a clear), so the copy converges on the shared area
    // whatever this Browser wrote since; the notices arrive in the shared
    // area's order (dom.storage_events: one FIFO sink). Out of memory, the
    // copy keeps what it had until the next notice.
    if (dom.browser_state.existingCachedAreasIn(scope)) |areas| {
        if (scope.of(storage_standard.UserAgentStorage)) |shared| {
            areas.refresh(shared, change.storage_key, change.key) catch {};
        } else |_| {}
    }
    const navigables = dom.browser_state.existingNavigablesIn(scope) orelse return;
    for (navigables.contexts()) |context| {
        if (context.orphaned or context.is_closed) continue;
        const remote: *runtime.Instance = @ptrCast(@alignCast(context.getActiveWindow() orelse continue));
        if (remote.stateAs(interfaces.Window.State) == null) continue;
        const remote_key = (dom.global_settings.storageKeyOf(remote) catch continue) orelse continue;
        if (!remote_key.equals(change.storage_key)) continue;
        queueStorageEvent(remote, .local, change.key, change.old_value, change.new_value, change.url);
    }
}

/// One remote Window's task: its Storage object, and the event at it.
const StorageTask = struct {
    window: *runtime.Instance,
    generation: u64,
    kind: WebStorageType,
    allocator: std.mem.Allocator,
    /// Owned copies.
    key: ?[]u8,
    old_value: ?[]u8,
    new_value: ?[]u8,
    url: []u8,

    fn destroy(self: *StorageTask) void {
        if (self.key) |v| self.allocator.free(v);
        if (self.old_value) |v| self.allocator.free(v);
        if (self.new_value) |v| self.allocator.free(v);
        self.allocator.free(self.url);
        self.allocator.destroy(self);
    }

    fn target(self: *const StorageTask) ?*runtime.Instance {
        if (runtime.SlabAllocator.generationOf(self.window) != self.generation) return null;
        return self.window;
    }

    fn run(data: ?*anyopaque) void {
        const self: *StorageTask = @ptrCast(@alignCast(data orelse return));
        defer self.destroy();
        const window = self.target() orelse return;
        engine.runTaskInRealm(window.ctx, steps, self) catch {};
    }

    /// The task will never run - its window's loop ended with it queued (or,
    /// for a realm with no loop, its timer ended with it armed): the event
    /// is never fired, and the task's copies go here.
    fn drop(data: ?*anyopaque) void {
        const self: *StorageTask = @ptrCast(@alignCast(data orelse return));
        self.destroy();
    }

    fn steps(data: ?*anyopaque) void {
        const self: *StorageTask = @ptrCast(@alignCast(data orelse return));
        const window = self.target() orelse return;
        // The event loop runs no task whose document is not fully active:
        // still the window's document, with a browsing context.
        const document = interfaces.Window.get_document(window) catch return;
        const view = (interfaces.Document.get_defaultView(document) catch null) orelse return;
        if (view != window) return;
        // remoteStorage: the window's Storage object of the type.
        const remote = switch (self.kind) {
            .local => interfaces.Window.get_localStorage(window),
            .session => interfaces.Window.get_sessionStorage(window),
        } catch return;
        // "... with key initialized to key, oldValue initialized to
        // oldValue, newValue initialized to newValue, url initialized to url,
        // and storageArea initialized to remoteStorage."
        const init_dict = dictionaries.StorageEventInit{
            .base = .{},
            .key = if (self.key) |v| runtime.DOMString.initInterned(v) else null,
            .oldValue = if (self.old_value) |v| runtime.DOMString.initInterned(v) else null,
            .newValue = if (self.new_value) |v| runtime.DOMString.initInterned(v) else null,
            .url = self.url,
            .storageArea = remote,
        };
        const event = interfaces.StorageEvent.call_constructor(
            window.ctx,
            runtime.DOMString.initInterned("storage"),
            webidl.Opt(dictionaries.StorageEventInit).passed(init_dict),
        ) catch return;
        const generation = runtime.SlabAllocator.generationOf(event);
        // Fired by the user agent: trusted.
        _ = dom.fire_event.dispatchTrusted(window, event) catch {};
        event.releaseIfUnwrapped(generation);
    }
};

fn queueStorageEvent(window: *runtime.Instance, kind: WebStorageType, key: ?[]const u8, old_value: ?[]const u8, new_value: ?[]const u8, url: []const u8) void {
    const allocator = window.ctx.allocator;
    const task = allocator.create(StorageTask) catch return;
    task.* = .{
        .window = window,
        .generation = runtime.SlabAllocator.generationOf(window),
        .kind = kind,
        .allocator = allocator,
        .key = null,
        .old_value = null,
        .new_value = null,
        .url = &.{},
    };
    task.key = if (key) |v| allocator.dupe(u8, v) catch return task.destroy() else null;
    task.old_value = if (old_value) |v| allocator.dupe(u8, v) catch return task.destroy() else null;
    task.new_value = if (new_value) |v| allocator.dupe(u8, v) catch return task.destroy() else null;
    task.url = allocator.dupe(u8, url) catch return task.destroy();
    // A TASK of the remote window's event loop, in order with every other
    // task ("queue a global task on the DOM manipulation task source"), as
    // in the three engines (each read at its main branch, 2026-11-15):
    // - Blink: modules/storage/storage_area.cc StorageArea::
    //   EnqueueStorageEvent - DomWindow()->EnqueueWindowEvent(event,
    //   TaskType::kDOMManipulation);
    // - WebKit: WebCore/storage/StorageEventDispatcher.cpp -
    //   document->queueTaskToDispatchEventOnWindow(window,
    //   TaskSource::DOMManipulation, StorageEvent::create(..));
    // - Gecko: dom/storage/Storage.cpp Storage::NotifyChange dispatches a
    //   StorageNotifierRunnable (SchedulerGroup::Dispatch), and
    //   dom/storage/StorageNotifierService.cpp a runnable to each observing
    //   window's event target.
    // It was a zero-delay native timer, which the loop's poll runs ahead of
    // every queued task: a storage event overtook the tasks queued before
    // its change (tests/html/tl1_storage_event_task_order_test.zig; Window.zig
    // queueDefinitelyClose moved for the same reason).
    //
    // The task names no document. Its steps check, when it runs, that the
    // window still shows a document with a browsing context, and fire
    // nothing otherwise - as before: a change made just before the remote
    // document left (unloaded, or into the back/forward cache) fires no
    // event later (whatwg/storage issue 119: no storage event for a page
    // after it is restored). With the document named, the loop would keep
    // the task for a cached document and run it at the restore. So this
    // HTML "queue a global task" (12.2.1 broadcast step 4) stays
    // document-less, a stated deviation from runtime.global_tasks
    // ([ruling queuetask1-2]; whatwg/storage#119).
    //
    // The loop's end drops a task that never runs (`StorageTask.drop`): a
    // storage change just before the remote window's Browser ended leaked
    // the task and its three copies while it had no drop - 12 allocations
    // at one WPT runner child's exit, from the three changes in the cleanup
    // of html/browsers/windows/auxiliary-browsing-contexts/
    // opener-noopener.html (lane wrap1 b2;
    // docs/lessons/architecture-a-task-queued-on-a-loop-that-never-runs-again-leaks-its-data.md).
    if (window.ctx.getOptionalEventLoop()) |loop| {
        loop.queueTask(.{ .callback = StorageTask.run, .context = task, .drop = StorageTask.drop, .source = .dom_manipulation });
        return;
    }
    // A realm with no event loop (an engine test's): its timer, owned by
    // the timer, whose end drops it.
    const timer = window.ctx.getOptionalTimer() orelse return task.destroy();
    if (timer.setTimeoutOwned(0, StorageTask.run, task, StorageTask.drop) != 0) return;
    // Not armed - the timer cannot promise the drop, or it failed: nothing
    // holds the task, and the event is not queued (lane tl1: no heap data
    // on a plain timer; tests/html/tl1_storage_event_plain_timer_test.zig).
    task.destroy();
}
