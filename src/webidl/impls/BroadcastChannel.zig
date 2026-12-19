//! Implementation for BroadcastChannel interface
//!
//! HTML §9.5 - Broadcasting to other browsing contexts
//! Spec: https://html.spec.whatwg.org/multipage/web-messaging.html#broadcasting-to-other-browsing-contexts
//!
//! A named channel: a message posted to one BroadcastChannel is delivered to
//! every other one of the same name whose relevant settings object has the
//! same storage key - in any window, frame or worker - as a `message` event
//! in a task of the receiver's global.
//!
//! A Browser's windows and frames run on its thread and every dedicated
//! worker on a thread of its own (docs/instances.md), so the channels live in
//! one list per Browser - a supplement of its scope (runtime.BrowserScope),
//! under a mutex - in creation order: what postMessage's destinations are
//! drawn from, and the order they are sorted in (step 8). An entry holds what
//! another thread may compare without touching the channel - its name and
//! its storage key, copied when it is made - and its realm's TaskSink: the
//! delivery is a task posted there, which runs on the channel's own thread.
//!
//! Stated, not modelled:
//! - The strong reference from the global while a channel that is not closed
//!   has `message` or `messageerror` listeners: a channel is held from its
//!   construction until close() or its document's destruction (its worker's
//!   end), listeners or not (Blink reads listeners at GC time, in
//!   HasPendingActivity; nothing here tells a channel when one is added).
//!   The hold is one counted keep (`InternalState.kept`), ended once: by
//!   close(), or by the unloading document cleanup step `endInRealm` - Blink's
//!   BroadcastChannel is an ExecutionContextLifecycleObserver whose
//!   ContextDestroyed ends it (CloseInternal), and its ActiveScriptWrappable
//!   keeps nothing of a destroyed context. Never by the channel's teardown,
//!   which runs only once the wrapper the keep was counted on is gone.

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
const BroadcastChannel = interfaces.BroadcastChannel;

pub const State = BroadcastChannel.State;

pub const ImplError = error{
    NotImplemented,
    InvalidStateError,
};

/// "A BroadcastChannel object has a channel name and a closed flag."
pub const InternalState = struct {
    allocator: std.mem.Allocator,
    /// The channel name. Owned.
    name: []u8 = &.{},
    closed: bool = false,
    /// The constructor's keep (engine.keepPlatformObjectAlive) is held:
    /// ended once, by close() or `endInRealm`.
    kept: bool = false,
};

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// A channel that is not closed, as other threads see it. Only `instance`'s
/// own thread dereferences it (the delivery task, generation-checked).
const Entry = struct {
    instance: *runtime.Instance,
    generation: u64,
    /// The channel's realm, compared, never dereferenced (an entry of
    /// another thread's realm is never read through).
    realm: runtime.Context,
    /// The channel name. Owned.
    name: []u8,
    /// Its relevant settings object's complete canonical storage key.
    /// Owned.
    storage_key: []u8,
    /// Its realm's loop's inbox. A reference.
    sink: *runtime.TaskSink,
};

/// One destination of a message, copied out of the registry: its channel
/// (dereferenced only on its own thread) and a reference to its sink.
const Destination = struct {
    instance: *runtime.Instance,
    generation: u64,
    sink: *runtime.TaskSink,
};

/// A Browser's BroadcastChannels that are not closed, in creation order: a
/// supplement of its scope, reached from any of its threads.
const Registry = struct {
    /// A Browser's channels are its Profile's when the Browser shares one
    /// (runtime.BrowserScope.ScopeOwner; lane conc1 B4): HTML 9.6's
    /// destinations are every BroadcastChannel of the user agent with the
    /// name and storage key, in any of its Browsers. Each entry leaves at
    /// its realm's end (`endInRealm`), so none outlives its Browser.
    pub const scope_owner = .profile;

    allocator: std.mem.Allocator,
    /// Protects `entries`. Never held across a channel's steps: posting to a
    /// sink takes only the sink's own lock.
    mutex: std.Io.Mutex = .init,
    entries: std.ArrayListUnmanaged(Entry) = .empty,

    pub fn init(allocator: std.mem.Allocator) Registry {
        return .{ .allocator = allocator };
    }

    /// The Browser's end: every channel's realm has ended.
    pub fn deinit(self: *Registry) void {
        for (self.entries.items) |entry| self.free(entry);
        self.entries.deinit(self.allocator);
    }

    fn free(self: *Registry, entry: Entry) void {
        self.allocator.free(entry.name);
        self.allocator.free(entry.storage_key);
        entry.sink.release();
    }

    fn of(realm: runtime.Context) ?*Registry {
        const scope = realm.browser_scope orelse return null;
        return scope.of(Registry) catch null;
    }

    /// The registry if one was made: a realm's end makes none.
    fn existing(realm: runtime.Context) ?*Registry {
        const scope = realm.browser_scope orelse return null;
        return scope.existing(Registry);
    }

    fn add(self: *Registry, entry: Entry) !void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        try self.entries.append(self.allocator, entry);
    }

    /// Step 6-8's destinations for a message `source` posts: the other
    /// channels named `name` whose storage key is `source_key`, in creation order - copied under the
    /// lock, each with a reference to its sink, which the caller releases.
    fn destinationsOf(
        self: *Registry,
        source: *runtime.Instance,
        name: []const u8,
        source_key: @import("storage").StorageKey,
        allocator: std.mem.Allocator,
    ) !std.ArrayListUnmanaged(Destination) {
        var list: std.ArrayListUnmanaged(Destination) = .empty;
        errdefer {
            for (list.items) |destination| destination.sink.release();
            list.deinit(allocator);
        }
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        for (self.entries.items) |entry| {
            if (entry.instance == source) continue;
            if (!std.mem.eql(u8, entry.name, name)) continue;
            const destination_key = @import("storage").StorageKey.parse(entry.storage_key) orelse continue;
            if (!source_key.equals(destination_key)) continue;
            try list.append(allocator, .{ .instance = entry.instance, .generation = entry.generation, .sink = entry.sink.retain() });
        }
        return list;
    }

    /// Take `realm`'s channels off the list, into `out` (the caller's).
    fn takeRealm(self: *Registry, realm: runtime.Context, out: *std.ArrayListUnmanaged(Entry), allocator: std.mem.Allocator) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var i: usize = 0;
        while (i < self.entries.items.len) {
            if (self.entries.items[i].realm != realm) {
                i += 1;
                continue;
            }
            // No room to hand it over: it leaves the list all the same, its
            // copies freed here (its keep stays, and ends with its realm). A
            // listed entry must not outlive its realm: a Profile's registry
            // outlives the realm's Browser (lane conc1 B4).
            const entry = self.entries.orderedRemove(i);
            out.append(allocator, entry) catch self.free(entry);
        }
    }

    fn remove(self: *Registry, instance: *runtime.Instance) void {
        const removed: ?Entry = blk: {
            std.Io.Threaded.mutexLockUncancelable(&self.mutex);
            defer std.Io.Threaded.mutexUnlock(&self.mutex);
            for (self.entries.items, 0..) |entry, i| {
                if (entry.instance == instance) break :blk self.entries.orderedRemove(i);
            }
            break :blk null;
        };
        if (removed) |entry| self.free(entry);
    }
};

/// Record `instance` - its name set - in its Browser's registry. A realm
/// with no Browser scope or no loop (a test's) has no channel to reach.
fn register(instance: *runtime.Instance) !void {
    const registry = Registry.of(instance.ctx) orelse return;
    const sink = instance.ctx.task_sink orelse return;
    const internal = getInternal(instance) orelse return;
    const global = relevantGlobal(instance) orelse return;
    const key = (try dom.global_settings.storageKeyForNonStoragePurposesOf(global)) orelse return;
    const name = try registry.allocator.dupe(u8, internal.name);
    errdefer registry.allocator.free(name);
    const storage_key = try key.serialize(registry.allocator);
    errdefer registry.allocator.free(storage_key);
    try registry.add(.{
        .instance = instance,
        .generation = runtime.SlabAllocator.generationOf(instance),
        .realm = instance.ctx,
        .name = name,
        .storage_key = storage_key,
        .sink = sink.retain(),
    });
}

fn unregister(instance: *runtime.Instance) void {
    const registry = Registry.existing(instance.ctx) orelse return;
    registry.remove(instance);
}

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    // A BroadcastChannel is an EventTarget: `message` is fired at it.
    const instance = try interfaces.EventTarget.initWithState(allocator, StateType, vtable, ctx);
    errdefer {
        interfaces.EventTarget.deinit(instance);
        runtime.gc.releaseStorage(instance);
    }
    const internal = try allocator.create(InternalState);
    internal.* = .{ .allocator = allocator };
    instance.getState(StateType).own._internal = internal;
    return instance;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    unregister(instance);
    // Releases nothing: the teardown runs only once the wrapper the keep was
    // counted on is gone - collected, its count with it (in a detached
    // realm the keep is an edge from the global, which the collector took
    // too), or with its realm's end. Releasing here ended a keep that no
    // longer existed ("releasePlatformObject on BroadcastChannel ... with no
    // keepPlatformObjectAlive left to end", the Debug runner, 2026-11-06).
    if (getInternal(instance)) |internal| internal.kept = false;
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.allocator.free(internal.name);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
    interfaces.EventTarget.deinit(instance);
    // NOTE: Do NOT call runtime.Instance.deinit() - GC layer handles slab freeing
}

/// Constructor: "1. Set this's channel name to name. 2. Set this's closed
/// flag to false."
pub fn call_constructor(instance: *runtime.Instance, name: runtime.DOMString) !void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    internal.name = try internal.allocator.dupe(u8, name.asSlice());
    try register(instance);
    // Held while it can hear a message (the file comment says how far). The
    // binding wraps the new instance as `this` once this returns, and the
    // wrapper takes the keep over (WrapperCache.set): the path every
    // constructor with pending activity takes (Worker, WebSocket).
    try engine.keepPlatformObjectAliveChecked(instance);
    internal.kept = true;
}

/// End the constructor's keep, once.
fn endKeep(instance: *runtime.Instance, internal: *InternalState) void {
    if (!internal.kept) return;
    internal.kept = false;
    engine.releasePlatformObject(instance);
}

/// Installed once at process start: a discarded global's - a destroyed
/// document's whose Window goes with it, or an ended worker's - channels are
/// no destinations and no longer kept. A global teardown step, not a
/// document step: HTML keeps a channel with a message listener strongly from
/// its relevant global while it is not closed, and a Window the next
/// document reuses (HTML "create and initialize a Document object" step 6)
/// is the same global, so its channels stay - Blink closes one only at
/// ContextDestroyed (CloseInternal), which a reused LocalDOMWindow never
/// gets (dom.unloading_cleanup).
pub fn installHooks() void {
    dom.unloading_cleanup.installGlobalTeardown(&endInRealm);
}

/// An unloading document cleanup step (dom.unloading_cleanup), which also
/// runs when a worker's global scope ends: `realm`'s channels leave the
/// Browser's list and their keeps end, while its wrapper cache still counts
/// them. HTML's postMessage step 1 ("If this's relevant global object is a
/// Window whose associated Document is not fully active, then return")
/// already makes no channel of a destroyed document a destination; Blink
/// ends the channel at ContextDestroyed (CloseInternal). The closed flag is
/// left as script set it: postMessage on such a channel returns at step 1.
fn endInRealm(realm: runtime.Context) void {
    const registry = Registry.existing(realm) orelse return;
    var taken: std.ArrayListUnmanaged(Entry) = .empty;
    defer taken.deinit(realm.allocator);
    registry.takeRealm(realm, &taken, realm.allocator);
    for (taken.items) |entry| {
        registry.free(entry);
        // This thread's own channel: read only while its slot is its own.
        if (runtime.SlabAllocator.generationOf(entry.instance) != entry.generation) continue;
        const internal = getInternal(entry.instance) orelse continue;
        endKeep(entry.instance, internal);
    }
}

/// "The name getter steps are to return this's channel name."
pub fn get_name(instance: *runtime.Instance) anyerror!runtime.DOMString {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    return runtime.DOMString.initDupe(instance.ctx.allocator, internal.name);
}

// Event handlers: onmessage and onmessageerror, in EventTarget's event
// handler map.

/// "The close() method steps are to set this's closed flag to true." A
/// closed channel is never a destination again, and nothing holds it.
pub fn call_close(instance: *runtime.Instance) anyerror!void {
    const internal = getInternal(instance) orelse return;
    // The constructor's keep is released once: the keep is counted, and a
    // second close() would end another owner's.
    if (internal.closed) return;
    internal.closed = true;
    unregister(instance);
    endKeep(instance, internal);
}

/// The postMessage(message) method steps.
pub fn call_postMessage(instance: *runtime.Instance, message: runtime.JSValue) anyerror!void {
    const internal = getInternal(instance) orelse return error.InvalidStateError;
    // "1. If this is not eligible for messaging, then return."
    if (!eligibleForMessaging(instance)) return;
    // "2. If this's closed flag is true, then throw an "InvalidStateError"
    // DOMException."
    if (internal.closed) return error.InvalidStateError;
    // "3. Let serialized be StructuredSerialize(message). Rethrow any
    // exceptions."
    const allocator = instance.ctx.allocator;
    var serialized = try engine.structuredSerializeWithTransfer(instance.ctx, message, &.{}, &nothingTransferable, null, allocator);
    defer serialized.deinit(allocator);
    // A Blob carried by reference - a file-backed one, its data in the
    // sidecar - reaches other Browsers when the channel's registry is a
    // Profile's: the sidecar each destination keeps is the Profile's, its
    // data copied there, so it outlives this Browser (lane conc1 B5a,
    // [ruling conc1-31]; Chromium's blobs are the browser context's,
    // file.BlobData.copyForRegistry).
    const profile_attachments = if (serialized.attachments) |attachments|
        if (dom.browser_state.profileAllocatorOf(instance.ctx)) |profile_allocator| try dom.blob_bytes.attachmentsForProfile(attachments, profile_allocator) else null
    else
        null;
    defer if (profile_attachments) |attachments| attachments.release();
    const delivered_attachments = profile_attachments orelse serialized.attachments;
    // "4. Let sourceOrigin be this's relevant settings object's origin."
    // "5. Let sourceStorageKey be the result of running obtain a storage key
    // for non-storage purposes with this's relevant settings object."
    const source_global = relevantGlobal(instance) orelse return;
    const source_origin = originOf(source_global) orelse return;
    defer source_global.ctx.allocator.free(source_origin);
    const source_key = (try dom.global_settings.storageKeyForNonStoragePurposesOf(source_global)) orelse return;
    // "6. Let destinations be a list of BroadcastChannel objects that match
    // the following criteria: They are eligible for messaging. [Their storage
    // key] equals sourceStorageKey. Their channel name is this's channel
    // name. 7. Remove source from destinations. 8. Sort destinations [by
    // creation order]." The registry is in creation order. A destination
    // may live on another thread: its name and storage key are compared
    // here from the registry's copies, and whether it is eligible for
    // messaging is decided by its own task, on its own thread (a stated
    // approximation: the spec decides it now).
    const registry = Registry.of(instance.ctx) orelse return;
    var destinations = try registry.destinationsOf(instance, internal.name, source_key, allocator);
    // Each delivery is the registry's: freed on its destination's thread,
    // which may be another Browser's, after this realm and its Browser
    // ended (lane conc1 B4).
    const delivery_allocator = registry.allocator;
    defer {
        for (destinations.items) |destination| destination.sink.release();
        destinations.deinit(allocator);
    }
    // "9. For each destination in destinations, queue a global task on the
    // DOM manipulation task source given destination's relevant global
    // object." Outside the registry's lock: each post allocates.
    for (destinations.items) |destination| queueDelivery(destination, serialized.serialized, serialized.shared_memory, delivered_attachments, source_origin, delivery_allocator);
}

/// Nothing is transferred: the transfer list is empty, so this is never
/// asked.
fn nothingTransferable(data: ?*anyopaque, instance: *runtime.Instance) runtime.TransferableState {
    _ = data;
    _ = instance;
    return .not_transferable;
}

/// The relevant global object of `instance`, from its relevant realm.
fn relevantGlobal(instance: *runtime.Instance) ?*runtime.Instance {
    const record = instance.ctx.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

/// `global`'s settings object's origin, serialized; null when no kind of
/// global answers for it. Owned, `global.ctx.allocator`.
fn originOf(global: *runtime.Instance) ?[]const u8 {
    const settings = dom.global_settings.of(global) orelse return null;
    return settings.origin(global) catch null;
}

/// "A BroadcastChannel object is said to be eligible for messaging when its
/// relevant global object is either: a Window object whose associated
/// Document is fully active, or a WorkerGlobalScope object whose closing
/// flag is false and is not suspendable."
///
/// Stated deviation (docs/deviations.md; GitHub #633, [ruling bfw2-5]): a
/// worker that is suspendable - its owner Documents in the back/forward
/// cache, so suspended ("run a worker" step 8) - stays eligible. The
/// message is queued and runs once a page is shown again and the worker
/// resumes, where the spec leaves it out of postMessage's destinations and
/// it is never delivered. All three browsers queue it (measured 2026-12-19
/// in Chrome 159, Firefox 161 and Safari 27.3: three messages to a cached
/// page's dedicated worker were delivered at the restore, wpt-results/
/// lanes/bfw2/measurements, mode dbcfew), and Chrome's tentative
/// back-forward-cache/broadcastchannel/dedicatedworker.tentative.window.js
/// expects it: a restored page whose worker silently missed messages its
/// peers sent is out of step with them. What a suspended worker holds is
/// bounded (runtime.task_sink `hold_budget_bytes`): past it, its pages are
/// evicted.
fn eligibleForMessaging(instance: *runtime.Instance) bool {
    const global = relevantGlobal(instance) orelse return false;
    if (global.stateAs(interfaces.Window.State) != null) {
        // A Window of a page the back/forward cache keeps: its Document is
        // its window's, and not fully active.
        if (@import("dom").bfcache.holds(global)) return false;
        // Fully active: still its Window's document, and still with a
        // browsing context ("destroy" sets it to null). Not `closed`: a
        // window that is closing is still fully active until it is
        // destroyed, and its beforeunload and unload handlers still post.
        const document = interfaces.Window.get_document(global) catch return false;
        const view = (interfaces.Document.get_defaultView(document) catch null) orelse return false;
        return view == global;
    }
    return !workerClosing(global);
}

/// A WorkerGlobalScope's closing flag, which the worker host keeps (close()
/// and "terminate a worker" set its phase). A global no worker host runs
/// has no flag to read, and counts as not closing.
fn workerClosing(global: *runtime.Instance) bool {
    return @import("html").worker_host.scopeClosing(global.ctx) orelse false;
}

/// One destination's task: step 9's steps, in its realm.
const Delivery = struct {
    channel: *runtime.Instance,
    generation: u64,
    allocator: std.mem.Allocator,
    /// StructuredSerialize(message)'s bytes. Owned.
    serialized: []u8,
    /// One retained owner for this recipient, released even if it drops.
    shared_memory: ?*runtime.SharedMemory,
    /// One retained owner of sidecar attachments (e.g. file-backed Blobs).
    attachments: ?*runtime.SerializedAttachments,
    /// sourceOrigin, serialized. Owned.
    origin: []u8,

    fn target(self: *const Delivery) ?*runtime.Instance {
        if (runtime.SlabAllocator.generationOf(self.channel) != self.generation) return null;
        return self.channel;
    }

    fn destroy(self: *Delivery) void {
        self.allocator.free(self.serialized);
        self.allocator.free(self.origin);
        if (self.shared_memory) |memory| memory.release();
        if (self.attachments) |attachments| attachments.release();
        self.allocator.destroy(self);
    }

    /// Never run: its loop has ended. Any thread; no isolate access.
    fn drop(data: ?*anyopaque) void {
        const self: *Delivery = @ptrCast(@alignCast(data orelse return));
        self.destroy();
    }

    /// The task, from the destination global's event loop.
    fn run(data: ?*anyopaque) void {
        const self: *Delivery = @ptrCast(@alignCast(data orelse return));
        defer self.destroy();
        const channel = self.target() orelse return;
        // A channel of a page the back/forward cache keeps is not eligible
        // for messaging (its Document is not fully active), and the page is
        // evicted rather than left to miss the message: Chromium's
        // "broadcastchannel-message" (BackForwardCacheImpl, kBroadcastChannelOnMessage),
        // which the design takes (tmp/plans/bfcache-design.md item 2). Decided
        // here, on the destination's own thread, before its realm is entered.
        // (A worker's global is never cached - a worker its page's cache keeps
        // is suspended, and this task waits in its loop until it resumes -
        // and its cache is another thread's: only a Window's is asked.)
        if (relevantGlobal(channel)) |global| if (global.stateAs(interfaces.Window.State) != null) {
            if (@import("dom").bfcache.holds(global)) {
                @import("dom").bfcache.evict(global, .broadcastchannel_message);
                return;
            }
        };
        @import("dom").bfcache.assertNotCached(channel.ctx);
        engine.runTaskInRealm(channel.ctx, steps, self) catch {};
    }

    fn steps(data: ?*anyopaque) void {
        const self: *Delivery = @ptrCast(@alignCast(data orelse return));
        const channel = self.target() orelse return;
        const internal = getInternal(channel) orelse return;
        // "1. If destination's closed flag is true, then abort these steps."
        if (internal.closed) return;
        // The event loop runs no task whose document is not fully active,
        // nor one of a worker whose closing flag is set.
        if (!eligibleForMessaging(channel)) return;
        // "2. Let targetRealm be destination's relevant realm. 3. Let data be
        // StructuredDeserialize(serialized, targetRealm). If this throws an
        // exception, catch it, fire an event named messageerror at
        // destination, using MessageEvent, with the origin attribute
        // initialized to the serialization of sourceOrigin, and then abort
        // these steps."
        // No transfer list: nothing was transferred.
        const value = engine.structuredDeserializeWithOptions(channel.ctx, self.serialized, .{ .shared_memory = self.shared_memory, .attachments = self.attachments }) catch {
            fire(channel, "messageerror", null, self.origin);
            return;
        };
        defer value.release();
        // "4. Fire an event named message at destination, using
        // MessageEvent, with the data attribute initialized to data and the
        // origin attribute initialized to the serialization of
        // sourceOrigin."
        fire(channel, "message", value.borrow(), self.origin);
    }
};

/// Queue step 9's task for the channel `entry` on its global's event loop:
/// posted to its realm's sink, from whichever thread posts. `allocator` is
/// thread-safe: the destination's thread frees what this one made.
fn queueDelivery(entry: Destination, serialized: []const u8, shared_memory: ?*runtime.SharedMemory, attachments: ?*runtime.SerializedAttachments, origin: []const u8, allocator: std.mem.Allocator) void {
    const task = allocator.create(Delivery) catch return;
    const bytes = allocator.dupe(u8, serialized) catch {
        allocator.destroy(task);
        return;
    };
    const origin_copy = allocator.dupe(u8, origin) catch {
        allocator.free(bytes);
        allocator.destroy(task);
        return;
    };
    task.* = .{
        .channel = entry.instance,
        .generation = entry.generation,
        .allocator = allocator,
        .serialized = bytes,
        .origin = origin_copy,
        .shared_memory = if (shared_memory) |memory| memory.retain() else null,
        .attachments = if (attachments) |a| a.retain() else null,
    };
    // A closed sink - its loop has ended - drops the task.
    // Step 9: "queue a global task on the DOM manipulation task source given
    // destination's relevant global object" (HTML 9.6).
    // Names no Window (runtime.CrossThreadTask.global; lane queuetask1): a
    // message to a page the back/forward cache keeps evicts the page
    // (`Delivery.run`, Chromium's "broadcastchannel-message"), where a global
    // task naming the Window would wait with it. A worker the cache keeps
    // suspended holds it, charged to its hold budget (`size`, GitHub #633).
    _ = entry.sink.post(.{ .run = Delivery.run, .drop = Delivery.drop, .data = task, .source = .dom_manipulation, .size = bytes.len + origin_copy.len });
}

/// Fire a MessageEvent named `event_type` at `channel`, with `data` (null for
/// messageerror) and `origin`. `data` is borrowed: the event keeps its own.
fn fire(channel: *runtime.Instance, event_type: []const u8, data: ?runtime.JSValue, origin: []const u8) void {
    const init_dict = dictionaries.MessageEventInit{
        .base = .{},
        .data = data,
        .origin = origin,
    };
    const event = interfaces.MessageEvent.call_constructor(
        channel.ctx,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.MessageEventInit).passed(init_dict),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    // Fired by the user agent: trusted.
    _ = dom.fire_event.dispatchTrusted(channel, event) catch {};
    event.releaseIfUnwrapped(generation);
}
