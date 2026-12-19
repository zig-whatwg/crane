//! The worker host: the HTML half of "run a worker".
//!
//! Spec: HTML Standard § 10.2.4 Processing model
//! https://html.spec.whatwg.org/#run-a-worker
//!
//! A worker is an agent and a realm in it whose global object is a
//! DedicatedWorkerGlobalScope or a SharedWorkerGlobalScope. The ENGINE half -
//! making the agent and the realm, binding the global object, running script,
//! the engine's own posted tasks, the realm's end - is the JavaScript
//! engine's, and this file reaches it only through the engine protocol
//! (`@import("engine")`; AGENTS.md, "The engine boundary"; V8's side is
//! src/runtime/engines/v8/worker_realm.zig). What is here is the worker as
//! HTML describes it:
//!
//! - its event loop. Every worker - dedicated or shared - runs on a thread
//!   of its own (docs/instances.md, "Decisions"; html/worker_thread.zig): its
//!   agent, its realm and this host are made on that thread, its tasks and
//!   timers run on the thread's WorkerEventLoop, and its end runs there
//!   synchronously once its loop stops (`startDedicatedWorker`, the shared
//!   worker manager's `startSharedWorker`, `ThreadHost`);
//! - its timers (§ 8.6), messages in both directions (a dedicated worker's
//!   implicit port is one end of a dom.port_channels Channel, whose other end
//!   is its Worker object's outside port; a shared worker's ports arrive
//!   through `connect`), errors reported to its global scope and then to its
//!   Worker object;
//! - the shared worker manager's steps (§ 10.2.6.4), with the Browser's
//!   SharedWorkerManager (shared_worker_manager.zig): the worker a
//!   SharedWorker constructor connects to, or runs, and its owner set;
//! - its life: running, closing (close() or "terminate a worker"), the
//!   realm's end, the agent's;
//! - its agent's host hooks: import() in the worker, and import.meta of the
//!   modules it imports, served by its own module map and resolved against
//!   its settings (its script's URL is its API base URL).

const std = @import("std");
/// The user agent's cookie jar (src/cookiestore's, reached through fetch).
const CookieJar = @import("fetch").internal.CookieJar;
const log = std.log.scoped(.worker_host);
const Allocator = std.mem.Allocator;

const runtime = @import("runtime");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const engine = @import("engine");
const callbacks = @import("callbacks");

// A worker's module scripts: its module map, and import()'s graph.
const module_script = @import("module_script.zig");
// The request a script fetch builds, populated from its client.
const script_request = @import("script_request.zig");
const fetch_mod = @import("fetch");
const csp_mod = @import("csp");

// Unhandled promise rejections: HostPromiseRejectionTracker and "notify about
// rejected promises", for the worker's global as for a window's.
const rejected_promises = @import("rejected_promises.zig");

// Firing an event at a target from outside EventTarget's hierarchy, and the
// MessagePort transfer steps.
const fire_event = @import("dom").fire_event;
const update_the_rendering = @import("dom").update_the_rendering;
const message_ports = @import("dom").message_ports;

// A string timer handler's checks at the call: Trusted Types' "get trusted
// type compliant string", and CSP's EnsureCSPDoesNotBlockStringCompilation
// over the global scope's CSP list.
const trusted_types = @import("dom").trusted_types;
const global_settings = @import("dom").global_settings;
const code_generation = @import("code_generation.zig");

// The agent cluster a dedicated worker's agent is in: its owner's.
const agent_clusters = @import("agent_clusters.zig");
const webassembly_streaming = @import("webassembly_streaming.zig");

// Worker types from html_core
const html_core = @import("html_core");
const UserAgentSnapshot = html_core.window.host_overrides.UserAgentSnapshot;
const workers = html_core.workers;
const WorkerType = workers.WorkerType;

// A dedicated worker on a thread of its own: the link both threads share,
// the thread's body and loop, and the Browser's registry of live workers.
const WorkerLink = @import("worker_link.zig").WorkerLink;
const WorkerThread = @import("worker_thread.zig").WorkerThread;
const WorkerEventLoop = @import("worker_event_loop.zig").WorkerEventLoop;
const WorkerRegistry = @import("worker_registry.zig").WorkerRegistry;
const worker_inspection = @import("worker_inspection.zig");

/// HTML's shared worker manager: a supplement of the Browser's scope.
pub const SharedWorkerManager = @import("shared_worker_manager.zig").SharedWorkerManager;

// The implicit ports' channel, whose ends cross threads.
const port_channels = @import("dom").port_channels;
const PortMessage = port_channels.PortMessage;
/// The one transfer step every carrier of a transfer list runs.
const transferables = @import("dom").transferables;

// ============================================================================
// Timers (HTML § 8.6)
// ============================================================================

// The timer nesting level and the § 8.6 clamp are the window's too
// (runtime.timer): a worker's task saves and restores the level around its
// callback, so the page's tasks, which never run inside it, keep theirs.

/// What a timer runs: the timer initialization steps' `handler` after step 1.
const TimerHandler = union(enum) {
    /// A Function, invoked with the timer's arguments (step 10.7). OWNED,
    /// with its callback context.
    function: engine.CallbackFunction,
    /// A string, compiled as a classic script when the timer fires (step
    /// 10.8) - what step 1's Trusted Types check left of the handler. OWNED
    /// (the timer's allocator).
    string: []u8,
};

/// One active timer.
const WorkerTimerContext = struct {
    /// The timer's handler (OWNED).
    handler: TimerHandler,
    /// The timer's `arguments` (each OWNED), for a Function handler; empty
    /// for a string, which runs none.
    arguments: []engine.Owned = &.{},
    /// The id script holds: HTML's key in the global's map of setTimeout and
    /// setInterval IDs, and its key in its host's `timers`. It names the
    /// timer for as long as it lives - a repeating timer keeps it across
    /// repeats (timer initialization steps, "previousId") - so clearInterval
    /// finds an interval however often it has fired.
    id: runtime.TimerId,
    /// The timer manager's id for the run currently armed; a repeat arms a
    /// new one. Never seen by script.
    current_timer_id: runtime.TimerId,
    /// Whether this is an interval (repeating) timer
    is_interval: bool,
    /// Interval delay in milliseconds (for rescheduling)
    interval_delay_ms: u64,
    /// The timer nesting level this timer was created at. HTML §8.6 records it so
    /// timers created INSIDE the callback nest one deeper and get clamped.
    nesting_level: u32,
    /// Allocator for cleanup
    allocator: Allocator,
    /// Whether this timer has been cancelled
    cancelled: bool,
    /// True while this timer's callback is on the stack.
    ///
    /// A callback may cancel ITSELF - clearTimeout(id) from inside the timer is
    /// ordinary JS. While this is set the running trampoline owns the context and is
    /// the only thing allowed to free it; freeing underneath it releases the
    /// handler the callback is still using.
    executing: bool = false,
    /// The worker that armed the timer. Its realm is the one the callback
    /// runs in, and it outlives the timer: teardown frees every timer first.
    worker_host: *WorkerHost,
};

/// Release a timer context, the handler it holds and its arguments.
fn freeWorkerTimer(ctx: *WorkerTimerContext) void {
    switch (ctx.handler) {
        .function => |function| function.release(),
        .string => |source| ctx.allocator.free(source),
    }
    for (ctx.arguments) |argument| argument.release();
    ctx.allocator.free(ctx.arguments);
    ctx.allocator.destroy(ctx);
}

/// Cancel and free every timer `owner` armed: HTML "terminate a worker" step 2
/// and close() step 1 discard the worker's tasks, and a timer is one. A timer
/// whose callback is on the stack is only marked: its trampoline owns it until
/// the callback returns, and frees it.
fn cancelWorkerTimers(owner: *WorkerHost) void {
    var ids: std.ArrayListUnmanaged(runtime.TimerId) = .empty;
    defer ids.deinit(owner.allocator);
    var iter = owner.timers.keyIterator();
    while (iter.next()) |id| ids.append(owner.allocator, id.*) catch {};
    for (ids.items) |id| owner.clearTimer(id);
}

// ============================================================================
// Animation frames (HTML 8.12) - a dedicated worker's
// ============================================================================
//
// A DedicatedWorkerGlobalScope is its own AnimationFrameProvider's target
// object, and is "supported" when its owner set contains a Document, or a
// DedicatedWorkerGlobalScope that is supported (`ownerSupportsAnimationFrames`,
// read on the owner's thread when it starts the worker). The worker event
// loop's processing model, step 6.1: when the user agent believes the worker
// would benefit from having its rendering updated, it runs the animation
// frame callbacks for the global scope, passing in now. Crane renders
// nothing; while callbacks wait, one timer - armed only then: an idle worker
// pays nothing - is due at the next refresh moment of the display grid a
// Window's rendering opportunities use (dom.update_the_rendering: the
// interval its owner Browser's platform names, from the worker's time
// origin), so consecutive frames are whole refresh intervals apart, as a
// vsync-driven worker's are (Blink's WorkerAnimationFrameProvider takes viz
// BeginFrames; Gecko's VsyncWorkerChild the vsync). Each callback is the map's
// until it runs, is cancelled, or the worker's tasks are discarded (close(),
// the realm's end: `discardAnimationFrames`), which releases it: a callback
// still queued when the worker ends left its Global for the agent's life
// (lane leaks2: 2 roots under leaks --atExit over workers/).

/// An entry of a global scope's map of animation frame callbacks.
const AnimationFrameCallback = struct {
    handle: u32,
    /// OWNED.
    callback: engine.CallbackFunction,
};

/// requestAnimationFrame(callback) for the dedicated worker global scope
/// whose realm is `ctx` (HTML 8.12). Takes `callback`: the map keeps it, or
/// it is released here.
pub fn requestAnimationFrame(ctx: runtime.Context, callback: engine.CallbackFunction) error{ NotSupportedError, OutOfMemory }!u32 {
    const wctx = forScope(ctx) orelse {
        // A global scope no worker this host runs has: nothing could ever
        // run its callbacks.
        callback.release();
        return error.NotSupportedError;
    };
    return wctx.requestAnimationFrame(callback);
}

/// cancelAnimationFrame(handle) for the dedicated worker global scope whose
/// realm is `ctx` (HTML 8.12).
pub fn cancelAnimationFrame(ctx: runtime.Context, handle: u32) error{NotSupportedError}!void {
    const wctx = forScope(ctx) orelse return error.NotSupportedError;
    return wctx.cancelAnimationFrame(handle);
}

/// HTML 8.12 "supported", for the dedicated worker the realm `owner_realm`
/// starts: its owner set - that realm's global object, a Window's being its
/// associated Document - contains a Document, or a DedicatedWorkerGlobalScope
/// that is supported. Read on the owner's thread.
fn ownerSupportsAnimationFrames(owner_realm: runtime.Context) bool {
    if (owner_realm.isWindow()) return true;
    const owner = forScope(owner_realm) orelse return false;
    return owner.supportsAnimationFrames();
}

/// The frame's timer: the worker's rendering opportunity.
fn animationFrameTrampoline(data: ?*anyopaque) void {
    const self: *WorkerHost = @ptrCast(@alignCast(data orelse return));
    self.animation_frame_timer = null;
    // A closing worker runs no further task; its end releases the callbacks.
    if (!self.runsTasks() or self.realm == null) return;
    if (self.animation_frame_callbacks.items.len == 0) return;
    const now = monotonicNs();
    self.animation_frame_last_ns = update_the_rendering.latestRefreshAtOrBefore(self.refreshOrigin(), self.refreshInterval(), now);
    self.runTask(AnimationFrames.steps, self);
    // What the callbacks requested waits for the next frame.
    if (self.animation_frame_callbacks.items.len > 0) self.armAnimationFrame();
}

/// The monotonic clock (ns), the platform's: the time base of worker time
/// origins and of the refresh grid.
fn monotonicNs() i64 {
    return @intCast(@import("platform").monotonicNow().ns);
}

const AnimationFrames = struct {
    /// The worker event loop's step 6.1, as a task of the worker's realm:
    /// 6.1.1. Let now be the current high resolution time given the
    /// DedicatedWorkerGlobalScope. 6.1.2. Run the animation frame callbacks
    /// for it, passing in now.
    fn steps(data: ?*anyopaque) void {
        const self: *WorkerHost = @ptrCast(@alignCast(data orelse return));
        const realm = self.realm orelse return;
        const now = self.currentHighResolutionTime();
        // "Run the animation frame callbacks": 1. Let callbacks be target's
        // map of animation frame callbacks. 2. Let callbackHandles be the
        // result of getting the keys of callbacks. Without memory for them
        // the frame is skipped: the callbacks wait for the next one.
        const handles = self.allocator.alloc(u32, self.animation_frame_callbacks.items.len) catch return;
        defer self.allocator.free(handles);
        for (handles, self.animation_frame_callbacks.items) |*handle, entry| handle.* = entry.handle;
        // 3. For each handle in callbackHandles, if handle exists in
        // callbacks - a callback before it may have cancelled it:
        for (handles) |handle| {
            if (!self.runsTasks()) break;
            const index = self.animationFrameIndex(handle) orelse continue;
            // 3.1-3.2. Let callback be callbacks[handle]; remove it.
            const entry = self.animation_frame_callbacks.orderedRemove(index);
            defer entry.callback.release();
            // 3.3. Invoke callback with « now » and "report" (no callback
            // this value) - its generated invoker.
            const returned = callbacks.call.FrameRequestCallback.invoke(realm, &entry.callback, .undefined, .{ .time = now }, .{
                .report = self.reporter(),
            }, self.allocator) catch continue;
            switch (returned) {
                .normal => |held| held.release(self.allocator),
                .throw => |thrown| thrown.release(),
            }
        }
    }
};

/// What a worker's global scope takes from the worker that runs it: "run a
/// worker" steps 7-9 set the global scope's type, URL and name before its
/// script runs. The slices are the worker's, valid while its realm is.
pub const ScopeSettings = struct {
    url: []const u8,
    worker_type: WorkerType,
    name: []const u8,
    /// The user agent's cookie jar: the creating global's, which the
    /// worker's settings object hands out in turn.
    cookie_jar: ?*CookieJar = null,
    /// The WorkerGlobalScope's policy container (HTML 7.1.6), which its
    /// settings object hands to every request it makes. BORROWED from the
    /// host, which owns it for as long as the worker lives.
    policy_container: ?*const fetch_mod.internal.PolicyContainer = null,
    /// The settings object's time origin (HR-Time): "run a worker" step 3's
    /// unsafe worker creation time, a monotonic moment in nanoseconds, not
    /// yet coarsened (dom.global_settings `time_origin`). Null when the host
    /// recorded none.
    time_origin_ns: ?i64 = null,
    /// The worker global scope's cross-origin isolated capability ("run a
    /// worker" onComplete steps 5-9), decided on the owner's thread
    /// (`workerCrossOriginIsolated`).
    cross_origin_isolated: bool = false,
    /// Whether the worker's owner - owner set[0]'s relevant settings object,
    /// the global that created it - is a secure context (HTML 8.1.3.5 step
    /// 1.2.1), read on the owner's thread when the worker started.
    owner_is_secure_context: bool = false,
    /// The owner's mixed-content restriction, read on its thread. Opaque
    /// data workers inherit it independently of secure-context status.
    owner_prohibits_mixed_security_contexts: bool = false,
    /// The owner's top-level site (dom.global_settings.topLevelSiteOf), read
    /// on the owner's thread when a dedicated or shared worker started.
    /// BORROWED from the host; null for a service worker or an owner with none.
    top_level_site: ?[]const u8 = null,
    top_level_origin: ?[]const u8 = null,
    /// The storage key's top-level site and has-cross-site-ancestor bit a
    /// DEDICATED or SHARED worker takes from its creator
    /// (`creatorStoragePartition`), read on the creator's thread. BORROWED
    /// from the host; null for a service worker, whose key is its own
    /// origin's.
    storage_top_level_site: ?[]const u8 = null,
    storage_top_level_nonce: ?u128 = null,
    origin_nonce: ?u128 = null,
    has_cross_site_ancestor: bool = false,
};

/// The settings for a global scope created in the realm whose runtime
/// context is `ctx`, if that is a worker this host runs.
pub fn scopeSettings(ctx: runtime.Context) ?ScopeSettings {
    const wctx = forScope(ctx) orelse return null;
    return .{
        .url = wctx.script_url,
        .worker_type = wctx.worker_type,
        .name = if (wctx.shared) |shared| shared.name else wctx.name,
        .cookie_jar = wctx.cookie_jar,
        .policy_container = &wctx.policy_container,
        .time_origin_ns = wctx.time_origin_ns,
        .owner_is_secure_context = wctx.owner_is_secure_context,
        .owner_prohibits_mixed_security_contexts = wctx.owner_prohibits_mixed_security_contexts,
        .cross_origin_isolated = wctx.cross_origin_isolated,
        .top_level_site = wctx.top_level_site,
        .top_level_origin = wctx.top_level_origin,
        .storage_top_level_site = wctx.storage_top_level_site,
        .storage_top_level_nonce = wctx.storage_top_level_nonce,
        .origin_nonce = wctx.origin_nonce,
        .has_cross_site_ancestor = wctx.has_cross_site_ancestor,
    };
}

/// The hooks a worker's realm carries for its host (runtime.ContextData):
/// the end of a task, and "report an exception" for what nothing else
/// reports. Installed as the realm is made, before any script runs in it.
pub fn installRealmHooks(realm: *runtime.ContextData) void {
    realm.end_of_task = endTaskOfRealm;
    realm.report_exception = reportExceptionOfRealm;
}

/// The worker's "report an exception", as its realm's `report_exception`:
/// what an event listener threw in the worker, say - an ErrorEvent at the
/// global scope, then at the Worker with `error` null. A realm no worker
/// runs any more reports nothing.
pub fn reportExceptionOfRealm(realm: *runtime.ContextData, info: *const runtime.ErrorInfo) void {
    const wctx = forScope(realm) orelse return;
    WorkerHost.reportException(wctx, info);
}

/// The worker's end of a task, as its realm's `end_of_task`: what
/// `finishTaskIn` does, found by the realm instead of the agent.
pub fn endTaskOfRealm(ctx: runtime.Context) void {
    const wctx = forScope(ctx) orelse return;
    wctx.endTask();
}

/// DedicatedWorkerGlobalScope close() for the global scope whose realm's
/// runtime context is `ctx`.
pub fn closeScope(ctx: runtime.Context) void {
    const wctx = forScope(ctx) orelse return;
    wctx.closeFromScript();
}

/// The closing flag of the worker global scope whose realm is `ctx`: true
/// once close() or "terminate a worker" has set it (the host's phase leaves
/// `running`). Null when no worker this host runs has that realm. The flag
/// lives here, not in WorkerGlobalScope's own state, which neither path sets.
pub fn scopeClosing(ctx: runtime.Context) ?bool {
    const wctx = forScope(ctx) orelse return null;
    return !wctx.runsTasks();
}

/// DedicatedWorkerGlobalScope postMessage(message, transfer) for the global
/// scope whose realm is `ctx`: the message port post message steps for the
/// worker's implicit port, whose entangled port is its Worker object's. The
/// message is serialized in the worker's realm now and leaves for the page
/// when the task ends (`endTask`).
pub fn postMessageFromScope(ctx: runtime.Context, message: runtime.JSValue, transfer: []const runtime.JSValue) anyerror!void {
    const wctx = forScope(ctx) orelse return;
    try wctx.postMessageToOwner(message, transfer);
}

/// A classic script importScripts() fetched: what "fetch a classic
/// worker-imported script" returns, for `runImportedScript`.
pub const ImportedScript = struct {
    allocator: Allocator,
    /// The source text, UTF-8 (a leading BOM stripped). Owned.
    source: []u8,
    /// The response's URL - after redirects. Owned.
    url: []u8,
    /// The script's muted errors: its response was CORS-cross-origin.
    muted: bool,

    pub fn deinit(self: *ImportedScript) void {
        self.allocator.free(self.source);
        self.allocator.free(self.url);
    }
};

/// HTML "fetch a classic worker-imported script" given `url` (parsed) and
/// the settings object of the worker whose realm is `ctx`.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#fetch-a-classic-worker-imported-script
/// "Let request be a new request whose URL is url, client is settingsObject,
///  destination is "script", initiator type is "other", parser metadata is
///  "not parser-inserted", and whose use-URL-credentials flag is set." Its
///  mode is a new request's, "no-cors", so a script from another origin
///  loads - with muted errors. "Unlike other algorithms in this section, the
///  fetching process is synchronous here."
/// Then, on the response's unsafe response - an opaque response's own status
/// and headers (Crane's fetch hands back the internal response, marked with
/// its filter type): "If any of the following are true: bodyBytes is null or
/// failure; response's status is not an ok status; or the result of
/// extracting a MIME type from response's header list is not a JavaScript
/// MIME type, then throw a "NetworkError" DOMException."
pub fn fetchClassicWorkerImportedScript(ctx: runtime.Context, url: []const u8) error{ NetworkError, OutOfMemory }!ImportedScript {
    return fetchClassicWorkerImportedScriptWithEntry(ctx, url, null, false);
}

pub fn fetchClassicWorkerImportedScriptWithEntry(ctx: runtime.Context, url: []const u8, entry: ?*fetch_mod.internal.request.CapturedBlobEntry, captured: bool) error{ NetworkError, OutOfMemory }!ImportedScript {
    // A service worker's importScripts() runs Service Workers 6.3.2's fetch
    // hook: its script resource map, set of used scripts and update check.
    if (serviceScopeOf(ctx)) |service| return service.hooks.import_script(service.manager, service.worker_id, ctx, url, entry, captured);
    const allocator = ctx.allocator;
    const request = fetch_mod.internal.InternalRequest.init(allocator, url) catch return error.OutOfMemory;
    defer request.deinit();
    if (captured) request.setCapturedBlobEntry(entry);
    request.destination = .script;
    request.initiator_type = .other;
    request.use_url_credentials = true;
    // "client is settingsObject": what Fetch reads from it.
    script_request.populateRequestFromClient(request, ctx) catch return error.OutOfMemory;

    // The worker agent's own fetch observer: its DevTools hear of the
    // import, and its page's sessions may hold it (Chrome pauses a dedicated
    // worker's importScripts on its page's session: lane cdp2 F3c2b, probe7
    // step 3), as a service worker's (Service Workers' hook, F3c2a).
    const fetches = @import("dom").agent_fetches.of(ctx);
    const agent_observer: ?*const ?fetch_mod.network.observer.Observer = if (fetches) |f| &f.observer else null;
    // The worker agent's engine parses for Fetch's opaque-response-safelist
    // check (its step 15): a cross-origin import is a no-cors request.
    const script_parser = if (fetches) |f| f.script_parser else null;
    var fetched = fetch_mod.algorithms.fetch(allocator, request, .{ .agent_observer = agent_observer, .script_parser = script_parser }) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => error.NetworkError,
    };
    defer fetched.timing_info.deinit();
    const response = fetched.response;
    defer response.deinit();

    if (response.response_type == .@"error") return error.NetworkError;
    if (response.status < 200 or response.status >= 300) return error.NetworkError;
    const content_type = response.header_list.getFirstValue("content-type") orelse "";
    if (!module_script.isJavaScriptMimeType(content_type)) return error.NetworkError;
    // HTML "fetch a classic worker-imported script" steps 7-8: a
    // successful empty response supplies zero body bytes. Fetch represents
    // that as no Body allocation; it is not a failed body consumption.
    const body = if (response.body) |b| b.data.items else "";

    // "Let sourceText be the result of UTF-8 decoding bodyBytes": a leading
    // BOM goes; the engine replaces what is not UTF-8.
    const text = if (std.mem.startsWith(u8, body, "\xEF\xBB\xBF")) body[3..] else body;
    const source = try allocator.dupe(u8, text);
    errdefer allocator.free(source);
    return .{
        .allocator = allocator,
        .source = source,
        .url = try allocator.dupe(u8, response.url() orelse url),
        // "Let mutedErrors be true if response was CORS-cross-origin."
        .muted = response.response_type == .@"opaque" or response.response_type == .opaqueredirect,
    };
}

/// "Import scripts into worker global scope" step 6.2: run the classic
/// script `script` in the worker whose realm is `ctx`, with rethrow errors
/// true.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#run-a-classic-script
/// "If evaluationStatus is an abrupt completion: If rethrow errors is true and
///  script's muted errors is false: Clean up after running script with
///  settings. Rethrow evaluationStatus.[[Value]]. If rethrow errors is true
///  and script's muted errors is true: Clean up after running script with
///  settings. Throw a "NetworkError" DOMException." So what the script throws
/// - a parse error included - reaches importScripts()'s caller as it was
/// thrown, and is not reported: the engine leaves the original exception
/// pending (ExceptionPending), with the location it was thrown at - an
/// uncaught one is reported at the imported script, however many
/// importScripts() calls it crossed (workers/Worker-nested-importScripts-error.html).
/// Throwing the value again from here located it at the importScripts() call.
///
/// importScripts() is called from script: the execution context stack is not
/// empty, so "clean up after running script" performs no microtask
/// checkpoint.
pub fn runImportedScript(ctx: runtime.Context, script: *const ImportedScript) anyerror!void {
    const wctx = forScope(ctx) orelse return error.InvalidStateError;
    if (!wctx.runsTasks()) return;
    const realm = wctx.realm orelse return error.InvalidStateError;
    // "Create a classic script" step 4: a script with muted errors has
    // about:blank as its base URL - its response's URL is not to be exposed,
    // an import() in it included.
    const record = try wctx.classicScript(if (script.muted) "about:blank" else script.url);

    wctx.entered += 1;
    defer wctx.entered -= 1;
    engine.runClassicScriptRethrowingErrors(realm, .{ .utf8 = script.source }, script.url, record, script.muted) catch |err| switch (err) {
        // 8.2: a muted script's error is a NetworkError.
        error.MutedScriptError => return error.NetworkError,
        else => return err,
    };
}

/// The worker host that runs the realm `ctx`, for `scopeSettings`, the
/// realm hooks and every lookup by realm: the realm's own record of it
/// (`ContextData.worker_host`), from the host's recording of the realm
/// (`recordRealm`) until the realm's end begins (`forgetRealm`). Null for
/// any other realm. Found from the realm on any thread - a nested worker's
/// owner asks on its own. It was a per-thread list of the thread's hosts,
/// searched by realm, empty on every thread but the worker's.
fn forScope(ctx: runtime.Context) ?*WorkerHost {
    const host: *WorkerHost = @ptrCast(@alignCast(ctx.worker_host orelse return null));
    return if (host.realm == ctx) host else null;
}

/// setTimeout() and setInterval() of a worker's global scope (`global`): the
/// timer initialization steps of the host that runs it (WorkerHost.setTimer),
/// which WindowOrWorkerGlobalScope's operations reach through
/// dom.global_settings (WorkerGlobalScope's `set_timer`). `handler` is
/// handed over; a global no host of this realm runs arms nothing and
/// releases it.
pub fn setTimerOf(global: *runtime.Instance, handler: global_settings.TimerHandler, timeout: i32, arguments: []const runtime.JSValue, repeat: bool) anyerror!i32 {
    const host = forScope(global.ctx) orelse {
        handler.release();
        return 0;
    };
    return host.setTimer(handler, timeout, arguments, repeat);
}

/// clearTimeout() and clearInterval() of a worker's global scope: remove
/// its map of setTimeout and setInterval IDs[id] - an id no timer has (zero,
/// a negative one) names nothing.
pub fn clearTimerOf(global: *runtime.Instance, id: i32) void {
    const host = forScope(global.ctx) orelse return;
    if (id > 0) host.clearTimer(@intCast(id));
}

/// Timer callback trampoline - invoked by the timer manager
fn workerTimerTrampoline(context_ptr: ?*anyopaque) void {
    const ctx: *WorkerTimerContext = @ptrCast(@alignCast(context_ptr orelse return));
    const wctx = ctx.worker_host;

    // Cancelled while armed, or its worker has closed: a discarded task (HTML
    // close() step 1, "terminate a worker" step 2). Free it - this is the last
    // time the timer system will reference this context.
    if (ctx.cancelled or !wctx.runsTasks()) {
        _ = wctx.timers.remove(ctx.id);
        freeWorkerTimer(ctx);
        return;
    }

    // This trampoline owns the context for the duration of the callback, so a
    // clearTimeout from inside it defers the free to us rather than pulling the
    // handler out from under the running callback.
    ctx.executing = true;
    runWorkerTimerCallback(ctx);
    ctx.executing = false;

    // For intervals, reschedule the timer
    if (ctx.is_interval and !ctx.cancelled and wctx.runsTasks()) {
        if (wctx.timer) |timer| {
            // HTML §8.6: each repeat nests one deeper, and the clamp is re-applied.
            // Without this a `setInterval(f, 0)` stays at 0ms forever and spins the
            // loop as fast as it can reschedule - the spec's answer is that by the
            // sixth repeat it is clamped to 4ms, exactly like nested setTimeout.
            ctx.nesting_level +|= 1;
            const repeat_ms = runtime.timer.clampTimeout(
                @intCast(@min(ctx.interval_delay_ms, @as(u64, std.math.maxInt(i32)))),
                ctx.nesting_level,
            );
            ctx.interval_delay_ms = if (repeat_ms >= 0) @intCast(repeat_ms) else 0;

            // Schedule the next interval. The plain form, for the reason at
            // setTimer's arm: the host's `timers` map owns the context.
            const new_timer_id = timer.setTimeout(ctx.interval_delay_ms, workerTimerTrampoline, ctx);
            if (new_timer_id != 0) {
                // The same timer, armed again: script's id, and the map entry
                // under it, stay (HTML timer initialization, "previousId").
                ctx.current_timer_id = new_timer_id;
                return;
            }
            // Reschedule failed: it is not armed now, so untrack and free it.
            _ = wctx.timers.remove(ctx.id);
            freeWorkerTimer(ctx);
            return;
        }
    }

    // A one-shot that has run, or a repeat that was cancelled: the timer
    // manager has already dropped it, so nothing will hand it back.
    _ = wctx.timers.remove(ctx.id);
    freeWorkerTimer(ctx);
}

/// The timer task's steps: run the callback in the worker's realm, then the
/// end of the task - a microtask checkpoint, the engine's posted tasks, and
/// the messages the callback posted leaving for the page.
fn runWorkerTimerCallback(ctx: *WorkerTimerContext) void {
    const wctx = ctx.worker_host;

    // HTML §8.6: while this callback runs, the worker agent's timer nesting
    // level (its host's, AgentHost.timer_nesting_level) IS this timer's level,
    // so a setTimeout called from inside it nests one deeper. Restored
    // afterwards because the same loop goes on to run other tasks.
    const level = &wctx.agent_host.timer_nesting_level;
    const saved_nesting = level.*;
    level.* = ctx.nesting_level;
    defer level.* = saved_nesting;

    // The built-ins (postMessage, the timers) find their worker here.

    // A task of the worker's realm: its agent entered from the page's loop,
    // and ended the worker's way (`endTaskOfRealm`).
    wctx.runTask(TimerCall.steps, ctx);
}

const TimerCall = struct {
    /// The timer's task, steps 10.7-10.8.
    fn steps(data: ?*anyopaque) void {
        const ctx: *WorkerTimerContext = @ptrCast(@alignCast(data orelse return));
        const wctx = ctx.worker_host;
        const realm = wctx.realm orelse return;
        switch (ctx.handler) {
            // 10.7: "invoke handler given arguments and "report", and with
            // callback this value set to thisArg" - the global.
            .function => |*function| {
                const arguments = wctx.allocator.alloc(runtime.JSValue, ctx.arguments.len) catch return;
                defer wctx.allocator.free(arguments);
                for (arguments, ctx.arguments) |*argument, owned| argument.* = owned.value;
                // The handler is a Function (TimerHandler's callback arm):
                // its generated invoker, the arguments as its `any...`. Long
                // Animation Frames names a timer's script "TimerHandler:..."
                // through "record timing info for timer handler", never
                // through the Function invoke's own record (and a worker's
                // timers make no LoAF entries).
                const returned = callbacks.call.Function.invoke(realm, function, .global_this, .{ .arguments = arguments }, .{
                    .report = wctx.reporter(),
                }, wctx.allocator) catch return;
                switch (returned) {
                    .normal => |held| held.release(wctx.allocator),
                    .throw => |thrown| thrown.release(),
                }
            },
            .string => |source| wctx.runTimerString(realm, source),
        }
    }
};

/// Where a worker is in its life, as its host sees it.
///
/// HTML "run a worker" runs the worker's event loop until its global scope's
/// closing flag is set; then the realm goes, and with it the agent - on the
/// worker's thread, in WorkerThread's order. The closing flag itself is the
/// link's (`runsTasks`): "terminate a worker" sets it from another thread.
const Phase = enum {
    /// Running tasks.
    running,
    /// close() set the closing flag: no further task runs. The realm is
    /// still there; the thread ends it once its loop stops.
    closing,
    /// The realm is gone: the engine released it. The agent goes next.
    realm_gone,
};

/// The worker a Worker object runs: its agent and realm (through the engine
/// protocol), its event loop's tasks, its life.
pub const WorkerHost = struct {
    /// The worker's agent - its own, separate from its owner's - made with
    /// this host's hooks (`worker_hooks`).
    agent: *runtime.Agent,
    /// Per-agent state shared by the HTML checkpoint hooks and IndexedDB.
    agent_host: html_core.agent_host.AgentHost,

    /// The worker's realm: its runtime context, which every Instance created
    /// in it points at - the global scope first. Null until the global scope
    /// is set up (`setupWorkerGlobalScope`) and again once the realm is gone.
    realm: ?runtime.Context = null,

    /// The realm's global object's platform object: its
    /// DedicatedWorkerGlobalScope or SharedWorkerGlobalScope. The realm owns
    /// it, and frees it when the realm goes.
    global_scope: ?*runtime.Instance = null,

    /// The worker's script URL, absolute: the URL its global scope reports
    /// as its own ("run a worker" step 9 - HTML takes the response's URL) and
    /// the one importScripts() resolves against. Owned.
    script_url: []const u8,
    /// A dedicated worker's global scope's name ("run a worker" step 8:
    /// options["name"]). Owned; empty for a shared worker, whose name is in
    /// `shared`.
    name: []const u8 = "",
    /// The user agent's cookie jar, from the global that created this
    /// worker (BORROWED: the Browser outlives its workers). The worker's
    /// global scope takes it through `scopeSettings`.
    cookie_jar: ?*CookieJar = null,

    /// Worker type (classic or module)
    worker_type: WorkerType,
    /// By-value options for this worker's initial module script graph.
    module_fetch_options: workers.ModuleFetchOptions = .{},

    /// The worker global scope's policy container: a new one until "run a
    /// worker" gives it the one "initialize a worker global scope's policy
    /// container" chose (`setPolicyContainer`). Owned.
    policy_container: fetch_mod.internal.PolicyContainer,

    /// The timers the worker's tasks run on: its own thread's loop's
    /// (WorkerEventLoop.timerInterface). Null once the realm has ended: the
    /// loop ends next.
    timer: ?runtime.TimerInterface,

    /// The worker's Browser scope (its creator's), and the cross-thread inbox
    /// of its own loop. The worker's realm carries both
    /// (ContextData.browser_scope, .task_sink): a MessagePort made in it
    /// binds its channel end to that inbox, and a Worker made in it is owned
    /// through it. BORROWED.
    browser_scope: ?*runtime.BrowserScope = null,
    task_sink: *runtime.TaskSink,

    /// Allocator. Thread-safe: a worker's messages are freed on the other
    /// thread. When the Browser uses Crane's general heap pools (`scope.general`),
    /// this is the worker thread's own `AgentCache.allocator()` so allocations
    /// hit its lock-free cache instead of falling back to the locked path
    /// (allocator-hardening design §3.7, §7 B.1, §10.2).
    allocator: Allocator,

    /// This worker thread's attached `AgentCache`, detached at the end of
    /// `WorkerHost.free` once the worker's realm, agent, and host state are gone.
    agent_cache: ?*runtime.heap.AgentCache = null,

    /// The worker's own event loop (WorkerEventLoop.eventLoop), which its
    /// realm records for host algorithms that queue tasks.
    event_loop: runtime.EventLoop,

    /// What this host shares with its owner's thread (the worker side's
    /// reference is the thread's, not this host's). Its state is the
    /// closing flag of the worker's global scope.
    link: *WorkerLink,

    /// The Browser's (or Profile's) live workers, which its thread joins its
    /// own nested workers through (WorkerThread.registry): where a hold
    /// budget's trip finds the pages that keep it suspended
    /// (`holdLimitReached`). Null where no Browser runs the worker.
    worker_registry: ?*WorkerRegistry = null,

    /// A dedicated worker's implicit port: its end of the channel whose other
    /// end is its Worker object's outside port ("run a worker" onComplete
    /// steps 3-5). Bound to this host on the worker's loop - its messages are
    /// fired at the global scope - from setup until the realm's end, which
    /// discards it ("run a worker" step 17: disentangle the worker's ports).
    inside_end: ?*port_channels.End = null,

    /// The worker's creation time ("run a worker" step 3, the unsafe worker
    /// creation time: hr_time's monotonic clock, in nanoseconds), its global
    /// scope's time origin; null when the host has none (a test's: now, when
    /// its Performance is made).
    time_origin_ns: ?i64 = null,

    /// Whether the worker's owner was a secure context when it started the
    /// worker (`ScopeSettings.owner_is_secure_context`).
    owner_is_secure_context: bool = false,

    /// The creator's captured mixed-content restriction, by value.
    owner_prohibits_mixed_security_contexts: bool = false,

    /// The worker global scope's cross-origin isolated capability, decided
    /// on the owner's thread (`ScopeSettings.cross_origin_isolated`) - or,
    /// for a shared worker whose script its own thread fetched, as the
    /// response arrives (`ThreadHost.adoptScript`).
    cross_origin_isolated: bool = false,

    /// Whether the worker's agent cluster has a cross-origin isolation mode
    /// other than "none", decided on the owner's thread
    /// (`workerAgentClusterIsolated`) - or as a shared worker's fetched
    /// script arrives (`ThreadHost.adoptScript`): HTML "create a new realm"
    /// step 5 reads it as the worker's realm is made
    /// (setupWorkerGlobalScope).
    agent_cluster_cross_origin_isolated: bool = false,

    /// The owner's top-level site, for a dedicated worker
    /// (`ScopeSettings.top_level_site`). OWNED.
    top_level_site: ?[]u8 = null,
    top_level_origin: ?[]u8 = null,
    /// The storage key partition taken from the creator
    /// (`ScopeSettings.storage_top_level_site`). OWNED.
    storage_top_level_site: ?[]u8 = null,
    storage_top_level_nonce: ?u128 = null,
    origin_nonce: ?u128 = null,
    has_cross_site_ancestor: bool = false,

    /// A dedicated worker's copy of its owner's tab's user agent override,
    /// taken as it was made (html_core.window.host_overrides.
    /// UserAgentSnapshot: Chrome's creation-params copy). Its navigator and
    /// its requests (`userAgentOverrideOfRealm`) read it. OWNED.
    user_agent_override: UserAgentSnapshot = .{},

    /// The worker's line to DevTools, while DevTools is installed on its
    /// Browser (worker_inspection.zig; CDP worker targets, GH #87): opened
    /// as its thread starts (`openInspection`), ended as it ends
    /// (`endInspection`), let go at the host's end. The host's reference.
    inspection: ?worker_inspection.Relay = null,
    /// What the worker's own DevTools sessions set for its requests - extra
    /// headers, request rules, a user agent - each group owned by the
    /// session that set it (worker_inspection.Overrides; batch F3b). Its
    /// requests read it (`requestOverridesOfRealm`), on this thread only.
    devtools_overrides: html_core.window.host_overrides.HostOverrides = .{},
    /// A dedicated worker's tab - its owner Window's top-level traversable's
    /// id, or its owner worker's tab - which its DevTools sessions are of,
    /// and which a nested worker it starts takes. 0 for shared and service
    /// workers.
    devtools_tab: u64 = 0,
    /// A dedicated worker's frame: the navigable of the Window that made the
    /// first worker of its chain (DevTools' parentFrameId).
    devtools_frame: u64 = 0,

    /// The worker object that ran the worker - a dedicated worker's Worker,
    /// a shared worker's first SharedWorker - as its owner's tasks find it:
    /// an address and slab generation, never dereferenced on this thread. An
    /// error report carries them to the owner's loop (`sendErrorToParent`,
    /// `ThreadHost.reportStartFailure`), which checks the generation there.
    owner_worker: ?OwnerWorker = null,

    /// How deep this host has run script in the worker on the current stack.
    /// While it is above zero the worker's script may be running, and the
    /// realm must not be torn down under it.
    entered: u32 = 0,

    phase: Phase = .running,

    /// "In error reporting mode" for the global scope (HTML "report an
    /// exception"): an error reported while one is being reported goes no
    /// further.
    reporting_error: bool = false,

    /// The worker's own classic script is running ("run a worker"
    /// onComplete step 10), and whether it failed to PARSE: a script whose
    /// error to rethrow is non-null takes onComplete step 1 instead - a plain
    /// `error` at the worker object, nothing reported at the global scope,
    /// nothing run.
    running_own_script: bool = false,
    own_script_parse_failed: bool = false,

    /// A shared worker's: what its SharedWorkerGlobalScope was made with
    /// ("run a worker" steps 8 and 10). Null for a dedicated worker. OWNED.
    shared: ?SharedScope = null,

    /// A service worker's: which service worker its ServiceWorkerGlobalScope
    /// is, and its owner (Service Workers "Setup ServiceWorkerGlobalScope").
    /// Null for a dedicated or shared worker.
    service: ?ServiceScope = null,

    /// The global's map of setTimeout and setInterval IDs (HTML 8.6): its
    /// active timers, keyed by the id its script holds. Each global has its
    /// own, and clearTimeout(id) removes this global's entry and nothing in
    /// any other - it used to be one map for every worker on the thread, so a
    /// worker clearing an id it never armed cancelled another worker's timer.
    /// Its ids only grow, so every key is one it never saw: a
    /// runtime.native_timer.TimerIdMap keeps its tombstones from taking the
    /// free slots (as a std map, 299 of 300 rounds of a worker's churn left
    /// none, and every setTimeout walked the table) and gives back what a
    /// burst took (lane timerheap1, tests/html/workers/worker_timer_table_test.zig).
    /// Both happen only before an insert (setTimer's ensureUnusedCapacity):
    /// cancelWorkerTimers walks it with no insert, and a removal never
    /// moves an entry. Values are their own allocations.
    timers: runtime.native_timer.TimerIdMap(*WorkerTimerContext) = .empty,

    /// The next id this global's script is handed: greater than zero, and
    /// never one in `timers` (timer initialization step 2). Its own counter,
    /// not the timer manager's: an interval's manager id changes on every
    /// repeat, and the id script holds must not.
    next_timer_id: runtime.TimerId = 1,

    /// HTML 8.12: the global scope's map of animation frame callbacks - a
    /// DedicatedWorkerGlobalScope is its own target object - in the order
    /// they were requested. Each callback OWNED until it runs, is cancelled
    /// or the worker's tasks are discarded (`discardAnimationFrames`).
    animation_frame_callbacks: std.ArrayListUnmanaged(AnimationFrameCallback) = .empty,
    /// Its animation frame callback identifier: the last handle handed out.
    animation_frame_identifier: u32 = 0,
    /// The refresh moment (monotonic ns) of the last frame that ran, 0
    /// before the first: one frame per refresh at most.
    animation_frame_last_ns: i64 = 0,
    /// The timer manager's id of the next frame's task, armed only while
    /// callbacks wait.
    animation_frame_timer: ?runtime.TimerId = null,
    /// Whether the global scope is a "supported" AnimationFrameProvider
    /// (`ownerSupportsAnimationFrames`, for a dedicated worker).
    animation_frames_owner_supported: bool = false,

    /// The worker's module map (HTML "module map" of its settings object):
    /// keys owned, values a `*module_script.ModuleScript`, disposed with the
    /// realm.
    modules: std.StringHashMapUnmanaged(*anyopaque) = .empty,

    /// The classic scripts run in the realm - the worker's own and each
    /// importScripts() one - as the [[HostDefined]] an import() in them
    /// names: their base URLs. They live as long as the realm, since a
    /// function one defined can call import() at any time.
    classic_scripts: std.ArrayListUnmanaged(*module_script.ClassicScript) = .empty,

    /// The classic script every string timer handler runs as (one of
    /// `classic_scripts`), made on first use (`timerScript`).
    timer_script: ?*module_script.ClassicScript = null,

    /// The worker's module loader: its import()s' fetches - the module map's
    /// callback lists, HTML "fetch a single module script" steps 6-7 - and
    /// their graphs, on the worker's own event loop. Made by the first
    /// import(); destroyed at the realm's end while the realm and agent are
    /// there, before the module map's records (`disposeModules`), as a
    /// Document disposes its loader before its own. OWNED.
    module_loader: ?*module_script.AsyncModuleLoader = null,

    const Self = @This();

    /// This host's "report an exception", as the engine protocol takes it.
    fn reporter(self: *Self) engine.Reporter {
        return .{ .report = reportEngineException, .host = self };
    }

    const moduleEnvironment = WorkerModules.moduleEnvironment;
    const disposeModules = WorkerModules.disposeModules;
    const startImport = WorkerModules.startImport;
    const destroyModuleLoader = WorkerModules.destroyModuleLoader;

    /// Attach a per-worker `AgentCache` on this worker's thread when the
    /// Browser uses Crane's general heap pools (allocator-hardening design
    /// §3.7, §7 B.1, §10.2). Falls back to `fallback` when the Browser uses
    /// the host allocator or in standalone/test scopes.
    ///
    /// First the heap's cold point (GH #413, lane conc1 #413-4, [ruling
    /// conc1-79]): a Profile's heap writes its State and Instance buckets
    /// before this worker's realm needs them (runtime.heap.Engine.
    /// hostRealms; one load on a Browser's heap) - whatever the allocator,
    /// since Instance and State blocks come from the heap. Out of memory
    /// there, the worker does not start.
    fn attachWorkerCache(fallback: Allocator, browser_scope: ?*runtime.BrowserScope) !struct { allocator: Allocator, cache: ?*runtime.heap.AgentCache } {
        const scope = browser_scope orelse return .{ .allocator = fallback, .cache = null };
        if (scope.existingHeapEngine()) |heap_engine| try heap_engine.hostRealms();
        if (!scope.general or !scope.isGeneralAllocator(fallback)) return .{ .allocator = fallback, .cache = null };
        const eng = scope.existingHeapEngine() orelse return .{ .allocator = fallback, .cache = null };
        const cache = eng.attachAgent() catch return .{ .allocator = fallback, .cache = null };
        return .{ .allocator = cache.allocator(), .cache = cache };
    }

    fn detachWorkerCache(browser_scope: ?*runtime.BrowserScope, agent_cache: ?*runtime.heap.AgentCache) void {
        const cache = agent_cache orelse return;
        const scope = browser_scope orelse return;
        const eng = scope.existingHeapEngine() orelse return;
        eng.detachAgent(cache);
    }

    /// A DEDICATED worker's host, made on the worker's own thread by its
    /// start step (`ThreadHost.start`): "run a worker" step 4, obtain a
    /// dedicated worker agent - [[CanBlock]] true - with this host's hooks.
    /// Its end takes down what the engine keeps for it - its realms among
    /// it - and nothing of another agent's. The agent is published through the link -
    /// from then on the owner can abort script in it - and is the thread's:
    /// WorkerThread destroys it after the realm's end, then this host is
    /// freed (`free`). `thread_host.host` is set before anything can fail,
    /// so a host half made is freed the same way. Whether the worker still
    /// runs: false when it was terminated before its agent existed.
    fn initOnThread(fallback_allocator: Allocator, thread_host: *ThreadHost, thread: *WorkerThread) !bool {
        const start = &thread_host.start;
        const attached = try attachWorkerCache(fallback_allocator, start.browser_scope);
        const allocator = attached.allocator;
        const self = allocator.create(Self) catch |err| {
            detachWorkerCache(start.browser_scope, attached.cache);
            return err;
        };
        self.* = .{
            .agent = undefined,
            .agent_host = html_core.agent_host.AgentHost.init(allocator),
            .script_url = "",
            .worker_type = start.worker_type,
            .module_fetch_options = start.module_fetch_options,
            .policy_container = fetch_mod.internal.PolicyContainer.init(allocator),
            .timer = thread.loop.timerInterface(),
            .event_loop = thread.loop.eventLoop(),
            .browser_scope = start.browser_scope,
            .task_sink = thread.loop.sink,
            .allocator = allocator,
            .agent_cache = attached.cache,
            .link = thread.link,
            .owner_worker = start.owner_worker,
            .cookie_jar = start.cookie_jar,
            .time_origin_ns = start.time_origin_ns,
            .owner_is_secure_context = start.owner_is_secure_context,
            .owner_prohibits_mixed_security_contexts = start.owner_prohibits_mixed_security_contexts,
            .cross_origin_isolated = start.cross_origin_isolated,
            .agent_cluster_cross_origin_isolated = start.agent_cluster_cross_origin_isolated,
            .animation_frames_owner_supported = start.owner_supports_animation_frames,
        };
        // Taken, not copied: the start's allocator is this one, and a move
        // has no failure to unwind.
        self.top_level_site = start.top_level_site;
        start.top_level_site = null;
        self.top_level_origin = start.top_level_origin;
        start.top_level_origin = null;
        self.storage_top_level_site = start.storage_top_level_site;
        self.storage_top_level_nonce = start.storage_top_level_nonce;
        self.origin_nonce = start.origin_nonce;
        start.storage_top_level_site = null;
        self.has_cross_site_ancestor = start.has_cross_site_ancestor;
        self.user_agent_override = start.user_agent_override;
        start.user_agent_override = .{};
        // "Obtain a worker/worklet agent" step 3: a dedicated worker's agent
        // is in its owner's agent cluster, which a WebAssembly.Module it
        // serializes is bound to and one it receives is checked against
        // (html.agent_clusters.agentClusterOf).
        self.agent_host.agent_cluster = start.agent_cluster;
        // And its cross-origin isolation mode, which a dedicated worker this
        // one starts takes as its own (html.agent_clusters.
        // crossOriginIsolationMode).
        self.agent_host.agent_cluster_cross_origin_isolated = start.agent_cluster_cross_origin_isolated;
        thread_host.host = self;
        // The agent's host and host state: this worker's AgentHost.
        const agent = try engine.createAgent(@import("dom").agent_hosts.agentOptions(&self.agent_host, .{
            .can_block = true,
            .from_snapshot = false,
            .hooks = &worker_hooks,
            .allocator = allocator,
            // A collected node's teardown is queued here, for the worker's
            // loop to run between tasks (runtime.gc.DeferredTeardown).
            .deferred_teardown = &self.agent_host.deferred_teardown,
            .engine_task_sink = thread.loop.sink,
            // The Browser's memory limit for its agents (GH #418).
            .memory_limit = workerMemoryLimit(start.browser_scope),
        }));
        self.agent = agent;
        thread.loop.agent = agent;
        thread.loop.deferred_teardown = &self.agent_host.deferred_teardown;
        // The worker agent's fetches, which its loop pumps.
        thread.loop.fetches = &self.agent_host.fetches;
        // Its suspension's reports, on its own thread (GitHub #632, #633).
        self.installSuspensionHooks(thread);
        const runs = thread.link.publishAgent(agent);
        self.script_url = try allocator.dupe(u8, start.script_url);
        self.name = try allocator.dupe(u8, start.name);
        // A shared worker's constructor key, type and credentials. Taken.
        self.shared = start.shared;
        start.shared = null;
        // "Run a worker" onComplete: the global scope's policy container,
        // chosen when the script was fetched. Taken.
        if (start.policy_container) |container| {
            self.setPolicyContainer(container);
            start.policy_container = null;
        }
        return runs;
    }

    /// What the worker's loop tells this host of its suspension (HTML "run
    /// a worker" step 8: a dedicated worker whose owner Document the
    /// back/forward cache keeps, a shared worker none of whose owners is
    /// fully active), on the worker's own thread between tasks
    /// (WorkerEventLoop.parkWhileSuspended). A service worker is never
    /// suspended; its host installs none.
    fn installSuspensionHooks(self: *Self, thread: *WorkerThread) void {
        self.worker_registry = thread.registry;
        thread.loop.suspension = .{ .context = self, .changed = suspensionChanged, .hold_limit = holdLimitReached };
    }

    /// The worker parked for its suspension (`suspended`), or was resumed:
    /// its realm's service worker client hears it (dom.service_worker_clients
    /// `workerSuspended`) - a shared worker's is kept from its park to its
    /// resumption (GitHub #632, [ruling bfw2-2]).
    ///
    /// Reported from here, not from the step that suspends the worker: that
    /// step runs under the worker registry's lock (WorkerRegistry.
    /// markSubtree) or the shared worker manager's, and the service worker
    /// manager takes the worker registry's lock under its own (its job
    /// thread's start: Manager.jobLink -> startJobThread ->
    /// WorkerRegistry.register), so telling it there would take the two
    /// locks in the other order. Here no lock is held. And here is where
    /// the suspension takes effect: a worker still running a script when it
    /// was suspended uses its registration until that script ends.
    fn suspensionChanged(context: *anyopaque, suspended: bool) void {
        const self: *Self = @ptrCast(@alignCast(context));
        const realm = self.realm orelse return;
        @import("dom").service_worker_clients.workerSuspended(realm, suspended);
    }

    /// What the suspended worker holds passed its hold budget (runtime.
    /// task_sink `hold_budget_bytes`, GitHub #633, [ruling bfw2-3]): the
    /// pages that keep it suspended are evicted, saying "masked"
    /// (`evictOwnerPages`). Its loop asks once per suspension; a page that
    /// cannot be doomed now (it is being restored) resumes the worker, which
    /// starts its budget again.
    fn holdLimitReached(context: *anyopaque) void {
        const self: *Self = @ptrCast(@alignCast(context));
        const registry = self.worker_registry orelse return;
        const scope = self.browser_scope orelse return;
        if (evictOwnerPages(registry, scope, self.link, .masked)) {
            log.debug("a suspended worker held more than its budget: its pages are evicted", .{});
        }
    }

    /// A SERVICE worker's host, made on its own thread by its start step
    /// (`ServiceThreadHost.startSteps`): Setup ServiceWorkerGlobalScope step
    /// 8, "obtain a service worker agent" - an agent of its own, [[CanBlock]]
    /// false, in an agent cluster of its own - with this host's hooks,
    /// published through the link, destroyed by WorkerThread after the
    /// realm's end. Whether the worker still runs.
    fn initServiceOnThread(fallback_allocator: Allocator, thread_host: *ServiceThreadHost, thread: *WorkerThread) !bool {
        const start = &thread_host.start;
        const attached = try attachWorkerCache(fallback_allocator, start.browser_scope);
        const allocator = attached.allocator;
        const self = allocator.create(Self) catch |err| {
            detachWorkerCache(start.browser_scope, attached.cache);
            return err;
        };
        self.* = .{
            .agent = undefined,
            .agent_host = html_core.agent_host.AgentHost.init(allocator),
            .script_url = "",
            .worker_type = start.worker_type,
            .policy_container = fetch_mod.internal.PolicyContainer.init(allocator),
            .timer = thread.loop.timerInterface(),
            .event_loop = thread.loop.eventLoop(),
            .browser_scope = start.browser_scope,
            .task_sink = thread.loop.sink,
            .allocator = allocator,
            .agent_cache = attached.cache,
            .link = thread.link,
            .cookie_jar = start.cookie_jar,
            .time_origin_ns = start.time_origin_ns,
            // HTML 8.1.3.5 step 1.2 asks owner set[0], and a service worker
            // has none: Service Workers 6.1 runs every service worker in a
            // secure context (Start Register step 4 refused a script URL that
            // is not potentially trustworthy), as Blink starts each one. Its
            // realm's [SecureContext] exposure and isSecureContext still read
            // its own URL through secure_context.ofWorker.
            .owner_is_secure_context = true,
            .service = start.service,
            // Service Workers "Run Service Worker" leaves the environment's
            // top-level origin implementation-defined. A service worker's
            // storage key is its registration's (lane sw1-b11; Chromium: a
            // version's storage key is its registration's), so its top-level
            // site is that key's: it keys every request its global makes - the
            // HTTP cache's partition (Fetch 2.7-2.8), the preflight cache's
            // and authentication entries' - as Chromium keys a service worker
            // by its storage key's top-level site. (Before, lane httpcache1's
            // G7: the site of the worker's own origin, unpartitioned.) A
            // start that names no site: its own origin's. Null for an opaque
            // site, an origin with no site, or no memory: its requests then
            // share nothing.
            .top_level_site = site: {
                if (start.top_level_site) |named| {
                    if (std.mem.eql(u8, named, "null")) break :site null;
                    break :site allocator.dupe(u8, named) catch null;
                }
                const origin = fetch_mod.internal.origins.serializedOriginOf(allocator, start.script_url) catch break :site null;
                defer allocator.free(origin);
                break :site agent_clusters.siteOf(allocator, origin) catch null;
            },
            // Its storage key's partition (WorkerGlobalScope's settings):
            // the registration's top-level site and cross-site-ancestor bit.
            .storage_top_level_site = if (start.top_level_site) |named| allocator.dupe(u8, named) catch null else null,
            .has_cross_site_ancestor = start.has_cross_site_ancestor,
            // Its agent cluster's mode ("concrete" when its embedder policy
            // allows: serviceWorkerAgentClusterIsolated) and so its global
            // scope's capability, as "run a worker" step 7 gives a worker's:
            // a service worker has no owner and no permissions policy to
            // take it away (steps 8-9).
            .agent_cluster_cross_origin_isolated = serviceWorkerAgentClusterIsolated(start),
            .cross_origin_isolated = serviceWorkerAgentClusterIsolated(start),
        };
        self.agent_host.agent_cluster_cross_origin_isolated = self.agent_cluster_cross_origin_isolated;
        thread_host.host = self;
        // The agent's host and host state: this worker's AgentHost.
        const agent = try engine.createAgent(@import("dom").agent_hosts.agentOptions(&self.agent_host, .{
            .can_block = false,
            .from_snapshot = false,
            .hooks = &worker_hooks,
            .allocator = allocator,
            .deferred_teardown = &self.agent_host.deferred_teardown,
            .engine_task_sink = thread.loop.sink,
            .memory_limit = workerMemoryLimit(start.browser_scope),
        }));
        self.agent = agent;
        thread.loop.agent = agent;
        thread.loop.deferred_teardown = &self.agent_host.deferred_teardown;
        thread.loop.fetches = &self.agent_host.fetches;
        const runs = thread.link.publishAgent(agent);
        self.script_url = try allocator.dupe(u8, start.script_url);
        self.name = try allocator.dupe(u8, "");
        // Setup step 8.5: the script resource's policy container. Taken.
        if (start.policy_container) |container| {
            self.setPolicyContainer(container);
            start.policy_container = null;
        }
        return runs;
    }

    /// Whether the worker runs tasks: not once its closing flag is set -
    /// close() in its script, or "terminate a worker" from another thread
    /// (its owner, its owner set emptying, the Browser's end).
    pub fn runsTasks(self: *const Self) bool {
        if (self.phase != .running) return false;
        return self.link.runsTasks();
    }

    /// Run `steps` as a task of the worker's realm - its agent entered, and
    /// the task ended the worker's way (`endTaskOfRealm`) - counting the
    /// entry.
    fn runTask(self: *Self, steps: runtime.RealmSteps, data: ?*anyopaque) void {
        const realm = self.realm orelse return;
        self.entered += 1;
        defer self.entered -= 1;
        engine.runTaskInRealm(realm, steps, data) catch {};
    }

    /// The end of a task that ran script in this worker: a microtask
    /// checkpoint. (The worker's own loop runs the engine's posted tasks
    /// every turn.) Call with the agent entered.
    fn endTask(self: *Self) void {
        if (self.realm != null) engine.performMicrotaskCheckpoint(self.agent) catch {};
    }

    // ------------------------------------------------------------------
    // Animation frames (HTML 8.12)
    // ------------------------------------------------------------------

    /// Whether this global scope is a supported AnimationFrameProvider: a
    /// dedicated worker's whose owner set has a Document, or a supported
    /// dedicated worker global scope.
    fn supportsAnimationFrames(self: *const Self) bool {
        return self.animation_frames_owner_supported and self.shared == null and self.service == null;
    }

    /// requestAnimationFrame(callback), taking `callback`.
    fn requestAnimationFrame(self: *Self, callback: engine.CallbackFunction) error{ NotSupportedError, OutOfMemory }!u32 {
        // 1. "If this is not supported, then throw a "NotSupportedError"
        // DOMException."
        if (!self.supportsAnimationFrames()) {
            callback.release();
            return error.NotSupportedError;
        }
        // 2-3. Increment target's animation frame callback identifier by
        // one, and let handle be the result (an unsigned long).
        self.animation_frame_identifier +%= 1;
        const handle = self.animation_frame_identifier;
        // A closing worker runs no further task (its tasks are discarded):
        // the callback could never run.
        if (!self.runsTasks()) {
            callback.release();
            return handle;
        }
        // 4-5. Set callbacks[handle] to callback.
        self.animation_frame_callbacks.append(self.allocator, .{ .handle = handle, .callback = callback }) catch {
            callback.release();
            return error.OutOfMemory;
        };
        self.armAnimationFrame();
        // 6. Return handle.
        return handle;
    }

    /// cancelAnimationFrame(handle).
    fn cancelAnimationFrame(self: *Self, handle: u32) error{NotSupportedError}!void {
        // 1. "If this is not supported, then throw a "NotSupportedError"
        // DOMException."
        if (!self.supportsAnimationFrames()) return error.NotSupportedError;
        // 2-3. Remove callbacks[handle].
        const index = self.animationFrameIndex(handle) orelse return;
        const entry = self.animation_frame_callbacks.orderedRemove(index);
        entry.callback.release();
    }

    fn animationFrameIndex(self: *const Self, handle: u32) ?usize {
        for (self.animation_frame_callbacks.items, 0..) |entry, i| {
            if (entry.handle == handle) return i;
        }
        return null;
    }

    /// The next frame's timer, unless one is armed: due at the first refresh
    /// moment after the last frame's, and not before now.
    fn armAnimationFrame(self: *Self) void {
        if (self.animation_frame_timer != null) return;
        const timer = self.timer orelse return;
        const now = monotonicNs();
        const due = update_the_rendering.nextRefreshAtOrAfter(self.refreshOrigin(), self.refreshInterval(), @max(now, self.animation_frame_last_ns + 1));
        const wait_ns = due - now;
        const wait_ms: u64 = if (wait_ns <= 0) 0 else @intCast(std.math.divCeil(i64, wait_ns, std.time.ns_per_ms) catch unreachable);
        const id = timer.setTimeout(wait_ms, animationFrameTrampoline, self);
        if (id != 0) self.animation_frame_timer = id;
    }

    /// The refresh grid's origin: the worker's time origin, or the
    /// monotonic clock's own (0) when it records none - any fixed origin.
    fn refreshOrigin(self: *const Self) i64 {
        return self.time_origin_ns orelse 0;
    }

    /// The display's refresh interval (ns), from the owner Browser's
    /// platform when the worker's realm reaches one (any thread).
    fn refreshInterval(self: *const Self) i64 {
        const realm = self.realm orelse return update_the_rendering.default_refresh_interval_ns;
        const browser = @import("platform_state.zig").of(realm) orelse return update_the_rendering.default_refresh_interval_ns;
        const interval = @import("platform").displayRefreshInterval(browser, 0);
        if (interval == 0 or interval > std.math.maxInt(i32)) return update_the_rendering.default_refresh_interval_ns;
        return @intCast(interval);
    }

    /// The worker's tasks are discarded (close() step 1, "terminate a
    /// worker", the realm's end): the frame's timer is cancelled, and every
    /// callback still in the map is released, never run.
    fn discardAnimationFrames(self: *Self) void {
        if (self.animation_frame_timer) |id| {
            if (self.timer) |timer| _ = timer.clearTimeout(id);
            self.animation_frame_timer = null;
        }
        for (self.animation_frame_callbacks.items) |entry| entry.callback.release();
        self.animation_frame_callbacks.clearAndFree(self.allocator);
    }

    /// HR-Time's current high resolution time given the global scope - what
    /// its performance.now() answers: the coarsened time since its time
    /// origin, in milliseconds. 0 when the global scope has none.
    fn currentHighResolutionTime(self: *const Self) f64 {
        const global_scope = self.global_scope orelse return 0;
        const performance = interfaces.WorkerGlobalScope.get_performance(global_scope) catch return 0;
        return interfaces.Performance.call_now(performance) catch 0;
    }

    // ------------------------------------------------------------------
    // A shared worker's connections
    // ------------------------------------------------------------------

    /// A new inside port on `end` - a MessagePort of this worker's realm,
    /// entangled with its SharedWorker's outside port - and `connect` fired
    /// at the global scope carrying it: the shared worker manager's steps
    /// 5.5-5.7, and "run a worker" onComplete steps 3, 5 and 13. A task of
    /// the worker's own loop (`Connect`), so a closing worker discards it.
    /// Takes `end`.
    fn connectInsidePort(self: *Self, end: *anyopaque) void {
        if (!self.runsTasks() or self.realm == null) return message_ports.discard(end);
        var task: ConnectEvent = .{ .host = self, .end = end };
        self.runTask(ConnectEvent.steps, &task);
        // The task did not run (its realm could not be entered).
        if (task.end) |left| message_ports.discard(left);
    }

    const ConnectEvent = struct {
        host: *Self,
        /// Null once a port took it.
        end: ?*anyopaque,

        /// Fire `connect` at the global scope, using MessageEvent, with data
        /// the empty string and ports and source the new inside port.
        fn steps(data: ?*anyopaque) void {
            const self: *ConnectEvent = @ptrCast(@alignCast(data orelse return));
            const realm = self.host.realm orelse return;
            const global_scope = self.host.global_scope orelse return;
            const end = self.end orelse return;
            self.end = null;
            // A new MessagePort in the inside settings' realm on the end
            // (it takes the end whatever happens).
            const port = message_ports.receive(realm, end) catch return;
            const ports = [_]*runtime.Instance{port};
            const init_dict = dictionaries.MessageEventInit{
                .base = .{},
                .data = runtime.JSValue.fromStringRef(""),
                .ports = &ports,
                .source = .{ .message_port = port },
            };
            const event = interfaces.MessageEvent.call_constructor(
                realm,
                runtime.DOMString.initInterned("connect"),
                webidl.Opt(dictionaries.MessageEventInit).passed(init_dict),
            ) catch return;
            const generation = runtime.SlabAllocator.generationOf(event);
            _ = fire_event.dispatchTrusted(global_scope, event) catch {};
            event.releaseIfUnwrapped(generation);
        }
    };

    // ------------------------------------------------------------------
    // The end of a worker
    // ------------------------------------------------------------------

    /// WorkerGlobalScope close(), from the worker's own script: 1. discard
    /// the tasks queued for the worker's agent, 2. set the closing flag. The
    /// task that called it runs to its end, and what it posts is delivered
    /// (workers/interfaces/WorkerGlobalScope/close/sending-messages); then
    /// the realm goes, at its thread's end, once its loop sees the flag.
    fn closeFromScript(self: *Self) void {
        if (self.phase != .running) return;
        self.phase = .closing;
        cancelWorkerTimers(self);
        self.discardAnimationFrames();
        // The loop runs no further task; its end discards them.
        _ = self.link.requestClose();
    }

    /// The realm's end, on the worker's thread once its loop has stopped
    /// (WorkerThread step c, `ThreadHost.endRealm`): what "run a worker" does
    /// once the event loop exits - clear the active timers, disentangle the
    /// ports - and the engine's end of the realm (`destroyWorkerRealm`).
    /// Nothing runs in the realm again.
    fn teardownRealm(self: *Self) void {
        self.phase = .realm_gone;
        // From the start of the realm's end, no fetch of it reports anything
        // more: the global it would report to is going (Resource Timing marks
        // entries for the global; Blink prevents a loader's notifications
        // when the context is destroyed - FetchManager::ContextDestroyed,
        // Loader::Dispose - before it disposes the global scope). Muted only
        // at the sweep after the realm's end (its `retire`), a body the
        // realm's objects held ended its fetch in their teardown and
        // reported timing to a global scope already freed. Muted, not
        // terminated: the fetch group is terminated in that sweep, as
        // before - terminated now, with its readers alive, a body's failure
        // reaches them, and a closing worker's loop runs the drop steps of
        // the tasks they queue at once, inside the failure
        // (AgentFetches.stopReporting).
        self.agent_host.fetches.stopReporting();
        self.forgetRealm();
        cancelWorkerTimers(self);
        self.discardAnimationFrames();
        // "Run a worker" step 17: disentangle the worker's ports - its
        // implicit port first. Its Worker object's outside port is no longer
        // entangled; what the worker was sent and never ran goes with it.
        if (self.inside_end) |end| end.discard();
        self.inside_end = null;

        const realm = self.realm orelse return;
        // The module loader's import()s are finished now, while the realm and
        // its agent are there to finish them in - every graph canceled, its
        // import finished, every fetch detached - before the records they
        // name.
        self.destroyModuleLoader();
        // The module map goes with the settings object: its records are
        // engine handles of this agent.
        self.disposeModules();
        // So do the rejected promises tracked for its globals (the worker's
        // global scope, and any ShadowRealm's in it), and the notifications
        // queued for them: Globals of this agent, on its host.
        rejected_promises.releaseAgent(self.agent);
        // The unloading document cleanup steps other specifications define,
        // run for the worker's realm as Blink runs them for every execution
        // context that ends (the File API's: the blob URL entries the worker
        // made leave the store - "This needs a similar hook when a worker is
        // unloaded"). Those for workers only: a document-only step - the
        // Fullscreen one - reads the window agent's state, and this is the
        // worker's thread (lane crash1).
        @import("dom").unloading_cleanup.runWorkerEnd(realm);
        self.realm = null;
        // The realm's per-context data - the callbacks its script registered,
        // its wrapper cache and every Instance in it, the global scope last -
        // goes with it; the realm is retired, so anything holding it across
        // turns (a fetch) reads it as gone.
        self.global_scope = null;
        engine.destroyWorkerRealm(realm, sweepFetches, &self.agent_host.fetches);
        // Nothing can call import() in the realm any more.
        self.freeClassicScripts();
    }

    /// Fetches still in flight for the realm release their promises, while the
    /// agent those belong to is alive: the worker agent's, on its host.
    fn sweepFetches(data: ?*anyopaque) void {
        const fetches: *fetch_mod.algorithms.AgentFetches = @ptrCast(@alignCast(data orelse return));
        _ = fetches.sweep();
    }

    /// This host's memory, from its thread's last step (`ThreadHost.free`),
    /// after its realm's end and its agent's - so nothing here may reach the
    /// engine: the realm's end left no timer, import or module behind.
    fn free(self: *Self) void {
        const browser_scope = self.browser_scope;
        const agent_cache = self.agent_cache;
        std.debug.assert(self.timers.count() == 0);
        self.timers.deinit(self.allocator);
        std.debug.assert(self.animation_frame_callbacks.items.len == 0);
        self.animation_frame_callbacks.deinit(self.allocator);
        if (self.shared) |*shared| shared.deinit(self.allocator);
        std.debug.assert(self.module_loader == null);
        std.debug.assert(self.modules.count() == 0);
        self.modules.deinit(self.allocator);
        self.freeClassicScripts();
        if (self.inside_end) |end| end.discard();
        self.inside_end = null;
        self.policy_container.deinit();
        self.agent_host.deinit();
        if (self.top_level_site) |site| self.allocator.free(site);
        if (self.top_level_origin) |origin| self.allocator.free(origin);
        if (self.storage_top_level_site) |site| self.allocator.free(site);
        self.user_agent_override.deinit(self.allocator);
        // After the loop's end: nothing runs its inspector channel any more.
        if (self.inspection) |relay| relay.release();
        self.inspection = null;
        self.devtools_overrides.deinit(self.allocator);
        self.allocator.free(self.script_url);
        self.allocator.free(self.name);
        self.allocator.destroy(self);
        // Flush and detach this worker's AgentCache after all worker-owned
        // allocations (including `self`) have been freed on this thread.
        detachWorkerCache(browser_scope, agent_cache);
    }

    /// Give the worker global scope `container` (taken), replacing its new
    /// one: HTML "initialize a worker global scope's policy container", done
    /// by "run a worker" before the script runs.
    pub fn setPolicyContainer(self: *Self, container: fetch_mod.internal.PolicyContainer) void {
        self.policy_container.deinit();
        self.policy_container = container;
    }

    // ------------------------------------------------------------------
    // The global scope
    // ------------------------------------------------------------------

    /// On the worker's thread, as it starts: its DevTools relay, when
    /// DevTools is installed on its Browser (worker_inspection.Slot) - its
    /// target made - and the loop runs the relay's inspector channel from
    /// now on.
    fn openInspection(self: *Self, thread: *WorkerThread, opening: worker_inspection.Opening) void {
        var with_record = opening;
        with_record.overrides = .{ .record = &self.devtools_overrides, .allocator = self.allocator };
        with_record.fetches = &self.agent_host.fetches;
        const relay = worker_inspection.Slot.open(self.browser_scope, with_record) orelse return;
        self.inspection = relay;
        thread.loop.inspector = relay.channel();
    }

    /// On the worker's thread, its script about to run: DevTools hears it,
    /// and when a session asked to wait for the debugger the loop runs only
    /// the inspector channel until it is let go (WorkerEventLoop.
    /// waitForDebugger). Whether the worker still runs - false when it was
    /// terminated meanwhile: its script must not run.
    fn waitForDebuggerIfHeld(self: *Self, thread: *WorkerThread) bool {
        const relay = self.inspection orelse return true;
        if (!relay.starting(self.script_url)) return true;
        return thread.loop.waitForDebugger(relay);
    }

    /// On the worker's thread: its main script has been evaluated - its
    /// DevTools sessions hear it (Inspector.workerScriptLoaded: "when main
    /// worker script and any imported scripts have been evaluated").
    fn scriptEvaluated(self: *Self) void {
        const relay = self.inspection orelse return;
        relay.loaded();
    }

    /// On the worker's thread, its closing flag set, before its realm ends:
    /// DevTools hears of the end - its sessions detach - and the inspector
    /// channel closes. The relay is let go at the host's end.
    fn endInspection(self: *Self, thread: *WorkerThread) void {
        const relay = self.inspection orelse return;
        thread.loop.inspector = null;
        relay.ending();
    }

    /// "Run a worker" steps 5-9: the realm - a new realm in the worker's agent
    /// whose global object is a new DedicatedWorkerGlobalScope, with its
    /// settings (URL, type, name) recorded before the global scope is made.
    /// This host puts nothing of its own on the global.
    ///
    /// The global object's members come from the generated bindings: the
    /// DedicatedWorkerGlobalScope Instance behind it, and the interfaces on
    /// its prototype chain - WorkerGlobalScope's, which include every
    /// WindowOrWorkerGlobalScope member, and EventTarget's. postMessage and
    /// importScripts are the bound operations (DedicatedWorkerGlobalScope,
    /// WorkerGlobalScope), which reach this host; so are the timers
    /// (WindowOrWorkerGlobalScope's, through dom.global_settings).
    pub fn setupWorkerGlobalScope(self: *Self) !void {
        const made = try engine.createWorkerRealm(self.agent, &.{
            .url = self.script_url,
            // "Run a worker" step 5: a SharedWorkerGlobalScope when `is
            // shared`; Setup ServiceWorkerGlobalScope step 8.1: a
            // ServiceWorkerGlobalScope for a service worker.
            .global = if (self.service != null) .service else if (self.shared != null) .shared else .dedicated,
            .timer = self.timer,
            // The worker's own loop, which host algorithms queue their tasks
            // on.
            .event_loop = self.event_loop,
            .end_of_task = endTaskOfRealm,
            .on_realm = recordRealm,
            .data = self,
            .allocator = self.allocator,
            // HTML 8.1.3.5 for [SecureContext] exposure (WebIDL 3.3.13): the
            // owner's answer and the worker's own URL, as WorkerGlobalScope's
            // isSecureContext answers it. Out of memory: not secure.
            .secure_context = @import("secure_context.zig").ofWorker(self.allocator, self.script_url, self.owner_is_secure_context) catch false,
            // HTML "create a new realm" step 5: the worker's agent cluster's
            // cross-origin isolation mode, decided on its owner's thread.
            .agent_cluster_cross_origin_isolated = self.agent_cluster_cross_origin_isolated,
        });
        self.global_scope = made.global_scope;

        // Nothing more: every member of the global comes from the bindings.
        // HTML § 8.6: the timers are WindowOrWorkerGlobalScope's bound
        // operations on WorkerGlobalScope.prototype, which the global
        // inherits (WebIDL 3.7.3: a mixin's members are its includer's
        // prototype's); they reach this host's timer initialization steps
        // through dom.global_settings (`setTimerOf`, `clearTimerOf`).
        // `performance` is the global scope's own Performance (the
        // WindowOrWorkerGlobalScope member, through WorkerGlobalScope's
        // settings), its time origin `time_origin_ns`. The console is the
        // realm's own console namespace ([Exposed=*], registered with every
        // namespace when the realm was made), whose output goes where a
        // window's does - the Browser's developer console when its host
        // shows one, else stderr. (A script here replaced it with an object
        // of no-op functions: a worker's console output went nowhere, and
        // the namespace's own checks failed in workers.) No browser defines
        // `GLOBAL` or `done` on a worker's global, and neither does this
        // host (GitHub #146): `wpt serve` defines `self.GLOBAL` in every
        // wrapper it generates (tools/serve/serve.py), and testharness.js
        // defines `done`.
    }

    /// `createWorkerRealm`'s `on_realm`: the realm exists, and its global
    /// scope - which reads this worker's settings as it is made
    /// (`scopeSettings`) - does not yet.
    fn recordRealm(data: ?*anyopaque, realm: runtime.Context) void {
        const self: *Self = @ptrCast(@alignCast(data orelse return));
        self.realm = realm;
        realm.browser_scope = self.browser_scope;
        realm.task_sink = self.task_sink;
        realm.worker_host = self;
        installRealmHooks(realm);
    }

    /// The realm's end has begun: from here on no lookup by realm finds this
    /// host (`forScope`) - its hooks, scopeSettings and the module
    /// evaluation's reaction see a realm no worker runs any more.
    fn forgetRealm(self: *Self) void {
        const realm = self.realm orelse return;
        if (realm.worker_host == @as(?*anyopaque, self)) realm.worker_host = null;
    }

    // ------------------------------------------------------------------
    // Running script
    // ------------------------------------------------------------------

    /// "Run a classic script" for the worker, with this host's "report an
    /// exception", then "clean up after running script". The script - its
    /// base URL, `url` - is what an import() in it resolves against, for as
    /// long as the realm lives.
    fn runScript(self: *Self, source: []const u8, url: []const u8, checkpoint_after: bool) !void {
        const realm = self.realm orelse return error.NoRealm;
        const script = try self.classicScript(url);
        self.entered += 1;
        defer self.entered -= 1;
        try engine.runClassicScript(realm, .{ .utf8 = source }, url, script, self.reporter());
        if (!checkpoint_after) return;
        try engine.performMicrotaskCheckpoint(self.agent);
    }

    /// A classic script whose base URL is `url` (copied), kept until the
    /// realm's end.
    fn classicScript(self: *Self, url: []const u8) !*module_script.ClassicScript {
        const script = try self.allocator.create(module_script.ClassicScript);
        errdefer self.allocator.destroy(script);
        const base_url = try self.allocator.dupe(u8, url);
        errdefer self.allocator.free(base_url);
        script.* = .{ .base_url = base_url };
        try self.classic_scripts.append(self.allocator, script);
        return script;
    }

    fn freeClassicScripts(self: *Self) void {
        for (self.classic_scripts.items) |script| {
            self.allocator.free(script.base_url);
            self.allocator.destroy(script);
        }
        self.classic_scripts.deinit(self.allocator);
        self.classic_scripts = .empty;
        self.timer_script = null;
    }

    /// "Run a worker" onComplete step 10 for a classic worker: run the
    /// classic script `source` - the worker's own, its base URL the worker's
    /// URL - then "clean up after running script" (a microtask checkpoint).
    pub fn executeScript(self: *Self, source: []const u8) !void {
        // A worker whose closing flag is set runs no further task.
        if (!self.runsTasks()) return error.WorkerClosed;

        self.running_own_script = true;
        defer self.running_own_script = false;
        try self.runScript(source, self.script_url, true);
    }

    /// "Run a worker" for a module worker, from "obtain script" on: fetch a
    /// module worker script graph - the root's response (`source`, fetched
    /// from `url`) already in hand, its URL the worker's - and onComplete:
    /// "If script is null or if script's error to rethrow is non-null", the
    /// worker fails - false, and the caller queues `error` at the worker
    /// object; otherwise "run the module script script", then the incoming
    /// messages, as a classic worker's script does.
    ///
    /// Spec: https://html.spec.whatwg.org/multipage/workers.html#run-a-worker
    pub fn executeModuleScript(self: *Self, url: []const u8, source: []const u8) bool {
        if (!module_script.supported) return false;
        if (!self.runsTasks()) return false;

        var env = self.moduleEnvironment() orelse return false;
        if (self.service == null) {
            // HTML "fetch a worklet/module worker script graph" step 1:
            // credentials belong to the root script and its descendants.
            env.fetch_options.credentials_mode = switch (self.module_fetch_options.credentials) {
                .omit => .omit,
                .same_origin => .same_origin,
                .include => .include,
            };
            env.fetch_options.referrer_policy = self.module_fetch_options.response_referrer_policy;
            env.static_referrer_policy = self.module_fetch_options.static_referrer_policy;
            env.script_destination = if (self.shared != null) .sharedworker else .worker;
            // Intentional browser majority: Firefox and WebKit use the
            // worker's own origin/CSP client for static descendants, while
            // Chromium follows the older outside-settings spec. Keep this
            // realm's reporters too; no creating-thread pointer is needed.
            // https://github.com/whatwg/html/issues/9571
            // Firefox: https://bugzilla.mozilla.org/show_bug.cgi?id=1841363#c3
            // WebKit: https://github.com/whatwg/html/issues/9571#issuecomment-1717229344
        }
        const graph = module_script.moduleWorkerScriptGraph(&env, url, self.script_url, source) orelse return false;
        if (graph.error_to_rethrow != null) return false;

        const evaluated = self.runModuleScript(&env, graph);
        // Service Workers "Run Service Worker" step 9.5: a module script
        // whose evaluation promise is rejected sets the start status to that
        // throw completion, so the worker does not start and its
        // registration's job rejects (as a classic script that throws). It
        // started: register() resolved for a module service worker that
        // throws at its top level (service-workers/service-worker/
        // registration-script-module.https.html 'uncaught exception' and
        // 'undefined error' cases; Chrome 157, Firefox 160 and Safari 27.2
        // pass). Other workers run on after reporting it.
        return evaluated or self.service == null;
    }

    /// HTML "run a module script" for the worker: evaluate between "prepare
    /// to run script" and "clean up after running script"; "upon rejection
    /// of evaluationPromise with reason, report an exception given by
    /// reason" for the worker's global scope.
    ///
    /// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#run-a-module-script
    /// "Upon rejection" is a reaction: even for a graph whose evaluation
    /// promise is already rejected, the report is a microtask queued after
    /// the ones the evaluation queued, and runs in step 9's checkpoint
    /// (microtasks/evaluation-order-1-throw-static-import: "body",
    /// "microtask", then "global-error").
    /// False when the evaluation promise was settled with a rejection
    /// (an error to rethrow, or a synchronous throw).
    fn runModuleScript(self: *Self, env: *const module_script.Environment, script: *module_script.ModuleScript) bool {
        const realm = self.realm orelse return false;
        self.entered += 1;
        defer self.entered -= 1;
        // Step 5: prepare to run script.
        const scope = engine.prepareToRunScript(realm) catch return false;
        // Step 9: clean up after running script - the microtask checkpoint.
        defer engine.cleanUpAfterRunningScript(scope);
        switch (module_script.run(env, script)) {
            .ok => return true,
            // Steps 6-7 settled the evaluation promise with a rejection (an
            // error to rethrow, or a synchronous throw): step 8's reaction.
            .report => |exception| {
                defer exception.release();
                const promise = engine.createRejectedPromise(realm, exception.value) catch {
                    self.reportValue(realm, exception.value);
                    return false;
                };
                defer promise.release();
                self.reportRejectionLater(realm, promise.value);
                return false;
            },
            .pending => |promise| {
                defer promise.release();
                self.reportRejectionLater(realm, promise.value);
                return true;
            },
        }
    }

    /// "Report an exception" `value` (BORROWED) for the worker's global
    /// scope, with the error information the engine extracts from it.
    fn reportValue(self: *Self, realm: runtime.Context, value: runtime.JSValue) void {
        const info = engine.extractErrorInformation(realm, value, self.allocator) catch return;
        defer self.allocator.free(info.message);
        defer self.allocator.free(info.filename);
        const runtime_info: runtime.ErrorInfo = .{
            .message = info.message,
            .filename = info.filename,
            .lineno = info.lineno,
            .colno = info.colno,
            .error_value = info.error_value,
        };
        reportException(self, &runtime_info);
    }

    /// Step 8: react to the evaluation promise, and report the reason if it
    /// rejects - while this host, held by address, is still a live one.
    fn reportRejectionLater(self: *Self, realm: runtime.Context, promise: runtime.JSValue) void {
        // Allocated from the realm's Browser-heap allocator (which outlives both
        // the realm and this host; the engine drops pending reactions when the
        // realm/agent ends before the BrowserScope tears down its heap).
        const alloc = realm.allocator;
        const pending = alloc.create(PendingModuleEvaluation) catch return;
        pending.* = .{ .allocator = alloc, .host = self, .realm = realm };
        engine.reactToPromise(realm, promise, &PendingModuleEvaluation.steps, pending) catch {
            alloc.destroy(pending);
        };
    }

    /// HTML "report an exception" for the worker's global scope, as
    /// runClassicScript and invokeCallbackFunction hand it over: fire `error`
    /// at the global scope (cancelable - `self.onerror` returning true, or a
    /// listener's preventDefault(), handles it); if not handled, the worker's
    /// Worker object hears it, with `error` null.
    fn reportEngineException(host: ?*anyopaque, info: *const engine.ErrorInfo) void {
        // The worker's own script did not parse: "run a worker" onComplete
        // step 1, which its caller takes - not "report an exception".
        if (host) |h| {
            const self: *Self = @ptrCast(@alignCast(h));
            if (self.running_own_script and info.parse_error) {
                self.own_script_parse_failed = true;
                return;
            }
        }
        const runtime_info: runtime.ErrorInfo = .{
            .message = info.message,
            .filename = info.filename,
            .lineno = info.lineno,
            .colno = info.colno,
            .error_value = info.error_value,
        };
        reportException(host, &runtime_info);
    }

    fn reportException(host: ?*anyopaque, info: *const runtime.ErrorInfo) void {
        const self: *Self = @ptrCast(@alignCast(host orelse return));
        log.debug("worker script error: {s}", .{info.message});
        var not_handled = true;
        if (!self.reporting_error) {
            self.reporting_error = true;
            defer self.reporting_error = false;
            not_handled = self.fireErrorAtGlobalScope(info);
        }
        if (!not_handled) return;
        // HTML 10.2.5 "runtime script errors": a dedicated worker's error
        // goes to its Worker object, and unhandled there the owner's global
        // reports it - to the developer console, at its step 7. "For shared
        // and service workers, if the error is still not handled afterwards,
        // the error may be reported to a developer console": the Browser's,
        // when its host shows one (dom.developer_console).
        if (self.shared != null or self.service != null) {
            self.reportToDeveloperConsole(info);
            return;
        }
        self.sendErrorToParent(info.message, info.filename, info.lineno, info.colno);
    }

    /// A shared or service worker's unhandled error, to its Browser's
    /// developer console when its host shows one (the debug log has it
    /// otherwise, as before).
    fn reportToDeveloperConsole(self: *Self, info: *const runtime.ErrorInfo) void {
        const realm = self.realm orelse return;
        const developer_console = @import("dom").developer_console;
        if (!developer_console.isAttached(realm)) return;
        // "Uncaught TypeError: ...", as DevTools words it (report_exception.zig).
        const text = if (std.mem.startsWith(u8, info.message, "Uncaught")) info.message else std.mem.concat(self.allocator, u8, &.{ "Uncaught ", info.message }) catch info.message;
        defer if (text.ptr != info.message.ptr) self.allocator.free(text);
        _ = developer_console.report(&.{
            .realm = realm,
            .kind = .exception,
            .level = .@"error",
            .text = text,
            .location = .{ .url = if (info.filename.len > 0) info.filename else self.script_url, .line = info.lineno, .column = info.colno },
        });
    }

    /// Fire an ErrorEvent named `error` at the global scope; whether it went
    /// unhandled (not canceled).
    fn fireErrorAtGlobalScope(self: *Self, info: *const runtime.ErrorInfo) bool {
        const realm = self.realm orelse return true;
        const global_scope = self.global_scope orelse return true;
        const init_dict = dictionaries.ErrorEventInit{
            .base = .{ .cancelable = true },
            .message = runtime.DOMString.initInterned(info.message),
            .filename = info.filename,
            .lineno = info.lineno,
            .colno = info.colno,
            .@"error" = info.error_value,
        };
        const event = interfaces.ErrorEvent.call_constructor(
            realm,
            runtime.DOMString.initInterned("error"),
            webidl.Opt(dictionaries.ErrorEventInit).passed(init_dict),
        ) catch return true;
        const generation = runtime.SlabAllocator.generationOf(event);
        const not_canceled = fire_event.dispatchTrusted(global_scope, event) catch true;
        event.releaseIfUnwrapped(generation);
        return not_canceled;
    }

    /// HTML "report an exception" step 7, for a dedicated worker's global
    /// scope when the error went unhandled there: "queue a global task on
    /// the DOM manipulation task source given workerObject's relevant global
    /// object" to fire an ErrorEvent at the Worker object, with the error's
    /// message, filename, line and column, and `error` null - the value stays
    /// in this realm. The task goes to the Worker's own loop (the link's
    /// owner sink); a shared worker has no Worker object to tell.
    fn sendErrorToParent(
        self: *Self,
        message: []const u8,
        filename: []const u8,
        lineno: u32,
        colno: u32,
    ) void {
        // Step 7 is a DedicatedWorkerGlobalScope's: a shared worker's errors
        // stay in it, whatever SharedWorker ran it.
        if (self.shared != null) return;
        const owner = self.owner_worker orelse return;
        const link = self.link;
        const report = ErrorReport.create(self.allocator, owner, .{
            .message = message,
            .filename = if (filename.len > 0) filename else self.script_url,
            .lineno = lineno,
            .colno = colno,
        }) catch {
            log.debug("out of memory reporting a worker's error to its owner; dropped", .{});
            return;
        };
        // A closed sink - the owner's loop has ended - drops it; so does the
        // owner's loop once the Worker's Window is gone (`ErrorReport.run`).
        _ = link.owner_sink.post(.{ .run = ErrorReport.run, .drop = ErrorReport.drop, .data = report, .source = .dom_manipulation, .global = owner.global.global, .global_generation = owner.global.generation });
    }

    // ------------------------------------------------------------------
    // Messages: a dedicated worker's implicit port
    // ------------------------------------------------------------------

    /// What the implicit port does with what reaches it, on the worker's own
    /// loop: its message event target is the global scope ("run a worker"
    /// onComplete step 4.1).
    const inside_port_hooks: port_channels.ReceiverHooks = .{
        .deliver = deliverToScope,
        .closed = insidePortClosed,
    };

    /// Bind the implicit port to this host on the worker's loop - its
    /// messages wait in its queue until it is enabled ("run a worker"
    /// onComplete step 12, after the script has run).
    fn bindInsidePort(self: *Self) void {
        const end = self.inside_end orelse return;
        end.bind(.{ .sink = self.task_sink, .receiver = self, .generation = 0, .hooks = &inside_port_hooks });
    }

    /// One task of the implicit port's message queue: the message port post
    /// message steps' step 7 - deserialized into the worker's realm, its
    /// transferred ports received there, and `message` fired at the global
    /// scope (or `messageerror`). A closing worker's tasks are discarded. The
    /// host outlives the binding: its realm's end discards the port first.
    fn deliverToScope(receiver: *anyopaque, _: u64, delivery: *port_channels.Delivery) void {
        const self: *Self = @ptrCast(@alignCast(receiver));
        if (!self.runsTasks()) return;
        var task: ScopeDelivery = .{ .host = self, .delivery = delivery };
        self.runTask(ScopeDelivery.steps, &task);
    }

    /// The Worker object's outside port was disentangled - its Worker went
    /// away. The implicit port is not script-visible: no event.
    fn insidePortClosed(_: *anyopaque, _: u64) void {}

    const ScopeDelivery = struct {
        host: *Self,
        delivery: *port_channels.Delivery,

        fn steps(data: ?*anyopaque) void {
            const self: *ScopeDelivery = @ptrCast(@alignCast(data orelse return));
            const realm = self.host.realm orelse return;
            const global_scope = self.host.global_scope orelse return;
            const message = self.delivery.next() orelse return;
            defer message.destroy();
            deliverPortMessage(realm, global_scope, message, fireMessageEvent);
        }
    };

    /// DedicatedWorkerGlobalScope postMessage(): the message port post
    /// message steps for the implicit port - serialized with transfer in the
    /// worker's realm (its transferred ports shipped), and queued at the
    /// Worker object's outside port, whose loop delivers it. A closing
    /// worker's messages still go: the task that called close() runs to its
    /// end (workers/interfaces/WorkerGlobalScope/close/sending-messages); a
    /// terminated one's are emptied by its owner ("terminate a worker" step
    /// 4) and discarded by its Worker object.
    fn postMessageToOwner(self: *Self, message: runtime.JSValue, transfer: []const runtime.JSValue) !void {
        const realm = self.realm orelse return;
        const end = self.inside_end orelse return;
        const port_message = try serializePortMessage(realm, message, transfer, self.allocator);
        end.post(port_message);
    }

    /// Remove `id` from this global's timers: cancel the timer and free it,
    /// unless its callback is on the stack - the running trampoline then
    /// frees it on return. An id this global never armed is no entry here,
    /// whoever else armed it.
    ///
    /// The timer is cleared from the manager before it is freed: a context
    /// freed while still armed would fire into workerTimerTrampoline, which
    /// reads it. A fired one-shot is already out of the map, so a context
    /// found here and not executing is never handed back.
    fn clearTimer(self: *Self, id: runtime.TimerId) void {
        const ctx = self.timers.get(id) orelse return;
        ctx.cancelled = true;
        if (ctx.executing) return;
        if (self.timer) |timer| _ = timer.clearTimeout(ctx.current_timer_id);
        _ = self.timers.remove(id);
        freeWorkerTimer(ctx);
    }

    /// Timer initialization step 2: an id greater than zero that is not
    /// already in this global's map.
    fn takeTimerId(self: *Self) runtime.TimerId {
        while (true) {
            const id = self.next_timer_id;
            // Script sees the id as a `long` (setTimeout()'s return type):
            // wrap past the greatest one, so every id is greater than zero.
            self.next_timer_id = if (id >= std.math.maxInt(i32)) 1 else id + 1;
            if (id != 0 and !self.timers.contains(id)) return id;
        }
    }

    /// done() for the WPT harness, which defines its own when it loads.
    /// setTimeout() and setInterval() for this worker's global scope: the
    /// timer initialization steps (HTML § 8.6) with no previousId, given the
    /// arguments as the binding converted them - `TimerHandler handler,
    /// optional long timeout = 0, any... arguments`, in WebIDL's order, at
    /// the call (WindowOrWorkerGlobalScope's operations on
    /// WorkerGlobalScope.prototype). The new timer's id, or 0 when none was
    /// armed. `handler` is handed over: a Function the timer does not keep
    /// is released here, on every path.
    fn setTimer(self: *Self, handler: global_settings.TimerHandler, timeout: i32, arguments: []const runtime.JSValue, repeat: bool) !i32 {
        // Ours until the timer keeps it.
        var function: ?engine.CallbackFunction = switch (handler) {
            .function => |taken| taken,
            .trusted_script, .string => null,
        };
        defer if (function) |unkept| unkept.release();
        const realm = self.realm orelse return 0;
        const global = self.global_scope orelse return 0;

        // Step 1: a handler that is not a Function, and no previousId: "Set
        // handler to the result of invoking the get trusted type compliant
        // string algorithm with TrustedScript, global, handler, sink, and
        // "script"", the sink being "WorkerGlobalScope setTimeout" or
        // "WorkerGlobalScope setInterval" - a TrustedScript's data, or the
        // default policy's value, or a TypeError where Trusted Types are
        // required. The default policy runs script.
        var source: ?[]u8 = null;
        errdefer if (source) |text| self.allocator.free(text);
        switch (handler) {
            .function => {},
            .trusted_script, .string => {
                const sink: []const u8 = if (repeat) "WorkerGlobalScope setInterval" else "WorkerGlobalScope setTimeout";
                const input: trusted_types.Input = switch (handler) {
                    .trusted_script => |instance| .{ .object = instance },
                    .string => |text| .{ .string = text },
                    .function => unreachable,
                };
                source = trusted_types.getCompliantString(self.allocator, .script, global, input, sink, trusted_types.script_sink_group) catch |err| return switch (err) {
                    error.TypeError => error.TypeError,
                    error.ExceptionPending => error.ExceptionPending,
                    error.OutOfMemory => error.OutOfMemory,
                    else => error.OperationFailed,
                };
                // Not in the spec, stated: step 10.8.2's CSP check runs here,
                // at the call, as the window's does (src/browser/Context.zig
                // initializeTimer cites the three engines - Blink's
                // DOMTimer, Gecko's SetTimeoutOrInterval, WebKit's
                // setTimeout, each `return 0` after reporting - and the
                // lesson "a spec step no engine runs breaks tests that never
                // test it"). The worker's CSP list is its global scope's
                // policy container's: an enforced policy that blocks the
                // string reports its violation at the global scope and the
                // call returns 0, scheduling nothing and reporting no
                // exception; a report-only one reports and the timer is set.
                if (!code_generation.timerHandlerAllowed(global, source.?)) {
                    self.allocator.free(source.?);
                    source = null;
                    return 0;
                }
            },
        }

        const timer = self.timer orelse {
            if (source) |text| self.allocator.free(text);
            source = null;
            return 0;
        };
        // Room for the entry first: a timer armed and then not tracked could
        // be neither cleared nor freed with its global.
        try self.timers.ensureUnusedCapacity(self.allocator, 1);

        const timer_ctx = try self.allocator.create(WorkerTimerContext);
        errdefer self.allocator.destroy(timer_ctx);
        timer_ctx.* = .{
            .handler = undefined,
            .id = 0, // Given once the timer is armed
            .current_timer_id = 0, // Updated after scheduling
            .is_interval = repeat,
            .interval_delay_ms = 0,
            .nesting_level = self.agent_host.timer_nesting_level +| 1,
            .allocator = self.allocator,
            .cancelled = false,
            .worker_host = self,
        };
        if (function) |kept_function| {
            // The handler as the callback function the binding converted -
            // its callback context the incumbent realm of the call - and
            // `arguments`, each kept for every run (step 10.7).
            const kept = try self.allocator.alloc(engine.Owned, arguments.len);
            var retained: usize = 0;
            errdefer {
                for (kept[0..retained]) |argument| argument.release();
                self.allocator.free(kept);
            }
            for (kept, arguments) |*argument, value| {
                argument.* = try engine.retainValue(realm, value);
                retained += 1;
            }
            timer_ctx.handler = .{ .function = kept_function };
            timer_ctx.arguments = kept;
            // The timer has it now (freeWorkerTimer releases it).
            function = null;
        } else {
            // A string runs no arguments.
            timer_ctx.handler = .{ .string = source.? };
            source = null;
        }

        // Steps 3-6: the timeout, 0 when negative, and HTML §8.6's clamp
        // against the CURRENT nesting level: the spec reads it in step 4,
        // clamps in step 6, and only then increments for the timer it is
        // creating (steps 11-12).
        const clamped_ms = runtime.timer.clampTimeout(@max(timeout, 0), self.agent_host.timer_nesting_level);
        const delay_u64: u64 = if (clamped_ms >= 0) @intCast(clamped_ms) else 0;
        timer_ctx.interval_delay_ms = delay_u64;

        // The plain form, with heap data - and a proof instead of a drop
        // (lane tl1: a plain timer's data is freed by nobody when its timer
        // manager ends first; docs/lessons/architecture-a-task-queued-on-a-loop-that-never-runs-again-leaks-its-data.md).
        // The host's `timers` map owns the context, not the timer. Who frees
        // it, on every path:
        // - the timer fires: workerTimerTrampoline (a one-shot, a cancelled
        //   one, a worker that no longer runs tasks, an interval whose
        //   re-arm failed);
        // - clearTimeout / clearInterval, close() and "terminate a worker":
        //   `clearTimer`, which frees it whatever the timer's clear answers
        //   (a callback on the stack is freed by its trampoline on return);
        // - the realm's end: `teardownRealm` runs `cancelWorkerTimers` over
        //   the whole map, on the worker's thread, BEFORE the agent and the
        //   event loop - and so the timer manager - end (WorkerThread.main
        //   steps c-e); `free` asserts the map is empty.
        // So no context is armed when the timer manager ends. A drop could
        // not do this work: freeing a context releases engine handles (its
        // function and arguments), and a drop runs at a loop's end, after
        // the agent's, where no engine call may be made
        // (tests/html/tl1_worker_timer_owner_test.zig pins the order).
        const timer_id = timer.setTimeout(delay_u64, workerTimerTrampoline, timer_ctx);
        if (timer_id == 0) {
            freeWorkerTimer(timer_ctx);
            return 0;
        }
        timer_ctx.current_timer_id = timer_id;
        timer_ctx.id = self.takeTimerId();
        self.timers.putAssumeCapacityNoClobber(timer_ctx.id, timer_ctx);
        // takeTimerId's ids are `long`s greater than zero.
        return @intCast(timer_ctx.id);
    }

    /// The timer task's step 10.8 for a string handler `source` whose CSP
    /// check passed at the call (setTimer): create a classic script with the
    /// default script fetch options and the settings object's API base URL -
    /// the worker's URL - and run it, its exception reported for the global
    /// scope.
    ///
    /// Step 10.8.5 would take the INITIATING script's base URL and fetch
    /// options instead (the active script when setTimeout was called): the
    /// engine protocol has no "active script" (GetActiveScriptOrModule) yet,
    /// and a window's string timer (src/browser/Context.zig runTimerSteps)
    /// takes its API base URL the same way. The two differ only for an
    /// import() inside the string when the script that called setTimeout
    /// came from importScripts().
    fn runTimerString(self: *Self, realm: runtime.Context, source: []const u8) void {
        const script = self.timerScript() catch return;
        engine.runClassicScript(realm, .{ .utf8 = source }, self.script_url, script, self.reporter()) catch |err| switch (err) {
            // Reported for the global scope already.
            error.ExceptionReported => {},
            else => log.debug("a timer's string handler did not run: {}", .{err}),
        };
    }

    /// The classic script every string timer handler runs as - its base URL
    /// the worker's API base URL, its fetch options the defaults - made on
    /// first use and kept with the realm's other classic scripts, since a
    /// function the string defined can call import() at any time.
    fn timerScript(self: *Self) !*module_script.ClassicScript {
        if (self.timer_script) |script| return script;
        const script = try self.classicScript(self.script_url);
        self.timer_script = script;
        return script;
    }
};

/// The message port post message steps' steps 2-5 for a worker's implicit
/// port or a Worker's outside port, from either side: serialize `message`
/// with `transfer` in `realm` (StructuredSerializeWithTransfer), running the
/// transfer steps of every platform object in `transfer` - the one shared
/// step (dom.transferables): a MessagePort ships its channel end, a stream
/// pipes to a cross-realm transform and ships its other port's end. OWNED
/// (`PortMessage.destroy`, or posted to an end, which takes it).
pub fn serializePortMessage(
    realm: runtime.Context,
    message: runtime.JSValue,
    transfer: []const runtime.JSValue,
    allocator: Allocator,
) !*PortMessage {
    var result = try engine.structuredSerializeWithTransfer(realm, message, transfer, transferables.check, null, allocator);
    // What the message does not take: the platform object list, or all of
    // it on failure.
    defer result.deinit(allocator);
    // A Blob carried by reference - its data in the sidecar, `realm`'s
    // memory - is copied to the message's when that is other memory: a
    // message to a service worker the Profile's manager runs outlives the
    // sender's Browser (lane conc1 B6a-2, [ruling conc1-51]), as a port
    // message on a Profile's channel does (MessagePort, B6a-1).
    if (result.attachments) |attachments| if (!port_channels.sameMemory(allocator, realm.allocator)) {
        const copied = try @import("dom").blob_bytes.attachmentsForProfile(attachments, allocator);
        attachments.release();
        result.attachments = copied;
    };

    // Step 5.5: each transferred object's data holder. A holder made and
    // then not taken by a message is discarded (a port's peer hears
    // `close`).
    const holders = try transferables.transferAll(realm, result.platform_objects, allocator);
    return PortMessage.create(allocator, &result, holders) catch |err| {
        for (holders) |holder| holder.discard();
        allocator.free(holders);
        return err;
    };
}

/// The message port post message steps' step 7 at `target` in `realm`, for
/// a message that reached a worker's implicit port or a Worker's outside
/// port: the transferred objects received into `realm` (their
/// transfer-receiving steps), StructuredDeserializeWithTransfer, and
/// `message` fired with the transferred MessagePorts - or `messageerror`,
/// when it does not deserialize. Call with `realm` entered. The message's
/// holders are taken; the message is the caller's to destroy.
pub fn deliverPortMessage(
    realm: runtime.Context,
    target: *runtime.Instance,
    message: *PortMessage,
    fire: *const fn (realm: runtime.Context, target: *runtime.Instance, event_type: []const u8, data: runtime.JSValue, ports: []const *runtime.Instance) void,
) void {
    const allocator = message.allocator;
    const holders = message.takeHolders();
    defer allocator.free(holders);
    var received = transferables.receiveAll(realm, holders, allocator) catch {
        fire(realm, target, "messageerror", runtime.JSValue.jsUndefined, &.{});
        return;
    };
    defer received.deinit();

    const data = engine.structuredDeserializeWithOptions(realm, message.serialized, .{ .array_buffers = message.array_buffers, .transferred = received.values, .shared_memory = message.shared_memory, .attachments = message.attachments }) catch {
        fire(realm, target, "messageerror", runtime.JSValue.jsUndefined, &.{});
        return;
    };
    defer data.release();
    fire(realm, target, "message", data.value, received.ports);
}

/// Fire a MessageEvent named `event_type` at `target`, made in `realm`. `data`
/// is borrowed: the event keeps its own.
pub fn fireMessageEvent(
    realm: runtime.Context,
    target: *runtime.Instance,
    event_type: []const u8,
    data: runtime.JSValue,
    ports: []const *runtime.Instance,
) void {
    const init_dict = dictionaries.MessageEventInit{
        .base = .{},
        .data = data,
        .ports = ports,
    };
    const event = interfaces.MessageEvent.call_constructor(
        realm,
        runtime.DOMString.initInterned(event_type),
        webidl.Opt(dictionaries.MessageEventInit).passed(init_dict),
    ) catch return;
    const generation = runtime.SlabAllocator.generationOf(event);
    // Fired by the user agent: trusted (DOM 2.10).
    _ = fire_event.dispatchTrusted(target, event) catch {};
    event.releaseIfUnwrapped(generation);
}

// ============================================================================
// Shared workers (HTML § 10.2.6.4): the shared worker manager's steps
// ============================================================================

/// What a shared worker's SharedWorkerGlobalScope was made with ("run a
/// worker" steps 8 and 10), and what the manager matches a constructor
/// against. Every slice OWNED.
pub const SharedScope = struct {
    /// The constructor origin: the outside settings' origin, serialized.
    constructor_origin: []const u8,
    /// The constructor URL: urlRecord, serialized.
    constructor_url: []const u8,
    /// The global scope's name: options["name"].
    name: []const u8,
    /// The global scope's type and credentials: options["type"] and
    /// options["credentials"].
    worker_type: WorkerType,
    credentials: workers.RequestCredentials,
    /// The global scope's extended lifetime: options["extendedLifetime"].
    extended_lifetime: bool = false,

    fn options(self: *const SharedScope) SharedWorkerManager.Options {
        return .{ .worker_type = self.worker_type, .credentials = self.credentials, .extended_lifetime = self.extended_lifetime };
    }

    fn deinit(self: *SharedScope, allocator: Allocator) void {
        allocator.free(self.constructor_origin);
        allocator.free(self.constructor_url);
        allocator.free(self.name);
    }
};

/// A SharedWorker constructor's step 11 inputs.
pub const SharedWorkerRequest = struct {
    /// The SharedWorker - "worker". It has pending activity until the
    /// manager's steps end - or, when they run a worker, until that worker
    /// has started or failed to - so an `error` event can still reach it:
    /// a keep its constructor took before the call, which `steps` end
    /// (OwnerSteps.release_keep, .started, .start_failed).
    worker: *runtime.Instance,
    /// What the worker's tasks do at `worker`, on its thread (the
    /// SharedWorker impl's steps).
    steps: *const OwnerSteps,
    /// The outside settings' realm: the SharedWorker's relevant realm, whose
    /// loop runs the manager's steps and whose Document joins the worker's
    /// owner set.
    owner_realm: runtime.Context,
    /// urlRecord, serialized. BORROWED for the call.
    url: []const u8,
    /// The constructor origin: the outside settings' origin, serialized.
    /// BORROWED for the call.
    origin: []const u8,
    /// outsideStorageKey: the outside settings' storage key for non-storage
    /// purposes, serialized (storage.StorageKey.serialize) - what the
    /// manager matches a running worker by. BORROWED for the call.
    storage_key: []const u8,
    /// options["name"], ["type"], ["credentials"] and ["extendedLifetime"].
    /// `name` BORROWED.
    name: []const u8,
    worker_type: WorkerType,
    credentials: workers.RequestCredentials,
    extended_lifetime: bool = false,
    /// The other end of outsidePort's channel, which becomes the inside
    /// port - a MessagePort of the worker's realm. OWNED: the manager takes
    /// it whatever happens, including when this returns an error.
    inside_end: *anyopaque,
    /// "Run a worker" step 3, the unsafe worker creation time (hr_time's
    /// monotonic clock, nanoseconds) - taken by the constructor, as a
    /// Worker's is: a worker these steps run takes it as its global scope's
    /// time origin.
    creation_time_ns: ?i64 = null,
    /// urlRecord's blob URL entry, resolved when the constructor parsed it
    /// (workers.script_fetch.captureBlobScript): the script a worker these
    /// steps run fetches, even if the URL was revoked since. OWNED: the
    /// manager takes it whatever happens. Null for any other URL.
    blob_entry: ?workers.FetchedScript = null,
};

/// The SharedWorker constructor's step 11: "enqueue the following steps to
/// the shared worker manager". They run as a task on the owner's loop - the
/// manager's parallel queue, which here is the Browser's window thread -
/// after the constructor has returned. A worker they run starts on a thread
/// of its own; a worker they find hears its new port as a task of its own
/// loop.
pub fn connectSharedWorker(request: SharedWorkerRequest) !void {
    errdefer message_ports.discard(request.inside_end);
    errdefer if (request.blob_entry) |entry| {
        var owned = entry;
        owned.deinit();
    };
    // A realm no loop runs connects nothing (before anything is made).
    if (request.owner_realm.getOptionalEventLoop() == null) return error.NoEventLoop;
    const allocator = request.owner_realm.allocator;
    const task = try allocator.create(SharedConnect);
    errdefer allocator.destroy(task);
    const url = try allocator.dupe(u8, request.url);
    errdefer allocator.free(url);
    const origin = try allocator.dupe(u8, request.origin);
    errdefer allocator.free(origin);
    const storage_key = try allocator.dupe(u8, request.storage_key);
    errdefer allocator.free(storage_key);
    const name = try allocator.dupe(u8, request.name);
    errdefer allocator.free(name);
    task.* = .{
        .worker = request.worker,
        .generation = runtime.SlabAllocator.generationOf(request.worker),
        .steps = request.steps,
        // Captured here, on the SharedWorker's thread: the worker's reports
        // name its Window.
        .global = runtime.global_tasks.crossThreadGlobal(request.worker),
        .owner_realm = request.owner_realm,
        .url = url,
        .origin = origin,
        .storage_key = storage_key,
        .name = name,
        .worker_type = request.worker_type,
        .credentials = request.credentials,
        .extended_lifetime = request.extended_lifetime,
        .inside_end = request.inside_end,
        .creation_time_ns = request.creation_time_ns,
        .blob_entry = request.blob_entry,
        .allocator = allocator,
    };
    // The SharedWorker has pending activity until the steps end - whatever
    // script holds, it is there for its `error` event - which its
    // constructor took before enqueuing them (SharedWorkerRequest.worker),
    // and which its own steps end once: `finish` (through
    // OwnerSteps.release_keep) unless the steps passed it on, the worker's
    // start's outcome when they did, or the SharedWorker's global's end.
    // A loop that will not run the task drops it: `drop` frees it. It is a
    // global task of the constructor's Window: a page the back/forward
    // cache keeps before it runs connects once it is shown again - its
    // Document joins the owner set fully active - or never (dropped with the
    // page). (runtime.global_tasks; lane queuetask1.)
    runtime.global_tasks.queueRealmGlobalTask(request.owner_realm, .internal, SharedConnect.run, task, SharedConnect.drop) catch SharedConnect.drop(task);
}

/// "Destroy a document" step 8 - "remove document from the owner set of
/// each WorkerGlobalScope object whose set contains document" - as an
/// unloading document cleanup step (the SharedWorker impl installs it): a
/// shared worker whose owner set this empties is closed (the manager's
/// "closing orphan workers") - one with an extended lifetime once the
/// extended lifetime shared worker timeout has passed, from a timer of the
/// ending realm's loop (a window realm's is its Browser's window loop, where
/// the manager's steps run). Every realm's end runs it, on its own thread; a
/// worker's realm owns no shared worker, and finds nothing.
pub fn sharedWorkerOwnerGone(realm: runtime.Context) void {
    const manager = SharedWorkerManager.existingOf(realm) orelse return;
    var extended: std.ArrayListUnmanaged(SharedWorkerManager.Orphan) = .empty;
    defer extended.deinit(manager.allocator);
    // A worker left with only cached owners (the Document going was the
    // last one shown) is suspended - Chrome's OnClientConnectionLost ->
    // OnClientStateChanged.
    var transitions = SharedWorkerManager.Transitions.init(manager.allocator, true);
    defer transitions.deinit();
    const closed = manager.removeOwner(realm, &extended, &transitions);
    if (closed > 0) log.debug("{d} shared worker(s) closed: their owner set emptied", .{closed});
    for (extended.items) |orphan| ExtendedOrphan.arm(manager, realm, orphan);
    applySharedTransitions(manager, realm, &transitions);
}

// ============================================================================
// Suspending workers with their back/forward cached owners
// ============================================================================
//
// HTML "run a worker" step 8: a worker that is suspendable - its owners'
// Documents not fully active, its owner set not empty - has its script
// suspended until it is not (WorkerLink.suspended, WorkerEventLoop.
// parkWhileSuspended). A Document the back/forward cache keeps is the one
// that stops being fully active while it stays an owner, so these are the
// cache's store and restore steps (dom.bfcache.installStoreStep,
// installRestoreStep), run for each kept Window's realm on the window
// thread: the Worker impl installs the dedicated pair, the SharedWorker impl
// the shared pair. A kept Document that is destroyed instead - evicted -
// leaves its owner sets through its unloading cleanup, which terminates its
// dedicated workers (Worker.endWorkersOf) and closes a shared worker whose
// owner set empties (`sharedWorkerOwnerGone`); a suspended worker hears
// that through its closing flag and wakes to end.

/// dom.bfcache store step: the back/forward cache keeps the Document of
/// `realm`, which is no longer fully active - its dedicated workers, and the
/// workers they own, are suspended (WorkerRegistry.suspendOwnedByRealm).
pub fn suspendDedicatedWorkersOf(realm: runtime.Context) void {
    const registry = WorkerRegistry.existingOf(realm) orelse return;
    _ = registry.suspendOwnedByRealm(realm);
}

/// dom.bfcache restore step: the Document of `realm` is fully active again -
/// its dedicated workers, and theirs, resume.
pub fn resumeDedicatedWorkersOf(realm: runtime.Context) void {
    const registry = WorkerRegistry.existingOf(realm) orelse return;
    _ = registry.resumeOwnedByRealm(realm);
}

/// dom.bfcache store step: the Document of `realm` stops counting in the
/// owner set of every shared worker it owns, and a worker left with no fully
/// active owner is suspended - now, or after the extended lifetime shared
/// worker timeout for one in extended lifetime (SharedWorkerManager, the
/// file's header).
pub fn sharedWorkerOwnerStored(realm: runtime.Context) void {
    const manager = SharedWorkerManager.existingOf(realm) orelse return;
    var transitions = SharedWorkerManager.Transitions.init(manager.allocator, true);
    defer transitions.deinit();
    manager.ownerInactive(realm, &transitions);
    applySharedTransitions(manager, realm, &transitions);
}

/// dom.bfcache restore step: the Document of `realm` is fully active again,
/// and every shared worker it owns is actively needed - resumed if it was
/// suspended.
pub fn sharedWorkerOwnerRestored(realm: runtime.Context) void {
    const manager = SharedWorkerManager.existingOf(realm) orelse return;
    var transitions = SharedWorkerManager.Transitions.init(manager.allocator, false);
    defer transitions.deinit();
    manager.ownerActive(realm, &transitions);
    applySharedTransitions(manager, realm, &transitions);
}

/// Suspend and resume what the manager asked, with their nested workers, and
/// arm the extended lifetime ones' timers on the manager's home's thread, or
/// `realm`'s loop (a window realm's: its Browser's window loop, where the
/// manager's steps run).
fn applySharedTransitions(manager: *SharedWorkerManager, realm: runtime.Context, transitions: *SharedWorkerManager.Transitions) void {
    transitions.apply(sharedRegistryOf(manager, realm));
    if (transitions.delayed) |*delayed| {
        for (delayed.items) |item| ExtendedInactive.arm(manager, realm, item);
        // Each link's reference went to its timer.
        delayed.clearRetainingCapacity();
    }
}

/// The link of the worker whose global scope's realm is `ctx` - retained,
/// the caller releases it; null for a realm that is no worker's.
pub fn linkOfScope(ctx: runtime.Context) ?*WorkerLink {
    const host = forScope(ctx) orelse return null;
    return host.link.retain();
}

/// Web Locks contention (web_locks.Delivery.contention, the registry's
/// `contend`) for a lock the worker of `link` holds: when the worker is
/// suspended - the pages that own it are in the back/forward cache - those
/// pages are doomed (dom.bfcache.doomRealms: never restored again), and
/// evicted from a task of the Browser's window loop (the owner loop of the
/// top of its owner chain); their end terminates the worker and with it its
/// locks. A dedicated root's owner page; a shared root's owner pages, all
/// of them, unless one is fully active (Chrome's SharedWorkerHost::
/// OnLockContention returns at the first active client, and evicts every
/// cached one otherwise) - and the shared worker closes now, so no page
/// connects to it again (`SharedWorkerManager.doomForLockContention`).
/// Whether the pages were doomed: the registry then breaks the lock at once
/// (Chrome's DedicatedWorkerHost and SharedWorkerHost::OnLockContention
/// answer true once they evicted, and LockManager breaks the lock -
/// Chromium c699bd7e6414). Any thread, with the lock registry's lock held:
/// it takes the worker registry's, the shared worker manager's and the
/// cache's locks, briefly, in that order (no path takes the lock registry's
/// lock while holding one of them), and posts.
pub fn evictForLockContention(registry: *WorkerRegistry, scope: *runtime.BrowserScope, link: *WorkerLink) bool {
    return evictOwnerPages(registry, scope, link, .weblocks_contention);
}

/// The pages that keep the suspended worker of `link` suspended are doomed
/// and evicted, recording `reason` - `evictForLockContention`'s steps, for
/// any cause: a lock contention ("weblocks-contention"), or what the worker
/// holds passing its hold budget ("masked", GitHub #633, [ruling bfw2-3];
/// WorkerHost.holdLimitReached, on the worker's own thread). A dedicated
/// root's owner page; a shared root's owner pages, all of them, unless one
/// is fully active - and the shared worker closes now, its held tasks
/// dropped with its loop. Whether the pages were doomed. Any thread, with
/// no lock held but the lock registry's (see `evictForLockContention`).
pub fn evictOwnerPages(registry: *WorkerRegistry, scope: *runtime.BrowserScope, link: *WorkerLink, reason: @import("dom").bfcache.Reason) bool {
    if (!link.isSuspended()) return false;
    const root = registry.ownerChainRoot(link);
    defer root.release();
    const allocator = registry.allocator;
    if (scope.existing(SharedWorkerManager)) |manager| {
        switch (manager.doomForLockContention(root, allocator, scope, doomPages)) {
            .not_shared => {},
            .kept => return false,
            .doomed => |groups| {
                defer SharedWorkerManager.DoomedPages.freeAll(groups, allocator);
                // Closing: its loop, parked while suspended, wakes to end.
                _ = root.terminate();
                // Each owner Browser's pages, from a task of its own window
                // loop (a Profile's Browsers share the worker).
                for (groups) |group| @import("dom").bfcache.queueRealmEvictions(group.scope orelse scope, group.sink orelse root.owner_sink, group.realms, reason);
                return true;
            },
        }
    }
    const realm = root.owner_realm orelse return false;
    const realms = [_]*const anyopaque{realm};
    if (!@import("dom").bfcache.doomRealms(scope, &realms)) return false;
    // A closed sink - its loop has ended, the Browser with it - drops it.
    @import("dom").bfcache.queueRealmEvictions(scope, root.owner_sink, &realms, reason);
    return true;
}

/// Doom one owner Browser's pages in its cache (`scope`; null: the
/// caller's, `context`).
fn doomPages(context: *anyopaque, scope: ?*runtime.BrowserScope, realms: []const *const anyopaque) bool {
    const caller: *runtime.BrowserScope = @ptrCast(@alignCast(context));
    return @import("dom").bfcache.doomRealms(scope orelse caller, realms);
}

/// A shared worker in extended lifetime whose owners are all cached: its
/// suspension waits for the extended lifetime shared worker timeout, on its
/// manager's home's thread (a Profile's) or its Browser's window loop.
/// Holds a link reference.
const ExtendedInactive = struct {
    manager: *SharedWorkerManager,
    registry: ?*WorkerRegistry,
    item: SharedWorkerManager.Inactive,

    /// Arm the timeout for `item` (its link reference taken). With nothing
    /// to arm it on, the worker is suspended now.
    fn arm(manager: *SharedWorkerManager, realm: runtime.Context, item: SharedWorkerManager.Inactive) void {
        const registry = sharedRegistryOf(manager, realm);
        const self = manager.allocator.create(ExtendedInactive) catch return suspendNow(manager, registry, item);
        self.* = .{ .manager = manager, .registry = registry, .item = item };
        const armed = armExtendedTimer(manager, realm, fire, self, drop) orelse {
            manager.allocator.destroy(self);
            suspendNow(manager, registry, item);
            return;
        };
        // Noted, so that closing the worker clears it
        // (SharedWorkerManager.closeOrphansNow, the WPT runner's bug-finding
        // settle only), as ExtendedOrphan's is.
        manager.noteExtendedTimer(.{ .link = item.link, .armed_on = armed.on, .id = armed.id, .record = self, .free = drop });
    }

    fn suspendNow(manager: *SharedWorkerManager, registry: ?*WorkerRegistry, item: SharedWorkerManager.Inactive) void {
        _ = manager.suspendIfStillInactive(item.link, item.epoch, registry);
        item.link.release();
    }

    /// The timeout has passed: suspended, unless an owner is fully active
    /// again (another epoch) or the worker closed.
    fn fire(data: ?*anyopaque) void {
        const self: *ExtendedInactive = @ptrCast(@alignCast(data.?));
        const manager = self.manager;
        const registry = self.registry;
        const item = self.item;
        manager.forgetExtendedTimer(self);
        manager.allocator.destroy(self);
        suspendNow(manager, registry, item);
    }

    /// Never fired: its loop ended (the Browser's end, which terminates
    /// every worker itself) - or the manager cleared it
    /// (SharedWorkerManager.closeOrphansNow, which closes the worker).
    fn drop(data: ?*anyopaque) void {
        const self: *ExtendedInactive = @ptrCast(@alignCast(data.?));
        const link = self.item.link;
        const manager = self.manager;
        manager.forgetExtendedTimer(self);
        manager.allocator.destroy(self);
        link.release();
    }
};

/// An extended lifetime's timer (`ExtendedOrphan`, `ExtendedInactive`): on
/// the manager's home's thread - a Profile's, whose workers outlive each
/// Browser - else on `realm`'s loop, its Browser's window loop, where the
/// manager's steps run. Null: nothing armed (the caller keeps `data`).
/// The timeout is 10 s: the caller notes the timer
/// (`SharedWorkerManager.noteExtendedTimer`) long before a home's thread
/// could fire it.
fn armExtendedTimer(
    manager: *SharedWorkerManager,
    realm: runtime.Context,
    run: *const fn (?*anyopaque) void,
    data: *anyopaque,
    drop: *const fn (?*anyopaque) void,
) ?struct { on: SharedWorkerManager.ArmedOn, id: u64 } {
    const ms = SharedWorkerManager.extended_lifetime_timeout_ms;
    if (manager.home) |home| {
        const id = home.timers.arm(home.timers.context, ms, run, data, drop);
        if (id == 0) return null;
        return .{ .on = .{ .home = home.timers }, .id = id };
    }
    const timer = realm.getOptionalTimer() orelse return null;
    const id = timer.setTimeoutOwned(ms, run, data, drop);
    if (id == 0) return null;
    return .{ .on = .{ .loop = timer }, .id = id };
}

/// A shared worker in extended lifetime: its timer, on its manager's home's
/// thread or its Browser's window loop. Holds a link reference; the manager
/// outlives the loop (the Browser's scope ends after its event loop; the
/// Profile's thread stops before its scope ends), so a timer never fired is
/// dropped while the manager is there.
const ExtendedOrphan = struct {
    manager: *SharedWorkerManager,
    orphan: SharedWorkerManager.Orphan,

    /// Arm the timeout for `orphan` (taken). With nothing to arm it on, the
    /// worker is closed now - the earliest the spec allows.
    fn arm(manager: *SharedWorkerManager, realm: runtime.Context, orphan: SharedWorkerManager.Orphan) void {
        const self = manager.allocator.create(ExtendedOrphan) catch return closeNow(manager, orphan);
        self.* = .{ .manager = manager, .orphan = orphan };
        const armed = armExtendedTimer(manager, realm, fire, self, drop) orelse {
            manager.allocator.destroy(self);
            closeNow(manager, orphan);
            return;
        };
        // Noted, so the manager can close the orphan before the timer fires
        // (SharedWorkerManager.closeOrphansNow, the WPT runner's bug-finding
        // settle only - Chromium's web-test harness TerminateAllWorkers).
        manager.noteExtendedTimer(.{ .link = orphan.link, .armed_on = armed.on, .id = armed.id, .record = self, .free = drop });
    }

    fn closeNow(manager: *SharedWorkerManager, orphan: SharedWorkerManager.Orphan) void {
        _ = manager.closeIfStillOrphaned(orphan.link, orphan.epoch);
        orphan.link.release();
    }

    /// The timeout has passed: closed, unless a Document connected since.
    fn fire(data: ?*anyopaque) void {
        const self: *ExtendedOrphan = @ptrCast(@alignCast(data.?));
        const manager = self.manager;
        const orphan = self.orphan;
        manager.forgetExtendedTimer(self);
        manager.allocator.destroy(self);
        closeNow(manager, orphan);
    }

    /// Never fired: its loop ended (the Browser's end, which terminates
    /// every worker itself) - or the manager cleared it
    /// (SharedWorkerManager.closeOrphansNow, which closes the worker).
    fn drop(data: ?*anyopaque) void {
        const self: *ExtendedOrphan = @ptrCast(@alignCast(data.?));
        const link = self.orphan.link;
        const manager = self.manager;
        manager.forgetExtendedTimer(self);
        manager.allocator.destroy(self);
        link.release();
    }
};

/// The manager's steps for one SharedWorker, as a task on its owner's loop.
const SharedConnect = struct {
    worker: *runtime.Instance,
    generation: u64,
    steps: *const OwnerSteps,
    /// `worker`'s Window, captured when the steps were enqueued, on its
    /// thread (OwnerWorker.global).
    global: runtime.global_tasks.CrossThreadGlobal,
    owner_realm: runtime.Context,
    url: []const u8,
    origin: []const u8,
    /// outsideStorageKey (SharedWorkerRequest.storage_key). OWNED.
    storage_key: []const u8,
    name: []const u8,
    worker_type: WorkerType,
    credentials: workers.RequestCredentials,
    extended_lifetime: bool,
    /// Null once a worker's loop has taken it.
    inside_end: ?*anyopaque,
    creation_time_ns: ?i64,
    /// urlRecord's blob URL entry (SharedWorkerRequest.blob_entry). OWNED.
    blob_entry: ?workers.FetchedScript,
    /// The SharedWorker's pending activity has passed to an `error` task, or
    /// to the start of the worker these steps ran.
    hold_passed: bool = false,
    allocator: Allocator,

    fn run(data: ?*anyopaque) void {
        const self: *SharedConnect = @ptrCast(@alignCast(data orelse return));
        defer self.finish();
        // The SharedWorker went with its realm: nothing to connect.
        if (runtime.SlabAllocator.generationOf(self.worker) != self.generation) return;
        self.connect();
    }

    /// The loop ended with the task queued: the steps never run.
    fn drop(data: ?*anyopaque) void {
        const self: *SharedConnect = @ptrCast(@alignCast(data orelse return));
        self.finish();
    }

    /// The steps' end: the inside end, unless a worker's loop took it, and
    /// the SharedWorker's pending activity, unless it passed on - ended by
    /// the SharedWorker's own steps, which end it once.
    fn finish(self: *SharedConnect) void {
        if (self.inside_end) |end| message_ports.discard(end);
        if (!self.hold_passed and runtime.SlabAllocator.generationOf(self.worker) == self.generation) {
            if (self.steps.release_keep) |release| release(self.worker);
        }
        if (self.blob_entry) |*entry| entry.deinit();
        self.allocator.free(self.url);
        self.allocator.free(self.origin);
        self.allocator.free(self.storage_key);
        self.allocator.free(self.name);
        self.allocator.destroy(self);
    }

    fn ownerWorker(self: *const SharedConnect) OwnerWorker {
        return .{ .instance = self.worker, .generation = self.generation, .steps = self.steps, .global = self.global, .sink = self.owner_realm.task_sink };
    }

    fn connect(self: *SharedConnect) void {
        const manager = SharedWorkerManager.of(self.owner_realm) orelse return self.fireError();
        // outsideStorageKey: the full key, so a creator under another
        // top-level site (or with a cross-site ancestor) never joins this
        // partition's worker - Chromium and Gecko key shared workers so.
        const key: SharedWorkerManager.Key = .{ .storage_key = self.storage_key, .url = self.url, .name = self.name };
        // 1-2. workerGlobalScope: the scope whose constructor storage key
        // equals outsideStorageKey, whose closing flag is false, whose
        // constructor URL equals urlRecord and whose name equals
        // options["name"] - and 5.8, the relevant owner to add (this
        // Document) joins its owner set.
        const options: SharedWorkerManager.Options = .{
            .worker_type = self.worker_type,
            .credentials = self.credentials,
            .extended_lifetime = self.extended_lifetime,
        };
        const found = manager.connect(key, options, ownerOf(self.owner_realm)) catch
            return self.fireError();
        if (found) |worker| {
            defer worker.link.release();
            // 3. No user agent configuration disallows the connection.
            // 4. A type, credentials or extended lifetime mismatch: `error`
            // at worker.
            if (!worker.matched) return self.fireError();
            // A worker whose owners were all in the back/forward cache was
            // suspended: with this fully active Document in its owner set
            // it is actively needed again, and resumes - with its nested
            // workers - before its `connect` (Chrome's SharedWorkerHost::
            // AddClient re-evaluates the freeze before Connect).
            if (worker.resumes) {
                if (sharedRegistryOf(manager, self.owner_realm)) |registry| {
                    _ = registry.markSubtree(worker.link, false);
                } else _ = worker.link.resumeFromSuspension();
            }
            // 5.1-5.3: a secure context mismatch fires `error` too. Crane's
            // settings objects record no secure context yet, so outside and
            // inside settings of one origin never differ here.
            // 5.4-5.7: associate, a new inside port entangled with
            // outsidePort, and a `connect` event carrying it - as a task of
            // the worker's own loop, on its thread. A worker still fetching
            // its script runs it once its script has run; one whose start
            // fails fires `error` at this SharedWorker too. Its pending
            // activity passes to that task (`Connect.owner`).
            // The task is the worker's memory (its link's allocator): the
            // worker's thread frees it, maybe after this Browser ended.
            if (postConnect(worker.link.allocator, worker.link, worker.host, self.takeInsideEnd(), self.ownerWorker())) self.hold_passed = true;
            return;
        }
        // 6. Otherwise, run a worker.
        self.runSharedWorker(manager, key);
    }

    fn takeInsideEnd(self: *SharedConnect) *anyopaque {
        const end = self.inside_end.?;
        self.inside_end = null;
        return end;
    }

    /// "Run a worker" with `is shared` true, in parallel: the worker starts
    /// on a thread of its own now - a constructor with the same key joins it
    /// from here on - and that thread fetches its script, as a dedicated
    /// worker's does (`ThreadHost.fetchScript`), while this loop runs on. Its
    /// CSP violations come back here, to the outside settings' global
    /// (`CspRelay`). A data: or blob: script is answered here, with no
    /// network, and comes with the start. (The creator's thread used to
    /// fetch it, blocking its loop until the script arrived: a slow script
    /// stalled the page and its timers, queue 294 / GH #197.)
    fn runSharedWorker(self: *SharedConnect, manager: *SharedWorkerManager, key: SharedWorkerManager.Key) void {
        // What the worker's thread takes is its home's memory - the
        // Profile's heap for a worker the Profile hosts, which outlives this
        // Browser (SharedWorkerManager.Home) - else this Browser's.
        const allocator = if (manager.home) |home| home.scope.allocator else self.allocator;
        // 7. The worker's environment, as its reserved client until its
        // realm adopts it (Service Workers 2.5.2). Released unless the
        // worker's thread takes it. A worker the Profile hosts is reserved in
        // the Profile's service worker manager - the one its realm becomes a
        // client of (lane conc1 B6a-2, [ruling conc1-51]; the interim of
        // [ruling conc1-46] reserved none).
        var reserved_client = @import("dom").service_worker_clients.reserve(self.owner_realm, .shared_worker, self.url);
        defer @import("dom").service_worker_clients.release(reserved_client);
        // 12. Fetch a classic worker script, or - for a module worker - the
        // root of its module worker script graph (the rest is fetched in the
        // worker's realm). A failed fetch is a null script: onComplete 1.
        var fetch_options: workers.script_fetch.WorkerScriptFetchOptions = .{
            .worker_type = self.worker_type,
            // HTML classic-worker fetch step 1 ignores the credentials
            // option; worklet/module-worker graph steps 1-2 forward it.
            .credentials = if (self.worker_type == .module) switch (self.credentials) {
                .omit => .omit,
                .same_origin => .same_origin,
                .include => .include,
            } else .same_origin,
            .requesting_origin = self.origin,
            .referrer_source = creatorReferrerSource(self.owner_realm),
            // A blob: script's blob is in the outside settings' Browser's
            // blob URL store.
            .blob_url_store = @ptrCast(@import("dom").browser_state.blobURLStoreOf(self.owner_realm)),
            // The outside settings' Browser's network.
            .network = @import("dom").browser_state.networkOf(self.owner_realm),
            // The script response's cookies belong to the creator's jar,
            // before the new shared worker receives that same borrowed jar.
            .cookie_jar = creatorCookieJar(self.owner_realm),
            // The outside settings' "has cross-site ancestor": the script
            // request's same-site mode (Fetch "determine the same-site
            // mode" step 4).
            .client_has_cross_site_ancestor = creatorHasCrossSiteAncestor(self.owner_realm),
            .shared = true,
            // The outside settings' policy container: its CSP decides
            // whether the script may be fetched at all.
            .policy_container = creatorPolicyContainer(self.owner_realm),
            // Its violations are reported to the outside settings' global.
            .csp_violation_reporter = @import("dom").csp_violations.reporterForRealm(self.owner_realm),
            // A blob: script is urlRecord's blob URL entry's blob, resolved
            // when the constructor parsed it - revoked since or not.
            .blob_entry = if (self.blob_entry) |*entry| entry else null,
            .reserved_client = reserved_client,
            .service_worker = @import("dom").service_worker_clients.routeOfReserved(reserved_client),
            // The outside settings' user agent override, which the request
            // copies.
            .user_agent_override = @import("user_agent_override.zig").ofRealm(self.owner_realm),
        };
        var start: WorkerStart = .{
            // The script's source and the global's URL come with the
            // response (`ThreadHost.adoptScript`), or below for a local
            // script.
            .source = "",
            .script_url = self.url,
            .worker_type = self.worker_type,
            .module_fetch_options = .{
                .credentials = self.credentials,
                .static_referrer_policy = if (creatorPolicyContainer(self.owner_realm)) |policy| policy.referrer_policy else .empty,
            },
            // 8. The global scope's name (its SharedScope has it too).
            .name = self.name,
            .policy_container = null,
            .cookie_jar = creatorCookieJar(self.owner_realm),
            .owner_realm = self.owner_realm,
            .owner_worker = self.ownerWorker(),
            .inside_end = null,
            // 3. The unsafe worker creation time: the global scope's time
            // origin.
            .time_origin_ns = self.creation_time_ns,
            .service_worker_client = reserved_client,
        };
        defer if (start.policy_container) |*container| container.deinit();
        defer if (start.shared) |*shared| shared.deinit(allocator);
        // What the worker's thread did not take goes with these steps.
        defer if (start.request) |request| request.deinit();
        defer if (start.csp_relay) |relay| relay.destroy();
        var fetched: ?workers.FetchedScript = null;
        defer if (fetched) |*script| script.deinit();
        if (workers.script_fetch.fetchesFromNetwork(self.url)) {
            // The request is made now, from the outside settings; the
            // worker's thread fetches it, and the violations it finds come
            // back to this realm's global through a relay. No timing
            // reporter: a shared worker's script puts no entry in its
            // creator's timeline (resource-timing/shared-worker-rt-entry.html,
            // "Shared workers should not generate Resource Timing Entries"),
            // as none did when this thread fetched it.
            const sink = self.owner_realm.task_sink orelse return self.fireError();
            start.csp_relay = CspRelay.create(allocator, sink, self.ownerWorker()) catch return self.fireError();
            fetch_options.csp_violation_reporter = start.csp_relay.?.reporter();
            start.request = workers.script_fetch.workerScriptRequest(allocator, self.url, fetch_options) catch |err| {
                log.debug("the shared worker's script request could not be made: {}", .{err});
                return self.fireError();
            };
        } else {
            fetched = workers.fetchWorkerScript(allocator, self.url, fetch_options) catch return self.fireError();
            start.source = fetched.?.source;
            start.script_url = fetched.?.final_url;
            start.module_fetch_options.response_referrer_policy = if (fetched.?.policy_container) |policy| policy.referrer_policy else .empty;
            // The global scope's policy container: the creator's, for a
            // data: or blob: script. Fails closed: a clone that cannot be
            // made is the start's failure, never a worker without its
            // creator's policies.
            start.policy_container = workerPolicyContainer(allocator, &fetched.?, self.owner_realm) catch return self.fireError();
        }
        // 10. The constructor key, type and credentials.
        start.shared = sharedScopeOf(allocator, self) catch return self.fireError();

        startSharedWorker(allocator, &start, manager, key, self.inside_end.?) catch |err| {
            log.debug("the shared worker's thread did not start: {}", .{err});
            return self.fireError();
        };
        // The worker's thread took the reserved client, and the request with
        // its relay.
        reserved_client = start.service_worker_client;
        // The worker's loop has the inside end now, and the SharedWorker's
        // pending activity is the worker's start's: its outcome - started,
        // or `error` - ends it (`OwnerSteps.started`, `.start_failed`).
        self.inside_end = null;
        self.hold_passed = true;
    }

    /// Queue a global task on the owner's loop to fire `error` at worker
    /// (the manager's step 4.1; onComplete 1.1) - on the loop's own task
    /// queue, behind the CSP violation a blocked fetch reported there.
    fn fireError(self: *SharedConnect) void {
        const report = ErrorReport.startFailed(self.allocator, self.ownerWorker()) catch return;
        // A global task of the SharedWorker's relevant global: dropped once
        // its page is gone, when the SharedWorker's global's end has ended
        // its pending activity (`ErrorReport.run`). A realm with no loop
        // fires nothing, and `finish` ends the hold.
        runtime.global_tasks.queueRealmGlobalTask(self.owner_realm, .dom_manipulation, ErrorReport.run, report, ErrorReport.drop) catch {
            ErrorReport.drop(report);
            return;
        };
        // The SharedWorker's pending activity is the error task's now: it
        // ends when the event has fired.
        self.hold_passed = true;
    }
};

fn sharedScopeOf(allocator: Allocator, connect: *const SharedConnect) !SharedScope {
    const origin = try allocator.dupe(u8, connect.origin);
    errdefer allocator.free(origin);
    const url = try allocator.dupe(u8, connect.url);
    errdefer allocator.free(url);
    return .{
        .constructor_origin = origin,
        .constructor_url = url,
        .name = try allocator.dupe(u8, connect.name),
        .worker_type = connect.worker_type,
        .credentials = connect.credentials,
        .extended_lifetime = connect.extended_lifetime,
    };
}

/// Start a shared worker on a thread of its own: a link whose owner's loop is
/// the manager's home's - the Profile thread's (SharedWorkerManager.Home) -
/// or, for a Browser with no Profile, the creator's (the Browser's window
/// loop), which hears the worker's end; registered with that home's - or
/// the Browser's - WorkerRegistry, whose end joins every worker thread, and
/// with its shared worker manager under `key`, its owner set the creator's
/// Document; then its first `connect`, on `inside_end`, posted to its loop,
/// where it waits until the script has run ("run a worker" onComplete 13).
/// `allocator` is the home's memory (the Profile's heap), or the creator's.
/// On success `start.policy_container`, `start.shared`, `start.request` with
/// its `start.csp_relay`, and `inside_end` are taken; on failure the caller
/// still holds them, and nothing runs.
fn startSharedWorker(
    allocator: Allocator,
    start: *WorkerStart,
    manager: *SharedWorkerManager,
    key: SharedWorkerManager.Key,
    inside_end: *anyopaque,
) !void {
    const creator_sink = start.owner_realm.task_sink orelse return error.NoEventLoop;
    const home = manager.home;
    const owner_sink = if (home) |h| h.sink else creator_sink;
    const registry = if (home) |h| h.scope.of(WorkerRegistry) catch null else WorkerRegistry.of(start.owner_realm);
    start.browser_scope = if (home) |h| h.scope else null;
    const link = try WorkerLink.create(allocator, owner_sink);
    // The registry's, the manager's and the thread's references keep it; a
    // shared worker has no object holding an owner side of its own. Its
    // `owner_realm` stays null: no realm's end terminates it - its owner
    // set's emptying does (`sharedWorkerOwnerGone`).
    defer link.release();
    if (registry) |r| try r.register(link);
    errdefer if (registry) |r| r.unregister(link);

    const shared = start.shared orelse return error.NotShared;
    const thread_host = try ThreadHost.create(allocator, start);
    errdefer thread_host.destroyUnstarted();
    const owner_end = try allocator.create(OwnerEnd);
    errdefer allocator.destroy(owner_end);
    owner_end.* = .{ .allocator = allocator, .owner = start.owner_worker, .registry = registry, .manager = manager };

    try manager.add(key, shared.options(), link, thread_host, ownerOf(start.owner_realm));
    errdefer manager.remove(link);

    // Its sink a reference from here on: the end's, which releases it.
    _ = owner_end.owner.retainSink();
    errdefer owner_end.owner.releaseSink();
    try WorkerThread.spawn(allocator, link, thread_host.asHost(), owner_end.asOwner(), registry);
    // The thread has them now.
    start.policy_container = null;
    start.shared = null;
    start.service_worker_client = null;
    start.request = null;
    start.csp_relay = null;
    // The SharedWorker that started it hears its start's outcome from the
    // thread itself (`ThreadHost.reportStarted`, `.reportStartFailure`).
    _ = postConnect(allocator, link, thread_host, inside_end, null);
}

/// The owner a Document's realm is in an owner set: the realm, its Browser
/// and its window loop (SharedWorkerManager.Owner) - one Profile's
/// Browsers share the set.
fn ownerOf(realm: runtime.Context) SharedWorkerManager.Owner {
    return .{ .realm = realm, .scope = realm.browser_scope, .sink = realm.task_sink };
}

/// The WorkerRegistry the manager's workers - and the workers they own -
/// are in: its home's (a Profile's), else `realm`'s Browser's.
fn sharedRegistryOf(manager: *SharedWorkerManager, realm: runtime.Context) ?*WorkerRegistry {
    if (manager.home) |home| return home.scope.existing(WorkerRegistry);
    return WorkerRegistry.existingOf(realm);
}

/// Post the manager's steps 5.5-5.7 (or "run a worker" onComplete 3, 5 and
/// 13) to the shared worker's loop: a new inside port on `end` (taken) and
/// `connect` at its global scope, once its script has run. A worker ending
/// first drops it, and the end is discarded - its SharedWorker's port hears
/// `close`. `owner` is a SharedWorker that joined the worker (null: the one
/// that started it): its pending activity passes to the task, which ends it
/// when it runs or is dropped - with `error` first when the worker's start
/// failed (`Connect`). False when the task could not be made: the end is
/// discarded, and the caller keeps `owner`'s pending activity. Owner's
/// thread. Pub for tests/html/cdp2_shared_worker_async_start_test.zig: a
/// connect dropped by a sink that closed after the manager matched the
/// worker is a race no other path reaches on demand.
pub fn postConnect(allocator: Allocator, link: *WorkerLink, host: *anyopaque, end: *anyopaque, owner: ?OwnerWorker) bool {
    const task = allocator.create(Connect) catch {
        message_ports.discard(end);
        return false;
    };
    task.* = .{ .allocator = allocator, .link = link.retain(), .thread_host = @ptrCast(@alignCast(host)), .end = end, .owner = if (owner) |joined| joined.retainSink() else null };
    // A closed sink drops it, on this thread.
    _ = link.worker_sink.post(.{ .run = Connect.run, .drop = Connect.drop, .data = task, .source = .dom_manipulation });
    return true;
}

/// A `connect` for a shared worker, as a task of its loop: the channel end
/// that becomes its inside port.
///
/// A SharedWorker that joined the worker before its script ran (the
/// manager's steps found its global scope, made in "run a worker" before the
/// fetch) waits for it here, kept alive until this task runs or is dropped,
/// as Blink keeps a SharedWorker while it is being connected
/// (SharedWorker::HasPendingActivity: is_being_connected_, cleared by
/// SharedWorkerClient's OnConnected or OnScriptLoadFailed).
///
/// When the worker's start fails, every SharedWorker connected to it gets
/// `error` - not only the one that started it, which is all "run a worker"
/// onComplete step 1 names. All three browsers tell each client (golden rule
/// 2; their source read, not copied):
/// - Chromium 461c62b66d content/browser/worker_host/shared_worker_host.cc
///   (BSD-3): SharedWorkerHost::OnScriptLoadFailed sends OnScriptLoadFailed
///   to every client, and so does ~SharedWorkerHost while `started_` is false;
/// - Gecko (mozilla-firefox/firefox main, 2026-12-07)
///   dom/workers/sharedworkers/SharedWorkerManager.cpp (MPL-2.0):
///   CreationFailed and ErrorReceived send SendError to every actor;
/// - WebKit (main, 2026-12-07) Source/WebKit/NetworkProcess/SharedWorker/
///   WebSharedWorkerServer.cpp (BSD-2):
///   didFinishFetchingSharedWorkerScript gives the fetch's error to every
///   shared worker object.
///
/// A worker that ends before it started without failing (terminated
/// meanwhile, Target.closeTarget during its script's fetch) tells its
/// joiners nothing, which is the majority: Gecko's
/// dom/workers/remoteworkers/RemoteWorkerController.cpp Shutdown, run while
/// the worker is pending, calls no observer, and WebKit's
/// WebSharedWorkerServer::shutDownSharedWorker notifies no object. Only
/// Chromium's destructor sends OnScriptLoadFailed then.
const Connect = struct {
    allocator: Allocator,
    /// A reference: `drop` reads the worker's start's outcome from it on
    /// whichever thread drops the task.
    link: *WorkerLink,
    /// The worker's thread host: read only by `run`, on the worker's thread,
    /// while its loop runs (the host goes after the loop has ended, and a
    /// task never run is dropped, not run).
    thread_host: *ThreadHost,
    end: *anyopaque,
    /// The SharedWorker that joined the worker, whose pending activity this
    /// task holds - its sink a reference - null for the one that started it.
    owner: ?OwnerWorker,

    fn run(data: ?*anyopaque) void {
        const self: *Connect = @ptrCast(@alignCast(data.?));
        const allocator = self.allocator;
        const link = self.link;
        const end = self.end;
        const thread_host = self.thread_host;
        const owner = self.owner;
        allocator.destroy(self);
        defer link.release();
        if (thread_host.host) |host| host.connectInsidePort(end) else message_ports.discard(end);
        // Connected: no `error` can come from the worker's start any more
        // (Blink's OnConnected).
        if (owner) |joined| {
            postStartOutcome(allocator, link, joined, .started);
            joined.releaseSink();
        }
    }

    /// Never run: the worker is ending - or its start failed. Any thread:
    /// the worker's, as its loop drops its tasks, or the poster's, whose post
    /// its closed sink refused. The end is discarded (thread-safe), no engine
    /// touched; a joined SharedWorker hears its outcome on its own loop.
    fn drop(data: ?*anyopaque) void {
        const self: *Connect = @ptrCast(@alignCast(data.?));
        const allocator = self.allocator;
        const link = self.link;
        const end = self.end;
        const owner = self.owner;
        allocator.destroy(self);
        defer link.release();
        message_ports.discard(end);
        if (owner) |joined| {
            postStartOutcome(allocator, link, joined, if (link.startFailed()) .start_failed else .started);
            joined.releaseSink();
        }
    }
};

/// Post a worker's start's outcome for `owner` - the worker object it is for
/// - to that object's loop (`link.owner_sink`): `error` at it when the start
/// failed, and in any case the end of the pending activity it holds for the
/// start (`OwnerSteps.start_failed`, `.started`). A global task of the
/// object's relevant global (OwnerWorker.global): a closed sink, or a gone
/// global, drops it. Any thread.
fn postStartOutcome(allocator: Allocator, link: *WorkerLink, owner: OwnerWorker, kind: enum { started, start_failed }) void {
    const report = switch (kind) {
        .started => ErrorReport.started(allocator, owner),
        .start_failed => ErrorReport.startFailed(allocator, owner),
    } catch return;
    _ = owner.sinkVia(link).post(.{
        .run = ErrorReport.run,
        .drop = ErrorReport.drop,
        .data = report,
        .source = switch (kind) {
            .started => .internal,
            .start_failed => .dom_manipulation,
        },
        .global = owner.global.global,
        .global_generation = owner.global.generation,
    });
}

/// HTML "initialize a worker global scope's policy container" for a worker
/// whose script `fetched` is, created by the global whose realm is
/// `owner_realm`: a clone of the owner's for a local URL (a data: or blob:
/// script - for blob:, "create a policy container from a fetch response"
/// step 1 takes its blob URL entry's environment's, which is the creator's
/// here: the blob store answers only the creator's origin), else the
/// response's. A new container when neither can be had: an owner whose
/// global has no policy container to give.
///
/// Fails closed: a clone that cannot be allocated is OutOfMemory, and the
/// caller fails the worker's start (an `error` event at the Worker or
/// SharedWorker). It used to fall back to a NEW container - no CSP list, the
/// default referrer policy - so a data: or blob: worker whose creator's
/// container could not be cloned ran without its creator's policies (lane
/// leaks2; tests/html/worker_policy_container_oom_test.zig).
pub fn workerPolicyContainer(allocator: Allocator, fetched: *workers.FetchedScript, owner_realm: runtime.Context) error{OutOfMemory}!fetch_mod.internal.PolicyContainer {
    const PolicyContainer = fetch_mod.internal.PolicyContainer;
    // Step 2: the response's, when a network fetch made one. Upgrade
    // Insecure Requests 3.3: a worker inherits its creator's insecure
    // requests policy ("set up a worker environment settings object").
    if (fetched.takePolicyContainer()) |container| {
        var result = container;
        // "Obtain an embedder policy" step 2: an environment that is not a
        // secure context gets a new policy. The worker's is a secure context
        // only when its owner is one too (HTML 8.1.3.5 step 1.2);
        // script_fetch could ask only the worker's URL.
        if (!ownerIsSecureContext(owner_realm)) {
            // A new policy: setting it allocates nothing, and cannot fail.
            result.setEmbedderPolicy(.{}) catch unreachable;
        }
        if (creatorPolicyContainer(owner_realm)) |owner| {
            if (owner.upgradesInsecureRequests()) result.inherited_upgrade_insecure_requests = true;
            // UIR 3.3 also inherits navigation tuples. Omitting that copy
            // here is unobservable: their sole reader (4.1 step 2.4) handles
            // navigation requests, which a dedicated/shared worker cannot
            // issue. Local workers below still clone the whole container.
        }
        return result;
    }
    // Step 1: "If workerGlobalScope's url is local but its scheme is not
    // "blob"": a clone of its owner's - the one owner a dedicated worker,
    // or a shared worker's creator, has.
    if (creatorPolicyContainer(owner_realm)) |owner| return owner.clone(allocator);
    return PolicyContainer.init(allocator);
}

/// The outside settings' referrer source. BORROWED on the creating
/// thread for the synchronous root-script fetch only. A srcdoc Window's
/// settings hook resolves its ancestor source, as requestClient does.
pub fn creatorReferrerSource(realm: runtime.Context) ?[]const u8 {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    const settings = @import("dom").global_settings.of(global) orelse return null;
    return if (settings.referrer_source) |source_of| source_of(global) else realm.documentUrl();
}

/// The policy container of the global whose realm is `realm`: the
/// worker's creator's settings object's.
pub fn creatorPolicyContainer(realm: runtime.Context) ?*const fetch_mod.internal.PolicyContainer {
    // A creator realm whose record, global or settings cannot be found has a
    // policy container nobody can read: the unavailable one, which blocks
    // every CSP decision - never null, which a data: or blob: worker took as
    // "no policy" (lane leaks6). A global that keeps no container (no hook,
    // or a hook answering null - a Window not yet given a document) is still
    // null.
    const unavailable = &fetch_mod.internal.PolicyContainer.unavailable;
    const record = realm.getRealm() orelse return unavailable;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return unavailable));
    const settings = @import("dom").global_settings.of(global) orelse return unavailable;
    const container_of = settings.policy_container orelse return null;
    return container_of(global);
}

/// The cookie jar of the global whose realm is `realm`: the worker's
/// creator's settings object's.
/// Whether the global of `realm` - a worker's owner - is a secure context.
fn ownerIsSecureContext(realm: runtime.Context) bool {
    const record = realm.getRealm() orelse return false;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return false));
    const settings = @import("dom").global_settings.of(global) orelse return false;
    return settings.is_secure_context(global);
}

/// HTML "run a worker" onComplete steps 5-9 for the worker `start` starts,
/// read on its owner's thread: its global scope's cross-origin isolated
/// capability.
///
/// - A shared worker's agent is its own agent cluster (isTopLevel), whose
///   cross-origin isolation mode step 5 sets - "concrete", Crane's choice
///   (BrowsingContext.CrossOriginIsolationMode) - when its embedder policy
///   is compatible with cross-origin isolation: step 7 grants it then.
/// - A dedicated worker's agent is in its owner's cluster, and step 8 makes
///   its capability false whenever its owner's is: its owner's capability
///   (which only a "concrete" cluster grants), except for a data: URL
///   (step 9).
fn workerCrossOriginIsolated(start: *const WorkerStart) bool {
    if (start.shared != null) {
        const container = if (start.policy_container) |*c| c else return false;
        return container.embedderPolicy().value.compatibleWithCrossOriginIsolation();
    }
    if (std.ascii.startsWithIgnoreCase(start.script_url, "data:")) return false;
    return agent_clusters.crossOriginIsolatedCapability(null, start.owner_realm);
}

/// Whether the agent cluster of the worker `start` starts has a cross-origin
/// isolation mode other than "none" when its realm is made (HTML "create a
/// new realm" step 5), read on its owner's thread:
///
/// - a shared worker's agent starts a cluster of its own (isTopLevel), whose
///   mode "run a worker" onComplete step 5 sets to "concrete" when its
///   embedder policy is compatible with cross-origin isolation (the spec notes
///   "This really ought to be set when the agent cluster is created", i.e.
///   before "create a new realm" step 5). Golden rule 2, "the spec was
///   updated and at least one browser ships it": the step came with
///   whatwg/html PR #4734 ("Raise the bar for SharedArrayBuffer via
///   postMessage()", merged 2020-07-08 as c9d8983a8b, "Add the cross-origin
///   isolated primitive"; then "require-corp", now "compatible with
///   cross-origin isolation"), and Safari 27.2 ships cross-origin isolated
///   COEP SharedWorkers (wpt.fyi 2358bd4835: `cross-origin-isolated-
///   permission-worker.https.window.js` `shared_worker (withCoopCoep: true)`
///   S PASS, `window-sharedworker-failure.https.html` S OK 1/1). Chrome 157
///   and Firefox 160 (both TIMEOUT 0/1 there) lag rather than decline:
///   Chromium 1a444eb868a0 content/browser/worker_host/
///   shared_worker_service_impl.cc SharedWorkerServiceImpl::CreateWorker
///   assumes a worker of an isolated creator "is non-isolated because we
///   don't know its COEP header", with a TODO (crbug.com/40122193) to place
///   it once its script is loaded; Gecko 364f744e37ec
///   dom/workers/remoteworkers/RemoteWorkerManager.cpp MatchRemoteType keeps
///   shared and service workers out of COOP+COEP processes as "an
///   intermediary step", "the ultimate goal" being their script's headers
///   (bug 1595206). Matching `workerCrossOriginIsolated` keeps
///   `self.crossOriginIsolated` and `SharedArrayBuffer` exposure consistent
///   for COEP SharedWorkers (lane smalls3 item 5a, ruling smalls3-7);
/// - a dedicated worker's agent is in its owner's cluster ("obtain a
///   worker/worklet agent" step 3), whose mode it shares - a data: URL's too:
///   step 9 takes only its capability away.
fn workerAgentClusterIsolated(start: *const WorkerStart) bool {
    if (start.shared != null) {
        const container = if (start.policy_container) |*c| c else return false;
        return container.embedderPolicy().value.compatibleWithCrossOriginIsolation();
    }
    return agent_clusters.crossOriginIsolationMode(start.owner_realm);
}

/// Whether a service worker's agent cluster is cross-origin isolated: its
/// script's embedder policy is compatible with cross-origin isolation.
///
/// Service Workers sets no mode for the cluster "obtain a service worker
/// agent" makes, and gives the global scope no cross-origin isolated
/// capability of its own; the browsers do not leave it there (golden rule 2,
/// no newer spec): Chrome 157 and Safari 27.2 make a service worker whose
/// script has COOP and COEP cross-origin isolated, Firefox 160 does not
/// (html/cross-origin-embedder-policy/cross-origin-isolated-permission-
/// worker.https.window.js "service_worker (withCoopCoep: true)": C PASS,
/// F FAIL, S PASS; withCoopCoep false: all three not isolated; wpt.fyi
/// 2358bd4835). Chrome's is "concrete" - its capability and its
/// SharedArrayBuffer (Blink's SharedArrayBufferConstructorEnabledCallback
/// reads the worker's SharedArrayBufferTransferAllowed) - as "run a worker"
/// step 7 gives a shared worker's. Without COOP and COEP no service worker
/// has the global in any of the three (html/infrastructure/safe-passing-of-
/// structured-data/shared-array-buffers/no-coop-coep.https.any.
/// serviceworker.html: C, F and S PASS).
fn serviceWorkerAgentClusterIsolated(start: *const ServiceThreadHost.Start) bool {
    const container = if (start.policy_container) |*c| c else return false;
    return container.embedderPolicy().value.compatibleWithCrossOriginIsolation();
}

/// A worker creator's mixed-content answer, read only on its own thread.
/// A nested data worker captures its owner's already-inherited restriction.
fn ownerProhibitsMixedSecurityContexts(realm: runtime.Context) error{OutOfMemory}!bool {
    const record = realm.getRealm() orelse return false;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return false));
    const settings = @import("dom").global_settings.of(global) orelse return false;
    const prohibits = settings.prohibits_mixed_security_contexts orelse return false;
    return try prohibits(global);
}

/// The owner's top-level site (Fetch "determine the network partition key"),
/// read in its realm on its thread and copied with `allocator` to cross to
/// the worker's. A nested worker's owner is a worker realm, whose answer is
/// the site it captured in turn. Shared workers use the creator's partition,
/// as their storage-key-based identity does.
/// A dedicated worker's copy of its owner's tab's user agent override, on
/// the owner's thread: a Window owner's top-level traversable's override
/// (html_core.window.host_overrides), or a dedicated worker owner's own copy.
fn ownerUserAgentOverride(allocator: Allocator, realm: runtime.Context) error{OutOfMemory}!UserAgentSnapshot {
    if (forScope(realm)) |owner| return owner.user_agent_override.clone(allocator);
    if (!realm.isWindow()) return .{};
    const record = realm.getRealm() orelse return .{};
    const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return .{}));
    const bc = @import("dom").browser_state.browsingContextOf(window) orelse return .{};
    return UserAgentSnapshot.of(allocator, &bc.getTop().host_overrides);
}

/// A dedicated worker's tab, and its owner worker's DevTools relay id, as
/// its DevTools target needs them (worker_inspection.Opening).
const OwnerDevtools = struct {
    tab: u64 = 0,
    frame: u64 = 0,
    parent: u64 = 0,
};

/// On the owner's thread: a Window owner's top-level traversable - the tab
/// whose page sessions auto-attach the worker - or a worker owner's own tab
/// and relay (a nested worker attaches on its owner worker's sessions).
fn ownerDevtools(realm: runtime.Context) OwnerDevtools {
    if (forScope(realm)) |owner| return .{
        .tab = owner.devtools_tab,
        .frame = owner.devtools_frame,
        .parent = if (owner.inspection) |relay| relay.id() else 0,
    };
    if (!realm.isWindow()) return .{};
    const record = realm.getRealm() orelse return .{};
    const window: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return .{}));
    const bc = @import("dom").browser_state.browsingContextOf(window) orelse return .{};
    return .{ .tab = bc.getTop().id, .frame = bc.id };
}

/// The user agent override of a worker global scope's realm `ctx` - a
/// dedicated worker's copy of its tab's - or null: its navigator and its
/// requests (the fetch user agent override reader) read it, on the worker's
/// thread. BORROWED for the worker's life.
pub fn userAgentOverrideOfRealm(ctx: runtime.Context) ?*const UserAgentSnapshot {
    const host = forScope(ctx) orelse return null;
    return &host.user_agent_override;
}

/// What a worker global scope's realm `ctx`'s requests carry: its creation
/// copy of its tab's user agent, and what its own DevTools sessions set
/// (`devtools_overrides`). On the worker's thread; BORROWED for the step.
pub const RequestOverrides = struct {
    creation: *const UserAgentSnapshot,
    devtools: *const html_core.window.host_overrides.HostOverrides,
};

pub fn requestOverridesOfRealm(ctx: runtime.Context) ?RequestOverrides {
    const host = forScope(ctx) orelse return null;
    return .{ .creation = &host.user_agent_override, .devtools = &host.devtools_overrides };
}

fn ownerTopLevelSite(allocator: Allocator, realm: runtime.Context) error{OutOfMemory}!?[]u8 {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    const site = (try @import("dom").global_settings.topLevelSiteOf(global)) orelse return null;
    defer global.ctx.allocator.free(site);
    return try allocator.dupe(u8, site);
}

/// A dedicated worker's settings snapshot, copied on its owner's thread.
/// The caller owns the result; failure cannot publish a partial snapshot.
pub fn creatorTopLevelOrigin(allocator: Allocator, realm: runtime.Context) error{OutOfMemory}!?[]u8 {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    const origin = (try @import("dom").global_settings.topLevelOriginOf(global)) orelse return null;
    defer global.ctx.allocator.free(origin);
    return try allocator.dupe(u8, origin);
}

/// The outside settings' "has cross-site ancestor" (HTML 8.1.3.2): the
/// creator realm `realm`'s global's, as its storage key records it
/// (dom.global_settings.hasCrossSiteAncestorOf) - what a worker's script
/// request, whose client the outside settings are, carries for its same-site
/// mode (Fetch "determine the same-site mode" step 4). A realm with no global
/// or no key: false; out of memory: true, the answer that shares less.
pub fn creatorHasCrossSiteAncestor(realm: runtime.Context) bool {
    const record = realm.getRealm() orelse return false;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return false));
    return (@import("dom").global_settings.hasCrossSiteAncestorOf(global) catch true) orelse false;
}

/// The storage key partition a dedicated or shared worker takes from its
/// creator - the realm `realm`, on its thread: its key's top-level site
/// (dom.global_settings.storageKeyForNonStoragePurposesOf), copied with
/// `allocator`, and HTML's "has cross-site ancestry": "1. If outside
/// settings's has cross-site ancestor is true, then return true. 2. If
/// worker global scope's url's scheme is "data", then return true. 3. Return
/// false." A dedicated worker's top-level origin is its owner's (HTML); a
/// shared worker's is implementation-defined, and Chromium keys a shared
/// worker by its creator's storage key - which SharedWorker matching
/// compares too. A creator with no key gives none (the worker then keys by
/// its own origin's site).
fn creatorStoragePartition(allocator: Allocator, realm: runtime.Context, script_url: []const u8) error{OutOfMemory}!struct { top_level_site: ?[]u8, has_cross_site_ancestor: bool, top_level_nonce: ?u128 = null, origin_nonce: ?u128 = null } {
    const is_data = std.ascii.startsWithIgnoreCase(script_url, "data:");
    const record = realm.getRealm() orelse return .{ .top_level_site = null, .has_cross_site_ancestor = is_data };
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return .{ .top_level_site = null, .has_cross_site_ancestor = is_data }));
    const key = (try @import("dom").global_settings.storageKeyForNonStoragePurposesOf(global)) orelse
        return .{ .top_level_site = null, .has_cross_site_ancestor = is_data };
    return .{
        .top_level_site = try allocator.dupe(u8, key.top_level_site),
        .has_cross_site_ancestor = key.has_cross_site_ancestor or is_data,
        .top_level_nonce = key.top_level_nonce,
        // HTML worker settings: data: creates a fresh opaque origin; a
        // blob: worker inherits the creator's captured opaque identity.
        .origin_nonce = if (is_data) null else key.origin_nonce,
    };
}

fn creatorCookieJar(realm: runtime.Context) ?*CookieJar {
    const record = realm.getRealm() orelse return null;
    const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
    return @import("dom").global_settings.cookieJarOf(global);
}

// ============================================================================
// import() in a worker - the agent's host hooks
// ============================================================================

/// The scope supplement that carries a Browser's
/// BrowserConfig.js_memory_limit to its worker agents (agent_memory_limit.zig;
/// GH #418): Browser.init writes it.
pub const AgentMemoryLimit = @import("agent_memory_limit.zig").AgentMemoryLimit;

/// The memory limit a worker agent made in `scope` gets: its Browser's
/// BrowserConfig.js_memory_limit, or null for the engine's own ceiling.
fn workerMemoryLimit(scope: ?*runtime.BrowserScope) ?usize {
    return @import("agent_memory_limit.zig").forWorkersOf(scope orelse return null);
}

/// A worker agent's host hooks (HTML "obtain a dedicated/shared worker
/// agent", which `WorkerHost.initOnThread` does): HostLoadImportedModule for
/// import() and HostGetImportMetaProperties for the modules it loads. The
/// hooks' `host` is the WorkerHost. (Only an engine with modules calls them.)
const worker_hooks: engine.HostHooks = .{
    .loadImportedModule = if (module_script.supported) loadImportedModule else null,
    .importMetaUrl = if (module_script.supported) module_script.importMetaUrl else null,
    .importMetaResolve = if (module_script.supported) importMetaResolve else null,
    // HTML 8.1.6.4 HostPromiseRejectionTracker, and "perform a microtask
    // checkpoint" step 5 - the unhandledrejection and rejectionhandled events
    // at the worker's global scope. A worker agent had neither, so no worker
    // ever heard one.
    .promiseRejectionTracker = rejected_promises.hooks.promiseRejectionTracker,
    .afterMicrotaskCheckpoint = @import("microtask_checkpoint.zig").afterMicrotaskCheckpoint,
    // HTML 8.1.6.2 HostEnsureCanCompileStrings, 8.1.6.3 HostGetCodeForEval
    // and the WebAssembly JS API's HostEnsureCanCompileWasmBytes, as a
    // window agent's (browser/Browser.zig window_agent_hooks): eval,
    // Function and WebAssembly compilation in a worker are checked against
    // its global scope's CSP list, and Trusted Types' default policy runs
    // over a string first. Without them a worker compiled anything.
    .ensureCanCompileStrings = code_generation.hooks.ensureCanCompileStrings,
    .getCodeForEval = code_generation.hooks.getCodeForEval,
    .ensureCanCompileWasmBytes = code_generation.hooks.ensureCanCompileWasmBytes,
    .agentClusterOf = @import("agent_clusters.zig").agentClusterOf,
    .crossOriginIsolatedCapability = @import("agent_clusters.zig").crossOriginIsolatedCapability,
    // WebAssembly Web API 2: compileStreaming and instantiateStreaming
    // ([Exposed=(Window,Worker)]), as a window agent's.
    .compilePotentialWebAssemblyResponse = if (webassembly_streaming.supported) webassembly_streaming.compilePotentialWebAssemblyResponse else null,
    // HTML 8.1.4.5: the worker's script reached its memory limit - the
    // worker is killed, never its owner or the process (GH #418).
    .scriptExceededMemoryLimit = if (engine.capabilities.memory_limit != .unsupported) scriptExceededMemoryLimit else null,
};

/// engine.HostHooks.scriptExceededMemoryLimit for a worker agent: HTML "kill
/// a worker" - the user agent may run it "at any time" - for a worker whose
/// script reached its memory limit ([ruling oom418-1] R2, Node's model:
/// v24.12.0 src/node_worker.cc Worker::NearHeapLimit ends only that worker;
/// in Chrome the whole renderer process, its owner's tabs with it, ends).
/// Record and post only, from inside the engine's collection on the worker's
/// thread: step 1, the closing flag (WorkerLink.requestClose - an atomic,
/// no wait), noted on the agent's host too. Step 3 is the engine's own (the
/// script is terminated, for good). The worker's loop sees the flag as the
/// script unwinds into it - every wait of that loop checks it first - and
/// step 2 discards the worker's tasks as its thread ends (WorkerThread step
/// a). Step 4, emptying the owner side's port message queue, is the owner's
/// terminate() alone: a killed worker's messages already posted may still
/// arrive.
fn scriptExceededMemoryLimit(host: ?*anyopaque, _: *engine.Agent) void {
    const agent_host: *html_core.agent_host.AgentHost = @ptrCast(@alignCast(host orelse return));
    agent_host.noteMemoryLimitExceeded();
    const worker: *WorkerHost = @alignCast(@fieldParentPtr("agent_host", agent_host));
    _ = worker.link.requestClose();
}

/// A worker's module evaluation promise, waiting to settle. Its host is
/// read only while it still runs the realm (`forScope`): its reactions run in
/// the realm, which its host outlives.
const PendingModuleEvaluation = struct {
    allocator: std.mem.Allocator,
    host: *WorkerHost,
    realm: runtime.Context,

    const steps: engine.PromiseReactionSteps = .{
        .fulfilled = settled,
        .rejected = rejected,
        .dropped = dropped,
    };

    fn liveHost(self: *const PendingModuleEvaluation) ?*WorkerHost {
        const host = forScope(self.realm) orelse return null;
        return if (host == self.host and host.runsTasks()) host else null;
    }

    fn settled(data: ?*anyopaque, _: runtime.JSValue) void {
        dropped(data);
    }

    /// Fulfilled, or ended without a step (the realm ended first): freed.
    fn dropped(data: ?*anyopaque) void {
        const self: *PendingModuleEvaluation = @ptrCast(@alignCast(data orelse return));
        self.allocator.destroy(self);
    }

    fn rejected(data: ?*anyopaque, reason: runtime.JSValue) void {
        const self: *PendingModuleEvaluation = @ptrCast(@alignCast(data orelse return));
        defer self.allocator.destroy(self);
        const host = self.liveHost() orelse return;
        host.reportValue(self.realm, reason);
    }
};

/// HTML HostGetImportMetaProperties steps 4-6 in a worker -
/// `HostHooks.importMetaResolve`: resolve a module specifier against
/// `base_url` in the worker whose realm is `realm` (a worker global's import
/// map is empty). OWNED (`allocator`), or null for the TypeError.
fn importMetaResolve(host: ?*anyopaque, realm: runtime.Context, base_url: []const u8, specifier: []const u8, allocator: Allocator) ?[]u8 {
    const agent_host: *html_core.agent_host.AgentHost = @ptrCast(@alignCast(host orelse return null));
    const self: *WorkerHost = @alignCast(@fieldParentPtr("agent_host", agent_host));
    if (self.realm != realm) return null;
    const env = self.moduleEnvironment() orelse return null;
    const url = module_script.resolve(&env, specifier, base_url) orelse return null;
    defer env.context_instance.ctx.allocator.free(url);
    return allocator.dupe(u8, url) catch null;
}

/// FinishLoadingImportedModule for an import(): ends the host's hold on
/// `request`.
fn finishImport(request: *engine.ImportRequest, outcome: engine.DynamicImportOutcome) void {
    if (module_script.supported) engine.finishDynamicImport(request, outcome);
}

/// FinishLoadingImportedModule with ThrowCompletion(a new TypeError).
fn finishImportWithTypeError(realm: runtime.Context, request: *engine.ImportRequest, message: []const u8) void {
    const exception = engine.createSimpleException(realm, .TypeError, message) catch
        return finishImport(request, .{ .failure = runtime.JSValue.jsUndefined });
    defer exception.release();
    finishImport(request, .{ .failure = exception.value });
}

/// HTML HostLoadImportedModule(referrer, moduleRequest, loadState: undefined,
/// payload) for an import() in a worker - `HostHooks.loadImportedModule`.
///
/// Spec: https://html.spec.whatwg.org/multipage/webappapis.html#hostloadimportedmodule
/// Every path finishes `request`.
fn loadImportedModule(
    host: ?*anyopaque,
    realm: runtime.Context,
    referrer: engine.ImportReferrer,
    specifier: []const u8,
    type_attribute: ?[]const u8,
    request: *engine.ImportRequest,
) void {
    const agent_host: *html_core.agent_host.AgentHost = @ptrCast(@alignCast(host orelse
        return finishImportWithTypeError(realm, request, "import() is not supported here")));
    const self: *WorkerHost = @alignCast(@fieldParentPtr("agent_host", agent_host));
    // Only the worker's own realm has its settings object.
    if (self.realm != realm or !self.runsTasks())
        return finishImportWithTypeError(realm, request, "import() in a worker that has ended");
    // Steps 1-2: settingsObject is the current settings object - this
    // worker's. "If settingsObject's global object implements
    // WorkletGlobalScope or ServiceWorkerGlobalScope and loadState is
    // undefined" - an import() call, or a dependency of the module it
    // imports - "perform FinishLoadingImportedModule(referrer,
    // moduleRequest, payload, ThrowCompletion(a new TypeError))" and
    // return: nothing is resolved or fetched, and the TypeError settles the
    // promise within the current microtask checkpoint (the engine's
    // ContinueDynamicImport). Every import() a service worker makes ends
    // here; its static imports are its module graph's, loaded by Update and
    // Run Service Worker (the module worker script graph), not by this
    // hook.
    if (self.service != null)
        return finishImportWithTypeError(realm, request, "import() is not allowed in a ServiceWorkerGlobalScope");
    const env = self.moduleEnvironment() orelse
        return finishImportWithTypeError(realm, request, "import() in a worker that has ended");

    // Steps 1-6: the settings object is the current one - the worker's - and
    // the referencing script is the referrer's [[HostDefined]] when there is
    // one: its base URL is what the specifier resolves against. With none
    // (an event handler, eval, a setup script) it is the settings object's
    // API base URL: for a worker, its global scope's URL - its script's.
    const base_url: []const u8 = switch (referrer) {
        .module => |host_defined| if (module_script.scriptOf(realm, host_defined)) |script| script.base_url else self.script_url,
        .script => |host_defined| module_script.classicScriptBaseUrl(host_defined),
        .realm => self.script_url,
    };
    // Steps 5-6: fetchOptions - the default classic script fetch options,
    // or the new descendant script fetch options for referencingScript's;
    // step 14's referrer is referencingScript's base URL, "client" without
    // one.
    const referencing: ?struct { options: module_script.FetchOptions, url: []const u8 } = switch (referrer) {
        .module => |host_defined| if (module_script.scriptOf(realm, host_defined)) |script| .{ .options = script.descendantFetchOptions(), .url = script.base_url } else null,
        .script => |host_defined| .{ .options = module_script.classicScriptOf(host_defined).descendantFetchOptions(), .url = base_url },
        .realm => null,
    };

    // Steps 7.1.4-7.1.5 (for the one request an import() makes): module type
    // allowed - "css" only where CSSStyleSheet is exposed, which a worker's
    // global is not - or a TypeError.
    const module_type = module_script.moduleTypeFromAttribute(type_attribute) orelse
        return finishImportWithTypeError(realm, request, "Unsupported module type");
    if (!env.moduleTypeAllowed(module_type)) return finishImportWithTypeError(realm, request, "Unsupported module type");

    // Steps 8-9: resolve a module specifier, or reject with its TypeError.
    const url = module_script.resolve(&env, specifier, base_url) orelse
        return finishImportWithTypeError(realm, request, "Failed to resolve module specifier");
    defer realm.allocator.free(url);

    // Step 14: fetch a single imported module script. A worker's goes
    // through its module loader, as a Window's does (a service worker's
    // never gets here: step 2): the request starts now (a blob: URL
    // revoked right after import() still loads), joins a fetch of the same
    // URL in flight, and a failure leaves no module map entry. The import
    // finishes from a task of the worker's loop - or from a microtask, when
    // the whole graph is in the module map already.
    var options: module_script.FetchOptions = if (referencing) |r| r.options else .{};
    options.integrity = env.resolveIntegrity(url);
    self.startImport(url, module_type, options, if (referencing) |r| r.url else "", request) catch
        return finishImportWithTypeError(realm, request, "Failed to start module fetch");
}

/// An import() its worker's module loader is loading: the engine request,
/// finished by exactly one of `done` and `gone`, which free this.
const LoaderImport = struct {
    host: *WorkerHost,
    request: *engine.ImportRequest,

    /// The graph's onComplete: FinishLoadingImportedModule with its record
    /// - ContinueDynamicImport (link, evaluate, settle) is the engine's - or
    /// with its error to rethrow, or a TypeError for a null graph.
    fn done(context: *anyopaque, result: ?*module_script.ModuleScript) void {
        const self: *LoaderImport = @ptrCast(@alignCast(context));
        const host = self.host;
        const request = self.request;
        host.allocator.destroy(self);
        const realm = host.realm orelse return finishImport(request, .{ .failure = runtime.JSValue.jsUndefined });
        const graph = result orelse return finishImportWithTypeError(realm, request, "Failed to fetch dynamically imported module");
        if (graph.error_to_rethrow) |reason| return finishImport(request, .{ .failure = reason.value });
        const record = graph.record orelse return finishImportWithTypeError(realm, request, "Failed to load dynamically imported module");
        finishImport(request, .{ .module = record });
    }

    /// The loader canceled the graph - the worker is ending, or its loop
    /// dropped the graph's task: finishing releases the request's owners
    /// while the agent lives; nothing observes the rejection.
    fn gone(context: *anyopaque) void {
        const self: *LoaderImport = @ptrCast(@alignCast(context));
        const request = self.request;
        self.host.allocator.destroy(self);
        finishImport(request, .{ .failure = runtime.JSValue.jsUndefined });
    }
};

// WorkerHost's side of import(), its module map included.
const WorkerModules = struct {
    /// The module loading environment for the worker's realm: its global
    /// scope, its module map, and no import map (a worker global's import map
    /// is empty).
    fn moduleEnvironment(self: *WorkerHost) ?module_script.Environment {
        const global_scope = self.global_scope orelse return null;
        return .{
            .allocator = self.allocator,
            .context_instance = global_scope,
            .map = .{ .context = self, .getFn = &mapGet, .putFn = &mapPut },
            // CSSStyleSheet is not exposed in a worker: a CSS module request
            // is a TypeError, and nothing is fetched for it.
            .css_allowed = false,
            // A service worker keeps the modules its graph imports in its
            // script resource map (ServiceHooks.module_fetched).
            .fetched = if (self.service != null) .{ .context = self, .run = &serviceModuleFetched } else null,
            // HTML "fetch a module worker script graph": the graph's
            // descendants are fetched with the worker's destination. A
            // service worker's environment serves only its static graph
            // (its import() rejects, HostLoadImportedModule step 2), so its
            // modules are "serviceworker" requests (Chrome; Safari at
            // install - soft-update-fetch-metadata's module case, wpt.fyi
            // 23b0b89b1a). For dedicated/shared workers this default serves
            // import(); executeModuleScript sets "worker"/"sharedworker"
            // for the initial static graph (HTML fetch-module-worker-graph
            // step 1's destination; Gecko TYPE_INTERNAL_WORKER_STATIC_MODULE
            // and WebKit WorkerModuleScriptLoader::load do the same).
            .script_destination = if (self.service != null) .serviceworker else .script,
        };
    }

    /// module_script.Environment.fetched for a service worker: a good
    /// response for a module its graph imported is handed to the manager
    /// (ServiceHooks.module_fetched); a network error, a status that is not
    /// an ok status or a MIME type that is not JavaScript is not kept (a bad
    /// import script response, which an update would ignore).
    fn serviceModuleFetched(context: *anyopaque, url: []const u8, response: *const fetch_mod.internal.InternalResponse) void {
        const self: *WorkerHost = @ptrCast(@alignCast(context));
        const service = self.service orelse return;
        const hook = service.hooks.module_fetched orelse return;
        if (response.response_type == .@"error" or response.status < 200 or response.status > 299) return;
        const content_type = response.header_list.getFirstValue("Content-Type") orelse return;
        if (!module_script.isJavaScriptMimeType(content_type)) return;
        const body = if (response.body) |b| b.getBytes() else "";
        hook(service.manager, service.worker_id, url, content_type, body);
    }

    fn mapGet(context: *anyopaque, key: []const u8) ?*anyopaque {
        const self: *WorkerHost = @ptrCast(@alignCast(context));
        return self.modules.get(key);
    }

    fn mapPut(context: *anyopaque, key: []const u8, value: *anyopaque) bool {
        const self: *WorkerHost = @ptrCast(@alignCast(context));
        const owned_key = self.allocator.dupe(u8, key) catch return false;
        const entry = self.modules.getOrPut(self.allocator, owned_key) catch {
            self.allocator.free(owned_key);
            return false;
        };
        if (entry.found_existing) {
            self.allocator.free(owned_key);
            module_script.disposeEntry(entry.value_ptr.*);
        }
        entry.value_ptr.* = value;
        return true;
    }

    /// Release every module script in the map: their records are the agent's.
    fn disposeModules(self: *WorkerHost) void {
        var it = self.modules.iterator();
        while (it.next()) |entry| {
            module_script.disposeEntry(entry.value_ptr.*);
            self.allocator.free(entry.key_ptr.*);
        }
        self.modules.deinit(self.allocator);
        self.modules = .empty;
    }

    /// The worker's module loader, made on first use.
    fn moduleLoader(self: *WorkerHost) ?*module_script.AsyncModuleLoader {
        if (self.module_loader) |loader| return loader;
        const env = moduleEnvironment(self) orelse return null;
        const global_scope = self.global_scope orelse return null;
        const loader = module_script.AsyncModuleLoader.create(env, global_scope) catch return null;
        self.module_loader = loader;
        return loader;
    }

    /// Start loading the graph of an import() of `url` through the module
    /// loader; `request` is finished by the graph's end (LoaderImport).
    /// `referrer` BORROWED for the call.
    fn startImport(self: *WorkerHost, url: []const u8, module_type: module_script.ModuleType, options: module_script.FetchOptions, referrer: []const u8, request: *engine.ImportRequest) !void {
        const loader = moduleLoader(self) orelse return error.OutOfMemory;
        const pending = try self.allocator.create(LoaderImport);
        pending.* = .{ .host = self, .request = request };
        // On success the client owns `pending`: done or gone frees it, maybe
        // before this returns (a task dropped at once by a closing worker).
        loader.startWithReferrer(url, module_type, null, options, referrer, .{
            .context = pending,
            .done = LoaderImport.done,
            .gone = LoaderImport.gone,
            .settle_cached_in_microtask = true,
        }) catch |err| {
            self.allocator.destroy(pending);
            return err;
        };
    }

    /// The realm's end: every graph of the loader canceled - its import
    /// finished (`LoaderImport.gone`) - and every fetch detached, then the
    /// loader freed. Queued payloads stay their tasks' until those run or
    /// are dropped (AsyncModuleLoader).
    fn destroyModuleLoader(self: *WorkerHost) void {
        const loader = self.module_loader orelse return;
        self.module_loader = null;
        loader.destroy();
    }
};

// ============================================================================
// A worker on a thread of its own
// ============================================================================

/// A worker object - a Worker, or the SharedWorker that ran a shared worker
/// - as its worker's tasks for it find it: its address and slab generation -
/// checked on the owner's thread before every use, since a collected
/// object's slot can be reissued - and its owner side's steps. The worker's
/// thread never dereferences it.
pub const OwnerWorker = struct {
    instance: *runtime.Instance,
    generation: u64,
    steps: *const OwnerSteps,
    /// The worker object's relevant global when it is a Window, captured on
    /// the object's own thread when this was made
    /// (runtime.global_tasks.crossThreadGlobal); none for a worker's realm.
    /// The reports the worker posts for the object name it
    /// (runtime.CrossThreadTask.global): global tasks of the object's
    /// relevant global, kept while its page is cached, dropped once it is
    /// gone. Copied by the worker's thread, never dereferenced there.
    global: runtime.global_tasks.CrossThreadGlobal = .none,
    /// A SharedWorker's own loop (its realm's task sink): where the reports
    /// for it go - its start's outcome, its worker's end - whichever loop
    /// its worker's link posts to (the creator's, or the Profile thread's
    /// for a worker the Profile hosts: SharedWorkerManager.Home). Null for a
    /// Worker: its link's owner sink is its loop. BORROWED by the value; a
    /// holder that keeps the value past the call that gave it holds a
    /// reference (`retainSink`, `releaseSink`).
    sink: ?*runtime.TaskSink = null,

    /// The Worker, if it is still the object this was made for. Owner's
    /// thread only.
    fn live(self: OwnerWorker) ?*runtime.Instance {
        if (runtime.SlabAllocator.generationOf(self.instance) != self.generation) return null;
        return self.instance;
    }

    /// The value, its sink retained for the caller's holder.
    fn retainSink(self: OwnerWorker) OwnerWorker {
        if (self.sink) |sink| _ = sink.retain();
        return self;
    }

    /// The holder lets go of the value's sink.
    fn releaseSink(self: OwnerWorker) void {
        if (self.sink) |sink| sink.release();
    }

    /// The object's loop's inbox: its own, else its worker's link's owner
    /// sink.
    fn sinkVia(self: OwnerWorker, link: *const WorkerLink) *runtime.TaskSink {
        return self.sink orelse link.owner_sink;
    }
};

/// `ThreadHost.fetchScript`'s fetch client, on the worker's thread: the
/// fetch's outcome, and whether the fetch is over (its last word heard).
const ScriptFetchOutcome = struct {
    result: ?(fetch_mod.algorithms.FetchError!fetch_mod.algorithms.FetchResult) = null,
    delivered: bool = false,
    over: bool = false,

    fn client(self: *ScriptFetchOutcome) fetch_mod.algorithms.AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = alive, .gone = gone, .finished = finished };
    }
    fn done(context: *anyopaque, result: fetch_mod.algorithms.FetchError!fetch_mod.algorithms.FetchResult) void {
        const self: *ScriptFetchOutcome = @ptrCast(@alignCast(context));
        self.result = result;
        self.delivered = true;
    }
    /// The loop that drives the fetch ends it itself when the worker is
    /// terminated (`ThreadHost.fetchScript`).
    fn alive(_: *anyopaque) bool {
        return true;
    }
    fn gone(context: *anyopaque) void {
        const self: *ScriptFetchOutcome = @ptrCast(@alignCast(context));
        self.over = true;
    }
    fn finished(context: *anyopaque) void {
        const self: *ScriptFetchOutcome = @ptrCast(@alignCast(context));
        self.over = true;
    }
};

/// A dedicated worker's "worker initialization" violation, made on its
/// thread, generated on its owner's (`ThreadHost.postInheritanceViolation`).
/// Its strings are owned (the worker's allocator, which is thread-safe).
const InheritanceViolation = struct {
    allocator: Allocator,
    owner: OwnerWorker,
    endpoint: []u8,
    body: []u8,

    /// Takes `body`; copies `endpoint`.
    fn create(allocator: Allocator, owner: OwnerWorker, endpoint: []const u8, body: []u8) Allocator.Error!*InheritanceViolation {
        const owned_endpoint = try allocator.dupe(u8, endpoint);
        errdefer allocator.free(owned_endpoint);
        const self = try allocator.create(InheritanceViolation);
        self.* = .{ .allocator = allocator, .owner = owner, .endpoint = owned_endpoint, .body = body };
        return self;
    }

    /// On the owner's thread: Reporting's "generate and queue a report" for
    /// the Worker's realm's global, while the Worker is the object it was.
    fn run(data: ?*anyopaque) void {
        const self: *InheritanceViolation = @ptrCast(@alignCast(data.?));
        defer self.destroy();
        const worker = self.owner.live() orelse return;
        const global = @import("dom").global_settings.liveGlobalOf(worker.ctx) orelse return;
        @import("dom").reporting.generate(global, "coep", self.endpoint, global.ctx.documentUrl() orelse "", self.body) catch {};
    }

    /// Never run: its owner's loop has ended. Any thread.
    fn drop(data: ?*anyopaque) void {
        destroy(@ptrCast(@alignCast(data.?)));
    }

    fn destroy(self: *InheritanceViolation) void {
        self.allocator.free(self.endpoint);
        self.allocator.free(self.body);
        self.allocator.destroy(self);
    }
};

/// The CSP violation reporter of a worker's script request, which the
/// worker's own thread fetches (`ThreadHost.fetchScript`): each violation
/// main fetch finds - step 7, and again at every redirect - is copied there
/// and posted to the worker object's loop, where the owner's global's
/// reporter (dom.csp_violations) reports it, as it would a request of its
/// own thread. Made on the owner's thread with the request, freed with the
/// worker's start once the fetch that reports through it is over.
pub const CspRelay = struct {
    allocator: Allocator,
    sink: *runtime.TaskSink,
    owner: OwnerWorker,

    pub fn create(allocator: Allocator, sink: *runtime.TaskSink, owner: OwnerWorker) Allocator.Error!*CspRelay {
        const self = try allocator.create(CspRelay);
        self.* = .{ .allocator = allocator, .sink = sink, .owner = owner };
        return self;
    }

    pub fn destroy(self: *CspRelay) void {
        self.allocator.destroy(self);
    }

    pub fn reporter(self: *CspRelay) fetch_mod.internal.CspViolationReporter {
        return .{ .context = self, .report = relay };
    }

    /// The request's timing reporter: Fetch "report timing" for the worker's
    /// script request goes to its client's global - the outside settings',
    /// on the owner's thread - as its CSP violations do. Chrome 157 reports
    /// none, Firefox 160 and Safari 27.2 put the entry in the owner's
    /// timeline (resource-timing/initiator-type/workers.html's classic
    /// worker, resource_nested_dedicated_worker.worker.js: the parent
    /// worker's). A dedicated worker's request only: a shared worker's
    /// script makes no entry (resource-timing/shared-worker-rt-entry.html).
    pub fn timingReporter(self: *CspRelay) fetch_mod.internal.TimingReporter {
        return .{ .context = self, .report = relayTiming };
    }

    /// On the fetching thread.
    fn relayTiming(context: *anyopaque, report: *const fetch_mod.internal.TimingReport) void {
        const self: *CspRelay = @ptrCast(@alignCast(context));
        const copy = RelayedTiming.create(self.allocator, self.owner, report) catch return;
        // A closed sink - the owner's loop has ended - drops it.
        _ = self.sink.post(.{ .run = RelayedTiming.run, .drop = RelayedTiming.drop, .data = copy, .source = .networking });
    }

    /// On the fetching thread.
    fn relay(context: *anyopaque, violation: *const fetch_mod.internal.CspViolation) void {
        const self: *CspRelay = @ptrCast(@alignCast(context));
        const copy = RelayedViolation.create(self.allocator, self.owner, violation) catch return;
        // A closed sink - the owner's loop has ended - drops it.
        // CSP "report a violation" step 3 queues a task but names no task source; HTML 8.1.7.5:
        // "pick one of the generic task sources that sounds most applicable".
        _ = self.sink.post(.{ .run = RelayedViolation.run, .drop = RelayedViolation.drop, .data = copy, .source = .dom_manipulation });
    }
};

/// A copy of a CSP violation, from the fetching thread to the owner's: the
/// violated policy (csp.parsing.copyPolicy) and the violation's strings, all
/// owned. A request's violation has no element.
const RelayedViolation = struct {
    allocator: Allocator,
    owner: OwnerWorker,
    policy: csp_mod.types.Policy,
    effective_directive: []u8,
    resource: csp_mod.violation_events.Resource,
    sample: []u8,
    location: ?csp_mod.violation_events.SourceLocation,

    fn create(allocator: Allocator, owner: OwnerWorker, violation: *const fetch_mod.internal.CspViolation) !*RelayedViolation {
        var policy = try csp_mod.parsing.copyPolicy(allocator, violation.policy);
        errdefer policy.deinit();
        const directive = try allocator.dupe(u8, violation.effective_directive);
        errdefer allocator.free(directive);
        const resource: csp_mod.violation_events.Resource = switch (violation.resource) {
            .url => |url| .{ .url = try allocator.dupe(u8, url) },
            else => violation.resource,
        };
        errdefer if (resource == .url) allocator.free(resource.url);
        const sample = try allocator.dupe(u8, violation.sample);
        errdefer allocator.free(sample);
        const location: ?csp_mod.violation_events.SourceLocation = if (violation.location) |l| .{ .url = try allocator.dupe(u8, l.url), .line = l.line, .column = l.column } else null;
        errdefer if (location) |l| allocator.free(l.url);
        const self = try allocator.create(RelayedViolation);
        self.* = .{
            .allocator = allocator,
            .owner = owner,
            .policy = policy,
            .effective_directive = directive,
            .resource = resource,
            .sample = sample,
            .location = location,
        };
        return self;
    }

    /// On the owner's thread: its global's reporter reports it, while the
    /// Worker is the object it was.
    fn run(data: ?*anyopaque) void {
        const self: *RelayedViolation = @ptrCast(@alignCast(data.?));
        defer self.destroy();
        const worker = self.owner.live() orelse return;
        const reporter = @import("dom").csp_violations.reporterForRealm(worker.ctx) orelse return;
        reporter.reportViolation(&.{
            .policy = &self.policy,
            .effective_directive = self.effective_directive,
            .resource = self.resource,
            .sample = self.sample,
            .location = self.location,
        });
    }

    /// Never run: its owner's loop has ended. Any thread.
    fn drop(data: ?*anyopaque) void {
        destroy(@ptrCast(@alignCast(data.?)));
    }

    fn destroy(self: *RelayedViolation) void {
        const allocator = self.allocator;
        self.policy.deinit();
        allocator.free(self.effective_directive);
        if (self.resource == .url) allocator.free(self.resource.url);
        allocator.free(self.sample);
        if (self.location) |l| allocator.free(l.url);
        allocator.destroy(self);
    }
};

/// A copy of a timing report, from the fetching thread to the owner's: its
/// timing info (server timing headers included), URL, cache state and body
/// info strings, all owned.
const RelayedTiming = struct {
    allocator: Allocator,
    owner: OwnerWorker,
    timing_info: fetch_mod.internal.FetchTimingInfo,
    url: []u8,
    initiator_type: fetch_mod.internal.InitiatorType,
    cache_state: []u8,
    body_info: fetch_mod.internal.ResponseBodyInfo,
    content_type: []u8,
    content_encoding: []u8,
    response_status: u16,
    timing_allow_passed: bool,

    fn create(allocator: Allocator, owner: OwnerWorker, report: *const fetch_mod.internal.TimingReport) !*RelayedTiming {
        var timing_info = report.timing_info.*;
        timing_info.allocator = allocator;
        timing_info.server_timing_headers = .empty;
        errdefer timing_info.deinit();
        for (report.timing_info.server_timing_headers.items) |header| try timing_info.addServerTimingHeader(header);
        const url = try allocator.dupe(u8, report.url);
        errdefer allocator.free(url);
        const cache_state = try allocator.dupe(u8, report.cache_state);
        errdefer allocator.free(cache_state);
        const content_type = try allocator.dupe(u8, report.body_info.content_type);
        errdefer allocator.free(content_type);
        const content_encoding = try allocator.dupe(u8, report.body_info.content_encoding);
        errdefer allocator.free(content_encoding);
        const self = try allocator.create(RelayedTiming);
        self.* = .{
            .allocator = allocator,
            .owner = owner,
            .timing_info = timing_info,
            .url = url,
            .initiator_type = report.initiator_type,
            .cache_state = cache_state,
            .body_info = report.body_info,
            .content_type = content_type,
            .content_encoding = content_encoding,
            .response_status = report.response_status,
            .timing_allow_passed = report.timing_allow_passed,
        };
        self.body_info.content_type = content_type;
        self.body_info.content_encoding = content_encoding;
        return self;
    }

    /// On the owner's thread: "mark resource timing" for the global of the
    /// realm the worker object lives in, while it is the object it was.
    fn run(data: ?*anyopaque) void {
        const self: *RelayedTiming = @ptrCast(@alignCast(data.?));
        defer self.destroy();
        const worker = self.owner.live() orelse return;
        const realm = worker.ctx.getRealm() orelse return;
        const global: *runtime.Instance = @ptrCast(@alignCast(realm.global_object orelse return));
        var reporter = @import("dom").performance_timeline.GuardedTimingReporter.forGlobal(global);
        const report = reporter.reporter();
        report.report(report.context, &.{
            .timing_info = &self.timing_info,
            .url = self.url,
            .initiator_type = self.initiator_type,
            .cache_state = self.cache_state,
            .body_info = self.body_info,
            .response_status = self.response_status,
            .timing_allow_passed = self.timing_allow_passed,
        });
    }

    /// Never run: its owner's loop has ended. Any thread.
    fn drop(data: ?*anyopaque) void {
        destroy(@ptrCast(@alignCast(data.?)));
    }

    fn destroy(self: *RelayedTiming) void {
        const allocator = self.allocator;
        self.timing_info.deinit();
        allocator.free(self.url);
        allocator.free(self.cache_state);
        allocator.free(self.content_type);
        allocator.free(self.content_encoding);
        allocator.destroy(self);
    }
};

/// What a worker's tasks do at its worker object, on the object's thread -
/// the Worker or SharedWorker impl's steps (its state is its own).
pub const OwnerSteps = struct {
    /// HTML "report an exception" step 7: an error a dedicated worker's
    /// global scope did not handle - fire an ErrorEvent at the Worker.
    error_reported: *const fn (worker: *runtime.Instance, report: *const ErrorReport.Info) void,
    /// "Run a worker" onComplete step 1.1: the worker could not start (its
    /// script is null or did not parse, its realm could not be made) - fire
    /// `error`; also the shared worker manager's step 4.1.
    start_failed: *const fn (worker: *runtime.Instance) void,
    /// The worker's script has run: it started. Null when the object does
    /// not need to hear it (a Worker hears its end instead).
    started: ?*const fn (worker: *runtime.Instance) void = null,
    /// The worker has ended: its thread is joined, its link unregistered.
    ended: *const fn (worker: *runtime.Instance) void,
    /// The manager's steps ended without passing the object's pending
    /// activity on (SharedConnect.finish), or the worker it started ended
    /// before it started (OwnerEnd.ended): end it. Null for an object whose
    /// steps never hold it (a Worker). The object's own steps end it once,
    /// whichever of these, its start's outcome or its global's end comes
    /// first.
    release_keep: ?*const fn (worker: *runtime.Instance) void = null,
};

/// A task of the worker object's loop, posted by its worker: an error it
/// reported, its start, or its failure to start. Its strings are owned (the
/// worker's allocator, which is thread-safe).
pub const ErrorReport = struct {
    allocator: Allocator,
    owner: OwnerWorker,
    kind: enum { exception, start_failed, started },
    info: Info,

    pub const Info = struct {
        message: []const u8,
        filename: []const u8,
        lineno: u32,
        colno: u32,
    };

    fn create(allocator: Allocator, owner: OwnerWorker, info: Info) Allocator.Error!*ErrorReport {
        const message = try allocator.dupe(u8, info.message);
        errdefer allocator.free(message);
        const filename = try allocator.dupe(u8, info.filename);
        errdefer allocator.free(filename);
        const self = try allocator.create(ErrorReport);
        self.* = .{
            .allocator = allocator,
            .owner = owner,
            .kind = .exception,
            .info = .{ .message = message, .filename = filename, .lineno = info.lineno, .colno = info.colno },
        };
        return self;
    }

    fn startFailed(allocator: Allocator, owner: OwnerWorker) Allocator.Error!*ErrorReport {
        return outcome(allocator, owner, .start_failed);
    }

    fn started(allocator: Allocator, owner: OwnerWorker) Allocator.Error!*ErrorReport {
        return outcome(allocator, owner, .started);
    }

    fn outcome(allocator: Allocator, owner: OwnerWorker, kind: @FieldType(ErrorReport, "kind")) Allocator.Error!*ErrorReport {
        const self = try allocator.create(ErrorReport);
        self.* = .{
            .allocator = allocator,
            .owner = owner,
            .kind = kind,
            .info = .{ .message = "", .filename = "", .lineno = 0, .colno = 0 },
        };
        return self;
    }

    /// On the owner's thread. The steps fire events at the worker object -
    /// "queue a global task ... given worker's relevant global object" - so
    /// the task names that global (OwnerWorker.global) and the window event
    /// loop runs it only while the global's Document is fully active: a
    /// report the worker posted just before its page entered the
    /// back/forward cache (its suspension takes effect at its next task
    /// boundary) waits with the page and runs once it is restored, or is
    /// dropped with it - as one whose page is gone is (`drop`). What the
    /// steps release - a SharedWorker's pending activity (SharedWorker
    /// started and startFailed) - ends with the object's global otherwise
    /// (lane keepdrop1, GitHub #136).
    fn run(data: ?*anyopaque) void {
        const self: *ErrorReport = @ptrCast(@alignCast(data.?));
        const worker = self.owner.live() orelse return destroy(self);
        defer destroy(self);
        switch (self.kind) {
            .exception => self.owner.steps.error_reported(worker, &self.info),
            .start_failed => self.owner.steps.start_failed(worker),
            .started => if (self.owner.steps.started) |started_steps| started_steps(worker),
        }
    }

    /// Never run - its owner's loop has ended, or its owner's Window is
    /// gone - on any thread: its bytes go, and nothing of the owner is
    /// touched. A SharedWorker's pending activity, which the steps would
    /// have ended, ended with its global (SharedWorker's global teardown
    /// step) or goes with its realm.
    fn drop(data: ?*anyopaque) void {
        destroy(@ptrCast(@alignCast(data.?)));
    }

    fn destroy(self: *ErrorReport) void {
        self.allocator.free(self.info.message);
        self.allocator.free(self.info.filename);
        self.allocator.destroy(self);
    }
};

/// "Run a worker", as its worker object's side hands it over: a dedicated
/// worker's Worker constructor (step 9: "run this step in parallel"), or the
/// shared worker manager's steps. A script fetched over the network is
/// fetched by the worker's own thread (`request`); a data: or blob: one - its
/// blob URL entry captured as the constructor parsed the URL, so a blob URL
/// revoked right after `new Worker(url)` still runs - comes with the start,
/// in hand.
pub const WorkerStart = struct {
    /// The classic script's source, or a module graph's root's. BORROWED
    /// (copied).
    source: []const u8,
    /// The script's response URL: the worker global scope's URL. BORROWED
    /// (copied).
    script_url: []const u8,
    worker_type: WorkerType,
    /// The module graph's options, copied as enum values only.
    module_fetch_options: workers.ModuleFetchOptions = .{},
    /// options["name"]. BORROWED (copied).
    name: []const u8,
    /// The global scope's policy container, as "initialize a worker global
    /// scope's policy container" chose it. Taken on success.
    policy_container: ?fetch_mod.internal.PolicyContainer,
    /// The user agent's cookie jar, the creating global's (Browser-lifetime,
    /// locked).
    cookie_jar: ?*CookieJar,
    /// The Worker object's realm - the worker's owner.
    owner_realm: runtime.Context,
    owner_worker: OwnerWorker,
    /// The scope the worker's realm is made in: its Profile's for a shared
    /// worker the Profile hosts (SharedWorkerManager.Home); null: its
    /// owner's Browser's.
    browser_scope: ?*runtime.BrowserScope = null,
    /// The implicit port: the end of the Worker's channel that its global
    /// scope receives on. Taken on success.
    inside_end: ?*port_channels.End,
    /// "Run a worker" step 3, the unsafe worker creation time (hr_time's
    /// monotonic clock, nanoseconds): the global scope's time origin.
    time_origin_ns: ?i64 = null,
    /// A shared worker's constructor key, type and credentials ("run a
    /// worker" step 10); null for a dedicated worker. Taken on success.
    shared: ?SharedScope = null,
    /// The worker's reserved client (dom.service_worker_clients), which its
    /// realm adopts as it becomes a service worker client. Taken on success.
    service_worker_client: ?*anyopaque = null,
    /// A worker whose script is fetched over the network: the request its
    /// own thread fetches ("run a worker" step 12; `source` is empty and
    /// `script_url` the request's URL until the response names the
    /// global's). Made on the owner's thread from the outside settings; its
    /// CSP violations go through `csp_relay`. Taken on success.
    request: ?*fetch_mod.internal.InternalRequest = null,
    /// The CSP reporter `request` reports through (`CspRelay`). Taken on
    /// success.
    csp_relay: ?*CspRelay = null,
};

/// Start a dedicated worker on a thread of its own: a link shared with the
/// owner's thread (`owner_realm`'s loop hears the worker through its sink),
/// registered with the Browser's WorkerRegistry, and a WorkerThread whose
/// host is `ThreadHost`. The owner's reference to the link, which it ends
/// with `terminate()` and `release()`. On success `start.policy_container`
/// and `start.inside_end` are taken (null); on failure the caller still
/// holds them, and nothing runs.
pub fn startDedicatedWorker(allocator: Allocator, start: *WorkerStart) !*WorkerLink {
    // "Run a worker" runs in parallel: the thread starts now, fetches its
    // script if it has none (`ThreadHost.fetchScript`), and checks the
    // owner's embedder policy itself (`ThreadHost.embedderPolicyAllows`) -
    // its report reaches the owner's observers after this task.
    // The owner's loop's inbox: where the worker's messages, errors and end
    // go. A realm with none (no event loop made it) runs no worker.
    const owner_sink = start.owner_realm.task_sink orelse return error.NoEventLoop;
    const registry = WorkerRegistry.of(start.owner_realm);
    const link = try WorkerLink.create(allocator, owner_sink);
    errdefer link.release();
    link.owner_realm = start.owner_realm;
    if (registry) |r| try r.register(link);
    errdefer if (registry) |r| r.unregister(link);

    const thread_host = try ThreadHost.create(allocator, start);
    errdefer thread_host.destroyUnstarted();
    const owner_end = try allocator.create(OwnerEnd);
    errdefer allocator.destroy(owner_end);
    owner_end.* = .{ .allocator = allocator, .owner = start.owner_worker, .registry = registry };

    try WorkerThread.spawn(allocator, link, thread_host.asHost(), owner_end.asOwner(), registry);
    // The thread has them now.
    start.policy_container = null;
    start.inside_end = null;
    start.service_worker_client = null;
    start.request = null;
    start.csp_relay = null;
    return link;
}

/// The owner's side of a worker's end: a task of the owner's loop once the
/// worker's thread is at its last instruction (WorkerThread.Owner). A shared
/// worker's owner's loop is its creator's - the Browser's window loop - and
/// its end also leaves the shared worker manager.
const OwnerEnd = struct {
    allocator: Allocator,
    /// Its sink, if any, a reference (`OwnerWorker.retainSink`).
    owner: OwnerWorker,
    registry: ?*WorkerRegistry,
    manager: ?*SharedWorkerManager = null,

    fn asOwner(self: *OwnerEnd) WorkerThread.Owner {
        return .{ .data = self, .ended = ended, .drop = dropped };
    }

    /// The owner's thread: join the worker's thread, forget it, and tell the
    /// Worker - whose pending activity can end now. A shared worker that
    /// ended before it started - terminated while its script was fetched or
    /// held for the debugger - ends the pending activity of the SharedWorker
    /// that started it here: no `error` and no start can come any more
    /// (`release_keep` ends it once). A failed start leaves it to its
    /// `error` task, which may still wait for a cached page.
    fn ended(data: ?*anyopaque, link: *WorkerLink) void {
        const self: *OwnerEnd = @ptrCast(@alignCast(data.?));
        defer self.allocator.destroy(self);
        defer self.owner.releaseSink();
        link.join();
        if (self.registry) |registry| registry.unregister(link);
        if (self.manager) |manager| manager.remove(link);
        // A SharedWorker on another loop than this one - its worker the
        // Profile's (SharedWorkerManager.Home), its Browser's thread its own
        // - hears the end there, a task of its loop: this thread never
        // reads another Browser's objects. A closed loop - that Browser
        // ended - drops it.
        if (self.owner.sink) |sink| if (sink != link.owner_sink) {
            OwnerEnded.post(self.allocator, sink, self.owner, !link.startFailed());
            return;
        };
        OwnerEnded.steps(self.owner, !link.startFailed());
    }

    /// The end never reaches the owner: its loop ended first (an outer
    /// worker's end, which has joined this thread already; the Browser's,
    /// which joins every thread first). A thread not yet joined stays
    /// registered for whoever joins it.
    fn dropped(data: ?*anyopaque, link: *WorkerLink) void {
        const self: *OwnerEnd = @ptrCast(@alignCast(data.?));
        defer self.allocator.destroy(self);
        defer self.owner.releaseSink();
        // Closing or ended: no constructor matches it any more.
        if (self.manager) |manager| manager.remove(link);
        if (link.hasThread()) return;
        if (self.registry) |registry| registry.unregister(link);
    }
};

/// A worker's end, as its worker object's steps hear it, on that object's
/// own loop: the SharedWorker that started a worker the Profile hosts, whose
/// end the Profile's thread heard (`OwnerEnd.ended`).
const OwnerEnded = struct {
    allocator: Allocator,
    owner: OwnerWorker,
    started: bool,

    fn post(allocator: Allocator, sink: *runtime.TaskSink, owner: OwnerWorker, started: bool) void {
        const self = allocator.create(OwnerEnded) catch return;
        self.* = .{ .allocator = allocator, .owner = owner, .started = started };
        _ = sink.post(.{ .run = run, .drop = drop, .data = self, .source = .internal });
    }

    /// The worker object's steps for its worker's end, on its own thread:
    /// its pending activity ends - unless its start failed, whose `error`
    /// task ends it - and it hears the end.
    fn steps(owner: OwnerWorker, started: bool) void {
        const worker = owner.live() orelse return;
        if (started) {
            if (owner.steps.release_keep) |release| release(worker);
        }
        owner.steps.ended(worker);
    }

    fn run(data: ?*anyopaque) void {
        const self: *OwnerEnded = @ptrCast(@alignCast(data.?));
        const owner = self.owner;
        const started = self.started;
        self.allocator.destroy(self);
        steps(owner, started);
    }

    /// Never run: the object's loop ended, and the object with it.
    fn drop(data: ?*anyopaque) void {
        const self: *OwnerEnded = @ptrCast(@alignCast(data.?));
        self.allocator.destroy(self);
    }
};

/// The worker host's part of a worker's thread (WorkerThread.Host): "run a
/// worker" from step 4 on, the realm's end, and the host's memory - all on
/// the worker's thread.
const ThreadHost = struct {
    allocator: Allocator,
    start: Start,
    /// The worker's host, once its start step made it.
    host: ?*WorkerHost = null,

    /// What the thread starts with: the owner's inputs, copied.
    const Start = struct {
        source: []u8,
        script_url: []u8,
        worker_type: WorkerType,
        module_fetch_options: workers.ModuleFetchOptions,
        name: []u8,
        policy_container: ?fetch_mod.internal.PolicyContainer,
        cookie_jar: ?*CookieJar,
        browser_scope: ?*runtime.BrowserScope,
        owner_worker: OwnerWorker,
        inside_end: ?*port_channels.End,
        time_origin_ns: ?i64,
        /// Whether the owner is a secure context, read on its thread.
        owner_is_secure_context: bool,
        /// The worker's cross-origin isolated capability, decided on the
        /// owner's thread (`workerCrossOriginIsolated`).
        cross_origin_isolated: bool = false,
        /// Whether the worker's agent cluster's cross-origin isolation mode
        /// is not "none", decided on the owner's thread
        /// (`workerAgentClusterIsolated`).
        agent_cluster_cross_origin_isolated: bool = false,
        /// The owner's mixed-content answer, read on that same thread.
        owner_prohibits_mixed_security_contexts: bool,
        /// Whether a dedicated worker's global scope will be a supported
        /// AnimationFrameProvider, read on the owner's thread
        /// (`ownerSupportsAnimationFrames`).
        owner_supports_animation_frames: bool = false,
        shared: ?SharedScope,
        /// The agent cluster of a DEDICATED worker's agent: its owner's
        /// ("obtain a worker/worklet agent" step 3 - isTopLevel is false, so
        /// the agent is in outside settings' agent cluster), read on the
        /// owner's thread (html.agent_clusters.ofRealm). 0 for a shared
        /// worker, whose agent starts a cluster of its own (isTopLevel), or
        /// when the owner's is not known.
        agent_cluster: u64,
        /// A DEDICATED worker's owner's top-level site, read on the owner's
        /// thread (dom.global_settings.topLevelSiteOf). OWNED; null for a
        /// shared worker: HTML leaves its top-level origin to the user agent,
        /// and Crane does not partition SharedWorker matching.
        top_level_site: ?[]u8,
        top_level_origin: ?[]u8,
        /// The storage key partition a dedicated or shared worker takes from
        /// its creator, read on the creator's thread
        /// (`creatorStoragePartition`). OWNED.
        storage_top_level_site: ?[]u8 = null,
        storage_top_level_nonce: ?u128 = null,
        origin_nonce: ?u128 = null,
        has_cross_site_ancestor: bool = false,
        /// The worker's reserved client, until its realm adopts it.
        service_worker_client: ?*anyopaque,
        /// The worker's script request, until `fetchScript` hands it to its
        /// fetch (WorkerStart.request).
        request: ?*fetch_mod.internal.InternalRequest = null,
        /// The request's CSP reporter: freed with the start, after the
        /// fetch that reports through it is over.
        csp_relay: ?*CspRelay = null,
        /// The script request's URL once the response has named the
        /// global's (`script_url`): the inheritance violation's blocked URL
        /// is the request's URL list[0]. OWNED.
        request_url: ?[]u8 = null,
        /// A dedicated worker's owner's embedder policy, copied on the
        /// owner's thread: what "check a global object's embedder policy"
        /// compares the worker's with (`embedderPolicyAllows`). OWNED.
        owner_embedder_policy: fetch_mod.internal.EmbedderPolicy = .{},
        /// Whether the owner upgrades insecure requests, read on its thread:
        /// a fetched script's container inherits it (UIR 3.3).
        owner_upgrades_insecure_requests: bool = false,
        /// A dedicated worker's copy of its owner's tab's user agent
        /// override, taken on the owner's thread (`ownerUserAgentOverride`).
        /// OWNED.
        user_agent_override: UserAgentSnapshot = .{},
        /// A dedicated worker's tab and its owner worker's DevTools relay
        /// id, read on the owner's thread (`ownerDevtools`): which sessions
        /// auto-attach it (worker_inspection.Opening).
        devtools: OwnerDevtools = .{},
        /// A shared worker's creator's frame, read on the creator's thread
        /// (`ownerDevtools`): the frame its script's held request names in
        /// DevTools (worker_inspection.Opening.frame), as Chrome's names the
        /// frame its WorkerScriptFetcher fetched the script for (probe9 row
        /// 0: the creating page's main frame). Not the worker's own
        /// `devtools_frame`, which a dedicated worker it starts would take.
        /// 0 for other workers.
        shared_creator_frame: u64 = 0,
    };

    fn create(allocator: Allocator, start: *const WorkerStart) !*ThreadHost {
        const source = try allocator.dupe(u8, start.source);
        errdefer allocator.free(source);
        const script_url = try allocator.dupe(u8, start.script_url);
        errdefer allocator.free(script_url);
        const name = try allocator.dupe(u8, start.name);
        errdefer allocator.free(name);
        // Fetch 2.7/2.8: both worker kinds use their creator's network
        // partition. Chromium SharedWorkerHost::ComputeIsolationInfoForNetworkRequest
        // likewise derives it from the worker's creator-keyed StorageKey.
        // A missing site means no cache, not a common unpartitioned cache.
        const top_level_site = try ownerTopLevelSite(allocator, start.owner_realm);
        errdefer if (top_level_site) |site| allocator.free(site);
        const top_level_origin = if (start.shared == null) try creatorTopLevelOrigin(allocator, start.owner_realm) else null;
        errdefer if (top_level_origin) |origin| allocator.free(origin);
        const owner_prohibits_mixed_security_contexts = try ownerProhibitsMixedSecurityContexts(start.owner_realm);
        // On the creator's thread, in its realm: the storage key partition
        // the worker takes - a shared worker's too (`creatorStoragePartition`).
        const storage_partition = try creatorStoragePartition(allocator, start.owner_realm, start.script_url);
        errdefer if (storage_partition.top_level_site) |site| allocator.free(site);
        // On the owner's thread: what a dedicated worker's own thread checks
        // its embedder policy against, and the owner's insecure-requests
        // policy a fetched script's container inherits - a shared worker's
        // too, from its creator (UIR 3.3), as workerPolicyContainer gave it
        // when the creator's thread fetched the script.
        const owner_container = creatorPolicyContainer(start.owner_realm);
        var owner_embedder_policy: fetch_mod.internal.EmbedderPolicy = if (start.shared != null) .{} else if (owner_container) |owner| try owner.embedderPolicy().clone(allocator) else .{};
        errdefer owner_embedder_policy.deinit(allocator);
        const owner_upgrades_insecure_requests = if (owner_container) |owner| owner.upgradesInsecureRequests() else false;
        // On the owner's thread: a dedicated worker's copy of its tab's user
        // agent override, as Chrome's DedicatedWorker copies its owner's
        // user agent into the worker's creation params. A shared worker has
        // no one tab.
        var user_agent_override: UserAgentSnapshot = if (start.shared == null) try ownerUserAgentOverride(allocator, start.owner_realm) else .{};
        errdefer user_agent_override.deinit(allocator);
        // On the owner's thread: a dedicated worker's tab, and its owner
        // worker's relay, for DevTools (a shared worker is no tab's).
        const devtools: OwnerDevtools = if (start.shared == null) ownerDevtools(start.owner_realm) else .{};
        const self = try allocator.create(ThreadHost);
        self.* = .{
            .allocator = allocator,
            .start = .{
                .source = source,
                .script_url = script_url,
                .worker_type = start.worker_type,
                .module_fetch_options = start.module_fetch_options,
                .name = name,
                .policy_container = start.policy_container,
                .cookie_jar = start.cookie_jar,
                // A shared worker the Profile hosts is the Profile's
                // (SharedWorkerManager.Home); any other, its owner's
                // Browser's.
                .browser_scope = start.browser_scope orelse start.owner_realm.browser_scope,
                .owner_worker = start.owner_worker.retainSink(),
                .inside_end = start.inside_end,
                .time_origin_ns = start.time_origin_ns,
                // On the owner's thread, in its realm: HTML 8.1.3.5 step
                // 1.2.1 asks owner set[0]'s relevant settings object.
                .owner_is_secure_context = ownerIsSecureContext(start.owner_realm),
                .owner_prohibits_mixed_security_contexts = owner_prohibits_mixed_security_contexts,
                // On the owner's thread: its capability and the worker's
                // embedder policy decide the worker's.
                .cross_origin_isolated = workerCrossOriginIsolated(start),
                // On the owner's thread: the mode HTML "create a new realm"
                // step 5 reads for the worker's realm.
                .agent_cluster_cross_origin_isolated = workerAgentClusterIsolated(start),
                // On the owner's thread: HTML 8.12's "supported" asks the
                // owner set.
                .owner_supports_animation_frames = start.shared == null and ownerSupportsAnimationFrames(start.owner_realm),
                .shared = start.shared,
                // On the owner's thread, in its realm: the owner's agent
                // cluster, for a dedicated worker.
                .agent_cluster = if (start.shared == null) agent_clusters.ofRealm(start.owner_realm) else 0,
                .top_level_site = top_level_site,
                .top_level_origin = top_level_origin,
                .storage_top_level_site = storage_partition.top_level_site,
                .storage_top_level_nonce = storage_partition.top_level_nonce,
                .origin_nonce = storage_partition.origin_nonce,
                .has_cross_site_ancestor = storage_partition.has_cross_site_ancestor,
                .service_worker_client = start.service_worker_client,
                .request = start.request,
                .csp_relay = start.csp_relay,
                .owner_embedder_policy = owner_embedder_policy,
                .owner_upgrades_insecure_requests = owner_upgrades_insecure_requests,
                .user_agent_override = user_agent_override,
                .devtools = devtools,
                .shared_creator_frame = if (start.shared != null) ownerDevtools(start.owner_realm).frame else 0,
            },
        };
        return self;
    }

    /// A thread host whose thread never started: what it copied goes; what
    /// it would have taken stays the caller's.
    fn destroyUnstarted(self: *ThreadHost) void {
        self.start.policy_container = null;
        self.start.inside_end = null;
        self.start.shared = null;
        self.start.service_worker_client = null;
        self.start.request = null;
        self.start.csp_relay = null;
        self.freeStart();
        self.allocator.destroy(self);
    }

    fn freeStart(self: *ThreadHost) void {
        self.allocator.free(self.start.source);
        self.allocator.free(self.start.script_url);
        self.allocator.free(self.start.name);
        if (self.start.policy_container) |*container| container.deinit();
        self.start.policy_container = null;
        if (self.start.inside_end) |end| end.discard();
        self.start.inside_end = null;
        if (self.start.shared) |*shared| shared.deinit(self.allocator);
        self.start.shared = null;
        if (self.start.top_level_site) |site| self.allocator.free(site);
        self.start.top_level_site = null;
        if (self.start.top_level_origin) |origin| self.allocator.free(origin);
        self.start.top_level_origin = null;
        if (self.start.storage_top_level_site) |site| self.allocator.free(site);
        self.start.storage_top_level_site = null;
        self.start.owner_worker.releaseSink();
        self.start.owner_worker.sink = null;
        @import("dom").service_worker_clients.release(self.start.service_worker_client);
        self.start.service_worker_client = null;
        // A request its fetch never took (the thread ended before it).
        if (self.start.request) |request| request.deinit();
        self.start.request = null;
        // After the fetch that reported through it is over.
        if (self.start.csp_relay) |relay| relay.destroy();
        self.start.csp_relay = null;
        if (self.start.request_url) |url| self.allocator.free(url);
        self.start.request_url = null;
        self.start.owner_embedder_policy.deinit(self.allocator);
        self.start.user_agent_override.deinit(self.allocator);
    }

    /// The worker's realm is a service worker client: it takes the reserved
    /// client its script's fetch went with (dom.service_worker_clients).
    fn becomeServiceWorkerClient(self: *ThreadHost, worker_host: *WorkerHost) void {
        const reserved = self.start.service_worker_client;
        self.start.service_worker_client = null;
        const realm = worker_host.realm orelse return @import("dom").service_worker_clients.release(reserved);
        const global = worker_host.global_scope orelse return @import("dom").service_worker_clients.release(reserved);
        const settings = @import("dom").global_settings.of(global) orelse return @import("dom").service_worker_clients.release(reserved);
        const origin = settings.origin(global) catch return @import("dom").service_worker_clients.release(reserved);
        defer realm.allocator.free(origin);
        @import("dom").service_worker_clients.created(realm, .{
            .kind = if (self.start.shared != null or worker_host.shared != null) .shared_worker else .dedicated_worker,
            .creation_url = self.start.script_url,
            .origin = origin,
            .secure_context = realm.secure_context,
            .reserved = reserved,
        });
    }

    fn asHost(self: *ThreadHost) WorkerThread.Host {
        return .{ .data = self, .start = startSteps, .end_realm = endRealm, .free = free };
    }

    /// "Run a worker" steps 4-13 on the worker's thread. False when the
    /// worker does not run: terminated before it started, or failed.
    fn startSteps(data: ?*anyopaque, thread: *WorkerThread) bool {
        const self: *ThreadHost = @ptrCast(@alignCast(data.?));
        // 4. The agent, on this thread.
        const runs = WorkerHost.initOnThread(self.allocator, self, thread) catch {
            self.reportStartFailure(thread.link);
            return false;
        };
        const worker_host = self.host.?;
        // The implicit port, until the realm's end.
        worker_host.inside_end = self.start.inside_end;
        self.start.inside_end = null;
        if (!runs) return false;
        // Its DevTools target, before its script is fetched (Chrome's
        // targetCreated comes first: CDP worker targets, GH #87).
        worker_host.devtools_tab = self.start.devtools.tab;
        worker_host.devtools_frame = self.start.devtools.frame;
        worker_host.openInspection(thread, .{
            // The shared record moved to the host (initOnThread).
            .kind = if (worker_host.shared != null) .shared else .dedicated,
            .script_url = self.start.script_url,
            .tab = self.start.devtools.tab,
            .frame = if (worker_host.shared != null) self.start.shared_creator_frame else self.start.devtools.frame,
            .parent = self.start.devtools.parent,
            .link = thread.link,
            // A shared worker's creator's loop, wherever its link posts.
            .report_sink = if (worker_host.shared != null) self.start.owner_worker.sink else null,
        });

        // 12. A script fetched over the network is fetched here, on the
        // worker's own thread (a data: or blob: one came with the start).
        if (self.start.request) |request| {
            self.start.request = null;
            if (!self.fetchScript(worker_host, thread, request)) return false;
        }
        // onComplete 6, a dedicated worker: "check a global object's
        // embedder policy" - a refusal is a network error, `error` at the
        // Worker, and nothing runs.
        if (self.start.shared == null and !self.embedderPolicyAllows(worker_host, thread.link)) {
            self.reportStartFailure(thread.link);
            return false;
        }

        // 5-9. The realm, whose global object is a new
        // DedicatedWorkerGlobalScope - or SharedWorkerGlobalScope, when
        // `is shared` - and the host's built-ins on it.
        worker_host.setupWorkerGlobalScope() catch {
            self.reportStartFailure(thread.link);
            return false;
        };
        // Service Workers 2.5.2: the worker is a service worker client from
        // here - before its script runs - adopting its reserved client.
        self.becomeServiceWorkerClient(worker_host);
        // onComplete 3-5 for a dedicated worker: the inside port, its message
        // event target the global scope, entangled with the Worker's outside
        // port (they are one channel already) - bound to this thread's loop.
        // (A shared worker's inside ports arrive with each `connect`.)
        worker_host.bindInsidePort();

        // A DevTools session asked to wait for the debugger: nothing runs
        // until it lets the worker go - its owner's messages, a shared
        // worker's first connect wait for the script (Blink's
        // WorkerInspectorController::WaitForDebuggerIfNeeded). Terminated
        // meanwhile: it runs nothing.
        if (!worker_host.waitForDebuggerIfHeld(thread)) return false;

        // onComplete 10: run the script.
        switch (self.start.worker_type) {
            // An exception it throws is reported to the global scope, then
            // the Worker; the worker runs on.
            .classic => {
                worker_host.executeScript(self.start.source) catch |err| log.debug("worker script: {}", .{err});
                // onComplete 1: a script that did not parse has an error to
                // rethrow - `error` at the Worker, and the worker runs nothing.
                if (worker_host.own_script_parse_failed) {
                    self.reportStartFailure(thread.link);
                    return false;
                }
            },
            // onComplete 1: a module graph that is null, or has an error to
            // rethrow, fires `error` at the worker object, and the worker's
            // settings are discarded. A shared worker's graph is keyed by its
            // constructor URL.
            .module => {
                const url = if (worker_host.shared) |shared| shared.constructor_url else self.start.script_url;
                if (!worker_host.executeModuleScript(url, self.start.source)) {
                    self.reportStartFailure(thread.link);
                    return false;
                }
            },
        }
        // The source is not needed again.
        self.allocator.free(self.start.source);
        self.start.source = &.{};
        worker_host.scriptEvaluated();
        // The worker started: its SharedWorker's pending activity can end.
        if (worker_host.shared != null) self.reportStarted(thread.link);

        // onComplete 12: enable the implicit port's message queue - what the
        // owner posted before now is delivered from the next turn on. (Step
        // 11, the outside port's queue, is enabled by the Worker
        // constructor: see Worker.zig.)
        if (worker_host.inside_end) |end| end.enable();
        return true;
    }

    /// The longest the script's fetch waits on its sockets before it looks
    /// at the link again: how long a terminated worker's thread can take to
    /// leave a fetch whose server does not answer, and so how long a join
    /// can wait for it.
    const fetch_slice_ms: u32 = 5;

    /// "Run a worker" step 12 for a script fetched over the network, on the
    /// worker's own thread: `request` (taken) goes to this agent's own
    /// fetches, which this thread drives until the response has arrived -
    /// waiting on the sockets, not in timer slices, so a worker starts as
    /// soon as its script is in - while the owner's thread runs on
    /// (in parallel, as "run a worker" is: workers/Worker-creation-happens-
    /// in-parallel.https.html busy-waits its main thread for the worker).
    /// Every slice it looks at the link: terminate(), the Worker's teardown,
    /// its realm's end and the Browser's end all move the worker to closing
    /// (WorkerLink.terminate), and the fetch is then terminated - its
    /// transfer cancelled - within a slice, with nothing fired at the
    /// Worker; no join waits on the network. Blink's DedicatedWorker::
    /// Terminate and ContextDestroyed cancel the WorkerClassicScriptLoader
    /// the same way (its threadable loader's Cancel); Gecko's WorkerPrivate
    /// cancels WorkerScriptLoader's main-script channel (NS_BINDING_ABORTED)
    /// and ends its sync loop when the worker is Canceling.
    ///
    /// What this thread reaches for the fetch, and why that is safe here:
    /// the cookie jar is the Browser's, locked (Fetch's cookie steps use
    /// cookiestore's locking entry points); the network context is the
    /// Browser's, "reached from every thread of the Browser" - its options
    /// fixed before any request, its connection share locked by curl, its
    /// HTTP cache "locked by itself" (fetch/network/network_context.zig);
    /// the NetworkScheduler is this agent's own, used on this thread only;
    /// a service worker's route starts Handle Fetch on the fetching thread
    /// and copies what crosses to the service worker's
    /// (fetch/internal/service_worker_fetch.zig Route). Each is what a
    /// worker's own fetch() already reaches from here.
    ///
    /// On the script: its URL is the global's from here, the response's
    /// policy container its own (with the owner's secure-context and
    /// insecure-requests rules), and its referrer policy the module graph's.
    /// No script - a network error, a bad status or MIME type - posts the
    /// start's failure. False when the worker does not run.
    fn fetchScript(self: *ThreadHost, worker_host: *WorkerHost, thread: *WorkerThread, request: *fetch_mod.internal.InternalRequest) bool {
        const allocator = self.allocator;
        const fetches = &worker_host.agent_host.fetches;
        var outcome: ScriptFetchOutcome = .{};
        const in_flight = fetch_mod.algorithms.AsyncFetch.start(allocator, request, .{}, fetches, outcome.client()) catch {
            self.reportStartFailure(thread.link);
            return false;
        };
        while (true) {
            // Its DevTools inspector channel, which the worker's loop runs
            // from its first turn on: a decision on its held script reaches it
            // here (ruling cdp2-2 (F): Chrome pauses a dedicated worker's
            // script on its page's session, probe7 step 1).
            _ = thread.loop.runInspectorTasks();
            const progressed = fetches.pump();
            if (outcome.over) break;
            if (!outcome.delivered and !thread.link.runsTasks()) {
                // Terminated mid-fetch: the fetch ends here, and the client
                // hears nothing more.
                in_flight.terminate();
                return false;
            }
            // A turn that moved the fetch - a transfer that ended, a step
            // of its job that follows - goes straight to the next one.
            if (progressed) continue;
            if (fetches.scheduler.jobs.items.len > 0) {
                fetches.scheduler.waitForSockets(fetch_slice_ms);
            } else {
                // Nothing on the sockets - a service worker's answer is
                // awaited, which each pump asks for.
                @import("platform").sleepThread(std.time.ns_per_ms);
            }
        }
        var fetched_result = (outcome.result orelse {
            self.reportStartFailure(thread.link);
            return false;
        }) catch {
            self.reportStartFailure(thread.link);
            return false;
        };
        defer fetched_result.deinit();
        var script = workers.script_fetch.scriptFromResponse(allocator, self.start.script_url, .{ .worker_type = self.start.worker_type }, fetched_result.response) catch |err| {
            log.debug("worker script: {}", .{err});
            self.reportStartFailure(thread.link);
            return false;
        };
        defer script.deinit();
        self.adoptScript(worker_host, &script) catch {
            self.reportStartFailure(thread.link);
            return false;
        };
        return true;
    }

    /// The fetched script becomes the start's: its source, its response URL
    /// as the global's (the request's kept for the violation report), and
    /// HTML "initialize a worker global scope's policy container" step 2 -
    /// the response's container, a new embedder policy for an owner that is
    /// not a secure context (HTML 8.1.3.5 step 1.2) and the owner's
    /// insecure-requests policy (UIR 3.3), as workerPolicyContainer does on
    /// the owner's thread for a script fetched there.
    fn adoptScript(self: *ThreadHost, worker_host: *WorkerHost, script: *workers.FetchedScript) error{OutOfMemory}!void {
        const allocator = self.allocator;
        const source = try allocator.dupe(u8, script.source);
        errdefer allocator.free(source);
        const final_url = try allocator.dupe(u8, script.final_url);
        errdefer allocator.free(final_url);
        const host_url = try worker_host.allocator.dupe(u8, script.final_url);
        allocator.free(self.start.source);
        self.start.source = source;
        self.start.request_url = self.start.script_url;
        self.start.script_url = final_url;
        worker_host.allocator.free(worker_host.script_url);
        worker_host.script_url = host_url;
        if (script.takePolicyContainer()) |container| {
            var result = container;
            if (!self.start.owner_is_secure_context) {
                // A new policy: setting it allocates nothing, and cannot fail.
                result.setEmbedderPolicy(.{}) catch unreachable;
            }
            if (self.start.owner_upgrades_insecure_requests) result.inherited_upgrade_insecure_requests = true;
            // A shared worker's agent is an agent cluster of its own, whose
            // cross-origin isolation mode - and its global's capability -
            // its script's embedder policy decides ("run a worker"
            // onComplete steps 5 and 7, as `workerAgentClusterIsolated` and
            // `workerCrossOriginIsolated` decide them on the owner's thread
            // for a script that came with the start): its realm is made
            // after this (setupWorkerGlobalScope), and a dedicated worker it
            // starts takes the mode from its agent host.
            if (worker_host.shared != null) {
                const isolated = result.embedderPolicy().value.compatibleWithCrossOriginIsolation();
                worker_host.cross_origin_isolated = isolated;
                worker_host.agent_cluster_cross_origin_isolated = isolated;
                worker_host.agent_host.agent_cluster_cross_origin_isolated = isolated;
            }
            self.start.module_fetch_options.response_referrer_policy = result.referrer_policy;
            worker_host.module_fetch_options = self.start.module_fetch_options;
            worker_host.setPolicyContainer(result);
        }
    }

    /// HTML "check a global object's embedder policy" for a dedicated
    /// worker, on its own thread once its script is in: false - the response
    /// is a network error, and `error` is fired at the Worker - when the
    /// owner's embedder policy value is compatible with cross-origin
    /// isolation and the worker's is not (steps 5-7), with the inheritance
    /// violations of steps 4 and 6 queued on the owner's settings
    /// (`postInheritanceViolation`).
    fn embedderPolicyAllows(self: *ThreadHost, worker_host: *WorkerHost, link: *WorkerLink) bool {
        const owner_policy = &self.start.owner_embedder_policy;
        if (!owner_policy.value.compatibleWithCrossOriginIsolation() and !owner_policy.report_only_value.compatibleWithCrossOriginIsolation()) return true;
        const compatible = worker_host.policy_container.embedderPolicy().value.compatibleWithCrossOriginIsolation();
        // 4. The report-only value's violation.
        if (owner_policy.report_only_value.compatibleWithCrossOriginIsolation() and !compatible) {
            self.postInheritanceViolation(link, owner_policy.report_only_reporting_endpoint, true);
        }
        // 5-7.
        if (!owner_policy.value.compatibleWithCrossOriginIsolation() or compatible) return true;
        self.postInheritanceViolation(link, owner_policy.reporting_endpoint, false);
        return false;
    }

    /// HTML "queue a cross-origin embedder policy inheritance violation"
    /// with type "worker initialization", on the owner's settings object:
    /// the body is made here and posted to the worker object's loop, where
    /// Reporting's "generate and queue a report" of the "coep" type runs for
    /// the owner's global (`InheritanceViolation`). A report that cannot be
    /// made is dropped.
    fn postInheritanceViolation(self: *ThreadHost, link: *WorkerLink, endpoint: []const u8, report_only: bool) void {
        const allocator = self.allocator;
        // Step 1: Fetch's "serializing a response URL for reporting" - not
        // CSP §5.4's strip rule, which is CSP's own - so no credentials, no
        // fragment, and a data: or blob: URL whole. The script URL is the
        // worker's request's URL list[0].
        const blocked_url = @import("dom").coep_reporting.serializeResponseUrlForReporting(allocator, &.{self.start.request_url orelse self.start.script_url}) catch return;
        defer allocator.free(blocked_url);
        const body = std.json.Stringify.valueAlloc(allocator, .{
            .type = "worker initialization",
            .blockedURL = blocked_url,
            .disposition = if (report_only) "reporting" else "enforce",
        }, .{}) catch return;
        errdefer allocator.free(body);
        const task = InheritanceViolation.create(allocator, self.start.owner_worker, endpoint, body) catch {
            allocator.free(body);
            return;
        };
        // A closed sink - the owner's loop has ended - drops it.
        _ = self.start.owner_worker.sinkVia(link).post(.{ .run = InheritanceViolation.run, .drop = InheritanceViolation.drop, .data = task, .source = .internal });
    }

    /// Post "run a worker" onComplete 1.1 to the worker object's loop. The
    /// link records the failure first, before this thread's loop drops its
    /// tasks: a shared worker's queued `connect`s fire `error` at the
    /// SharedWorkers that joined it (`Connect.drop`).
    fn reportStartFailure(self: *ThreadHost, link: *WorkerLink) void {
        link.markStartFailed();
        // A closed sink - the owner's loop has ended - drops it; so does the
        // owner's loop once the object's Window is gone.
        postStartOutcome(self.allocator, link, self.start.owner_worker, .start_failed);
    }

    /// Post the worker's start - its script has run - to the worker object's
    /// loop.
    fn reportStarted(self: *ThreadHost, link: *WorkerLink) void {
        // A closed sink - the owner's loop has ended - drops it; so does the
        // owner's loop once the object's Window is gone.
        postStartOutcome(self.allocator, link, self.start.owner_worker, .started);
    }

    /// The realm's end, with the agent alive and the loop's tasks dropped
    /// (WorkerThread step c): "run a worker" steps 16-17 and the engine's end
    /// of the realm.
    fn endRealm(data: ?*anyopaque, thread: *WorkerThread) void {
        const self: *ThreadHost = @ptrCast(@alignCast(data.?));
        const worker_host = self.host orelse return;
        // DevTools hears of the end first: its sessions detach, its target
        // goes (the nested workers' went before: WorkerThread step b).
        worker_host.endInspection(thread);
        worker_host.teardownRealm();
        // The loop - its timers - ends next: nothing may reach them after.
        worker_host.timer = null;
    }

    /// After the agent's end: the host's memory and the thread host's, on
    /// the worker's thread.
    fn free(data: ?*anyopaque) void {
        const self: *ThreadHost = @ptrCast(@alignCast(data.?));
        if (self.host) |worker_host| worker_host.free();
        self.freeStart();
        self.allocator.destroy(self);
    }
};

// ============================================================================
// Service workers (Service Workers "Run Service Worker" and "Setup
// ServiceWorkerGlobalScope") - html's third kind of worker
// ============================================================================

/// What a service worker's ServiceWorkerGlobalScope is made with: which
/// service worker it is, in which registration, and the owner of both - the
/// Browser's service worker manager (src/service_worker), opaque here: html
/// never imports it; it reaches html through these hooks.
pub const ServiceScope = struct {
    worker_id: u64,
    registration_id: u64,
    /// The service worker manager. BORROWED: it outlives every service
    /// worker thread (the end of its scope - its Browser's, or its
    /// Profile's - joins them before the scope ends).
    manager: *anyopaque,
    hooks: *const ServiceHooks,
};

/// The manager's steps a service worker's thread runs, on that thread.
pub const ServiceHooks = struct {
    /// Run Service Worker step 9: the script has been evaluated - `ok` false
    /// when it was not, or threw (its start status an abrupt completion), or
    /// its global scope could not be set up. `global` is the worker's
    /// ServiceWorkerGlobalScope (null when none was made), on this thread for
    /// the call: whose event listeners make the service worker's set of
    /// event types to handle.
    evaluated: *const fn (manager: *anyopaque, worker_id: u64, ok: bool, global: ?*runtime.Instance) void,
    /// importScripts() in the service worker (Service Workers 6.3.2): the
    /// fetch hook's steps - answered from its script resource map, or
    /// fetched and recorded there. NetworkError for a network error.
    /// The parsed entry is borrowed for the call; a fetch request retains
    /// its own reference. The stored-resource branch need not read it.
    import_script: *const fn (manager: *anyopaque, worker_id: u64, ctx: runtime.Context, url: []const u8, entry: ?*fetch_mod.internal.request.CapturedBlobEntry, captured: bool) error{ NetworkError, OutOfMemory }!ImportedScript,
    /// A module service worker's graph fetched the module script at `url`
    /// (a good response: `content_type`, `body` BORROWED for the call): the
    /// manager keeps it in the worker's script resource map while the worker
    /// is parsed or installing (Registry.addModuleScript).
    module_fetched: ?*const fn (manager: *anyopaque, worker_id: u64, url: []const u8, content_type: []const u8, body: []const u8) void = null,
    /// DevTools has a session attached to the worker, or no longer has
    /// (CDP worker targets, GH #87): the manager's timeouts do not end it
    /// meanwhile (Chromium's ServiceWorkerVersion::SetDevToolsAttached).
    devtools_attached: ?*const fn (manager: *anyopaque, worker_id: u64, attached: bool) void = null,
};

/// The service worker scope of the realm `ctx`, when it is a service
/// worker's: through its realm record's kind (any other realm answers null
/// there), then its agent's host - a service worker's agent is its
/// WorkerHost's (`agent_host`).
pub fn serviceScopeOf(ctx: runtime.Context) ?ServiceScope {
    const record = ctx.getRealm() orelse return null;
    if (record.info.context_type != .service_worker) return null;
    const host = serviceHostOf(ctx) orelse return null;
    return host.service;
}

fn serviceHostOf(ctx: runtime.Context) ?*WorkerHost {
    const agent_host: *html_core.agent_host.AgentHost = @import("dom").agent_hosts.ofOwnAgent(ctx) orelse return null;
    const host: *WorkerHost = @alignCast(@fieldParentPtr("agent_host", agent_host));
    if (host.service == null) return null;
    return host;
}

/// What a service worker's thread starts with (Run Service Worker steps
/// 7-9): its script resource, its global scope's settings and its owner -
/// the Browser's service worker job thread, whose loop hears the worker's
/// end.
pub const ServiceWorkerStart = struct {
    /// The script resource (the main script's body). BORROWED (copied).
    source: []const u8,
    /// The service worker's script url: its global scope's URL and API base
    /// URL. BORROWED (copied).
    script_url: []const u8,
    worker_type: WorkerType,
    /// The script resource's policy container (Setup step 8.5). Taken on
    /// success.
    policy_container: ?fetch_mod.internal.PolicyContainer,
    /// The user agent's cookie jar (Browser-lifetime, locked).
    cookie_jar: ?*CookieJar,
    /// The Browser's scope: the worker's realm carries it, and its
    /// WorkerRegistry ends the worker's thread with the Browser.
    browser_scope: ?*runtime.BrowserScope,
    /// The inbox of the loop the worker's end is posted to (WorkerThread
    /// step g): the job thread's. The worker's thread is registered as owned
    /// by it, so the job thread's end ends the worker first.
    owner_sink: *runtime.TaskSink,
    /// What runs there at the worker's end. Taken on success.
    owner: WorkerThread.Owner,
    service: ServiceScope,
    /// Setup step 1, the unsafe creation time (hr_time's monotonic clock,
    /// nanoseconds): the global scope's time origin.
    time_origin_ns: ?i64 = null,
    /// Its registration's storage key's partition (registrations are
    /// partitioned by storage key, lane sw1-b11): the top-level site,
    /// serialized ("null" for an opaque one), and "has cross-site ancestor"
    /// - its global's storage key's, and the top-level site its requests are
    /// keyed by. BORROWED (copied). Null: none named - the script URL's own
    /// origin's site, with no cross-site ancestor.
    top_level_site: ?[]const u8 = null,
    has_cross_site_ancestor: bool = false,
};

/// A service worker started on a thread of its own.
pub const StartedServiceWorker = struct {
    /// The caller's reference to the worker's link: terminate it with
    /// `terminate()`, and `release()` it once its end has reached the owner
    /// (`endServiceWorkerLink`).
    link: *WorkerLink,
    /// The worker's thread host, for `postServiceTask`. Dereferenced only
    /// on the worker's thread.
    handle: *anyopaque,
};

/// Start a service worker on a thread of its own: a link whose owner's loop
/// is the job thread's (`start.owner_sink`), registered with the Browser's
/// WorkerRegistry - the Browser's end terminates and joins it - and a
/// WorkerThread whose host makes a ServiceWorkerGlobalScope realm, runs the
/// script and reports through `start.service.hooks`. On success
/// `start.policy_container` is taken, and the thread owns `start.owner`.
pub fn startServiceWorker(allocator: Allocator, start: *ServiceWorkerStart) !StartedServiceWorker {
    const registry: ?*WorkerRegistry = if (start.browser_scope) |scope| scope.of(WorkerRegistry) catch null else null;
    const link = try WorkerLink.create(allocator, start.owner_sink);
    errdefer link.release();
    if (registry) |r| try r.register(link);
    errdefer if (registry) |r| r.unregister(link);
    const thread_host = try ServiceThreadHost.create(allocator, start);
    errdefer thread_host.destroyUnstarted();
    try WorkerThread.spawn(allocator, link, thread_host.asHost(), start.owner, registry);
    start.policy_container = null;
    return .{ .link = link, .handle = thread_host };
}

/// A service worker's end has reached its owner's loop: join its thread and
/// forget it in the Browser's WorkerRegistry. The caller then releases its
/// reference.
pub fn endServiceWorkerLink(browser_scope: ?*runtime.BrowserScope, link: *WorkerLink) void {
    link.join();
    if (browser_scope) |scope| if (scope.existing(WorkerRegistry)) |registry| registry.unregister(link);
}

/// A task of a service worker's realm, posted to its loop
/// (`postServiceTask`).
pub const ServiceTask = struct {
    /// On the worker's thread, as a task of its realm (its agent entered,
    /// ended the worker's way): `realm` and its global scope.
    run: *const fn (data: ?*anyopaque, realm: runtime.Context, global_scope: *runtime.Instance) void,
    /// The task will never run - the worker is closing, or ended. Any
    /// thread; no engine.
    drop: *const fn (data: ?*anyopaque) void,
    data: ?*anyopaque,
};

/// Post `task` to the service worker `handle` (`StartedServiceWorker`)
/// whose link is `link`. A worker that is ending drops it.
pub fn postServiceTask(allocator: Allocator, link: *WorkerLink, handle: *anyopaque, task: ServiceTask) void {
    const box = allocator.create(ServiceTaskBox) catch return task.drop(task.data);
    box.* = .{ .allocator = allocator, .thread_host = @ptrCast(@alignCast(handle)), .task = task };
    // A closed sink drops it.
    _ = link.worker_sink.post(.{ .run = ServiceTaskBox.run, .drop = ServiceTaskBox.drop, .data = box, .source = .internal });
}

const ServiceTaskBox = struct {
    allocator: Allocator,
    /// Read only by `run`, on the worker's thread, while its loop runs.
    thread_host: *ServiceThreadHost,
    task: ServiceTask,
    ran: bool = false,

    fn run(data: ?*anyopaque) void {
        const self: *ServiceTaskBox = @ptrCast(@alignCast(data.?));
        defer {
            if (!self.ran) self.task.drop(self.task.data);
            self.allocator.destroy(self);
        }
        const host = self.thread_host.host orelse return;
        if (!host.runsTasks()) return;
        host.runTask(steps, self);
    }

    fn steps(data: ?*anyopaque) void {
        const self: *ServiceTaskBox = @ptrCast(@alignCast(data.?));
        const host = self.thread_host.host orelse return;
        const realm = host.realm orelse return;
        const global_scope = host.global_scope orelse return;
        self.ran = true;
        self.task.run(self.task.data, realm, global_scope);
    }

    fn drop(data: ?*anyopaque) void {
        const self: *ServiceTaskBox = @ptrCast(@alignCast(data.?));
        self.task.drop(self.task.data);
        self.allocator.destroy(self);
    }
};

/// The worker host's part of a service worker's thread (WorkerThread.Host):
/// Run Service Worker steps 7-9 - Setup ServiceWorkerGlobalScope and the
/// script - then the realm's end, and the host's memory.
const ServiceThreadHost = struct {
    allocator: Allocator,
    start: Start,
    /// The worker's host, once its start step made it.
    host: ?*WorkerHost = null,

    const Start = struct {
        source: []u8,
        script_url: []u8,
        worker_type: WorkerType,
        policy_container: ?fetch_mod.internal.PolicyContainer,
        cookie_jar: ?*CookieJar,
        browser_scope: ?*runtime.BrowserScope,
        time_origin_ns: ?i64,
        service: ServiceScope,
        /// ServiceWorkerStart.top_level_site, copied. OWNED.
        top_level_site: ?[]u8,
        has_cross_site_ancestor: bool,
    };

    fn create(allocator: Allocator, start: *const ServiceWorkerStart) !*ServiceThreadHost {
        const source = try allocator.dupe(u8, start.source);
        errdefer allocator.free(source);
        const script_url = try allocator.dupe(u8, start.script_url);
        errdefer allocator.free(script_url);
        const top_level_site: ?[]u8 = if (start.top_level_site) |site| try allocator.dupe(u8, site) else null;
        errdefer if (top_level_site) |site| allocator.free(site);
        const self = try allocator.create(ServiceThreadHost);
        self.* = .{
            .allocator = allocator,
            .start = .{
                .source = source,
                .script_url = script_url,
                .worker_type = start.worker_type,
                .policy_container = start.policy_container,
                .cookie_jar = start.cookie_jar,
                .browser_scope = start.browser_scope,
                .time_origin_ns = start.time_origin_ns,
                .service = start.service,
                .top_level_site = top_level_site,
                .has_cross_site_ancestor = start.has_cross_site_ancestor,
            },
        };
        return self;
    }

    /// A thread host whose thread never started: what it copied goes; the
    /// policy container stays the caller's.
    fn destroyUnstarted(self: *ServiceThreadHost) void {
        self.start.policy_container = null;
        self.freeStart();
        self.allocator.destroy(self);
    }

    fn freeStart(self: *ServiceThreadHost) void {
        self.allocator.free(self.start.source);
        self.allocator.free(self.start.script_url);
        if (self.start.top_level_site) |site| self.allocator.free(site);
        self.start.top_level_site = null;
        if (self.start.policy_container) |*container| container.deinit();
        self.start.policy_container = null;
    }

    fn asHost(self: *ServiceThreadHost) WorkerThread.Host {
        return .{ .data = self, .start = startSteps, .end_realm = endRealm, .free = free };
    }

    /// Run Service Worker steps 7-9 on the worker's thread. False when the
    /// worker does not run: terminated before it started, or failed - its
    /// start status is reported either way.
    fn startSteps(data: ?*anyopaque, thread: *WorkerThread) bool {
        const self: *ServiceThreadHost = @ptrCast(@alignCast(data.?));
        const service = self.start.service;
        const ok = self.run(thread) catch |err| blk: {
            log.debug("a service worker did not start: {}", .{err});
            break :blk false;
        };
        // Step 9.7: its start status, for its owner. A worker whose script
        // was not evaluated, or threw, does not stay: its owner terminates it.
        const global: ?*runtime.Instance = if (self.host) |h| h.global_scope else null;
        service.hooks.evaluated(service.manager, service.worker_id, ok, global);
        return ok;
    }

    fn run(self: *ServiceThreadHost, thread: *WorkerThread) !bool {
        // 8, "obtain a service worker agent": the agent, on this thread.
        if (!try WorkerHost.initServiceOnThread(self.allocator, self, thread)) return false;
        const worker_host = self.host.?;
        // Its DevTools target (GH #87), which tells the manager while a
        // session is attached (Chromium's ServiceWorkerVersion::
        // SetDevToolsAttached: no start or idle timeout ends it meanwhile).
        worker_host.openInspection(thread, .{
            .kind = .service,
            .script_url = self.start.script_url,
            .tab = 0,
            .parent = 0,
            .link = thread.link,
            .attached_changed = if (self.start.service.hooks.devtools_attached != null) .{ .context = self, .call = devtoolsAttached } else null,
        });
        // 8.1-8.7: the realm, its global a new ServiceWorkerGlobalScope, its
        // URL, type and policy container the service worker's.
        try worker_host.setupWorkerGlobalScope();
        // Held for the debugger: its script waits, and with it the job that
        // started it (registration settles after it ran).
        if (!worker_host.waitForDebuggerIfHeld(thread)) return false;
        switch (self.start.worker_type) {
            // 9.4: run the classic script. An abrupt completion - a throw, a
            // parse error, an abort - fails the start (Update step 16).
            .classic => {
                worker_host.executeScript(self.start.source) catch return false;
                if (worker_host.own_script_parse_failed) return false;
            },
            // 9.5: run the module script; a rejected evaluation fails it.
            .module => if (!worker_host.executeModuleScript(self.start.script_url, self.start.source)) return false,
        }
        // The source is not needed again.
        self.allocator.free(self.start.source);
        self.start.source = &.{};
        worker_host.scriptEvaluated();
        return true;
    }

    /// The number of DevTools sessions attached to the worker went from none
    /// to one, or back: the manager hears it, on this thread.
    fn devtoolsAttached(context: *anyopaque, attached: bool) void {
        const self: *ServiceThreadHost = @ptrCast(@alignCast(context));
        const service = self.start.service;
        if (service.hooks.devtools_attached) |hook| hook(service.manager, service.worker_id, attached);
    }

    /// The realm's end, with the agent alive and the loop's tasks dropped.
    fn endRealm(data: ?*anyopaque, thread: *WorkerThread) void {
        const self: *ServiceThreadHost = @ptrCast(@alignCast(data.?));
        const worker_host = self.host orelse return;
        worker_host.endInspection(thread);
        worker_host.teardownRealm();
        worker_host.timer = null;
    }

    /// After the agent's end: the host's memory and the thread host's.
    fn free(data: ?*anyopaque) void {
        const self: *ServiceThreadHost = @ptrCast(@alignCast(data.?));
        if (self.host) |worker_host| worker_host.free();
        self.freeStart();
        self.allocator.destroy(self);
    }
};

// ============================================================================
// Tests
// ============================================================================

test "WorkerHost - struct definition" {
    const T = WorkerHost;
    try std.testing.expect(@sizeOf(T) > 0);
}

// The HTML module root is not V8-linked. The linked tests/html target runs
// these two owner-local harnesses; production exports no test operation.
pub const worker_origin_oom_test_cases = if (@import("builtin").is_test) struct {
    pub fn startup() !void {
        const Harness = struct {
            const settings = @import("dom").global_settings;
            const methods = .{};
            const vtable: runtime.VTable = .{ .name = "pm2-startup-global", .deinit = null, .methods_ptr = &methods };

            fn owns(global: *runtime.Instance) bool {
                return std.mem.eql(u8, global.vtable.name, "pm2-startup-global");
            }

            fn origin(global: *runtime.Instance) anyerror!runtime.USVString {
                return global.ctx.allocator.dupe(u8, "https://owner.example.test");
            }

            fn topOrigin(global: *runtime.Instance) error{OutOfMemory}!?[]u8 {
                return try global.ctx.allocator.dupe(u8, "https://top.example.test:8443");
            }

            fn secure(_: *runtime.Instance) bool {
                return true;
            }

            fn isolated(_: *runtime.Instance) bool {
                return false;
            }

            fn errorReported(_: *runtime.Instance, _: *const ErrorReport.Info) void {}
            fn ended(_: *runtime.Instance) void {}

            fn allocationScenario(allocator: Allocator, realm: runtime.Context, global: *runtime.Instance) !void {
                const saved_allocator = realm.allocator;
                realm.allocator = allocator;
                defer realm.allocator = saved_allocator;
                const start: WorkerStart = .{
                    .source = "postMessage('ready')",
                    .script_url = "https://owner.example.test/worker.js",
                    .worker_type = .classic,
                    .name = "pm2",
                    .policy_container = null,
                    .cookie_jar = null,
                    .owner_realm = realm,
                    .owner_worker = .{
                        .instance = global,
                        .generation = 0,
                        .steps = &.{ .error_reported = errorReported, .start_failed = ended, .ended = ended },
                    },
                    .inside_end = null,
                };
                const host = try ThreadHost.create(allocator, &start);
                defer host.destroyUnstarted();
                try std.testing.expectEqualStrings("https://top.example.test:8443", host.start.top_level_origin.?);
            }
        };
        // Native settings only: no V8 realm, thread or running worker.
        // The supplied immutable hook accepts only this test's global kind.
        const override = Harness.settings.overrideForTest();
        defer override.restore();
        Harness.settings.install(.{
            .owns = Harness.owns,
            .origin = Harness.origin,
            .is_secure_context = Harness.secure,
            .cross_origin_isolated = Harness.isolated,
            .top_level_origin = Harness.topOrigin,
        });
        var realm = try runtime.ContextData.init(std.testing.allocator, .{});
        defer realm.deinit();
        var native_state: u8 = 0;
        var global: runtime.Instance = .{ .vtable = &Harness.vtable, .state = &native_state, .ctx = &realm };
        const record = try runtime.Realm.init(std.testing.allocator, .{ .context_type = .window, .global_object = &global });
        defer record.deinit();
        realm.setRealm(record);
        defer realm.clearRealm();
        try std.testing.checkAllAllocationFailures(std.testing.allocator, Harness.allocationScenario, .{ &realm, &global });
        std.debug.print("pm2 worker startup owns its top-level origin across every allocation failure: passed\n", .{});
    }

    pub fn scopeCopies() !void {
        const Harness = struct {
            fn allocationScenario(allocator: Allocator, realm: runtime.Context) !void {
                // The global scope is made with the allocator under test, and an
                // EventTarget is made with the allocator its Browser scope frees
                // with (lane perf2 batch 6): a standalone scope of that
                // allocator for this attempt, ended after the global scope.
                const browser_scope = try allocator.create(runtime.BrowserScope);
                browser_scope.* = runtime.BrowserScope.init(allocator);
                const previous = runtime.BrowserScope.standalone();
                runtime.BrowserScope.setStandalone(browser_scope);
                defer {
                    runtime.BrowserScope.setStandalone(previous);
                    browser_scope.deinit();
                    allocator.destroy(browser_scope);
                }
                const scope = try interfaces.WorkerGlobalScope.init(allocator, realm);
                // Freed whole: an interface's deinit is its destructor only.
                defer runtime.Instance.deinit(scope);
                const settings = @import("dom").global_settings;
                const site = (try settings.topLevelSiteOf(scope)).?;
                defer realm.allocator.free(site);
                const origin = (try settings.topLevelOriginOf(scope)).?;
                defer realm.allocator.free(origin);
                try std.testing.expectEqualStrings("https://example.test", site);
                try std.testing.expectEqualStrings("https://top.example.test:8443", origin);
            }

            fn body() !void {
                const allocator = std.testing.allocator;
                interfaces.process_hooks.startHooksForTest();
                runtime.initializeRuntime(allocator);
                defer runtime.deinitializeRuntime();
                var realm = try runtime.ContextData.init(allocator, .{});
                defer realm.deinit();
                const site = try allocator.dupe(u8, "https://example.test");
                defer allocator.free(site);
                const origin = try allocator.dupe(u8, "https://top.example.test:8443");
                defer allocator.free(origin);
                // Only scopeSettings reads this host. It never starts an agent,
                // task sink, loop or thread; those fields are deliberately unused.
                var host: WorkerHost = .{
                    .agent = undefined,
                    .agent_host = undefined,
                    .realm = &realm,
                    .script_url = "https://worker.example.test/worker.js",
                    .worker_type = .classic,
                    .policy_container = fetch_mod.internal.PolicyContainer.init(allocator),
                    .timer = null,
                    .task_sink = undefined,
                    .allocator = allocator,
                    .event_loop = undefined,
                    .link = undefined,
                    .owner_is_secure_context = true,
                    .top_level_site = site,
                    .top_level_origin = origin,
                };
                defer host.policy_container.deinit();
                realm.worker_host = &host;
                defer realm.worker_host = null;
                try std.testing.checkAllAllocationFailures(allocator, allocationScenario, .{&realm});
            }
        };
        try Harness.body();
        std.debug.print("pm2 hosted worker scope unwinds its own state when a settings copy fails: passed\n", .{});
    }
} else struct {};

/// A worker realm's host is found from its realm on any thread (lane
/// gstate4): what a nested worker's owner, a task's end and "report an
/// exception" ask by realm. `withRecordedHost` makes a realm whose worker
/// host is recorded the way the host records it, and hands it to `body`;
/// tests/html/gs4_worker_scope_lookup_test.zig asks from another thread.
pub const scope_lookup_test_cases = if (@import("builtin").is_test) struct {
    pub const worker_url = "https://worker.example.test/worker.js";

    pub fn withRecordedHost(body: *const fn (realm: runtime.Context) anyerror!void) !void {
        const allocator = std.testing.allocator;
        var realm = try runtime.ContextData.init(allocator, .{});
        defer realm.deinit();
        // Only scopeSettings reads this host. It never starts an agent,
        // task sink, loop or thread; those fields are deliberately unused.
        var host: WorkerHost = .{
            .agent = undefined,
            .agent_host = undefined,
            .realm = &realm,
            .script_url = worker_url,
            .worker_type = .classic,
            .policy_container = fetch_mod.internal.PolicyContainer.init(allocator),
            .timer = null,
            .task_sink = undefined,
            .allocator = allocator,
            .event_loop = undefined,
            .link = undefined,
            .owner_is_secure_context = true,
        };
        defer host.policy_container.deinit();
        // How the host records its realm (recordRealm).
        realm.worker_host = &host;
        defer realm.worker_host = null;
        try body(&realm);
    }
} else struct {};
