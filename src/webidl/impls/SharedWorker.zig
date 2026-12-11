//! Implementation for SharedWorker interface
//!
//! Spec: HTML Standard § 10.2.6.4 Shared workers and the SharedWorker
//! interface
//! https://html.spec.whatwg.org/multipage/workers.html#shared-workers-and-the-sharedworker-interface
//!
//! The constructor's own steps are here: the options, the URL, the outside
//! port. Step 11 - the shared worker manager's steps, which find a running
//! SharedWorkerGlobalScope or run a new worker on a thread of its own -
//! belongs to the worker host (src/html/worker_host.zig), which runs every
//! worker's agent. What the worker's start does at this object - `error`
//! when it cannot start, the end of the object's pending activity when it
//! has - comes back as a task of this object's loop (`owner_steps`).

const std = @import("std");
const runtime = @import("runtime");
const interfaces = @import("interfaces");
const typedefs = @import("typedefs");
const enums = @import("enums");
const dictionaries = @import("dictionaries");
const callbacks = @import("callbacks");
const webidl = @import("webidl");
const engine = @import("engine");
const SharedWorker = interfaces.SharedWorker;

// A SharedWorker is an EventTarget: made and ended through EventTarget's
// interface, its event handlers in EventTarget's map (dom.event_handlers).
const event_handlers = @import("dom").event_handlers;

// Keeping the port's wrapper alive for as long as this object.
const same_object = @import("dom").same_object;

// URL parsing and origins, for steps 3-5 and the constructor origin.
const api_parser = @import("api_parser");
const url_serializer = @import("url_serializer");
const url_origin = @import("origin");

// The channel the port pair is made of. The outside port is a new
// MessagePort made on one end (no IDL member makes a port on a given end:
// MessagePort's `message_ports` hook does); the worker host makes the inside
// port on the other the same way.
const port_channels = @import("dom").port_channels;
const message_ports = @import("dom").message_ports;

/// The worker host: "run a worker", and the shared worker manager.
const worker_host = @import("html").worker_host;
const workers = @import("html_core").workers;
const WorkerType = workers.WorkerType;
const RequestCredentials = workers.RequestCredentials;

pub const State = SharedWorker.State;

pub const ImplError = error{
    NotImplemented,
    SyntaxError,
    OutOfMemory,
};

/// The SharedWorker's own state.
pub const InternalState = struct {
    /// HTML: the SharedWorker's port - outsidePort, a new MessagePort in the
    /// constructor's realm (steps 6-7). The worker's side of the channel is
    /// the inside port the `connect` event carries.
    port: *runtime.Instance,
    /// Keeps `port`'s wrapper alive for as long as this object's:
    /// `worker.port.onmessage = f` leaves nothing in script holding the port.
    /// An edge, not a root (same_object.Traced); Blink traces `port_` from
    /// SharedWorker::Trace.
    port_edge: same_object.Traced = .{ .slot = .{ .name = "port" } },
    allocator: std.mem.Allocator,
    /// The constructor's pending-activity keep is held (Blink's
    /// SharedWorker::HasPendingActivity: is_being_connected_): ended once,
    /// by whichever comes first - the manager's steps' end, the worker's
    /// start or its failure to start (`owner_steps`), or this object's
    /// global's end (`endKeepsIn`).
    kept: bool = false,
};

/// Initialize instance (creates the instance)
pub fn init(
    allocator: std.mem.Allocator,
    comptime StateType: type,
    vtable: *const runtime.VTable,
    ctx: runtime.Context,
) !*runtime.Instance {
    return interfaces.EventTarget.initWithState(allocator, StateType, vtable, ctx);
}

/// The hooks this type owns (src/dom), installed once, at process start,
/// by crane.Process through the generated interface (docs/instances.md).
pub fn installHooks() void {
    // "Destroy a document" step 8: the Document leaves every shared worker's
    // owner set, and a worker whose owner set empties is closed.
    @import("dom").unloading_cleanup.install(&worker_host.sharedWorkerOwnerGone);
    // A page in a shared worker's owner set is kept by the back/forward
    // cache, and stays in the owner set while it is cached - no longer fully
    // active, so it no longer makes the worker actively needed: a worker with
    // no fully active owner left is suspended until one is (HTML "run a
    // worker" step 8; SharedWorkerManager, "Suspending workers"). Chrome
    // (SharedWorkerHost::OnClientStateChanged, kFreezeSharedWorker), Firefox
    // (SharedWorkerManager::UpdateFrozen) and Safari keep such a page:
    // back-forward-cache/eligibility/shared-worker.html and
    // shared-worker-active-client.window.js pass in all three on wpt.fyi
    // (stable, 2026-11-15/16).
    @import("dom").bfcache.installStoreStep(&worker_host.sharedWorkerOwnerStored);
    @import("dom").bfcache.installRestoreStep(&worker_host.sharedWorkerOwnerRestored);
    // A discarded global's SharedWorkers hold nothing for their start any
    // more (`endKeepsIn`).
    @import("dom").unloading_cleanup.installGlobalTeardown(&endKeepsIn);
}

/// A global teardown step (dom.unloading_cleanup): `realm`'s global is
/// discarded - its document destroyed, its Window not reused - so its
/// SharedWorkers' pending activity ends now, not when their start's outcome
/// would have reached them: that task is a global task of the gone Window,
/// which the event loop drops unrun (worker_host.ErrorReport; lane
/// keepdrop1, GitHub #136). Blink keeps no wrapper of a destroyed context
/// whatever its pending activity (active_script_wrappable_manager.cc
/// ScriptWrappableIsActive: IsContextDestroyed), and a SharedWorker's
/// is_being_connected_ never clears once its client holder's receivers are
/// cleared with the context (shared_worker_client_holder.cc); WebKit's
/// wrappers ask `!isContextStopped()` before hasPendingActivity().
fn endKeepsIn(realm: runtime.Context) void {
    const objects = realm.objects(.shared_workers);
    var i = objects.items.len;
    while (i > 0) {
        i -= 1;
        if (i >= objects.items.len) continue;
        endKeep(@ptrCast(@alignCast(objects.items[i])));
    }
}

/// End the constructor's keep, if it is still held (once).
fn endKeep(worker: *runtime.Instance) void {
    const internal = getInternal(worker) orelse return;
    if (!internal.kept) return;
    internal.kept = false;
    engine.releasePlatformObject(worker);
}

fn getInternal(instance: *runtime.Instance) ?*InternalState {
    const state = instance.stateAs(State) orelse return null;
    return state.own._internal;
}

/// Deinitialize instance
pub fn deinit(instance: *runtime.Instance) void {
    instance.ctx.forgetObject(.shared_workers, instance);
    // Releases nothing: the teardown runs only once the wrapper the keep
    // was counted on is gone - its start's outcome, the connect steps' end
    // or its global's end released it, or it went with its realm (in a
    // detached realm the keep is an edge from the global, which the
    // collector took too) - and a release then ends a keep that no longer
    // exists.
    const state = instance.getState(State);
    if (state.own._internal) |internal| {
        internal.port_edge.release(instance);
        internal.allocator.destroy(internal);
        state.own._internal = null;
    }
    interfaces.EventTarget.deinit(instance);
}

/// The SharedWorker(scriptURL, options) constructor steps.
///
/// Spec: HTML Standard § 10.2.6.4
/// https://html.spec.whatwg.org/multipage/workers.html#dom-sharedworker
///
/// `options` is `optional (DOMString or SharedWorkerOptions) options = {}`,
/// converted by the binding BEFORE these steps: its getters run before step
/// 1's Trusted Types callback. Chrome 157, Firefox 159 and Safari 27 all read
/// credentials, name and type (Chrome also extendedLifetime and
/// sameSiteCookies) before the default policy's createScriptURL (probe
/// tmp/probes/bind1-nullmember/report-g3.txt, 2026-11-24). The hand
/// conversion this replaced ran in step 2, after that callback
/// (crane/bind1-g3-conversion-order.html).
pub fn call_constructor(instance: *runtime.Instance, scriptURL: typedefs.TrustedScriptURLOrUSVString, options: webidl.Opt(typedefs.DOMStringOrSharedWorkerOptions)) !void {
    const ctx = instance.ctx;
    const allocator = ctx.allocator;
    // 1. "Let compliantScriptURL be the result of invoking the get trusted
    // type compliant string algorithm with TrustedScriptURL, this's relevant
    // global object, scriptURL, "SharedWorker constructor", and "script"."
    const compliant_script_url = try @import("dom").trusted_types.compliantStringForRealm(allocator, .script_url, ctx, scriptURL, "SharedWorker constructor");
    defer allocator.free(compliant_script_url);

    // 2. If options is a DOMString, it is a WorkerOptions whose name is
    // options; otherwise it is the dictionary.
    var worker_options = try optionsOf(allocator, options);
    defer worker_options.deinit(allocator);

    // 3-5. outsideSettings is this's relevant settings object; urlRecord is
    // compliantScriptURL encoding-parsed relative to it; failure throws a
    // "SyntaxError" DOMException.
    const base_url = apiBaseURL(instance);
    defer if (base_url) |b| allocator.free(b);
    const url_record = encodingParseScriptURL(instance, allocator, compliant_script_url, base_url) catch |err| switch (err) {
        error.SyntaxError => return error.SyntaxError,
        else => |e| return e,
    };
    defer allocator.free(url_record);

    // 6-7. outsidePort: a new MessagePort in outsideSettings' realm, this's
    // port. Its channel's other end waits for the worker's realm, where it
    // becomes the inside port (manager step 5.5, or "run a worker").
    // In the memory of the realm's channels (port_channels.allocatorFor):
    // a Profile's heap when this Browser shares one, since the inside end
    // goes to a worker the Profile hosts, which outlives this Browser while
    // another Browser's page owns it (lane conc1 B6a-1, [ruling conc1-45]).
    const channel = try port_channels.Channel.create(port_channels.allocatorFor(ctx));
    const inside_end = channel.end(1);
    var inside_end_owned = true;
    errdefer if (inside_end_owned) inside_end.discard();
    // `adopt` takes the outside end whatever happens.
    const outside_port = try message_ports.adopt(ctx, channel.end(0));
    var outside_port_owned = true;
    errdefer if (outside_port_owned) runtime.gc.releaseOwned(outside_port);
    const internal = try allocator.create(InternalState);
    internal.* = .{ .port = outside_port, .allocator = allocator };
    instance.getState(State).own._internal = internal;
    outside_port_owned = false;
    // Its global's end reaches it (`endKeepsIn`); deinit takes it off.
    try ctx.addObject(.shared_workers, instance);
    // A failed edge fails the construction (lane traceerr1); the port is
    // the instance's already, and its teardown frees it.
    try internal.port_edge.hold(instance, outside_port);

    // The constructor origin: the outside settings' origin, serialized.
    const origin = try outsideSettingsOrigin(instance, allocator, base_url);
    defer allocator.free(origin);
    // 9. outsideStorageKey: obtain a storage key for non-storage purposes,
    // given outsideSettings - its origin, top-level site and
    // has-cross-site-ancestor bit (dom.global_settings), serialized and
    // BORROWED from the global; a global with none is keyed by its origin.
    const outside_storage_key = (try outsideSettingsStorageKey(instance)) orelse origin;

    // 5, the URL parser's blob step: "If url's scheme is "blob", set url's
    // blob URL entry to the result of resolving the blob URL url" - now,
    // while the constructor runs. The manager's steps fetch the script after
    // it has returned, and script may revoke the URL first
    // (`new SharedWorker(url); URL.revokeObjectURL(url)` still runs the blob,
    // in every browser: workers/shared-worker-from-blob-url.window.js).
    var blob_entry = try workers.script_fetch.captureBlobScript(
        allocator,
        url_record,
        outside_storage_key,
        @ptrCast(@import("dom").browser_state.blobURLStoreOf(ctx)),
        worker_options.worker_type,
    );
    errdefer if (blob_entry) |*entry| entry.deinit();

    // 8, 10-11. Enqueue the manager's steps: they find a running
    // SharedWorkerGlobalScope for (origin, urlRecord, name) or run a new
    // worker, and fire `connect` - or `error` at this object. They take the
    // inside end and the blob URL entry whatever happens.
    inside_end_owned = false;
    const entry_for_steps = blob_entry;
    blob_entry = null;
    // Pending activity until the manager's steps end, or the worker they run
    // has started or failed to: whatever script holds, the object is there
    // for its `error` event. Taken before the steps are enqueued, as a loop
    // can drop them before the call returns - their end releases it then
    // (`releaseKeep`). A keep its realm could not record fails the
    // construction here (lane traceerr1).
    try engine.keepPlatformObjectAliveChecked(instance);
    internal.kept = true;
    errdefer endKeep(instance);
    try worker_host.connectSharedWorker(.{
        .worker = instance,
        .steps = &owner_steps,
        .owner_realm = ctx,
        .url = url_record,
        .origin = origin,
        .storage_key = outside_storage_key,
        .name = worker_options.name,
        .worker_type = worker_options.worker_type,
        .credentials = worker_options.credentials,
        .extended_lifetime = worker_options.extended_lifetime,
        .inside_end = @ptrCast(inside_end),
        // "Run a worker" step 3, should the steps run one: the unsafe worker
        // creation time.
        .creation_time_ns = @intCast(@import("hr_time").MonotonicClock.unsafeCurrentTime()),
        .blob_entry = entry_for_steps,
    });
}

/// What the shared worker manager's steps, and the start of the worker they
/// ran, do at this object - on its own realm's loop, each after a check of
/// its slab generation (html.worker_host.OwnerSteps).
const owner_steps: worker_host.OwnerSteps = .{
    .error_reported = errorReported,
    .start_failed = startFailed,
    .started = started,
    .ended = ended,
    .release_keep = endKeep,
};

/// A shared worker's errors stay in it ("report an exception" step 7 is a
/// dedicated worker's): never called.
fn errorReported(_: *runtime.Instance, _: *const worker_host.ErrorReport.Info) void {}

/// "Run a worker" onComplete step 1.1, and the manager's step 4.1: "queue a
/// global task on the DOM manipulation task source given worker's relevant
/// global object to fire an event named error at worker" - a plain Event,
/// not cancelable. Then the object's pending activity ends.
fn startFailed(worker: *runtime.Instance) void {
    defer endKeep(worker);
    engine.runTaskInRealm(worker.ctx, fireErrorSteps, worker) catch {};
}

fn fireErrorSteps(data: ?*anyopaque) void {
    const worker: *runtime.Instance = @ptrCast(@alignCast(data orelse return));
    const event = interfaces.Event.call_constructor(
        worker.ctx,
        runtime.DOMString.initInterned("error"),
        webidl.Opt(dictionaries.EventInit).notPassed(),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    _ = @import("dom").fire_event.dispatchTrusted(worker, event) catch {};
    event.releaseIfUnwrapped(generation);
}

/// The worker this object ran has started: no `error` can come from its
/// start any more, and its pending activity ends.
fn started(worker: *runtime.Instance) void {
    endKeep(worker);
}

/// A shared worker's end tells its SharedWorkers nothing.
fn ended(_: *runtime.Instance) void {}

/// SharedWorkerOptions, as the constructor's step 2 leaves it. `name` OWNED.
const Options = struct {
    name: []const u8,
    worker_type: WorkerType = .classic,
    credentials: RequestCredentials = .same_origin,
    /// SharedWorkerOptions' own member: the worker's extended lifetime.
    extended_lifetime: bool = false,

    fn deinit(self: *Options, allocator: std.mem.Allocator) void {
        allocator.free(self.name);
    }
};

/// Step 2: "If options is a DOMString, set options to a new WorkerOptions
/// dictionary whose name member is set to the value of options and whose
/// other members are set to their default values." `options` is the union
/// the binding converted (WebIDL 3.2.25: undefined, null or an object is the
/// dictionary, its members read inherited first - credentials, name, type -
/// then extendedLifetime and sameSiteCookies; anything else a DOMString; an
/// enumeration value that is not one of the enum's threw a TypeError there).
/// Not passed is the dictionary's defaults. The name is copied: the
/// binding's string is borrowed for the call.
///
/// TODO: sameSiteCookies (in the pinned IDL's SharedWorkerOptions) is
/// converted and then not used - nothing in Crane's shared worker setup
/// reads it yet, as the hand conversion never read it either.
fn optionsOf(allocator: std.mem.Allocator, options: webidl.Opt(typedefs.DOMStringOrSharedWorkerOptions)) !Options {
    if (!options.wasPassed()) return .{ .name = try allocator.dupe(u8, "") };
    switch (options.getValue()) {
        .domstring => |name| return .{ .name = try allocator.dupe(u8, name.asSlice()) },
        .shared_worker_options => |dictionary| {
            const base = dictionary.base;
            return .{
                .name = try allocator.dupe(u8, if (base.name) |name| name.asSlice() else ""),
                .worker_type = if (base.type) |t| switch (t) {
                    ._classic_ => .classic,
                    ._module_ => .module,
                } else .classic,
                .credentials = if (base.credentials) |c| switch (c) {
                    ._omit_ => .omit,
                    ._same_origin_ => .same_origin,
                    ._include_ => .include,
                } else .same_origin,
                .extended_lifetime = dictionary.extendedLifetime orelse false,
            };
        },
    }
}

/// HTML "encoding-parsing a URL" given `script_url`, relative to the outside
/// settings, serialized (the constructor's "Let urlRecord/workerURL be the
/// result of encoding-parsing a URL given compliantScriptURL, relative to
/// outsideSettings"): a window's settings parse against its document's base
/// URL and encode the query with its document's character encoding - the
/// one helper every document URL goes through, dom.encoding_parse - and a
/// worker's against its API base URL, in UTF-8. OWNED (`allocator`).
/// SyntaxError for failure.
fn encodingParseScriptURL(instance: *runtime.Instance, allocator: std.mem.Allocator, script_url: []const u8, api_base_url: ?[]const u8) error{ SyntaxError, OutOfMemory }![]const u8 {
    if (relevantWindow(instance)) |window| {
        if (interfaces.Window.get_document(window) catch null) |document| {
            const serialized = (try @import("dom").encoding_parse.encodingParseAndSerialize(document, script_url)) orelse
                return error.SyntaxError;
            defer document.ctx.allocator.free(serialized);
            return allocator.dupe(u8, serialized);
        }
    }
    return @import("dom").encoding_parse.encodingParseAndSerializeUtf8(allocator, script_url, api_base_url);
}

/// The outside settings' origin, serialized - "this's relevant settings
/// object"'s, as its global's kind answers it (dom.global_settings): a
/// sandboxed or otherwise opaque-origin document's is "null", whatever its
/// URL. The origin of `api_base_url` only where the global's kind answers
/// nothing. OWNED (`allocator`).
fn outsideSettingsOrigin(instance: *runtime.Instance, allocator: std.mem.Allocator, api_base_url: ?[]const u8) ![]u8 {
    if (instance.ctx.getRealm()) |record| if (record.global_object) |object| {
        const global: *runtime.Instance = @ptrCast(@alignCast(object));
        if (@import("dom").global_settings.of(global)) |settings| {
            if (settings.origin(global)) |origin| {
                defer global.ctx.allocator.free(origin);
                return allocator.dupe(u8, origin);
            } else |err| if (err == error.OutOfMemory) return error.OutOfMemory;
        }
    };
    return serializedOriginOf(allocator, api_base_url);
}

/// The outside settings' storage key for non-storage purposes, serialized
/// (dom.global_settings): BORROWED from `instance`'s relevant global, which
/// outlives the constructor; null where its kind keeps none.
fn outsideSettingsStorageKey(instance: *runtime.Instance) error{OutOfMemory}!?[]const u8 {
    const record = instance.ctx.getRealm() orelse return null;
    const object = record.global_object orelse return null;
    return @import("dom").global_settings.serializedStorageKeyOf(@ptrCast(@alignCast(object)));
}

/// The outside settings' origin, serialized: the origin of `api_base_url`,
/// or "null" (an opaque origin) without one. OWNED (`allocator`).
fn serializedOriginOf(allocator: std.mem.Allocator, api_base_url: ?[]const u8) ![]u8 {
    const base = api_base_url orelse return allocator.dupe(u8, "null");
    var record = api_parser.parseURL(allocator, base, null) catch return allocator.dupe(u8, "null");
    defer record.deinit();
    const origin = try url_origin.getOrigin(allocator, &record);
    defer origin.deinit(allocator);
    return origin.serialize(allocator);
}

/// The relevant settings object's API base URL, for the instance a
/// constructor just made in it: a window's document's base URL, read through
/// the Document's `baseURI`; a worker's is its script URL, which its realm
/// records as its document URL. OWNED by `instance.ctx.allocator`.
fn apiBaseURL(instance: *runtime.Instance) ?[]u8 {
    const ctx = instance.ctx;
    if (relevantWindow(instance)) |window| {
        const document = interfaces.Window.get_document(window) catch null;
        if (document) |d| {
            const base = interfaces.Node.get_baseURI(d) catch null;
            if (base) |b| {
                if (b.len > 0) return @constCast(b);
                d.ctx.allocator.free(b);
            }
        }
    }
    if (ctx.documentUrl()) |document_url| {
        if (document_url.len > 0) return ctx.allocator.dupe(u8, document_url) catch null;
    }
    return null;
}

/// `instance`'s relevant global object, when it is a Window.
fn relevantWindow(instance: *runtime.Instance) ?*runtime.Instance {
    const record = instance.ctx.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    if (global.stateAs(interfaces.Window.State) == null) return null;
    return global;
}

/// Getter for port: "The port getter steps are to return this's port."
pub fn get_port(instance: *runtime.Instance) anyerror!*runtime.Instance {
    const internal = instance.getState(State).own._internal orelse return error.InvalidStateError;
    return internal.port;
}

// The AbstractWorker mixin's event handler IDL attribute (HTML §8.1.8.1): its
// value lives in EventTarget's event handler map, where the host's `error`
// event finds it.
