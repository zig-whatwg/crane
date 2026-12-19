//! Service worker clients made when their realms are (Service Workers 2.4,
//! 2.5): every window and worker environment is a service worker client from
//! its creation, its active service worker decided then - from the
//! navigation's or the worker's reserved client, which Handle Fetch may have
//! made controlled, or inherited from its creator for a document no fetch
//! went through HTTP for.
//!
//! Clients are the service worker module's state (a Browser's manager), and
//! the realms are made by navigation (HTMLIFrameElement) and the worker host,
//! which may not import it - so the ServiceWorkerContainer impl installs its
//! steps here, once, at process start, and those call them. The handles are
//! opaque here and to every caller: a caller only holds, hands on, or
//! releases one.
//!
//! Spec: https://w3c.github.io/ServiceWorker/#control-and-use
//! Spec: https://html.spec.whatwg.org/multipage/browsing-the-web.html#create-navigation-params-by-fetching
//! Spec: https://html.spec.whatwg.org/multipage/workers.html#run-a-worker
//!
//! lint-impls: hook for ServiceWorkerContainer

const std = @import("std");
const runtime = @import("runtime");
const fetch = @import("fetch");
const Hook = @import("hook.zig").Hook;

/// What kind of client a realm is.
pub const ClientKind = enum { window, dedicated_worker, shared_worker };

/// A realm becoming a client: what it is, as its creator knows it.
pub const ClientInit = struct {
    kind: ClientKind,
    /// The environment's creation URL: the document's URL (a navigation's
    /// response's), the worker's script response's. BORROWED for the call.
    creation_url: []const u8,
    /// Its origin, serialized - "null" for an opaque one, which makes no
    /// client. BORROWED for the call.
    origin: []const u8,
    secure_context: bool,
    /// The handle `reserve` gave for the fetch that made this realm's
    /// document or script, TAKEN: the client adopts its reserved
    /// environment, if Handle Fetch made one. Null: no fetch went through
    /// HTTP (about:blank, about:srcdoc, data:, blob:).
    reserved: ?*anyopaque = null,
    /// A window's creator, on this thread: the realm of the document whose
    /// client's active service worker a document no fetch went through HTTP
    /// for inherits (SW 2.5.1), when same origin. Null: none.
    creator: ?runtime.Context = null,
};

/// What the service worker owner supplies.
pub const Implementation = struct {
    /// "Create navigation params by fetching" (a navigation's reserved
    /// client) and "run a worker" step 7 (a worker's inside settings, before
    /// its script is fetched), on the creator's thread: a handle the caller
    /// OWNS until it hands it to `created` or `release`s it. `url` is the
    /// URL fetched. Null: no Browser's service workers to reserve with.
    reserve: *const fn (creator: runtime.Context, kind: ClientKind, url: []const u8) ?*anyopaque,
    /// The route the reserved client's request takes to Handle Fetch.
    route_of_reserved: *const fn (reserved: *anyopaque) ?fetch.internal.ServiceWorkerRoute,
    /// `realm` is a service worker client from now on, before any of its
    /// script runs. Takes `init.reserved`.
    created: *const fn (realm: runtime.Context, init: ClientInit) void,
    /// A handle never handed to `created`: its reserved environment, if
    /// Handle Fetch made one, is discarded (HTML "environment discarding
    /// steps").
    release: *const fn (reserved: *anyopaque) void,
    /// "Populate request from client" for `global`'s settings object: the
    /// route its requests take while a service worker controls it.
    route_for_global: *const fn (global: *runtime.Instance) ?fetch.internal.ServiceWorkerRoute,
    /// How many service worker registrations the Browser whose scope is
    /// `scope` has in its registration map (the WPT runner's question: a
    /// file that leaves one gets a fresh Browser after it).
    registration_count: *const fn (scope: *runtime.BrowserScope) usize,
    /// "Terminate Service Worker" for every service worker the Browser whose
    /// scope is `scope` is starting or running; how many. TEST HARNESS
    /// ONLY: the WPT runner's bug-finding settle (tests/wpt_runner/
    /// wpt_browser.zig settleForHandleGate) ends a closed page's service
    /// workers before it reads V8's live handles, as Chromium's web-test
    /// harness - test-only code too - stops every starting or running
    /// version before its leak detector counts (content/web_test/browser/
    /// web_test_control_host.cc OnTestFinished ->
    /// ServiceWorkerContext::ClearAllServiceWorkersForTest). No production
    /// step calls it.
    terminate_running: *const fn (scope: *runtime.BrowserScope) usize,
    /// The browsing context of `realm`'s document was focused at `at_ns` (the
    /// platform's monotonic clock, nanoseconds), as html.focus's focus update
    /// steps report it: Clients' matchAll() order (Service Workers 4.3.4
    /// step 2.6.4, "most recently focused").
    focused: *const fn (realm: runtime.Context, at_ns: u64) void,
    /// The id of `realm`'s environment (HTML "an environment has an id"):
    /// the UUID its Client's `id` is - the one id every API that names the
    /// environment reports (Web Locks' LockInfo clientId). Null when the
    /// realm is no client (an opaque origin's, a Browser-less realm, one
    /// ended). Optional: an owner that keeps no ids leaves it out.
    client_id: ?*const fn (realm: runtime.Context) ?[client_id_len]u8 = null,
    /// The worker whose realm is `realm` parked for its suspension (HTML
    /// "run a worker" step 8; `suspended` true), or was resumed - on the
    /// worker's own thread, between tasks, no lock held
    /// (html.WorkerEventLoop.parkWhileSuspended). A shared worker's client is
    /// kept from its park to its resumption, as a cached page's clients are
    /// (GitHub #632). Optional: an owner that keeps no clients leaves it out.
    suspended: ?*const fn (realm: runtime.Context, suspended: bool) void = null,
};

/// The length of an environment's id: a UUID's string form.
pub const client_id_len = 36;

// process-wide: one function table the ServiceWorkerContainer impl installs once at process start (crane.Process), the same for every Browser and thread; the clients themselves are each Browser's (its service worker manager)
var implementation: Hook(?Implementation) = .init(null);

/// Called by ServiceWorkerContainer's installHooks, once, at process start.
pub fn install(impl: Implementation) void {
    implementation.install(impl);
}

/// A reserved client for a fetch from `creator`'s thread; null when there
/// is no owner.
pub fn reserve(creator: runtime.Context, kind: ClientKind, url: []const u8) ?*anyopaque {
    const impl = implementation.get() orelse return null;
    return impl.reserve(creator, kind, url);
}

/// The route a request for the reserved client `reserved` takes.
pub fn routeOfReserved(reserved: ?*anyopaque) ?fetch.internal.ServiceWorkerRoute {
    const handle = reserved orelse return null;
    const impl = implementation.get() orelse return null;
    return impl.route_of_reserved(handle);
}

/// `realm` is a client from now on. Takes `init.reserved`.
pub fn created(realm: runtime.Context, init: ClientInit) void {
    const impl = implementation.get() orelse return;
    impl.created(realm, init);
}

/// The worker whose realm is `realm` parked for its suspension, or was
/// resumed (`Implementation.suspended`).
pub fn workerSuspended(realm: runtime.Context, suspended: bool) void {
    const impl = implementation.get() orelse return;
    const step = impl.suspended orelse return;
    step(realm, suspended);
}

/// Let go of a reserved client never handed to `created`.
pub fn release(reserved: ?*anyopaque) void {
    const handle = reserved orelse return;
    const impl = implementation.get() orelse return;
    impl.release(handle);
}

/// How many service worker registrations the Browser whose scope is `scope`
/// holds; 0 with nothing installed.
pub fn registrationCount(scope: *runtime.BrowserScope) usize {
    const impl = implementation.get() orelse return 0;
    return impl.registration_count(scope);
}

/// "Terminate Service Worker" for every service worker the Browser whose
/// scope is `scope` is starting or running (Implementation.terminate_running:
/// the WPT runner's bug-finding settle, test harness only); how many - 0
/// with nothing installed.
pub fn terminateRunning(scope: *runtime.BrowserScope) usize {
    const impl = implementation.get() orelse return 0;
    return impl.terminate_running(scope);
}

/// The route `global`'s requests take, while a service worker controls it.
pub fn routeForGlobal(global: *runtime.Instance) ?fetch.internal.ServiceWorkerRoute {
    const impl = implementation.get() orelse return null;
    return impl.route_for_global(global);
}

/// The id of `realm`'s environment, as its service worker Client reports it;
/// null when it is no client, or with no owner installed.
pub fn clientId(realm: runtime.Context) ?[client_id_len]u8 {
    const impl = implementation.get() orelse return null;
    const lookup = impl.client_id orelse return null;
    return lookup(realm);
}

/// `realm`'s document's browsing context was focused at `at_ns`; nothing
/// with no owner installed.
pub fn focused(realm: runtime.Context, at_ns: u64) void {
    const impl = implementation.get() orelse return;
    impl.focused(realm, at_ns);
}

test "with nothing installed, no client is reserved and no request is routed" {
    const override = implementation.overrideForTest(null);
    defer override.restore();
    var realm: runtime.ContextData = undefined;
    try std.testing.expect(reserve(&realm, .window, "https://a.test/") == null);
    try std.testing.expect(routeOfReserved(null) == null);
    release(null);
    created(&realm, .{ .kind = .window, .creation_url = "about:blank", .origin = "null", .secure_context = true });
    var scope = runtime.BrowserScope.init(std.testing.allocator);
    defer scope.deinit();
    try std.testing.expectEqual(@as(usize, 0), registrationCount(&scope));
    try std.testing.expectEqual(@as(usize, 0), terminateRunning(&scope));
}
