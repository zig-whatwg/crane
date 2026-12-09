//! The steps of CacheStorage's and Cache's members (Service Workers 5.4,
//! 5.5) in a realm: what the impls call. The lists themselves are the
//! Browser's (store.zig); this side turns Request and Response objects into
//! records and back - a cached response is a new Response object each time,
//! its headers immutable - reads response bodies, and fetches for add() and
//! addAll().
//!
//! Every member settles its promise from a task (`Call`), queued on the
//! realm's loop on the DOM manipulation task source once the spec's "in
//! parallel" steps that read or change the lists have run - and those run
//! after what each member waits for (a body to be read, a fetch: a promise
//! reaction). Chrome 157, Firefox 161 and Safari 27 settle every Cache and
//! CacheStorage member in a later task (lane smallrt1's three-browser
//! probe, tests/wpt/crane/smallrt1-cache-settles-in-a-task.https.html).
//!
//! Three early answers the browsers split on settle as their majority does
//! (the user's ruling smallrt1-2, `early_answers`).
//!
//! matchAll()'s step 5.4 - an "opaque" response that Fetch's cross-origin
//! resource policy check blocks rejects the promise with a TypeError, after
//! the check's COEP CORP violation reports - runs for match(), matchAll()
//! and CacheStorage's match(), which run matchAll()'s steps (`corpBlocks`).
//!
//! Stated deviations:
//! - Handle Fetch's cache source (`routerMatch`) does not run its step
//!   13.3.3.7.4.6 check yet.
//!
//! An opaque or opaque-redirect response is kept as the spec keeps the
//! filtered response: with its internal response (InternalResponse
//! .internal) - the network's status, headers, URL list and body, which
//! script never reads - and filtered again when match() makes a Response
//! object of it, so a service worker answering from the cache hands a
//! script element what the network would have.
//! - addAll() step 5.3 (a request a service worker's Cache makes skips the
//!   service workers) waits for batch 3's Handle Fetch, which is what it
//!   skips.
//! - A store failure rejects with an "UnknownError" DOMException (as
//!   Chromium's backend errors do); the spec names none.
//!
//! With a profile directory (lane prof2) the store work of every member - a
//! read or a write - is a job on the Browser's storage sequence, run in the
//! order called, and its promise settles from a task posted back to the
//! realm's loop: Chromium runs every Cache Storage operation through its
//! CacheStorageScheduler on the cache storage's own sequence and answers the
//! renderer asynchronously (content/browser/cache_storage/
//! cache_storage_scheduler.cc), and the spec's steps that read or change the
//! lists run "in parallel" and settle the promise from a task. The promise
//! waits in a pending call of the realm (`PendingCalls`), released on the
//! realm's own thread - by its answer, or by the realm's end (an unloading
//! cleanup step, which a worker's end runs too). With no profile directory
//! the steps run at the call, in the order called, under the Browser's cache
//! lock, and their answer takes the same way back: a pending call settled by
//! a task queued at once on the realm's own loop (`Call.runHere`). A
//! router's cache source (`routerMatch`)
//! stays synchronous - Handle Fetch needs the answer now - and waits for the
//! sequence's earlier work first (`barrier`): the requests it waits behind
//! are the ones Chromium's matcher would be queued behind.
//!
//! Spec: https://w3c.github.io/ServiceWorker/#cache-objects

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const dictionaries = @import("dictionaries");
const webidl = @import("webidl");
const dom = @import("dom");
const html = @import("html");
const fetch = @import("fetch");
const platform = @import("platform");
const store_mod = @import("store.zig");
const records = @import("records.zig");
const storage_mod = @import("storage");
const Job = storage_mod.sequence.Job;

const Storage = store_mod.Storage;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const RequestInfo = @import("typedefs").RequestInfo;

const log = std.log.scoped(.service_worker);

/// A Cache object's state: the cache of its Browser's Cache Storage it
/// represents (a request response list, by id).
pub const CacheHandle = struct {
    /// The Browser's (a BrowserScope supplement: it outlives every realm).
    storage: *Storage,
    cache: u64,
};

/// What a member needs of its realm: the Browser's Cache Storage and
/// platform state, and the storage key - the relevant settings object's
/// (Storage "obtain a storage key"), serialized: its origin, top-level site
/// and cross-site-ancestor bit. Caches are partitioned by it as all three
/// browsers partition them (wpt.fyi 23b0b89b1a, 0f26972422:
/// service-workers/cache-storage/cross-partition.https.tentative.html 4/4
/// in Chrome 155, Firefox 158 and Safari 27); a service worker's key is its
/// registration's (lane sw1-b11). Caches persisted under the old origin-only
/// key are not found under it (no migration).
/// The store platform `realm`'s caches live in: its Browser's Profile's, when
/// the Browser shares one - the Cache Storage `Storage` is the Profile's then
/// (lane conc1 B3) - else its Browser's own platform state.
fn storePlatformOf(realm: runtime.Context) ?*platform.BrowserPlatform {
    const browser_scope = realm.browserScope() orelse return null;
    const owner = browser_scope.profile orelse browser_scope;
    const state = owner.existing(html.platform_state.PlatformState) orelse return null;
    return state.browser;
}

const Scope = struct {
    realm: runtime.Context,
    storage: *Storage,
    browser: *platform.BrowserPlatform,
    /// OWNED (`realm.allocator`).
    storage_key: []u8,

    fn of(realm: runtime.Context) !Scope {
        const browser_scope = realm.browserScope() orelse return error.InvalidStateError;
        const storage = try browser_scope.of(Storage);
        const browser = storePlatformOf(realm) orelse return error.InvalidStateError;
        const global = globalOf(realm) orelse return error.InvalidStateError;
        const settings = dom.global_settings.of(global) orelse return error.InvalidStateError;
        const origin = try settings.origin(global);
        defer realm.allocator.free(origin);
        // "Obtain a local storage bottle map": an opaque origin has no
        // storage key - a SecurityError, as Chromium and Firefox reject.
        if (std.mem.eql(u8, origin, "null")) return error.SecurityError;
        // A global whose kind keeps no key: its origin alone.
        if ((try dom.global_settings.serializedStorageKeyOf(global)) == null) {
            return .{ .realm = realm, .storage = storage, .browser = browser, .storage_key = try realm.allocator.dupe(u8, origin) };
        }
        // Obtain a storage key: failure - an opaque top-level site - is the
        // same SecurityError.
        const key = (try dom.global_settings.storageKeyOf(global)) orelse return error.SecurityError;
        return .{ .realm = realm, .storage = storage, .browser = browser, .storage_key = try key.serialize(realm.allocator) };
    }

    fn deinit(self: *Scope) void {
        self.realm.allocator.free(self.storage_key);
    }
};

fn globalOf(realm: runtime.Context) ?*runtime.Instance {
    const record = realm.getRealm() orelse return null;
    return @ptrCast(@alignCast(record.global_object orelse return null));
}

fn resolved(realm: runtime.Context, value: runtime.JSValue) !runtime.JSValue {
    return (try engine.createResolvedPromise(realm, value)).take();
}

/// When the answers that need no list settle: Chrome 157, Firefox 161 and
/// Safari 27 split on each (lane smallrt1's probe, 2026-11-30), and each
/// follows their majority - the user's ruling smallrt1-2 (golden rule 2, no
/// newer spec: the browsers' majority, where it differs from the spec's
/// steps). False: the promise settles from its task like every other
/// member's (`Call`, work `.nothing`).
const early_answers = struct {
    /// matchAll() and keys() of a Request object whose method is not GET,
    /// without ignoreMethod, return "a promise resolved with" an empty
    /// array, delete() one resolved with false (5.4.2 step 2.1.2, 5.4.7 step
    /// 2.1.2, 5.4.6 step 2.2): settled in the call, as Chrome (cache.cc
    /// Cache::MatchAllImpl `resolver->Resolve(...)` before returning) and
    /// Safari (DOMCache::matchAll `promise.resolve({ })`) do; Firefox settles
    /// it in a later task.
    const non_get_query_in_call = true;
    /// match() and CacheStorage's match() of such a Request: matchAll()'s
    /// answer, waited for in parallel (5.4.1 step 2, 5.5.1): settled in a
    /// later task, as Firefox and Safari (DOMCache::doMatch, then
    /// queueTaskKeepingObjectAlive) do; Chrome settles it in the call
    /// (Cache::MatchImpl `resolver->Resolve()`).
    const non_get_match_in_call = false;
    /// addAll([]): resolved in the call, as Chrome (Cache::AddAllImpl `if
    /// (request_list.empty()) return ToResolvedUndefinedPromise`) and
    /// Firefox (dom/cache/Cache.cpp Cache::AddAll "If there is no work to
    /// do, then resolve immediately") do; Safari and the spec's steps
    /// (5.4.4 step 7.6.3) reach a task.
    const empty_add_all_in_call = true;
};

/// The exception a store error rejects with.
fn storeException(realm: runtime.Context, err: store_mod.Error) !engine.Owned {
    return switch (err) {
        error.TypeError => engine.createSimpleException(realm, .TypeError, "The cache operation is not allowed"),
        error.InvalidStateError => engine.createDOMException(realm, "InvalidStateError", "A batch puts the same request twice"),
        error.QuotaExceeded => engine.createDOMException(realm, "QuotaExceededError", "The cache is over its quota"),
        error.OutOfMemory => error.OutOfMemory,
        error.StoreFailed => engine.createDOMException(realm, "UnknownError", "The cache storage failed"),
    };
}

// ============================================================================
// Records from objects, objects from records
// ============================================================================

fn headersOf(allocator: Allocator, list: *const fetch.internal.HeaderList) Allocator.Error![]records.Header {
    const items = list.iterator();
    const out = try allocator.alloc(records.Header, items.len);
    var made: usize = 0;
    errdefer {
        for (out[0..made]) |h| {
            allocator.free(h.name);
            allocator.free(h.value);
        }
        allocator.free(out);
    }
    for (items) |h| {
        const name = try allocator.dupe(u8, h.name);
        errdefer allocator.free(name);
        out[made] = .{ .name = name, .value = try allocator.dupe(u8, h.value) };
        made += 1;
    }
    return out;
}

fn intOf(value: anytype) u8 {
    return @intCast(@backingInt(value));
}

comptime {
    std.debug.assert(records.StoredResponse.opaque_types[0] == @backingInt(fetch.internal.ResponseType.@"opaque"));
    std.debug.assert(records.StoredResponse.opaque_types[1] == @backingInt(fetch.internal.ResponseType.opaqueredirect));
}

fn enumOf(comptime T: type, value: u8, default: T) T {
    return std.enums.fromInt(T, value) orelse default;
}

/// A request's record. OWNED.
fn storedRequestOf(allocator: Allocator, request: *const InternalRequest) Allocator.Error!records.StoredRequest {
    var out: records.StoredRequest = .{
        .url = try allocator.dupe(u8, request.currentUrl()),
        .method = &.{},
        .mode = intOf(request.mode),
        .credentials = intOf(request.credentials_mode),
        .cache = intOf(request.cache_mode),
        .redirect = intOf(request.redirect_mode),
        .referrer_policy = intOf(request.referrer_policy),
        .destination = intOf(request.destination),
        .keepalive = request.keepalive,
        .reload_navigation = request.reload_navigation,
        .history_navigation = request.history_navigation,
    };
    errdefer out.deinit(allocator);
    out.method = try allocator.dupe(u8, request.method);
    out.headers = try headersOf(allocator, &request.header_list);
    out.integrity = try allocator.dupe(u8, request.integrity_metadata);
    out.referrer = try allocator.dupe(u8, switch (request.referrer) {
        .client => "client",
        .no_referrer => "no-referrer",
        .url => |url| url,
    });
    return out;
}

/// A request from its record. OWNED.
fn internalRequestOf(allocator: Allocator, stored: *const records.StoredRequest) !*InternalRequest {
    const request = try InternalRequest.init(allocator, stored.url);
    errdefer request.deinit();
    try request.setMethod(stored.method);
    for (stored.headers) |h| try request.header_list.append(h.name, h.value);
    request.mode = enumOf(@TypeOf(request.mode), stored.mode, request.mode);
    request.credentials_mode = enumOf(@TypeOf(request.credentials_mode), stored.credentials, request.credentials_mode);
    request.cache_mode = enumOf(@TypeOf(request.cache_mode), stored.cache, request.cache_mode);
    request.redirect_mode = enumOf(@TypeOf(request.redirect_mode), stored.redirect, request.redirect_mode);
    request.referrer_policy = enumOf(@TypeOf(request.referrer_policy), stored.referrer_policy, request.referrer_policy);
    request.destination = enumOf(@TypeOf(request.destination), stored.destination, request.destination);
    try request.setIntegrityMetadata(stored.integrity);
    if (std.mem.eql(u8, stored.referrer, "client")) {
        request.setReferrer(.client);
    } else if (std.mem.eql(u8, stored.referrer, "no-referrer")) {
        request.setReferrer(.no_referrer);
    } else {
        try request.setReferrerUrl(stored.referrer);
    }
    request.keepalive = stored.keepalive;
    request.reload_navigation = stored.reload_navigation;
    request.history_navigation = stored.history_navigation;
    return request;
}

fn isOpaque(response: *const InternalResponse) bool {
    return response.response_type == .@"opaque" or response.response_type == .opaqueredirect;
}

/// The response whose fields and body a cache keeps for `response`, a
/// Response object's: an opaque or opaque-redirect filtered response's
/// internal response, else the response itself.
fn keptOf(response: *const InternalResponse) *const InternalResponse {
    return if (isOpaque(response)) response.internal orelse response else response;
}

/// A response's record, without its body (put() reads it after): an opaque
/// response's internal response's fields, marked with its filter. OWNED.
fn storedResponseOf(allocator: Allocator, filtered: *const InternalResponse) Allocator.Error!records.StoredResponse {
    const response = keptOf(filtered);
    var out: records.StoredResponse = .{
        .response_type = intOf(filtered.response_type),
        .status = response.status,
        .range_requested = response.range_requested,
        .request_includes_credentials = response.request_includes_credentials,
        .timing_allow_passed = response.timing_allow_passed,
    };
    errdefer out.deinit(allocator);
    const urls = try allocator.alloc([]u8, response.url_list.items.len);
    @memset(urls, &.{});
    out.url_list = urls;
    for (response.url_list.items, urls) |url, *slot| slot.* = try allocator.dupe(u8, url);
    out.status_message = try allocator.dupe(u8, response.status_message);
    out.headers = try headersOf(allocator, &response.header_list);
    const exposed = try allocator.alloc([]u8, response.cors_exposed_header_name_list.items.len);
    @memset(exposed, &.{});
    out.cors_exposed = exposed;
    for (response.cors_exposed_header_name_list.items, exposed) |name, *slot| slot.* = try allocator.dupe(u8, name);
    return out;
}

/// A response from its record. OWNED.
fn internalResponseOf(allocator: Allocator, stored: *const records.StoredResponse) !*InternalResponse {
    const response = try InternalResponse.init(allocator);
    errdefer response.deinit();
    response.response_type = enumOf(@TypeOf(response.response_type), stored.response_type, .default);
    for (stored.url_list) |url| {
        const copy = try allocator.dupe(u8, url);
        response.url_list.append(allocator, copy) catch |err| {
            allocator.free(copy);
            return err;
        };
    }
    response.status = stored.status;
    try response.setStatusMessage(stored.status_message);
    for (stored.headers) |h| try response.header_list.append(h.name, h.value);
    for (stored.cors_exposed) |name| {
        const copy = try allocator.dupe(u8, name);
        response.cors_exposed_header_name_list.append(allocator, copy) catch |err| {
            allocator.free(copy);
            return err;
        };
    }
    if (stored.body) |body| response.body = try fetch.internal.Body.fromBytes(allocator, body);
    response.range_requested = stored.range_requested;
    response.request_includes_credentials = stored.request_includes_credentials;
    response.timing_allow_passed = stored.timing_allow_passed;
    // An opaque record is the internal response's: filtered again, as the
    // Response object script gets shows it, the record kept as its
    // internal response.
    if (isOpaque(response)) try response.filter();
    return response;
}

/// Wrap `object` at once: its wrapper owns it from here, so a step that fails
/// before script holds it leaves nothing behind.
fn wrapNow(realm: runtime.Context, object: *runtime.Instance) !*runtime.Instance {
    const wrapper = engine.retainValue(realm, runtime.JSValue.fromInstance(object)) catch |err| {
        object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
        return err;
    };
    wrapper.release();
    return object;
}

/// "A new Response object associated with response and a new Headers object
/// whose guard is immutable", in `realm`.
fn responseObject(realm: runtime.Context, stored: *const records.StoredResponse) !*runtime.Instance {
    const internal = try internalResponseOf(realm.allocator, stored);
    const object = interfaces.Response.init(realm.allocator, realm) catch |err| {
        internal.deinit();
        return err;
    };
    if (!dom.fetch_objects.adoptResponse(object, internal, .immutable)) {
        internal.deinit();
        object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
        return error.InvalidStateError;
    }
    return wrapNow(realm, object);
}

/// "A new Request object associated with request and a new associated
/// Headers object whose guard is immutable", in `realm`.
fn requestObject(realm: runtime.Context, stored: *const records.StoredRequest) !*runtime.Instance {
    const internal = try internalRequestOf(realm.allocator, stored);
    const object = interfaces.Request.init(realm.allocator, realm) catch |err| {
        internal.deinit();
        return err;
    };
    const adopted = dom.fetch_objects.adoptRequest(object, internal, .immutable) catch |err| {
        internal.deinit();
        object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
        return err;
    };
    if (!adopted) {
        internal.deinit();
        object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
        return error.InvalidStateError;
    }
    return wrapNow(realm, object);
}

/// A RequestInfo as a request record: a Request object's request, or the
/// request of "the initial value of Request as constructor" with a string
/// (its exception rethrown). OWNED.
fn storedRequestFromInfo(realm: runtime.Context, info: RequestInfo) !records.StoredRequest {
    switch (info) {
        .request => |object| {
            const request: *InternalRequest = @ptrCast(@alignCast(dom.fetch_objects.requestOf(object) orelse return error.TypeError));
            return storedRequestOf(realm.allocator, request);
        },
        .usvstring => {
            const object = try interfaces.Request.call_constructor(realm, info, webidl.Opt(dictionaries.RequestInit).notPassed());
            const generation = runtime.SlabAllocator.generationOf(object);
            defer object.releaseIfUnwrapped(generation);
            const request: *InternalRequest = @ptrCast(@alignCast(dom.fetch_objects.requestOf(object) orelse return error.TypeError));
            return storedRequestOf(realm.allocator, request);
        },
    }
}

fn isHttpScheme(url: []const u8) bool {
    return std.ascii.startsWithIgnoreCase(url, "http:") or std.ascii.startsWithIgnoreCase(url, "https:");
}

/// Whether `response`'s header list has a `Vary` whose field-values include
/// "*".
fn varyHasStar(allocator: Allocator, response: *const InternalResponse) Allocator.Error!bool {
    const vary = (try response.header_list.get(allocator, "Vary")) orelse return false;
    defer allocator.free(vary);
    var fields = std.mem.splitScalar(u8, vary, ',');
    while (fields.next()) |field| {
        if (std.mem.eql(u8, std.mem.trim(u8, field, " \t"), "*")) return true;
    }
    return false;
}

fn queryOptionsOf(options: ?dictionaries.CacheQueryOptions) store_mod.QueryOptions {
    const given = options orelse return .{};
    return .{
        .ignore_search = given.ignoreSearch orelse false,
        .ignore_method = given.ignoreMethod orelse false,
        .ignore_vary = given.ignoreVary orelse false,
    };
}

// ============================================================================
// Handle Fetch's cache source (static routing)
// ============================================================================

/// Handle Fetch step 13.3.3.6-13.3.3.7 for the cache source `cache_name`
/// (null: "cache", any cache), on the fetching thread in `realm` (whose
/// Browser's Cache Storage it reads): the caches of `storage_key` in order,
/// those not named `cache_name` skipped; Query Cache with `request` and a
/// new CacheQueryOptions in the first left - "if requestResponses is an
/// empty list, return timingInfo" - so only that one is asked. The response
/// (filtered as the record keeps it, its body with it), OWNED by
/// `allocator`; null: the network. Step 13.3.3.7.4.6's cross-origin resource
/// policy check of an opaque response is not made (stated, as the Cache
/// API's matchAll()).
pub fn routerMatch(realm: runtime.Context, allocator: Allocator, storage_key: []const u8, cache_name: ?[]const u8, request: *const InternalRequest) ?*InternalResponse {
    return routerMatchSteps(realm, allocator, storage_key, cache_name, request) catch |err| {
        log.debug("a router's cache source: {s}", .{@errorName(err)});
        return null;
    };
}

fn routerMatchSteps(realm: runtime.Context, allocator: Allocator, storage_key: []const u8, cache_name: ?[]const u8, request: *const InternalRequest) !?*InternalResponse {
    const browser_scope = realm.browserScope() orelse return null;
    const storage = try browser_scope.of(Storage);
    const browser = storePlatformOf(realm) orelse return null;
    var stored = try storedRequestOf(allocator, request);
    defer stored.deinit(allocator);
    // The work handed to the storage sequence before this, done first:
    // Handle Fetch waits for the answer here, on this thread.
    if (storage.sequence) |sequence| sequence.barrier();
    // 13.3.3.6-7: the storage key's caches, queried in order.
    var entry = (storage.routerMatch(browser, allocator, storage_key, cache_name, store_mod.Query.of(&stored)) catch return null) orelse return null;
    defer entry.deinit(allocator);
    // 13.3.3.7.4.2. Its response.
    return try internalResponseOf(allocator, &entry.response);
}

// ============================================================================
// CacheStorage (5.5)
// ============================================================================

/// match(request, options) (5.5.1).
pub fn storageMatch(cache_storage: *runtime.Instance, request: RequestInfo, options: ?dictionaries.MultiCacheQueryOptions) !runtime.JSValue {
    const realm = cache_storage.ctx;
    var scope = try Scope.of(realm);
    defer scope.deinit();
    const allocator = realm.allocator;
    const query_options = queryOptionsOf(if (options) |o| o.base else null);
    var stored = try storedRequestFromInfo(realm, request);
    defer stored.deinit(allocator);
    // matchAll()'s step 2.1.2: a Request object whose method is not GET
    // matches nothing, without ignoreMethod - no cache to ask
    // (`early_answers`).
    if (request == .request and !query_options.ignore_method and !std.mem.eql(u8, stored.method, "GET")) {
        if (early_answers.non_get_match_in_call) return resolved(realm, runtime.JSValue.jsUndefined);
        return Call.start(&scope, .nothing, .first_response);
    }
    const store_allocator = scope.storage.allocator;
    const work: Call.Work = built: {
        var built: Call.Work = .{ .match_storage = .{ .request = try stored.clone(store_allocator), .options = query_options } };
        errdefer built.deinit(store_allocator);
        if (options) |o| if (o.cacheName) |name| {
            built.match_storage.cache_name = try store_allocator.dupe(u8, name.asSlice());
        };
        break :built built;
    };
    return Call.start(&scope, work, .first_response);
}

/// has(cacheName) (5.5.2).
pub fn storageHas(cache_storage: *runtime.Instance, name: []const u8) !runtime.JSValue {
    var scope = try Scope.of(cache_storage.ctx);
    defer scope.deinit();
    return Call.start(&scope, .{ .has = try scope.storage.allocator.dupe(u8, name) }, .boolean);
}

/// open(cacheName) (5.5.3): a new Cache object representing the cache,
/// made when there is none.
pub fn storageOpen(cache_storage: *runtime.Instance, name: []const u8) !runtime.JSValue {
    var scope = try Scope.of(cache_storage.ctx);
    defer scope.deinit();
    return Call.start(&scope, .{ .open = try scope.storage.allocator.dupe(u8, name) }, .cache);
}

/// delete(cacheName) (5.5.4).
pub fn storageDelete(cache_storage: *runtime.Instance, name: []const u8) !runtime.JSValue {
    var scope = try Scope.of(cache_storage.ctx);
    defer scope.deinit();
    return Call.start(&scope, .{ .delete_cache = try scope.storage.allocator.dupe(u8, name) }, .boolean);
}

/// keys() (5.5.5): the map's names, in the order they were added.
pub fn storageKeys(cache_storage: *runtime.Instance) !runtime.JSValue {
    var scope = try Scope.of(cache_storage.ctx);
    defer scope.deinit();
    return Call.start(&scope, .names, .names);
}

// ============================================================================
// Cache (5.4): the queries
// ============================================================================

/// Service Workers 5.4.2 matchAll() step 5.4, for `response`: "If
/// response's type is "opaque" and cross-origin resource policy check with
/// promise's relevant settings object's origin, promise's relevant settings
/// object, "", and response's internal response returns blocked" - `origin`
/// being that settings object's origin (serialized) and `embedder_policy`
/// its policy container's. A record keeps an opaque response's internal
/// response (records.StoredResponse.hidesHeaders): its headers, URL list
/// and request-includes-credentials are the check's. Any other type -
/// opaque-redirect included - is not checked. The reports the check asks
/// for (Fetch's steps 4 and 6) are the caller's: `corpBlocks`.
pub fn corpCheckOf(allocator: Allocator, origin: []const u8, embedder_policy: *const fetch.internal.EmbedderPolicy, response: *const records.StoredResponse) error{OutOfMemory}!fetch.internal.cross_origin_policies.CorpCheck {
    if (response.response_type != records.StoredResponse.opaque_types[0]) return .{ .result = .allowed };
    // "Getting `Cross-Origin-Resource-Policy` from response's header list":
    // the combined value, as Fetch's internal check reads it.
    const corp = try response.header(allocator, "Cross-Origin-Resource-Policy");
    defer if (corp) |value| allocator.free(value);
    return fetch.internal.cross_origin_policies.corpCheck(allocator, origin, embedder_policy, .{
        // The response's URL: the last URL of its URL list.
        .url = if (response.url_list.len > 0) response.url_list[response.url_list.len - 1] else "",
        .corp = corp,
        .request_includes_credentials = response.request_includes_credentials,
    }, false);
}

/// The URL a CORP violation report of `response` names before Fetch's
/// "serialize a response URL for reporting" strips it: its URL list[0], the
/// URL its fetch started at (dom.coep_reporting serializes it). BORROWED.
pub fn reportedUrlOf(response: *const records.StoredResponse) []const u8 {
    return if (response.url_list.len > 0) response.url_list[0] else "";
}

/// matchAll() step 5.4 over `entries`, in order, for `realm`'s global - the
/// promise's relevant settings object: true when one of them is blocked,
/// and the caller rejects with a TypeError ("and abort these steps": the
/// responses after it are not checked). Each check's reports go to the
/// settings object's Reporting queue first: Fetch "queue a cross-origin
/// embedder policy CORP violation report" with the destination "" - a
/// "reporting" one when the report-only value's check blocks (step 4), an
/// "enforce" one when the embedder policy's value blocks (step 6).
/// Chromium does the same in CacheStorageDispatcherHost
/// (ResponseBlockedByCrossOriginResourcePolicy: an opaque response checked
/// with the client's origin and COEP, its reporter's
/// QueueCorpViolationReport, kErrorCrossOriginResourcePolicy -> TypeError);
/// cache-storage-reporting-document.https.html: Chrome 2/2 at wpt.fyi
/// cc74d2669f (Firefox and Safari make no COEP report here).
fn corpBlocks(realm: runtime.Context, entries: []const records.Entry) !bool {
    // Nothing to check without an opaque response: the common case reads
    // no settings.
    for (entries) |*entry| {
        if (entry.response.response_type == records.StoredResponse.opaque_types[0]) break;
    } else return false;
    const global = globalOf(realm) orelse return false;
    const settings = dom.global_settings.of(global) orelse return false;
    const allocator = realm.allocator;
    const origin = try settings.origin(global);
    defer allocator.free(origin);
    const no_policy: fetch.internal.EmbedderPolicy = .{};
    const container = if (settings.policy_container) |container_of| container_of(global) else null;
    const embedder_policy = if (container) |c| c.embedderPolicy() else &no_policy;
    const reporter = dom.coep_reporting.reporterFor(global);
    for (entries) |*entry| {
        const check = try corpCheckOf(allocator, origin, embedder_policy, &entry.response);
        const blocked_url = reportedUrlOf(&entry.response);
        if (check.report_only_blocks) reporter.report(reporter.context, &.{
            .blocked_url = blocked_url,
            .destination = .empty,
            .report_only = true,
            .endpoint = embedder_policy.report_only_reporting_endpoint,
        });
        if (check.enforced_by_embedder_policy) reporter.report(reporter.context, &.{
            .blocked_url = blocked_url,
            .destination = .empty,
            .report_only = false,
            .endpoint = embedder_policy.reporting_endpoint,
        });
        if (check.result == .blocked) return true;
    }
    return false;
}

/// match(request, options) (5.4.1): matchAll()'s first response, or
/// undefined.
pub fn match(cache_object: *runtime.Instance, handle: CacheHandle, request: RequestInfo, options: ?dictionaries.CacheQueryOptions) !runtime.JSValue {
    var scope = try Scope.of(cache_object.ctx);
    defer scope.deinit();
    return startQuery(&scope, handle.cache, request, queryOptionsOf(options), .first_response);
}

/// match(), matchAll() and keys(): the query made in parallel, its answer
/// made of the entries in the task that settles the promise (`answer`).
fn startQuery(scope: *Scope, cache: u64, request: ?RequestInfo, options: store_mod.QueryOptions, answer: Call.Answer) !runtime.JSValue {
    const realm = scope.realm;
    var work: Call.Work = .{ .query = .{ .cache = cache, .options = options } };
    if (request) |info| {
        var stored = try storedRequestFromInfo(realm, info);
        defer stored.deinit(realm.allocator);
        // 2.1.2. A Request object whose method is not GET: nothing, without
        // ignoreMethod - no list to read (`early_answers`).
        if (info == .request and !options.ignore_method and !std.mem.eql(u8, stored.method, "GET")) {
            const in_call = if (answer == .first_response) early_answers.non_get_match_in_call else early_answers.non_get_query_in_call;
            if (!in_call) return Call.start(scope, .nothing, answer);
            if (answer == .first_response) return resolved(realm, runtime.JSValue.jsUndefined);
            const array = try engine.createFrozenArray(realm, &[_]runtime.JSValue{});
            defer array.release();
            return resolved(realm, array.borrow());
        }
        work.query.request = try stored.clone(scope.storage.allocator);
    }
    return Call.start(scope, work, answer);
}

/// matchAll(request, options) (5.4.2): a new Response object for each
/// matching response, in a frozen array.
pub fn matchAll(cache_object: *runtime.Instance, handle: CacheHandle, request: ?RequestInfo, options: ?dictionaries.CacheQueryOptions) !runtime.JSValue {
    var scope = try Scope.of(cache_object.ctx);
    defer scope.deinit();
    return startQuery(&scope, handle.cache, request, queryOptionsOf(options), .responses);
}

/// keys(request, options) (5.4.7): a new Request object for each matching
/// request, in a frozen array.
pub fn keys(cache_object: *runtime.Instance, handle: CacheHandle, request: ?RequestInfo, options: ?dictionaries.CacheQueryOptions) !runtime.JSValue {
    var scope = try Scope.of(cache_object.ctx);
    defer scope.deinit();
    return startQuery(&scope, handle.cache, request, queryOptionsOf(options), .requests);
}

/// delete(request, options) (5.4.6): true when Batch Cache Operations
/// removed something.
pub fn delete(cache_object: *runtime.Instance, handle: CacheHandle, request: RequestInfo, options: ?dictionaries.CacheQueryOptions) !runtime.JSValue {
    const realm = cache_object.ctx;
    var scope = try Scope.of(realm);
    defer scope.deinit();
    const allocator = realm.allocator;
    const query_options = queryOptionsOf(options);
    var stored = try storedRequestFromInfo(realm, request);
    defer stored.deinit(allocator);
    // 2.2. A Request object whose method is not GET: "a promise resolved
    // with" false, without ignoreMethod (`early_answers`).
    if (request == .request and !query_options.ignore_method and !std.mem.eql(u8, stored.method, "GET")) {
        if (early_answers.non_get_query_in_call) return resolved(realm, runtime.JSValue.fromBoolean(false));
        return Call.start(&scope, .nothing, .removed_any);
    }
    // 4-12. One delete operation, in parallel; its task settles the promise.
    const store_allocator = scope.storage.allocator;
    const operations = made: {
        const made = try store_allocator.alloc(Call.OwnedOperation, 1);
        errdefer store_allocator.free(made);
        made[0] = .{ .kind = .delete, .request = try stored.clone(store_allocator), .options = query_options };
        break :made made;
    };
    return Call.start(&scope, .{ .batch = .{ .cache = handle.cache, .operations = operations } }, .removed_any);
}

// ============================================================================
// Cache (5.4): put(), add(), addAll()
// ============================================================================

/// put(request, response) (5.4.5).
pub fn put(cache_object: *runtime.Instance, handle: CacheHandle, request: RequestInfo, response: *runtime.Instance) !runtime.JSValue {
    const realm = cache_object.ctx;
    var scope = try Scope.of(realm);
    defer scope.deinit();
    const allocator = realm.allocator;
    // 1-3. innerRequest.
    var stored_request = try storedRequestFromInfo(realm, request);
    errdefer stored_request.deinit(allocator);
    // 4. An http(s) URL, GET.
    if (!isHttpScheme(stored_request.url) or !std.mem.eql(u8, stored_request.method, "GET")) return error.TypeError;
    // 5. innerResponse.
    const inner: *InternalResponse = @ptrCast(@alignCast(dom.fetch_objects.responseOf(response) orelse return error.TypeError));
    // 6. A partial response.
    if (inner.status == 206) return error.TypeError;
    // 7. Vary: *.
    if (try varyHasStar(allocator, inner)) return error.TypeError;
    // 8. A body that is disturbed or locked.
    if (try interfaces.Response.get_bodyUsed(response)) return error.TypeError;
    if (try interfaces.Response.get_body(response)) |stream| {
        if (try interfaces.ReadableStream.get_locked(stream)) return error.TypeError;
    }
    // 9. clonedResponse, its body still to come.
    var stored_response = try storedResponseOf(allocator, inner);
    errdefer stored_response.deinit(allocator);
    const op = try PutOp.create(realm, handle, &.{stored_request}, &.{stored_response});
    stored_request = undefined;
    stored_response = undefined;
    defer op.release();
    // 10-11. A non-null body: read all its bytes - which locks and disturbs
    // the response's body - then 19, the batch. An opaque response's body
    // is its internal response's, which script cannot read: read from Zig.
    if (isOpaque(inner) and keptOf(inner).body != null) {
        try InternalBodyRead.start(op, 0, keptOf(inner).body.?);
    } else if (inner.body != null) {
        const read = try interfaces.Response.call_arrayBuffer(response);
        try op.readBody(read, 0);
    } else {
        op.slots[0].read = true;
        op.slots[0].response.?.body = null;
    }
    op.maybeCommit();
    return op.promise();
}

/// add(request) (5.4.3): addAll([request]), resolving with undefined.
pub fn add(cache_object: *runtime.Instance, handle: CacheHandle, request: RequestInfo) !runtime.JSValue {
    return addRequests(cache_object, handle, &.{request});
}

/// addAll(requests) (5.4.4), `requests` the script's sequence<RequestInfo>.
pub fn addAll(cache_object: *runtime.Instance, handle: CacheHandle, requests: runtime.JSValue) !runtime.JSValue {
    const realm = cache_object.ctx;
    const allocator = realm.allocator;
    const values = try engine.convertToSequence(realm, requests, allocator);
    defer {
        for (values) |v| v.release();
        allocator.free(values);
    }
    const infos = try allocator.alloc(RequestInfo, values.len);
    defer allocator.free(infos);
    var strings: std.ArrayListUnmanaged([]u8) = .empty;
    defer {
        for (strings.items) |s| allocator.free(s);
        strings.deinit(allocator);
    }
    for (values, infos) |value, *info| {
        if (engine.convertToPlatformObject(realm, value.value)) |object| {
            if (object.stateAs(interfaces.Request.State) != null) {
                info.* = .{ .request = object };
                continue;
            }
        }
        const text = try engine.convertToUSVString(realm, value.value, allocator);
        try strings.append(allocator, text);
        info.* = .{ .usvstring = text };
    }
    return addRequests(cache_object, handle, infos);
}

fn addRequests(cache_object: *runtime.Instance, handle: CacheHandle, requests: []const RequestInfo) !runtime.JSValue {
    const realm = cache_object.ctx;
    const allocator = realm.allocator;
    var scope = try Scope.of(realm);
    defer scope.deinit();
    // No request: nothing to fetch or put (`early_answers`).
    if (requests.len == 0 and early_answers.empty_add_all_in_call) return resolved(realm, runtime.JSValue.jsUndefined);
    const global = globalOf(realm) orelse return error.InvalidStateError;
    // 3. A Request object whose URL is not http(s), or whose method is not
    // GET: TypeError.
    for (requests) |info| {
        if (info != .request) continue;
        const request: *InternalRequest = @ptrCast(@alignCast(dom.fetch_objects.requestOf(info.request) orelse return error.TypeError));
        if (!isHttpScheme(request.currentUrl()) or !std.mem.eql(u8, request.method, "GET")) return error.TypeError;
    }
    // 5.1-5.4. Each request, made anew with Request's constructor: its URL
    // must be http(s); requestList keeps its request.
    const objects = try allocator.alloc(*runtime.Instance, requests.len);
    defer allocator.free(objects);
    var made: usize = 0;
    const stored = try allocator.alloc(records.StoredRequest, requests.len);
    var stored_made: usize = 0;
    defer {
        for (stored[0..stored_made]) |*s| s.deinit(allocator);
        allocator.free(stored);
    }
    for (requests) |info| {
        const object = try interfaces.Request.call_constructor(realm, info, webidl.Opt(dictionaries.RequestInit).notPassed());
        // Wrapped at once: fetch() is handed it, and the collector owns it.
        const wrapper = engine.retainValue(realm, runtime.JSValue.fromInstance(object)) catch |err| {
            object.releaseIfUnwrapped(runtime.SlabAllocator.generationOf(object));
            return err;
        };
        wrapper.release();
        objects[made] = object;
        made += 1;
        const request: *InternalRequest = @ptrCast(@alignCast(dom.fetch_objects.requestOf(object) orelse return error.TypeError));
        if (!isHttpScheme(request.currentUrl())) return error.TypeError;
        stored[stored_made] = try storedRequestOf(allocator, request);
        stored_made += 1;
    }
    const op = try PutOp.create(realm, handle, stored[0..stored_made], null);
    // The op has the requests now.
    stored_made = 0;
    defer op.release();
    // 5.6. Fetch each; its response checked, then its body read.
    for (objects[0..made], 0..) |object, index| {
        const fetched = interfaces.WindowOrWorkerGlobalScope.call_fetch(global, .{ .request = object }, webidl.Opt(dictionaries.RequestInit).notPassed()) catch |err| {
            op.failWith(err);
            break;
        };
        op.reactToFetch(fetched, index) catch |err| {
            op.failWith(err);
            break;
        };
    }
    op.maybeCommit();
    return op.promise();
}

/// put()'s and addAll()'s wait: each response's checks and body, then one
/// Batch Cache Operations of put operations, then the promise settled.
/// Reference counted, on its realm's thread: the creator holds one, each
/// pending reaction one.
const PutOp = struct {
    allocator: Allocator,
    realm: runtime.Context,
    handle: CacheHandle,
    capability: engine.PromiseCapability,
    /// The promise, held for the caller.
    held: ?engine.Owned,
    refs: u32 = 1,
    slots: []Slot,
    settled: bool = false,

    const Slot = struct {
        request: records.StoredRequest,
        response: ?records.StoredResponse = null,
        read: bool = false,
    };

    /// An op for `requests` (taken) and, for put(), their `responses`
    /// (taken; addAll()'s come from its fetches).
    fn create(realm: runtime.Context, handle: CacheHandle, requests: []const records.StoredRequest, responses: ?[]const records.StoredResponse) !*PutOp {
        const allocator = realm.allocator;
        const self = try allocator.create(PutOp);
        errdefer allocator.destroy(self);
        const slots = try allocator.alloc(Slot, requests.len);
        errdefer allocator.free(slots);
        var capability = try engine.createPromise(realm);
        errdefer engine.releasePromiseCapability(&capability);
        const held = try engine.retainValue(realm, capability.promiseValue().?);
        errdefer held.release();
        try handle.storage.retain(handle.cache);
        for (requests, slots, 0..) |request, *slot, i| slot.* = .{ .request = request, .response = if (responses) |r| r[i] else null };
        self.* = .{ .allocator = allocator, .realm = realm, .handle = handle, .capability = capability, .held = held, .slots = slots };
        return self;
    }

    fn retain(self: *PutOp) *PutOp {
        self.refs += 1;
        return self;
    }

    fn release(self: *PutOp) void {
        self.refs -= 1;
        if (self.refs > 0) return;
        for (self.slots) |*slot| {
            slot.request.deinit(self.allocator);
            if (slot.response) |*r| r.deinit(self.allocator);
        }
        self.allocator.free(self.slots);
        engine.releasePromiseCapability(&self.capability);
        if (self.held) |h| h.release();
        self.handle.storage.release(self.handle.cache);
        self.allocator.destroy(self);
    }

    /// The promise, for the caller (taken once).
    fn promise(self: *PutOp) runtime.JSValue {
        const held = self.held.?;
        self.held = null;
        return held.take();
    }

    fn reject(self: *PutOp, reason: runtime.JSValue) void {
        if (self.settled) return;
        self.settled = true;
        engine.rejectPromise(&self.capability, reason) catch {};
    }

    fn rejectWithTypeError(self: *PutOp, message: []const u8) void {
        if (self.settled) return;
        const exception = engine.createSimpleException(self.realm, .TypeError, message) catch return;
        defer exception.release();
        self.reject(exception.borrow());
    }

    /// An error from a step of ours (not a promise's reason).
    fn failWith(self: *PutOp, err: anyerror) void {
        log.debug("a cache put failed: {s}", .{@errorName(err)});
        self.rejectWithTypeError("The cache operation failed");
    }

    /// Every slot has its response and body: Batch Cache Operations, then
    /// the promise settled (put() step 19.2.3, addAll() step 7.6.3).
    fn maybeCommit(self: *PutOp) void {
        if (self.settled) return;
        for (self.slots) |slot| if (!slot.read) return;
        self.settled = true;
        const operations = self.allocator.alloc(store_mod.Operation, self.slots.len) catch {
            self.settled = false;
            return self.failWith(error.OutOfMemory);
        };
        defer self.allocator.free(operations);
        for (self.slots, operations) |*slot, *operation| operation.* = .{ .kind = .put, .request = &slot.request, .response = &slot.response.? };
        const browser = storePlatformOf(self.realm) orelse {
            self.settled = false;
            return self.failWith(error.InvalidStateError);
        };
        // The batch runs in parallel and the promise settles from its task
        // (`Call`), this op held until then.
        self.commit(browser, operations);
    }

    /// Batch Cache Operations of `operations` (borrowed from the slots),
    /// copied into the call that runs them.
    fn commit(self: *PutOp, browser: *platform.BrowserPlatform, operations: []const store_mod.Operation) void {
        const store_allocator = self.handle.storage.allocator;
        const owned = Call.OwnedOperation.copyAll(store_allocator, operations) catch {
            self.settled = false;
            return self.failWith(error.OutOfMemory);
        };
        Call.startPut(self, browser, .{ .batch = .{ .cache = self.handle.cache, .operations = owned } }) catch |err| {
            self.settled = false;
            self.failWith(err);
        };
    }

    /// One reaction of the op: to a fetch, then to its response's body.
    const Item = struct {
        op: *PutOp,
        index: usize,

        fn destroy(self: *Item) void {
            const op = self.op;
            op.allocator.destroy(self);
            op.release();
        }
    };

    const fetch_steps: engine.PromiseReactionSteps = .{
        .fulfilled = fetched,
        .rejected = rejected,
        .dropped = dropped,
    };

    const body_steps: engine.PromiseReactionSteps = .{
        .fulfilled = bodyRead,
        .rejected = rejected,
        .dropped = dropped,
    };

    fn reactTo(self: *PutOp, promise_value: runtime.JSValue, index: usize, steps: *const engine.PromiseReactionSteps) !void {
        const item = try self.allocator.create(Item);
        item.* = .{ .op = self.retain(), .index = index };
        engine.reactToPromise(self.realm, promise_value, steps, item) catch |err| {
            item.destroy();
            return err;
        };
    }

    /// addAll() step 5.6: fetch's promise, `promise_value` (taken).
    fn reactToFetch(self: *PutOp, promise_value: runtime.JSValue, index: usize) !void {
        defer releaseValue(self.realm, promise_value);
        try self.reactTo(promise_value, index, &fetch_steps);
    }

    /// put() step 11: the body's bytes, from `promise_value` (taken).
    fn readBody(self: *PutOp, promise_value: runtime.JSValue, index: usize) !void {
        defer releaseValue(self.realm, promise_value);
        try self.reactTo(promise_value, index, &body_steps);
    }

    /// addAll()'s processResponse: a network error, a status that is not ok
    /// or 206, or Vary: * rejects; otherwise the body is read.
    fn fetched(data: ?*anyopaque, value: runtime.JSValue) void {
        const item: *Item = @ptrCast(@alignCast(data.?));
        const op = item.op;
        const index = item.index;
        if (op.settled) return item.destroy();
        const response = engine.convertToPlatformObject(op.realm, value) orelse {
            op.rejectWithTypeError("fetch() did not give a Response");
            return item.destroy();
        };
        const inner: *InternalResponse = @ptrCast(@alignCast(dom.fetch_objects.responseOf(response) orelse {
            op.rejectWithTypeError("fetch() did not give a Response");
            return item.destroy();
        }));
        if (inner.response_type == .@"error" or inner.status < 200 or inner.status > 299 or inner.status == 206) {
            op.rejectWithTypeError("The response is not ok, or is partial");
            return item.destroy();
        }
        if (varyHasStar(op.allocator, inner) catch true) {
            op.rejectWithTypeError("The response varies on *");
            return item.destroy();
        }
        op.slots[index].response = storedResponseOf(op.allocator, inner) catch {
            op.failWith(error.OutOfMemory);
            return item.destroy();
        };
        if (inner.body == null) {
            op.slots[index].read = true;
            item.destroy();
            return op.maybeCommit();
        }
        // processResponseEndOfBody: the body, read to its end.
        const read = interfaces.Response.call_arrayBuffer(response) catch |err| {
            op.failWith(err);
            return item.destroy();
        };
        defer releaseValue(op.realm, read);
        engine.reactToPromise(op.realm, read, &body_steps, item) catch |err| {
            op.failWith(err);
            return item.destroy();
        };
    }

    fn bodyRead(data: ?*anyopaque, value: runtime.JSValue) void {
        const item: *Item = @ptrCast(@alignCast(data.?));
        const op = item.op;
        const index = item.index;
        defer item.destroy();
        op.bodyBytes(index, engine.borrowArrayBufferBytes(op.realm, value) orelse &.{});
    }

    /// Slot `index`'s body is `bytes` (borrowed): kept, then the batch once
    /// every slot has its own.
    fn bodyBytes(self: *PutOp, index: usize, bytes: []const u8) void {
        if (self.settled) return;
        const copy = self.allocator.dupe(u8, bytes) catch return self.failWith(error.OutOfMemory);
        if (self.slots[index].response) |*response| {
            if (response.body) |old| self.allocator.free(old);
            response.body = copy;
        } else self.allocator.free(copy);
        self.slots[index].read = true;
        self.maybeCommit();
    }

    /// A fetch or a body read rejected: so does the op, with its reason.
    fn rejected(data: ?*anyopaque, reason: runtime.JSValue) void {
        const item: *Item = @ptrCast(@alignCast(data.?));
        const op = item.op;
        defer item.destroy();
        op.reject(reason);
    }

    fn dropped(data: ?*anyopaque) void {
        const item: *Item = @ptrCast(@alignCast(data.?));
        item.destroy();
    }
};

/// put() steps 10-11 for an opaque or opaque-redirect response: its
/// internal response's body, read to its end from Zig - its bytes at once,
/// or, still arriving from the network, through a reader of its own (a
/// tee, so the Response's own body is left as it was) - then the op hears
/// it in a task of its realm, since a pipe's news arrives outside it.
const InternalBodyRead = struct {
    op: *PutOp,
    index: usize,
    pipe: *fetch.internal.BodyPipe,
    allocator: Allocator,
    bytes: std.ArrayListUnmanaged(u8) = .empty,
    /// How the body ended, once it has: closed (true) or errored.
    closed: ?bool = null,

    fn start(op: *PutOp, index: usize, body: *fetch.internal.Body) !void {
        const pipe = body.pipe orelse return op.bodyBytes(index, body.getBytes());
        const branch = try pipe.tee();
        const self = op.allocator.create(InternalBodyRead) catch |err| {
            branch.release();
            return err;
        };
        self.* = .{ .op = op.retain(), .index = index, .pipe = branch, .allocator = body.allocator };
        branch.consumer = .{ .context = self, .notify = notify };
        // What it holds already.
        notify(self);
    }

    fn notify(context: *anyopaque) void {
        const self: *InternalBodyRead = @ptrCast(@alignCast(context));
        if (self.closed != null) return;
        // `end` may free this read (a realm with no event loop runs its task
        // at once), so it is the last step of every path: the chunk taken is
        // freed before it, never by a `defer` after it (lane crashes8, as
        // fetch_event.zig's InternalBodyPump).
        if (self.pipe.hasBytes()) {
            const chunk = self.pipe.take() catch return self.end(false);
            const kept = if (self.bytes.appendSlice(self.op.allocator, chunk)) |_| true else |_| false;
            self.allocator.free(chunk);
            if (!kept) return self.end(false);
        }
        switch (self.pipe.state) {
            .open => {},
            .closed => self.end(true),
            .errored => self.end(false),
        }
    }

    fn end(self: *InternalBodyRead, closed: bool) void {
        self.closed = closed;
        self.pipe.consumer = null;
        // A realm with no event loop (a bare test realm) hears it now. No
        // document, as the answer task above ([ruling queuetask1-7]).
        const loop = self.op.realm.getOptionalEventLoop() orelse return runTask(self);
        loop.queueTask(.{ .callback = runTask, .context = self, .drop = dropTask, .source = .internal });
    }

    fn runTask(context: ?*anyopaque) void {
        const self: *InternalBodyRead = @ptrCast(@alignCast(context.?));
        defer self.destroy();
        engine.runTaskInRealm(self.op.realm, steps, self) catch {};
    }

    fn steps(data: ?*anyopaque) void {
        const self: *InternalBodyRead = @ptrCast(@alignCast(data.?));
        if (self.closed orelse false)
            self.op.bodyBytes(self.index, self.bytes.items)
        else
            self.op.rejectWithTypeError("The response's body failed");
    }

    fn dropTask(context: ?*anyopaque) void {
        const self: *InternalBodyRead = @ptrCast(@alignCast(context.?));
        self.destroy();
    }

    fn destroy(self: *InternalBodyRead) void {
        self.pipe.release();
        self.bytes.deinit(self.op.allocator);
        const op = self.op;
        op.allocator.destroy(self);
        op.release();
    }
};

// ============================================================================
// On the Browser's storage sequence (lane prof2)
// ============================================================================

/// The Cache Storage calls of a Browser's realms still waiting for their
/// answer from the storage sequence: a BrowserScope supplement, shared by
/// every thread of the Browser. A pending call holds its promise - engine
/// handles of its realm's agent - so it is released on that realm's thread
/// only: by its answer's task, or at the realm's end (`environmentEnded`),
/// never by the sequence or a dropped task.
pub const PendingCalls = struct {
    allocator: Allocator,
    mutex: std.Io.Mutex = .init,
    calls: std.ArrayListUnmanaged(*PendingCall) = .empty,
    next_id: u64 = 1,

    pub fn init(allocator: Allocator) PendingCalls {
        return .{ .allocator = allocator };
    }

    /// With the Browser's scope, after every realm ended - each released
    /// its calls (`environmentEnded`). What is left has no agent to release
    /// its handles in: its memory goes.
    pub fn deinit(self: *PendingCalls) void {
        if (self.calls.items.len != 0) log.warn("{d} Cache Storage calls outlived their realms", .{self.calls.items.len});
        for (self.calls.items) |call| call.allocator.destroy(call);
        self.calls.deinit(self.allocator);
    }

    fn lock(self: *PendingCalls) void {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
    }

    fn unlock(self: *PendingCalls) void {
        std.Io.Threaded.mutexUnlock(&self.mutex);
    }

    /// List `call`, giving it its id.
    fn add(self: *PendingCalls, call: *PendingCall) Allocator.Error!void {
        self.lock();
        defer self.unlock();
        try self.calls.append(self.allocator, call);
        call.id = self.next_id;
        self.next_id += 1;
    }

    /// The call `id`, taken off the list: null when its realm ended first.
    fn take(self: *PendingCalls, id: u64) ?*PendingCall {
        self.lock();
        defer self.unlock();
        for (self.calls.items, 0..) |call, i| {
            if (call.id == id) return self.calls.swapRemove(i);
        }
        return null;
    }

    /// Every call of `realm`, taken off the list into `out`.
    fn takeRealm(self: *PendingCalls, realm: runtime.Context, out: *std.ArrayListUnmanaged(*PendingCall), out_allocator: Allocator) void {
        self.lock();
        defer self.unlock();
        var i: usize = 0;
        while (i < self.calls.items.len) {
            const call = self.calls.items[i];
            if (call.realm != realm) {
                i += 1;
                continue;
            }
            out.append(out_allocator, call) catch {
                // No room to move it out: released here, under the lock
                // (it releases engine handles of this thread only).
                _ = self.calls.swapRemove(i);
                call.destroy();
                continue;
            };
            _ = self.calls.swapRemove(i);
        }
    }
};

/// The end of an environment (dom.unloading_cleanup, installed by
/// CacheStorage; it runs for a document's end and for every worker's, a
/// service worker's included): its Cache Storage calls still waiting for the
/// storage sequence are released, on its own thread - their promises are
/// never settled, as Chromium drops the callbacks of a destroyed execution
/// context. Their jobs still run; their answers find no call.
pub fn environmentEnded(environment: runtime.Context) void {
    const browser_scope = environment.browserScope() orelse return;
    const pending = browser_scope.existing(PendingCalls) orelse return;
    var ended: std.ArrayListUnmanaged(*PendingCall) = .empty;
    defer ended.deinit(environment.allocator);
    pending.takeRealm(environment, &ended, environment.allocator);
    for (ended.items) |call| call.destroy();
}

/// How a call's answer becomes its promise's value, in its realm.
const PendingCall = struct {
    id: u64 = 0,
    /// The realm's: the call is made and released on its thread.
    allocator: Allocator,
    realm: runtime.Context,
    storage: *Storage,
    answer: Call.Answer,
    target: union(enum) {
        promise: engine.PromiseCapability,
        /// put()'s and addAll()'s batch: their op settles its own promise.
        put: *PutOp,
    },

    /// On the realm's thread, its agent alive.
    fn destroy(self: *PendingCall) void {
        switch (self.target) {
            .promise => |*capability| engine.releasePromiseCapability(capability),
            .put => |op| op.release(),
        }
        self.allocator.destroy(self);
    }

    fn resolve(self: *PendingCall, value: runtime.JSValue) !void {
        switch (self.target) {
            .promise => |*capability| try engine.resolvePromise(capability, value),
            .put => |op| {
                // The op was marked settled when its batch was handed over.
                try engine.resolvePromise(&op.capability, value);
            },
        }
    }

    fn reject(self: *PendingCall, err: anyerror) !void {
        const exception = try exceptionFor(self.realm, err);
        defer exception.release();
        switch (self.target) {
            .promise => |*capability| try engine.rejectPromise(capability, exception.borrow()),
            .put => |op| try engine.rejectPromise(&op.capability, exception.borrow()),
        }
    }

    /// A query that read no list (a Request object whose method is not GET,
    /// matchAll() step 2.1.2): undefined, an empty frozen array, or false.
    fn settleEmpty(self: *PendingCall) !void {
        switch (self.answer) {
            .first_response, .put => try self.resolve(runtime.JSValue.jsUndefined),
            .responses, .requests => {
                const array = try engine.createFrozenArray(self.realm, &[_]runtime.JSValue{});
                defer array.release();
                try self.resolve(array.borrow());
            },
            .boolean, .removed_any => try self.resolve(runtime.JSValue.fromBoolean(false)),
            .cache, .names => return error.InvalidStateError,
        }
    }

    /// The answer, as the member's steps settle the promise with it.
    fn settle(self: *PendingCall, outcome: *const Call.Outcome) !void {
        const realm = self.realm;
        switch (outcome.*) {
            .failure => |err| return self.reject(err),
            // No list was read (work `.nothing`): what finds nothing.
            .none => return self.settleEmpty(),
            else => {},
        }
        switch (self.answer) {
            .boolean => try self.resolve(runtime.JSValue.fromBoolean(outcome.boolean)),
            // open() step 2.4: a new Cache object representing the cache.
            .cache => {
                const object = try wrapNow(realm, try interfaces.Cache.initWith(realm.allocator, realm, .{ .cache = CacheHandle{ .storage = self.storage, .cache = outcome.cache } }));
                try self.resolve(runtime.JSValue.fromInstance(object));
            },
            .names => {
                const names = outcome.names;
                const values = try realm.allocator.alloc(runtime.JSValue, names.len);
                defer realm.allocator.free(values);
                for (names, values) |name, *value| value.* = runtime.JSValue.fromStringRef(name);
                const array = try engine.createSequenceOfValues(realm, values);
                defer array.release();
                try self.resolve(array.borrow());
            },
            // match() (5.4.1) and CacheStorage's match() (5.5.1): matchAll()'s
            // step 5.4 over every match, then the first, or undefined.
            .first_response => {
                const entries = outcome.entries;
                if (try corpBlocks(realm, entries)) return self.reject(error.TypeError);
                if (entries.len == 0) return self.resolve(runtime.JSValue.jsUndefined);
                try self.resolve(runtime.JSValue.fromInstance(try responseObject(realm, &entries[0].response)));
            },
            .responses => {
                const entries = outcome.entries;
                if (try corpBlocks(realm, entries)) return self.reject(error.TypeError);
                const values = try realm.allocator.alloc(runtime.JSValue, entries.len);
                defer realm.allocator.free(values);
                for (entries, values) |*entry, *value| value.* = runtime.JSValue.fromInstance(try responseObject(realm, &entry.response));
                const array = try engine.createFrozenArray(realm, values);
                defer array.release();
                try self.resolve(array.borrow());
            },
            .requests => {
                const entries = outcome.entries;
                const values = try realm.allocator.alloc(runtime.JSValue, entries.len);
                defer realm.allocator.free(values);
                for (entries, values) |*entry, *value| value.* = runtime.JSValue.fromInstance(try requestObject(realm, &entry.request));
                const array = try engine.createFrozenArray(realm, values);
                defer array.release();
                try self.resolve(array.borrow());
            },
            .removed_any => try self.resolve(runtime.JSValue.fromBoolean(outcome.removed > 0)),
            .put => try self.resolve(runtime.JSValue.jsUndefined),
        }
    }
};

/// The exception a call's failure rejects with: a store error's, matchAll()
/// step 5.4's TypeError, or - a step of ours that failed - a TypeError.
fn exceptionFor(realm: runtime.Context, err: anyerror) !engine.Owned {
    return switch (err) {
        error.TypeError, error.InvalidStateError, error.QuotaExceeded, error.StoreFailed => storeException(realm, @errorCast(err)),
        error.OutOfMemory => error.OutOfMemory,
        else => engine.createSimpleException(realm, .TypeError, "The cache operation failed"),
    };
}

/// One Cache Storage call's store work - on the Browser's storage sequence
/// with a profile directory, at the call without (`runHere`): its inputs
/// (copies, the storage's allocator: freed where the work ran), its outcome
/// (made there, read on the realm's thread), and the way back - the realm's
/// task sink or its loop, and the id of its pending call.
const Call = struct {
    job: Job = .{ .run = run, .drop = drop },
    /// The storage's: thread-safe.
    allocator: Allocator,
    storage: *Storage,
    /// BORROWED: the Browser's platform state, which outlives the sequence.
    browser: *platform.BrowserPlatform,
    pending: *PendingCalls,
    id: u64,
    /// A reference to the realm's task sink, for the sequence's answer.
    /// Null: the work runs at the call and its answer is queued on the
    /// realm's loop (`runHere`), or the realm has no loop, and its caller
    /// waits (`barrier`) and settles.
    sink: ?*runtime.TaskSink,
    /// OWNED.
    storage_key: []u8,
    work: Work,
    outcome: Outcome = .none,
    /// The pending call, once the answer's task took it (its realm's
    /// thread; a task queued again for a page in the back/forward cache).
    record: ?*PendingCall = null,

    const Answer = enum { boolean, cache, names, first_response, responses, requests, removed_any, put };

    /// A batch operation, owning its request and response.
    const OwnedOperation = struct {
        kind: @FieldType(store_mod.Operation, "kind"),
        request: records.StoredRequest,
        response: ?records.StoredResponse = null,
        options: ?store_mod.QueryOptions = null,

        fn deinit(self: *OwnedOperation, allocator: Allocator) void {
            self.request.deinit(allocator);
            if (self.response) |*response| response.deinit(allocator);
        }

        /// Copies of `operations`. OWNED.
        fn copyAll(allocator: Allocator, operations: []const store_mod.Operation) Allocator.Error![]OwnedOperation {
            const owned = try allocator.alloc(OwnedOperation, operations.len);
            var made: usize = 0;
            errdefer {
                for (owned[0..made]) |*operation| operation.deinit(allocator);
                allocator.free(owned);
            }
            for (operations) |operation| {
                var request = try operation.request.clone(allocator);
                errdefer request.deinit(allocator);
                const response: ?records.StoredResponse = if (operation.response) |r| try r.clone(allocator) else null;
                owned[made] = .{ .kind = operation.kind, .request = request, .response = response, .options = operation.options };
                made += 1;
            }
            return owned;
        }
    };

    const Work = union(enum) {
        /// No list to read: a Request object whose method is not GET
        /// (matchAll() step 2.1.2), answered from its task with what finds
        /// nothing (`early_answers`).
        nothing,
        has: []u8,
        open: []u8,
        delete_cache: []u8,
        names,
        match_storage: struct { request: records.StoredRequest, options: store_mod.QueryOptions, cache_name: ?[]u8 = null },
        query: struct { cache: u64, request: ?records.StoredRequest = null, options: store_mod.QueryOptions },
        batch: struct { cache: u64, operations: []OwnedOperation },

        fn deinit(self: *Work, allocator: Allocator) void {
            switch (self.*) {
                .has, .open, .delete_cache => |name| allocator.free(name),
                .nothing, .names => {},
                .match_storage => |*m| {
                    m.request.deinit(allocator);
                    if (m.cache_name) |name| allocator.free(name);
                },
                .query => |*q| if (q.request) |*request| request.deinit(allocator),
                .batch => |b| {
                    for (b.operations) |*operation| operation.deinit(allocator);
                    allocator.free(b.operations);
                },
            }
            self.* = .names;
        }
    };

    const Outcome = union(enum) {
        none,
        failure: store_mod.Error,
        boolean: bool,
        /// open()'s cache, held for the Cache object the answer makes.
        cache: u64,
        names: [][]u8,
        entries: []records.Entry,
        removed: usize,
    };

    /// Run `work` (taken, whatever happens) for `scope`'s realm - on the
    /// storage sequence with a profile directory, now without (`hand`); the
    /// promise its task answers. The realm's thread.
    fn start(scope: *Scope, work: Work, answer: Answer) !runtime.JSValue {
        var owned_work = work;
        errdefer owned_work.deinit(scope.storage.allocator);
        const realm = scope.realm;
        var capability = try engine.createPromise(realm);
        var capability_owned = true;
        errdefer if (capability_owned) engine.releasePromiseCapability(&capability);
        const promise = try engine.retainValue(realm, capability.promiseValue().?);
        errdefer promise.release();
        const record = try realm.allocator.create(PendingCall);
        record.* = .{ .allocator = realm.allocator, .realm = realm, .storage = scope.storage, .answer = answer, .target = .{ .promise = capability } };
        capability_owned = false;
        errdefer {
            // Still the record's, never listed: released here.
            record.destroy();
        }
        try hand(scope.storage, scope.browser, scope.storage_key, &owned_work, record);
        return promise.take();
    }

    /// put()'s and addAll()'s batch (`work`, taken): `op` settles when its
    /// task answers. The op's realm's thread.
    fn startPut(op: *PutOp, browser: *platform.BrowserPlatform, work: Work) !void {
        var owned_work = work;
        errdefer owned_work.deinit(op.handle.storage.allocator);
        const realm = op.realm;
        const record = try realm.allocator.create(PendingCall);
        record.* = .{ .allocator = realm.allocator, .realm = realm, .storage = op.handle.storage, .answer = .put, .target = .{ .put = op.retain() } };
        errdefer record.destroy();
        try hand(op.handle.storage, browser, "", &owned_work, record);
    }

    /// Make the call for `record` (listed by this), taking `work.*` once
    /// nothing can fail, and run it: posted to the storage sequence with a
    /// profile directory (`Storage.sequence`), run here without
    /// (`runHere`). A realm with no loop to answer on is answered at once.
    fn hand(store: *Storage, browser: *platform.BrowserPlatform, storage_key: []const u8, work: *Work, record: *PendingCall) !void {
        const realm = record.realm;
        const browser_scope = realm.browserScope() orelse return error.InvalidStateError;
        const pending = try browser_scope.of(PendingCalls);
        const key = try store.allocator.dupe(u8, storage_key);
        errdefer store.allocator.free(key);
        const self = try store.allocator.create(Call);
        errdefer store.allocator.destroy(self);
        try pending.add(record);
        const sequence = store.sequence;
        // Nothing below fails: the work and the record are the call's.
        self.* = .{
            .allocator = store.allocator,
            .storage = store,
            .browser = browser,
            .pending = pending,
            .id = record.id,
            // The sequence answers from its own thread, through the realm's
            // sink; run here, the answer is queued on the realm's loop.
            .sink = if (sequence != null) if (realm.task_sink) |sink| sink.retain() else null else null,
            .storage_key = key,
            .work = work.*,
        };
        work.* = .names;
        const on_sequence = sequence orelse return self.runHere(realm);
        const answered_here = self.sink == null;
        on_sequence.post(&self.job);
        if (!answered_here) return;
        // No loop to post the answer to: waited for, and settled now.
        on_sequence.barrier();
        self.settleNow();
    }

    /// No profile directory: the store is the Browser's memory, and the
    /// in-parallel steps that only read or change its lists run now, under
    /// its lock, in the order called. The promise is settled from a task
    /// queued now on the realm's own loop, on the DOM manipulation task
    /// source (Service Workers 5.4.2 step 5.5, 5.4.5 step 19.2.3, 5.4.6 step
    /// 12.3, 5.4.7 step 5.4: "queue a task ... to resolve"), as the
    /// browsers settle every Cache Storage call in a later task - Blink from
    /// its mojo reply (third_party/blink/renderer/modules/cache_storage/
    /// cache.cc Cache::MatchImpl, chromium/src 945bde054ce0), WebKit from
    /// queueTaskKeepingObjectAlive(*this, TaskSource::DOMManipulation, ...)
    /// (Source/WebCore/Modules/cache/DOMCache.cpp, WebKit 011b3a1f8b78).
    /// It took the place of a settle in the call (lane smallrt1). A realm
    /// with no loop (a bare test realm) is answered now: the caller is its
    /// script.
    fn runHere(self: *Call, realm: runtime.Context) void {
        self.outcome = self.perform() catch |err| .{ .failure = err };
        self.work.deinit(self.allocator);
        const loop = realm.getOptionalEventLoop() orelse return self.settleNow();
        // No document, on purpose ([ruling queuetask1-7], golden rule 2 by
        // mechanism): a removed frame's caches.open() is dropped by Chrome
        // 157, rejected by Safari 27.0 and resolved by Firefox 161 (lane
        // queuetask1's probe, 2026-12-04). That the task runs is the
        // majority's; how it settles has no majority, so the spec decides -
        // Service Workers 5.5.3 open() step 2.4, "Resolve promise with a new
        // Cache object", with no removed-document case - and resolving is
        // what this task does.
        loop.queueTask(.{ .callback = answerRun, .context = self, .drop = answerDrop, .source = .dom_manipulation });
    }

    /// The answer, settled now on the realm's thread by its script's own
    /// call: no loop to queue it on.
    fn settleNow(self: *Call) void {
        const taken = self.pending.take(self.id) orelse return self.destroy();
        defer taken.destroy();
        defer self.destroy();
        taken.settle(&self.outcome) catch |err| taken.reject(err) catch {};
    }

    /// On the storage sequence: the store work, then the answer posted.
    fn run(job: *Job) void {
        const self: *Call = @fieldParentPtr("job", job);
        self.outcome = self.perform() catch |err| .{ .failure = err };
        self.work.deinit(self.allocator);
        self.postAnswer();
    }

    /// The sequence had stopped (the Browser is ending, after its realms):
    /// a store failure, answered as one.
    fn drop(job: *Job) void {
        const self: *Call = @fieldParentPtr("job", job);
        self.outcome = .{ .failure = error.StoreFailed };
        self.work.deinit(self.allocator);
        self.postAnswer();
    }

    fn postAnswer(self: *Call) void {
        // A realm with no loop: its caller settles after `barrier`.
        const sink = self.sink orelse return;
        // Names no Window (runtime.CrossThreadTask.global) [ruling
        // queuetask1-7]: a removed frame's call still settles (Service
        // Workers 5.5.3's steps resolve it), which a global task of a gone
        // Window would not; a cached page's answer waits on the realm's
        // thread (`answerRun`).
        _ = sink.post(.{ .run = answerRun, .drop = answerDrop, .data = self, .source = .dom_manipulation });
    }

    fn perform(self: *Call) store_mod.Error!Outcome {
        const store = self.storage;
        const browser = self.browser;
        const allocator = self.allocator;
        const key = self.storage_key;
        switch (self.work) {
            .nothing => return .none,
            .has => |name| return .{ .boolean = try store.hasCache(browser, key, name) },
            .open => |name| {
                const cache = try store.openCache(browser, key, name);
                // Held now, before any later job can delete it: the Cache
                // object the answer makes takes over (Chromium's backend
                // hands the renderer a cache handle as open() completes).
                try store.retain(cache);
                return .{ .cache = cache };
            },
            .delete_cache => |name| return .{ .boolean = try store.deleteCache(browser, key, name) },
            .names => return .{ .names = try store.cacheNames(browser, allocator, key) },
            .match_storage => |*m| return .{ .entries = try matchStorage(store, browser, allocator, key, m.request, m.options, m.cache_name) },
            .query => |*q| return .{ .entries = try store.query(browser, allocator, q.cache, if (q.request) |*request| store_mod.Query.of(request) else null, q.options) },
            .batch => |b| {
                const operations = try allocator.alloc(store_mod.Operation, b.operations.len);
                defer allocator.free(operations);
                for (b.operations, operations) |*owned, *operation| operation.* = .{
                    .kind = owned.kind,
                    .request = &owned.request,
                    .response = if (owned.response) |*response| response else null,
                    .options = owned.options,
                };
                return .{ .removed = try store.batch(browser, b.cache, operations) };
            },
        }
    }

    /// CacheStorage's match() (5.5.1), on the sequence: the named cache's
    /// entries for the request (none when the map has no such cache), or
    /// those of the first cache in the map with a match. OWNED.
    fn matchStorage(store: *Storage, browser: *platform.BrowserPlatform, allocator: Allocator, key: []const u8, request: records.StoredRequest, options: store_mod.QueryOptions, cache_name: ?[]const u8) store_mod.Error![]records.Entry {
        const caches = try store.caches(browser, allocator, key);
        defer {
            for (caches) |c| allocator.free(c.name);
            allocator.free(caches);
        }
        // 1. options["cacheName"]: that cache's match(), or undefined.
        if (cache_name) |name| {
            for (caches) |c| {
                if (std.mem.eql(u8, c.name, name)) return store.query(browser, allocator, c.cache, store_mod.Query.of(&request), options);
            }
            return allocator.alloc(records.Entry, 0);
        }
        // 2. Each cache in order, until one matches.
        for (caches) |c| {
            const entries = try store.query(browser, allocator, c.cache, store_mod.Query.of(&request), options);
            if (entries.len != 0) return entries;
            allocator.free(entries);
        }
        return allocator.alloc(records.Entry, 0);
    }

    /// The realm's thread: the pending call settled, if its realm still
    /// waits for it.
    fn answerRun(data: ?*anyopaque) void {
        const self: *Call = @ptrCast(@alignCast(data.?));
        const record = self.pending.take(self.id) orelse return self.destroy();
        self.record = record;
        // A Window whose page is in the back/forward cache: the task waits
        // with the page (dom.document_activity).
        if (record.realm.hasEngine()) if (globalOf(record.realm)) |global| {
            if (dom.document_activity.queuedUntilFullyActive(global, .dom_manipulation, answerAgain, answerDropped, self)) return;
        };
        self.settleRecord();
    }

    /// The task queued again with its page, now run.
    fn answerAgain(data: ?*anyopaque) void {
        const self: *Call = @ptrCast(@alignCast(data.?));
        self.settleRecord();
    }

    /// Its page was evicted: the call goes unanswered (the window thread).
    fn answerDropped(data: ?*anyopaque) void {
        const self: *Call = @ptrCast(@alignCast(data.?));
        if (self.record) |record| record.destroy();
        self.record = null;
        self.destroy();
    }

    fn settleRecord(self: *Call) void {
        const record = self.record.?;
        self.record = null;
        defer {
            record.destroy();
            self.destroy();
        }
        if (!record.realm.hasEngine()) return;
        var settling: Settling = .{ .call = self, .record = record };
        engine.runTaskInRealm(record.realm, Settling.steps, &settling) catch |err| {
            log.debug("a Cache Storage answer not run: {s}", .{@errorName(err)});
        };
    }

    const Settling = struct {
        call: *Call,
        record: *PendingCall,

        fn steps(data: ?*anyopaque) void {
            const self: *Settling = @ptrCast(@alignCast(data.?));
            self.record.settle(&self.call.outcome) catch |err| self.record.reject(err) catch {};
        }
    };

    /// Never run (the realm's loop ended): nothing to settle - the realm's
    /// end released the pending call. Any thread.
    fn answerDrop(data: ?*anyopaque) void {
        const self: *Call = @ptrCast(@alignCast(data.?));
        self.destroy();
    }

    /// Any thread: the outcome (open()'s hold let go), the key, the sink.
    fn destroy(self: *Call) void {
        const allocator = self.allocator;
        switch (self.outcome) {
            .cache => |cache| self.storage.release(cache),
            .names => |names| {
                for (names) |name| allocator.free(name);
                allocator.free(names);
            },
            .entries => |entries| records.freeEntries(allocator, entries),
            else => {},
        }
        self.work.deinit(allocator);
        allocator.free(self.storage_key);
        if (self.sink) |sink| sink.release();
        allocator.destroy(self);
    }
};

/// Release a promise an IDL member handed back (a hold of the caller's).
fn releaseValue(realm: runtime.Context, value: runtime.JSValue) void {
    const owned: engine.Owned = .{ .value = value };
    _ = realm;
    owned.release();
}
