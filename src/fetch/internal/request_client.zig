//! A request's client, as fetch reads it: what "populate request from
//! client" takes from an environment settings object, and the user agent's
//! cookie jar the settings object reaches.
//!
//! The settings object is HTML's, and fetch knows nothing of globals:
//! `dom.global_settings.requestClient` reads one out of a global into a
//! `RequestClient`, and `populateRequestFromClient` applies it to a request.
//! Every caller that fetches on a global's behalf - `fetch()`,
//! XMLHttpRequest, WebSocket, the script and worker loaders - uses the pair,
//! so "the client" means the same thing to all of them.
//!
//! Spec: https://fetch.spec.whatwg.org/#populate-request-from-client

const std = @import("std");
const invariant = @import("invariant");
const request_mod = @import("request.zig");
const InternalRequest = request_mod.InternalRequest;
const CookieJar = request_mod.CookieJar;
const PolicyContainer = request_mod.PolicyContainer;

/// The length of an opaque top-level site's serialization
/// (`writeOpaqueTopLevelSite`): "null", a space, 32 hex digits.
pub const opaque_top_level_site_len = opaque_site_prefix.len + 32;
const opaque_site_prefix = "null ";

/// Fetch 2.7 "determine the network partition key" step 4 for an opaque
/// top-level origin: HTML "obtain a site" step 1 returns the origin itself,
/// so the key's top-level site is that opaque origin - unique to it, equal
/// to no other origin's, opaque or not (GitHub #627, [ruling opq1-1]). Its
/// serialization "null" names no origin, so the site is written with the
/// origin's identity: "null " and its opaque nonce (dom.origin_record
/// OriginRecord.opaqueNonce, the identity the storage key already carries),
/// 32 lowercase hex digits. No tuple site ("scheme://host") has that form,
/// so the network partition keys of an opaque and of a tuple top-level
/// origin never meet, and two opaque origins' meet only when they are one
/// origin. In `buffer`.
pub fn writeOpaqueTopLevelSite(buffer: *[opaque_top_level_site_len]u8, nonce: u128) []const u8 {
    // The buffer is the form's exact length: the write cannot run out.
    return std.fmt.bufPrint(buffer, opaque_site_prefix ++ "{x:0>32}", .{nonce}) catch |err| invariant.unexpected(err, @src());
}

/// Whether `site` - a network partition key's top-level site - is an opaque
/// top-level origin's (`writeOpaqueTopLevelSite`): a site that never recurs
/// once its origin is gone, so nothing keyed by it outlives its Browser
/// (the HTTP cache keeps such a partition in memory only).
pub fn isOpaqueTopLevelSite(site: []const u8) bool {
    return site.len == opaque_top_level_site_len and std.mem.startsWith(u8, site, opaque_site_prefix);
}

/// What a request takes from its client. Every slice is borrowed for the
/// call that applies it.
pub const RequestClient = struct {
    /// The settings object's origin, serialized - "null" for an opaque one.
    /// Null while the global does not know it yet: the request's origin
    /// then stays "client".
    origin: ?[]const u8 = null,
    origin_nonce: ?u128 = null,
    /// The settings object's top-level site, serialized: what "determine the
    /// network partition key" makes the key of (step 4, "obtain a site" of
    /// the top-level origin). A tuple origin's site is "scheme://host"; an
    /// opaque top-level origin IS its site (HTML "obtain a site" step 1), so
    /// it is written with its identity (`writeOpaqueTopLevelSite`). Null for
    /// none known. BORROWED.
    top_level_site: ?[]const u8 = null,
    /// What Referrer Policy's "determine request's referrer" takes as the
    /// referrer source of a "client" referrer: a Window's document's URL, a
    /// worker's creation URL. Null or empty for none.
    referrer_source: ?[]const u8 = null,
    /// A Window's navigable's traversable navigable, with the Window that
    /// stands in for its navigable (request.Traversable). Null for any other
    /// global, and for a Window whose navigable is null: "no-traversable".
    traversable: ?request_mod.Traversable = null,
    /// A global that is not a Window, whose user agent override its requests
    /// send (http_fetch.userAgentOverrideOf): a dedicated worker carries a
    /// copy of its tab's (Chrome's creation-params copy, which
    /// WorkerFetchContext::PrepareRequest sends). Null for a Window - its
    /// traversable is read - and where no Browser runs the global. BORROWED
    /// with the client's lifetime, as the traversable is.
    user_agent_client: ?*anyopaque = null,
    /// The user agent's cookie jar, as the settings object reaches it.
    /// BORROWED: the Browser that owns it outlives every fetch.
    cookie_jar: ?*CookieJar = null,
    /// The user agent's blob URL store (a `file.BlobURLStore`), as the
    /// settings object reaches it: its Browser's. BORROWED, as the jar is.
    blob_url_store: ?*anyopaque = null,
    /// Browser-local resolver. Returns an OWNED immutable entry; no global
    /// resolver or realm is retained by the entry or the request.
    capture_blob: ?*const fn (*anyopaque, []const u8) ?*request_mod.CapturedBlobEntry = null,
    /// The settings object's storage key for non-storage purposes,
    /// serialized (storage.StorageKey.serialize): what a blob: request
    /// obtains its blob for. BORROWED for the call.
    storage_key: ?[]const u8 = null,
    /// The settings object's creation URL when its global is a top-level
    /// Window (its navigable's parent is null): scheme fetch "blob" step 5's
    /// "top-level-self-fetch". BORROWED for the call; null otherwise.
    top_level_creation_url: ?[]const u8 = null,
    /// The network context of the settings object's Browser. BORROWED, as
    /// the jar is.
    network: ?*request_mod.NetworkContext = null,
    /// The settings object's policy container: a Window's associated
    /// Document's, a WorkerGlobalScope's own. BORROWED for the call; the
    /// request takes a clone. Null for a global that has none.
    policy_container: ?*const PolicyContainer = null,
    /// Mixed Content 4.3's answer for this settings object, captured by value.
    prohibits_mixed_security_contexts: bool = false,
    /// HTML 8.1.3.2: the settings object's "has cross-site ancestor", as its
    /// storage key for non-storage purposes records it - what Fetch
    /// "determine the same-site mode" step 4 reads. False for a global that
    /// keeps no key.
    has_cross_site_ancestor: bool = false,
    /// The settings object's global is a Window dispatching a trusted
    /// user-input event (dom.user_activation_state; GitHub #560): its
    /// requests take the urgent connection class (`InternalRequest.
    /// urgent_start`). False for any other global.
    handling_user_input: bool = false,
    /// Where the settings object's global hears of CSP violations its
    /// requests cause (CSP §5.5). BORROWED: the request keeps it while its
    /// client is there. Null for a global that reports none.
    csp_violation_reporter: ?request_mod.CspViolationReporter = null,
    /// Where the settings object's global hears of its requests' timing
    /// (Resource Timing "mark resource timing"). BORROWED, as
    /// csp_violation_reporter is. Null for a global that reports none.
    timing_reporter: ?request_mod.TimingReporter = null,
    /// The service workers its requests go to (Service Workers "Handle
    /// Fetch" step 10): set only while a service worker controls the
    /// settings object. BORROWED: its Browser outlives every fetch.
    service_worker: ?request_mod.ServiceWorkerRoute = null,
    /// A Window's document's resources, which Fetch step 11 consumes a
    /// preload from (InternalRequest.document_resources). BORROWED: asked
    /// only at a fetch's start. Null for any other global.
    document_resources: ?request_mod.DocumentResourcesRoute = null,
    /// SRI §3.8.3. BORROWED with the CSP reporter's client lifetime.
    integrity_violation_reporter: ?request_mod.IntegrityViolationReporter = null,
    /// Fetch 3.7's CORP violation reports. BORROWED with the CSP reporter's
    /// client lifetime.
    coep_violation_reporter: ?request_mod.CoepViolationReporter = null,
};

/// Fetch "populate request from client", for a request whose client is the
/// settings object `client` describes. Also resolves a "client" referrer to
/// its source, and gives the request the client's cookie jar - neither is a
/// step of the algorithm, but both read the client, which only the caller
/// can reach.
fn isBlobUrl(url: []const u8) bool {
    return std.ascii.startsWithIgnoreCase(url, "blob:");
}

pub fn populateRequestFromClient(request: *InternalRequest, client: RequestClient) !void {
    // 1. If request's traversable for user prompts is "client": set it to
    //    "no-traversable", then to the client's global's navigable's
    //    traversable navigable if the global is a Window with a navigable.
    if (request.traversable_for_user_prompts == .client) {
        request.traversable_for_user_prompts = if (client.traversable) |t| .{ .traversable = t } else .no_traversable;
    }
    // Not a step either: a worker client's user agent override, which the
    // traversable stands for in a Window's request.
    if (request.user_agent_client == null) request.user_agent_client = client.user_agent_client;
    // 2. If request's origin is "client": set it to request's client's
    //    origin. (One the global does not know yet leaves it "client".)
    if (request.origin == .client) {
        if (client.origin) |origin| {
            if (origin.len > 0) {
                try request.setOrigin(origin);
                request.origin_nonce = client.origin_nonce;
            }
        }
    }
    // 3. "If request's policy container is "client": if request's client is
    //    non-null, set request's policy container to a clone of request's
    //    client's policy container; otherwise set it to a new policy
    //    container." A client whose global keeps no container leaves it
    //    "client", which main fetch reads as the defaults.
    if (request.policy_container == .client) {
        if (client.policy_container) |container| {
            request.setPolicyContainer(try container.clone(request.allocator));
        }
    }

    // Mixed Content 4.3: take the client's answer now; redirects and clones
    // must not ask a later document or retain the settings object.
    request.prohibits_mixed_security_contexts = client.prohibits_mixed_security_contexts;
    // Fetch "determine the same-site mode" step 4 reads the request's
    // client's "has cross-site ancestor": taken now, by value, as Mixed
    // Content's answer is - a redirect or a clone must not ask a later
    // document.
    request.client_has_cross_site_ancestor = client.has_cross_site_ancestor;
    // Not a step either (GitHub #560, [ruling net10-3]): a client handling
    // user input makes the request urgent - by value, as the two above, so
    // a redirect or a clone keeps what the client was doing when it asked.
    if (client.handling_user_input) request.urgent_start = true;

    // Not a step: whether the client may load local files (scheme fetch
    // "file", file_fetch.zig) - a client whose document is a file: one. The
    // referrer source is that document's URL (a srcdoc document's is its
    // ancestor's, a worker's its creation URL).
    if (client.referrer_source) |source| {
        if (std.ascii.startsWithIgnoreCase(source, "file:")) request.local_file_access = true;
    }

    // Referrer Policy "determine request's referrer", step 3's "client" case,
    // resolved here where the client is known; main fetch step 9 takes it
    // from there as a URL referrer, which is the same referrerSource. A
    // client with an opaque origin names no referrer.
    if (request.referrer == .client) {
        if (request.origin == .origin and std.mem.eql(u8, request.origin.origin, "null")) {
            request.setReferrer(.no_referrer);
        } else if (client.referrer_source) |source| {
            if (source.len > 0) try request.setReferrerUrl(source);
        }
    }

    // The jar HTTP-network-or-cache fetch sends cookies from, and
    // HTTP-network fetch stores a response's in, when the request includes
    // credentials.
    if (request.cookie_jar == null) request.cookie_jar = client.cookie_jar;

    // The blob URL store scheme fetch "blob" obtains a blob from: the
    // client's Browser's, never another Browser's.
    if (request.blob_url_store == null) request.blob_url_store = client.blob_url_store;

    // Scheme fetch "blob" steps 3-5, taken now - only a blob: request reads
    // them, so no other request copies anything: the environment's storage
    // key, and whether the client is a top-level Window fetching its own
    // creation URL (a blob URL never redirects).
    if (isBlobUrl(request.currentUrl())) {
        if (!request.blob_url_captured) if (client.capture_blob) |capture| {
            const entry = if (request.blob_url_store) |store| capture(store, request.currentUrl()) else null;
            defer if (entry) |e| e.release();
            request.setCapturedBlobEntry(entry);
        };
        if (request.blob_storage_key == null) {
            if (client.storage_key) |key| try request.setBlobStorageKey(key);
        }
        if (client.top_level_creation_url) |creation_url| {
            if (std.mem.eql(u8, creation_url, request.currentUrl())) request.blob_top_level_self_fetch = true;
        }
    }

    // Fetch determine the network partition key: (top-level site, null).
    if (request.network_partition_key == null) {
        if (client.top_level_site) |site| request.network_partition_key = try request.allocator.dupe(u8, site);
    }

    // The network the request goes out on: its client's Browser's
    // connections and TLS options, never another Browser's.
    if (request.network == null) request.network = client.network;

    // CSP §2.4.2: a violation the request causes is its client's global's.
    if (request.csp_violation_reporter == null) request.csp_violation_reporter = client.csp_violation_reporter;

    // Fetch "fetch response handover" step 4.3: the report timing steps run
    // given the request's client's global.
    if (request.timing_reporter == null) request.timing_reporter = client.timing_reporter;

    // Service Workers "Handle Fetch" step 10: a subresource request goes to
    // its client's active service worker - one the client has when it is
    // populated.
    if (request.service_worker == null) request.service_worker = client.service_worker;
    // Fetch step 11 asks the Window client's document's resources.
    if (request.document_resources == null) request.document_resources = client.document_resources;
    if (request.integrity_violation_reporter == null) request.integrity_violation_reporter = client.integrity_violation_reporter;
    if (request.coep_violation_reporter == null) request.coep_violation_reporter = client.coep_violation_reporter;
}

test "populate request from client: traversable, origin, referrer and jar" {
    const allocator = std.testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    var window: u8 = 0;

    const request = try InternalRequest.init(allocator, "https://example.com/a");
    defer request.deinit();
    try populateRequestFromClient(request, .{
        .origin = "https://example.com",
        .referrer_source = "https://example.com/page",
        .traversable = .{ .tab = 7, .window = &window },
        .cookie_jar = &jar,
    });
    try std.testing.expectEqual(@as(u64, 7), request.traversable_for_user_prompts.traversable.tab);
    try std.testing.expect(request.traversable_for_user_prompts.traversable.window == @as(*anyopaque, &window));
    try std.testing.expectEqualStrings("https://example.com", request.origin.origin);
    try std.testing.expectEqualStrings("https://example.com/page", request.referrer.url);
    try std.testing.expect(request.cookie_jar == &jar);
}

test "populate request from client: only a blob: request takes the storage key, and a top-level self-fetch is recognised" {
    const allocator = std.testing.allocator;
    const key = "https://a.test https://a.test 0";
    const client: RequestClient = .{ .origin = "https://a.test", .storage_key = key, .top_level_creation_url = "blob:https://a.test/1" };

    const other = try InternalRequest.init(allocator, "https://a.test/x");
    defer other.deinit();
    try populateRequestFromClient(other, client);
    try std.testing.expect(other.blob_storage_key == null);
    try std.testing.expect(!other.blob_top_level_self_fetch);

    const self_fetch = try InternalRequest.init(allocator, "blob:https://a.test/1");
    defer self_fetch.deinit();
    try populateRequestFromClient(self_fetch, client);
    try std.testing.expectEqualStrings(key, self_fetch.blob_storage_key.?);
    try std.testing.expect(self_fetch.blob_top_level_self_fetch);

    const another_blob = try InternalRequest.init(allocator, "blob:https://a.test/2");
    defer another_blob.deinit();
    try populateRequestFromClient(another_blob, client);
    try std.testing.expectEqualStrings(key, another_blob.blob_storage_key.?);
    try std.testing.expect(!another_blob.blob_top_level_self_fetch);

    // A clone carries both.
    const copy = try self_fetch.clone();
    defer copy.deinit();
    try std.testing.expectEqualStrings(key, copy.blob_storage_key.?);
    try std.testing.expect(copy.blob_storage_key.?.ptr != self_fetch.blob_storage_key.?.ptr);
    try std.testing.expect(copy.blob_top_level_self_fetch);
}

test "populate request from client: a worker has no traversable, an opaque origin no referrer" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://example.com/a");
    defer request.deinit();
    try populateRequestFromClient(request, .{ .origin = "null", .referrer_source = "https://example.com/page" });
    try std.testing.expect(request.traversable_for_user_prompts == .no_traversable);
    try std.testing.expectEqualStrings("null", request.origin.origin);
    try std.testing.expect(request.referrer == .no_referrer);
    try std.testing.expect(request.cookie_jar == null);
}

test "populate request from client: what the request already has stands" {
    const allocator = std.testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    var other = CookieJar.init(allocator);
    defer other.deinit();

    const request = try InternalRequest.init(allocator, "https://example.com/a");
    defer request.deinit();
    try request.setOrigin("https://other.example");
    request.setReferrer(.no_referrer);
    request.traversable_for_user_prompts = .no_traversable;
    request.cookie_jar = &other;
    var window: u8 = 0;
    try populateRequestFromClient(request, .{ .origin = "https://example.com", .referrer_source = "https://example.com/", .traversable = .{ .tab = 7, .window = &window }, .cookie_jar = &jar });
    try std.testing.expectEqualStrings("https://other.example", request.origin.origin);
    try std.testing.expect(request.referrer == .no_referrer);
    try std.testing.expect(request.traversable_for_user_prompts == .no_traversable);
    try std.testing.expect(request.cookie_jar == &other);
}

test "populate request from client: the request takes a clone of the client's policy container" {
    const allocator = std.testing.allocator;
    var container = try PolicyContainer.fromResponse(allocator, "no-referrer");
    defer container.deinit();

    const request = try InternalRequest.init(allocator, "https://example.com/a");
    defer request.deinit();
    try populateRequestFromClient(request, .{ .origin = "https://example.com", .policy_container = &container });
    try std.testing.expect(request.policy_container == .container);
    try std.testing.expectEqual(request_mod.ReferrerPolicy.no_referrer, request.policyContainerReferrerPolicy());
    // A clone: the client's later changes do not reach the request.
    container.referrer_policy = .unsafe_url;
    try std.testing.expectEqual(request_mod.ReferrerPolicy.no_referrer, request.policyContainerReferrerPolicy());
}

test "populate request from client: a request's own policy container stands" {
    const allocator = std.testing.allocator;
    var container = try PolicyContainer.fromResponse(allocator, "no-referrer");
    defer container.deinit();

    const request = try InternalRequest.init(allocator, "https://example.com/a");
    defer request.deinit();
    request.setPolicyContainer(try PolicyContainer.fromResponse(allocator, "origin"));
    try populateRequestFromClient(request, .{ .policy_container = &container });
    try std.testing.expectEqual(request_mod.ReferrerPolicy.origin, request.policyContainerReferrerPolicy());
}
