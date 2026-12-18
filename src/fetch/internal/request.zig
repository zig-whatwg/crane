//! WHATWG Fetch Standard - Internal Request Struct
//!
//! This module implements the internal request representation per Fetch spec.
//! This is distinct from the Request WebIDL interface (which wraps this).
//!
//! Spec: https://fetch.spec.whatwg.org/#requests

const std = @import("std");
const Allocator = std.mem.Allocator;
const header_list = @import("header_list.zig");
const HeaderList = header_list.HeaderList;
const body_mod = @import("body.zig");
const origins = @import("origins.zig");
const cookiestore = @import("cookiestore");
const csp = @import("csp");
const encoding = @import("encoding");

/// Where a request's CSP violations go (CSP §5.5): its client's global.
pub const CspViolationReporter = csp.violation_events.Reporter;
/// What a CspViolationReporter is handed.
pub const CspViolation = csp.violation_events.Violation;

/// The user agent's cookie jar (src/cookiestore). Reached through fetch by
/// modules that take a request's client but not cookiestore itself.
pub const CookieJar = cookiestore.CookieJar;
pub const NetworkContext = @import("../network/network_context.zig").NetworkContext;
pub const CapturedBlobEntry = @import("url_record").URLRecord.BlobEntry;

const fetch_timing = @import("fetch_timing.zig");
const UserAgentMetadata = @import("user_agent.zig").Metadata;
const load_priority = @import("load_priority.zig");

/// What a request's client hears of the request's timing once its response
/// is over: the arguments Fetch "fetch response handover" step 4.2's report
/// timing steps hand Resource Timing's "mark resource timing" (all but the
/// global, which is the reporter's).
///
/// Spec: https://fetch.spec.whatwg.org/#fetch-finale
pub const TimingReport = struct {
    /// timingInfo - an opaque timing info when the response's timing allow
    /// passed flag is not set. BORROWED for the call.
    timing_info: *const fetch_timing.FetchTimingInfo,
    /// The request's URL (the first of its URL list). BORROWED.
    url: []const u8,
    initiator_type: InitiatorType,
    /// cacheState: "", "local" or "validated".
    cache_state: []const u8,
    /// bodyInfo, its content type minimized as step 4.2.7.3 says. Its strings
    /// are BORROWED for the call.
    body_info: fetch_timing.ResponseBodyInfo,
    /// responseStatus: 0 for a cross-origin-redirected navigation.
    response_status: u16,
    /// The response's timing allow passed flag: when unset the timing info
    /// is opaque, and Resource Timing exposes no transfer size.
    timing_allow_passed: bool = true,
};

/// Where a request's timing goes when its response is over (Fetch "report
/// timing", Resource Timing "mark resource timing"): its client's global.
/// `report` runs in the fetch's own turn and may only queue what it needs.
pub const TimingReporter = struct {
    context: *anyopaque,
    report: *const fn (context: *anyopaque, timing: *const TimingReport) void,
};
/// How a request reaches its Browser's service workers (Service Workers
/// "Handle Fetch"; service_worker_fetch.zig).
pub const ServiceWorkerRoute = @import("service_worker_fetch.zig").Route;
pub const DocumentResourcesRoute = @import("document_resources.zig").Route;

/// SRI §3.8.3: all strings and endpoint names are BORROWED for the call.
pub const IntegrityViolation = struct {
    blocked_url: []const u8,
    destination: Destination,
    report_only: bool,
    endpoints: []const []const u8,
};

/// The client's existing reporting queue, reached synchronously by Fetch.
/// The callback only queues reports; it must not pump the network.
pub const IntegrityViolationReporter = struct {
    context: *anyopaque,
    report: *const fn (context: *anyopaque, violation: *const IntegrityViolation) void,
};

/// Fetch "queue a cross-origin embedder policy CORP violation report": the
/// blocked response's URL, the request's destination, whether the report is
/// the report-only value's ("reporting") or the enforced one's ("enforce"),
/// and the embedder policy's endpoint for it. BORROWED for the call.
pub const CoepViolation = struct {
    blocked_url: []const u8,
    destination: Destination,
    report_only: bool,
    endpoint: []const u8,
};

/// The client's reporting queue for its embedder policy's CORP violations,
/// reached synchronously by HTTP fetch step 5, as IntegrityViolationReporter
/// is. The callback only queues reports.
pub const CoepViolationReporter = struct {
    context: *anyopaque,
    report: *const fn (context: *anyopaque, violation: *const CoepViolation) void,
};
const Body = body_mod.Body;

// =============================================================================
// Enums per WHATWG Fetch Spec
// =============================================================================

/// Service workers mode for request.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-service-workers-mode
pub const ServiceWorkersMode = enum {
    /// Relevant service workers will get a fetch event.
    all,
    /// No service workers will get events for this fetch.
    none,
};

/// Request initiator.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-initiator
pub const Initiator = enum {
    empty,
    download,
    imageset,
    manifest,
    prefetch,
    prerender,
    xslt,
};

/// Fetch "no-cors media request state" (whatwg/fetch#1755).
pub const NoCorsMediaRequestState = enum { none, initial, subsequent };

/// Request destination.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-destination
pub const Destination = enum {
    empty,
    audio,
    audioworklet,
    document,
    embed,
    font,
    frame,
    iframe,
    image,
    json,
    manifest,
    object,
    paintworklet,
    report,
    script,
    serviceworker,
    sharedworker,
    style,
    /// HTML "fetch destination from module type": `import ... with { type:
    /// "text" }` (whatwg/fetch, CSP connect-src).
    text,
    track,
    video,
    webidentity,
    worker,
    xslt,

    /// Check if destination is script-like.
    /// Spec: "A request's destination is script-like if it is audioworklet,
    /// paintworklet, script, serviceworker, sharedworker, or worker."
    pub fn isScriptLike(self: Destination) bool {
        return switch (self) {
            .audioworklet, .paintworklet, .script, .serviceworker, .sharedworker, .worker => true,
            else => false,
        };
    }
};

/// Request priority.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-priority
pub const Priority = enum {
    high,
    low,
    auto,
};

/// Request mode.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-mode
pub const RequestMode = enum {
    same_origin,
    cors,
    no_cors,
    navigate,
    websocket,
};

/// Credentials mode.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-credentials-mode
pub const CredentialsMode = enum {
    omit,
    same_origin,
    include,
};

/// Cache mode.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-cache-mode
pub const CacheMode = enum {
    default,
    no_store,
    reload,
    no_cache,
    force_cache,
    only_if_cached,
};

/// Redirect mode.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-redirect-mode
pub const RedirectMode = enum {
    follow,
    @"error",
    manual,
};

/// Response tainting.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-response-tainting
pub const ResponseTainting = enum {
    basic,
    cors,
    @"opaque",
};

/// Parser metadata.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-parser-metadata
pub const ParserMetadata = enum {
    empty,
    parser_inserted,
    not_parser_inserted,
};

/// Initiator type for Resource Timing.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-initiator-type
pub const InitiatorType = enum {
    audio,
    beacon,
    body,
    css,
    early_hints,
    embed,
    fetch,
    font,
    frame,
    iframe,
    image,
    img,
    input,
    link,
    /// Not one of Fetch's initiator types: a navigation preload request's
    /// (Service Workers Handle Fetch step 15.1), which Chromium reports to
    /// the service worker's timeline as "navigation"
    /// (navigation-preload/resource-timing.https.html expects it).
    navigation,
    object,
    ping,
    script,
    track,
    video,
    xmlhttprequest,
    other,
};

/// Referrer policy values.
/// Spec: https://w3c.github.io/webappsec-referrer-policy/#referrer-policy
pub const ReferrerPolicy = enum {
    empty,
    no_referrer,
    no_referrer_when_downgrade,
    same_origin,
    origin,
    strict_origin,
    origin_when_cross_origin,
    strict_origin_when_cross_origin,
    unsafe_url,
};

/// How related a URL is to a request's origin, least related last: same
/// origin, same site (HTML's schemeful "same site"), or neither - the values
/// Fetch Metadata's `Sec-Fetch-Site` walks a URL list to.
pub const SiteRelation = enum(u2) { same_origin, same_site, cross_site };

/// Request origin - either "client" sentinel or actual origin string.
pub const RequestOrigin = union(enum) {
    /// "client" - will be resolved during fetch
    client,
    /// Actual origin (scheme://host:port or "null")
    origin: []const u8,
};

/// A request's policy container: "client" or a policy container.
/// Spec: https://fetch.spec.whatwg.org/#concept-request-policy-container
pub const RequestPolicyContainer = union(enum) {
    /// "client": "populate request from client" replaces it with a clone of
    /// the client's.
    client,
    /// A policy container, OWNED by the request: `deinit` releases it and
    /// `clone` copies it.
    container: PolicyContainer,
};

pub const PolicyContainer = @import("policy_container.zig").PolicyContainer;

/// One DevTools extra header (CDP Network.setExtraHTTPHeaders).
pub const ExtraHeader = struct {
    name: []const u8,
    value: []const u8,
};

/// A tab's user agent override - a host's emulation (CDP's
/// Emulation/Network.setUserAgentOverride, Network.setExtraHTTPHeaders;
/// WebDriver BiDi's emulation) - copied onto a request made where the tab
/// can be read, for a fetch that runs where it cannot: a navigation's
/// request (its fetch outlives the document that started it) and a
/// dedicated worker's script request (made on its creator's thread, fetched
/// on the worker's). Chrome's model: DevTools overrides are applied to a
/// navigation once, as it starts, keyed by its frame
/// (content/browser/devtools/devtools_instrumentation.cc
/// Emulated network conditions for a request (CDP
/// Network.emulateNetworkConditions / emulateNetworkConditionsByRule).
/// Zero/false fields mean no emulation for that dimension.
pub const NetworkConditions = struct {
    offline: bool = false,
    latency_ms: u32 = 0,
    download_bps: u64 = 0,
    upload_bps: u64 = 0,

    pub fn isDefault(self: NetworkConditions) bool {
        return !self.offline and self.latency_ms == 0 and self.download_bps == 0 and self.upload_bps == 0;
    }
};

/// A network rule's URL pattern, compiled where the rule is set and run
/// where the request is: CDP Network.emulateNetworkConditionsByRule's
/// urlPattern is a URLPattern constructor string, which Chrome's network
/// service matches with url_pattern::SimpleUrlPatternMatcher
/// (services/network/throttling/throttling_controller.cc FindInterceptor,
/// Chromium 157). Fetch does not import URLPattern (it would bring the
/// engine below fetch): the rule's setter (src/devtools) compiles the
/// pattern and hands it over behind this interface. Read only once made,
/// so any thread may run it - the network thread included. OWNED by its
/// rule: `clone` and `destroy` follow the rule's copies.
pub const UrlMatcher = struct {
    ptr: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// Whether `url` (serialized) matches; temporaries from `allocator`.
        matches: *const fn (ptr: *anyopaque, allocator: Allocator, url: []const u8) Allocator.Error!bool,
        clone: *const fn (ptr: *anyopaque, allocator: Allocator) Allocator.Error!UrlMatcher,
        destroy: *const fn (ptr: *anyopaque, allocator: Allocator) void,
    };

    pub fn matches(self: UrlMatcher, allocator: Allocator, url: []const u8) Allocator.Error!bool {
        return self.vtable.matches(self.ptr, allocator, url);
    }
    pub fn clone(self: UrlMatcher, allocator: Allocator) Allocator.Error!UrlMatcher {
        return self.vtable.clone(self.ptr, allocator);
    }
    pub fn destroy(self: UrlMatcher, allocator: Allocator) void {
        self.vtable.destroy(self.ptr, allocator);
    }
};

/// One URL-scoped network condition rule (CDP
/// Network.emulateNetworkConditionsByRule). An empty `url_pattern` (and no
/// matcher) matches every URL, as Chrome's matcher list takes an empty
/// pattern (throttling_controller.cc: `pattern.first.empty() ||
/// pattern.second->Match(url)`).
pub const NetworkRule = struct {
    url_pattern: []const u8 = "",
    /// The compiled `url_pattern`; null for the empty one.
    matcher: ?UrlMatcher = null,
    conditions: NetworkConditions = .{},

    pub fn matches(self: NetworkRule, allocator: Allocator, url: []const u8) Allocator.Error!bool {
        const m = self.matcher orelse return true;
        return m.matches(allocator, url);
    }
};

/// The emulated network conditions for `url`: the first rule whose pattern
/// matches it, or none. Chrome's ThrottlingProfile::FindInterceptor walks
/// its matchers in the rules' order, one per rule (each rule's conditions
/// carry their own rule_id, so no two compare equal and none merge:
/// throttling_controller.cc FindConditions, network_conditions.h
/// operator==): the first entry wins. Measured on Chrome 157 (lane mcp4
/// probe, step B8).
pub fn resolveNetworkConditions(allocator: Allocator, rules: []const NetworkRule, url: []const u8) Allocator.Error!NetworkConditions {
    for (rules) |rule| {
        if (try rule.matches(allocator, url)) return rule.conditions;
    }
    return .{};
}

/// ApplyNetworkRequestOverrides, called from NavigationRequest), and to a
/// dedicated worker's main script in the browser process that fetches it.
/// Not a spec concept: user agent data, read only by http_fetch.
/// userAgentOverrideOf. Everything OWNED by the snapshot (lane mcp1).
pub const OverrideSnapshot = struct {
    user_agent: ?[]const u8 = null,
    accept_language: ?[]const u8 = null,
    extra_headers: []const ExtraHeader = &.{},
    network_rules: []const NetworkRule = &.{},
    /// The user agent override's client hints (`setUserAgentMetadata`);
    /// read only with `user_agent`.
    user_agent_metadata: ?*UserAgentMetadata = null,

    /// A copy of the given override, or null when it overrides nothing.
    pub fn create(allocator: Allocator, user_agent: ?[]const u8, accept_language: ?[]const u8, extra_headers: []const ExtraHeader) Allocator.Error!?*OverrideSnapshot {
        return createWithNetwork(allocator, user_agent, accept_language, extra_headers, &.{});
    }

    pub fn createWithNetwork(
        allocator: Allocator,
        user_agent: ?[]const u8,
        accept_language: ?[]const u8,
        extra_headers: []const ExtraHeader,
        network_rules: []const NetworkRule,
    ) Allocator.Error!?*OverrideSnapshot {
        if (user_agent == null and accept_language == null and extra_headers.len == 0 and network_rules.len == 0) return null;
        const self = try allocator.create(OverrideSnapshot);
        self.* = .{};
        errdefer self.destroy(allocator);
        if (user_agent) |ua| self.user_agent = try allocator.dupe(u8, ua);
        if (accept_language) |al| self.accept_language = try allocator.dupe(u8, al);
        if (extra_headers.len > 0) {
            const headers = try allocator.alloc(ExtraHeader, extra_headers.len);
            // Each entry starts empty, so destroy frees exactly what was
            // copied when a later copy fails.
            @memset(headers, .{ .name = "", .value = "" });
            self.extra_headers = headers;
            for (extra_headers, headers) |from, *to| {
                to.name = try allocator.dupe(u8, from.name);
                to.value = try allocator.dupe(u8, from.value);
            }
        }
        if (network_rules.len > 0) {
            const rules = try allocator.alloc(NetworkRule, network_rules.len);
            @memset(rules, .{});
            self.network_rules = rules;
            for (network_rules, rules) |from, *to| {
                to.url_pattern = if (from.url_pattern.len > 0) try allocator.dupe(u8, from.url_pattern) else "";
                if (from.matcher) |m| to.matcher = try m.clone(allocator);
                to.conditions = from.conditions;
            }
        }
        return self;
    }

    pub fn clone(self: *const OverrideSnapshot, allocator: Allocator) Allocator.Error!?*OverrideSnapshot {
        const copy = (try createWithNetwork(allocator, self.user_agent, self.accept_language, self.extra_headers, self.network_rules)) orelse return null;
        errdefer copy.destroy(allocator);
        try copy.setUserAgentMetadata(allocator, self.user_agent_metadata);
        return copy;
    }

    /// Replace the snapshot's client hints with a copy of `metadata` (null:
    /// none).
    pub fn setUserAgentMetadata(self: *OverrideSnapshot, allocator: Allocator, metadata: ?*const UserAgentMetadata) Allocator.Error!void {
        const copy = if (metadata) |given| try given.clone(allocator) else null;
        if (self.user_agent_metadata) |old| old.destroy(allocator);
        self.user_agent_metadata = copy;
    }

    pub fn destroy(self: *OverrideSnapshot, allocator: Allocator) void {
        if (self.user_agent_metadata) |metadata| metadata.destroy(allocator);
        if (self.user_agent) |ua| allocator.free(ua);
        if (self.accept_language) |al| allocator.free(al);
        for (self.extra_headers) |header| {
            allocator.free(header.name);
            allocator.free(header.value);
        }
        if (self.extra_headers.len > 0) allocator.free(self.extra_headers);
        for (self.network_rules) |rule| {
            if (rule.url_pattern.len > 0) allocator.free(rule.url_pattern);
            if (rule.matcher) |m| m.destroy(allocator);
        }
        if (self.network_rules.len > 0) allocator.free(self.network_rules);
        allocator.destroy(self);
    }
};

/// Referrer - either special value or URL string.
pub const Referrer = union(enum) {
    no_referrer,
    client,
    url: []const u8,
};

/// Traversable for user prompts: "no-traversable", "client", or a traversable
/// navigable.
pub const TraversableForUserPrompts = union(enum) {
    no_traversable,
    client,
    traversable: Traversable,
};

/// A traversable navigable, as a request holds it.
/// KEEP: `window` uses *anyopaque because it is an HTML global (fetch sits
/// below HTML), not a WebIDL interface type.
pub const Traversable = struct {
    /// The traversable navigable itself: its tab's id, the top-level
    /// traversable's navigable id (runtime.TabScope.id, what
    /// Browser.traversableIds lists). An id, not a pointer, so the request
    /// can cross to another thread and outlive every Window: a navigation's
    /// request outlives the Window its commit replaces, and a worker's script
    /// request is fetched on the worker's thread.
    tab: u64,
    /// The request's client's Window, standing in for its navigable (whose
    /// traversable `tab` is): what DevTools attributes a page's request to,
    /// and whose tab's overrides the request reads as it goes
    /// (http_fetch.userAgentOverrideOf). BORROWED with the client's lifetime.
    /// Null for a request fetched away from every Window - a navigation's, a
    /// worker's script request - which carries a copy of its tab's overrides
    /// instead (InternalRequest.override_snapshot).
    window: ?*anyopaque = null,
};

/// Redirect taint result.
pub const RedirectTaint = enum {
    same_origin,
    same_site,
    cross_site,
};

/// Request body - either bytes or Body object.
pub const RequestBody = union(enum) {
    bytes: []const u8,
    body: *Body,
};

// =============================================================================
// Internal Request Struct
// =============================================================================

/// Internal request representation per Fetch spec.
///
/// This is the internal representation used by fetch algorithms.
/// The Request WebIDL interface wraps this struct.
///
/// Spec: https://fetch.spec.whatwg.org/#concept-request
pub const InternalRequest = struct {
    allocator: Allocator,

    // === Core Fields ===

    /// HTTP method (default: "GET")
    method: []const u8,

    /// Header list
    header_list: HeaderList,

    /// Request body (null, byte sequence, or Body)
    body: ?RequestBody = null,

    // === Client/Context Fields ===
    // KEEP: These client fields use *anyopaque because they represent internal
    // HTML spec concepts (environment settings objects), not WebIDL interface types.
    // The Fetch spec defines these as opaque to the fetch layer.

    /// Client environment settings object (internal HTML spec concept, not WebIDL)
    client: ?*anyopaque = null,

    /// Mixed Content 4.3, captured from the client's settings at population.
    /// Owned by value, preserved across clones and redirects; false for a
    /// null/UA client. Never inferred from the request URL or current realm.
    prohibits_mixed_security_contexts: bool = false,

    /// HTML 8.1.3.2's "has cross-site ancestor" of the request's client, the
    /// fact Fetch "determine the same-site mode" step 4 reads (RFC 6265bis
    /// 5.2: such a client's "site for cookies" is an opaque origin, so every
    /// request it makes is cross-site). Captured by value, as
    /// `prohibits_mixed_security_contexts` is: by "populate request from
    /// client" from the client's storage key for non-storage purposes, which
    /// records the bit (dom.global_settings.requestClient), and for a
    /// navigation from its source snapshot params' fetch client. Kept across
    /// clones and redirects; false for a request with no client.
    client_has_cross_site_ancestor: bool = false,

    /// Not a spec field (GitHub #560, [ruling net10-3]): the request's
    /// client was handling user input when it was populated
    /// (RequestClient.handling_user_input), so its transfer may take one of
    /// its destination's spare connections, Firefox's urgent start
    /// (http_fetch.zig `urgentStart`). Kept across clones and redirects.
    urgent_start: bool = false,

    /// The client is a local document - a file: document, or a srcdoc one
    /// inside it - which may load local files: scheme fetch "file" serves a
    /// file: URL to it, and to a request with no client, and to nothing else
    /// (fetch/algorithms/file_fetch.zig; Blink's SecurityOrigin::
    /// CanLoadLocalResources). Captured from the client at population, kept
    /// across clones and redirects.
    local_file_access: bool = false,

    /// Reserved client for navigation/worker requests (internal HTML spec concept)
    reserved_client: ?*anyopaque = null,

    /// ID of client being replaced (for navigations)
    replaces_client_id: []const u8 = "",

    /// Traversable for user prompts
    traversable_for_user_prompts: TraversableForUserPrompts = .client,

    /// A worker client's global, whose user agent override the request
    /// sends (RequestClient.user_agent_client; http_fetch.
    /// userAgentOverrideOf). BORROWED: cleared, as the traversable is, when
    /// a kept fetch outlives its client.
    user_agent_client: ?*anyopaque = null,

    /// The tab's user agent override, copied when the request was made
    /// (OverrideSnapshot: a navigation's, a dedicated worker's script's),
    /// which http_fetch.userAgentOverrideOf answers before asking the tab.
    /// OWNED; a clone takes its own copy. Null: none copied.
    override_snapshot: ?*OverrideSnapshot = null,

    // === Request Metadata ===

    /// Keep request alive after environment terminates
    keepalive: bool = false,

    /// Initiator type for Resource Timing
    initiator_type: ?InitiatorType = null,

    /// Service workers mode
    service_workers_mode: ServiceWorkersMode = .all,

    /// Initiator
    initiator: Initiator = .empty,

    /// Fetch "no-cors media request state" (whatwg/fetch#1755, for the
    /// opaque-response-safelist check only, algorithms/orb.zig): HTML sets
    /// "initial" for the first request a media element makes for a resource
    /// and "subsequent" for the range requests that follow.
    no_cors_media_request_state: NoCorsMediaRequestState = .none,

    /// Fetch "no-cors JavaScript fallback encoding" (whatwg/fetch#1755, for
    /// the opaque-response-safelist check only): the encoding its step 15
    /// decodes a body with when the response names none - HTML gives a
    /// classic script's (its charset attribute's, or its document's). A
    /// static table entry; UTF-8 unless set.
    no_cors_javascript_fallback_encoding: *const encoding.Encoding = encoding.UTF_8,

    /// Destination type
    destination: Destination = .empty,

    /// Priority
    priority: Priority = .auto,

    /// Internal priority: "null or an implementation-defined object" -
    /// Crane's is Chrome's urgency and incremental flag (load_priority.zig),
    /// set by "fetch" step 15 unless the request's maker set it first.
    internal_priority: ?load_priority.InternalPriority = null,

    // === Origin/Policy Fields ===

    /// Origin ("client" or actual origin)
    origin: RequestOrigin = .client,
    /// Whether `origin`'s string is this request's to free (`setOrigin`);
    /// callers that assign the field directly lend theirs.
    origin_owned: bool = false,
    /// An opaque client's origin identity, never its public serialization.
    origin_nonce: ?u128 = null,

    /// The user agent's cookie jar, as the request's client reaches it
    /// ("populate request from client"; BORROWED - the Browser outlives
    /// every fetch). HTTP-network-or-cache fetch sends its cookies and
    /// HTTP-network fetch stores a response's Set-Cookie in it, when the
    /// request includes credentials. Null: a request the user agent makes
    /// for itself, which neither sends nor keeps cookies.
    cookie_jar: ?*CookieJar = null,

    /// The user agent's blob URL store (the File API's; a `file.BlobURLStore`,
    /// which fetch does not import), as the request's client reaches it -
    /// its Browser's ("populate request from client"; BORROWED - the Browser
    /// outlives every fetch). Scheme fetch "blob" obtains the blob from it
    /// (`scheme_fetch.BlobResolver`). Null: a request no Browser's realm
    /// made, for which every blob URL is a network error.
    blob_url_store: ?*anyopaque = null,
    /// The entry captured when the URL was parsed. OWNED. `captured` is
    /// separate because a failed lookup must not later acquire a new entry.
    blob_url_entry: ?*CapturedBlobEntry = null,
    blob_url_captured: bool = false,

    /// For a blob: request, the storage key for non-storage purposes of the
    /// environment it obtains its blob for (Fetch scheme fetch "blob" step
    /// 3, "determining the environment"), serialized
    /// (storage.StorageKey.serialize): its client's ("populate request from
    /// client"), or the reserved environment a navigation or a worker's
    /// script fetch names. OWNED. Null: no environment, so no blob URL entry
    /// is obtained - unless the request is a top-level navigation or
    /// self-fetch (File API 8.3.2: a missing partition is not a shared one).
    blob_storage_key: ?[]u8 = null,

    /// Scheme fetch "blob" step 5: the request's client is a top-level
    /// Window whose creation URL equals the request's URL - "top-level-self-
    /// fetch", which obtains the blob unchecked.
    blob_top_level_self_fetch: bool = false,

    /// The network context of the request's client's Browser
    /// (fetch.network.NetworkContext; "populate request from client" -
    /// BORROWED, the Browser outlives every fetch): the connections its
    /// transfer joins, the TLS options it is verified with. Null: a request
    /// no Browser's realm made, which uses the defaults and shares nothing.
    network: ?*NetworkContext = null,

    /// Where CSP violations this request causes are reported (CSP §2.4.2:
    /// a request's violation's global object is its client's global), as
    /// "populate request from client" takes it from the client. BORROWED:
    /// main fetch reports only while its client is there - a fetch whose
    /// client is gone is terminated, or, keepalive, kept with this dropped
    /// (async_fetch's `alive`, AsyncFetch.keep). A global's reporter names
    /// its realm and resolves the global at use (dom.csp_violations
    /// .reporterFor), answering nothing once the realm retired. Null: a
    /// request with no client, whose violations nobody hears.
    csp_violation_reporter: ?CspViolationReporter = null,

    /// The location of the script that started this request, for the CSP
    /// violations its checks find when no script is running (CSP 2.4.1 step
    /// 2): HTML "update the image data" fetches after a microtask, by which
    /// time the script that set `src` has returned. Firefox and Safari report
    /// that script's location (Gecko's ImageLoadTask captures
    /// JSCallingLocation when the microtask is queued and installs it as
    /// JSCallingLocation::AutoFallback around LoadSelectedImage; WebKit's
    /// ImageLoader requests the image while the script runs); Chrome and
    /// CSP's text report none (golden rule 2, the majority by mechanism;
    /// lane quick1, 2026-11-12). Only main fetch's checks before any redirect
    /// read it (fetch.algorithms.csp_check), the ones those browsers make
    /// while the location stands. OWNED: set it with
    /// `setCspViolationLocation`; `deinit` frees its URL and `clone` copies it.
    csp_violation_location: ?csp.violation_events.SourceLocation = null,

    /// Where this request's timing is reported once its response is over
    /// (Fetch "fetch response handover" step 4.2: its client's global), as
    /// "populate request from client" takes it from the client. BORROWED,
    /// with csp_violation_reporter's lifetime: a fetch whose client is gone
    /// is terminated, or kept with this dropped, before it reports. Null: a
    /// request with no client.
    timing_reporter: ?TimingReporter = null,

    /// Where HTTP fetch step 3 hands the request to a service worker: its
    /// Browser's service workers, reached through the request's controlled
    /// client ("populate request from client") or through the reserved client
    /// a navigation or worker made (`reserved_client`). BORROWED: the Browser
    /// outlives every fetch. Null: no service worker sees the request, and
    /// step 3 costs one check.
    service_worker: ?ServiceWorkerRoute = null,

    /// Fetch step 11's way to the request's client's document's resources -
    /// its map of preloaded resources, and what it loaded while loading
    /// (document_resources.zig) - set by "populate request from client" for
    /// a Window client. BORROWED, and read once, at the fetch's start
    /// (FetchJob.start clears it), while the client is alive. Null: no
    /// Window client.
    document_resources: ?DocumentResourcesRoute = null,

    /// HTML "preload": the request is a preload's (a `link rel=preload`'s),
    /// whose response the document keeps in its map of preloaded resources
    /// for a later fetch to consume.
    link_preload: bool = false,

    /// HTML 4.6.8.9 icon fetch (a `<link rel="icon">` or default `/favicon.ico`):
    /// destination stays `"image"` for Accept/Sec-Fetch-Dest/CSP img-src, while
    /// CDP Network reports `type: "Other"` and `initiator.type: "other"` as Chrome
    /// 157 does (Blink `RequestContextType::FAVICON` / `InspectorPageAgent`).
    is_favicon: bool = false,

    /// Fetch "fetch" step 12 appended this request's `Accept` (its value is
    /// the user agent's default for the destination), and step 13 its
    /// `Accept-Language`. Chrome sends a default it adds in another place
    /// than one the page set, so the network request's wire order needs to
    /// know which it is (network/wire_order.zig; queue 247).
    accept_by_fetch: bool = false,
    accept_language_by_fetch: bool = false,

    /// HTML 13.2.8 "speculative fetch": the request is the speculative HTML
    /// parser's, made "as if the element was processed normally" before the
    /// parser reaches the element. Its response goes into the document's
    /// map of preloaded resources as a speculative entry, for the element's
    /// own fetch to consume (Fetch step 11) - Blink's speculative preload,
    /// which the element's request matches (ResourceFetcher::MatchPreload).
    speculative_preload: bool = false,

    /// SRI policy reports go to the client's global. BORROWED with the CSP
    /// reporter's lifetime: a fetch whose client is gone is terminated, or
    /// kept with this dropped, before it reports. Null for a request whose
    /// reports nobody hears.
    integrity_violation_reporter: ?IntegrityViolationReporter = null,

    /// The client's embedder policy CORP violation reports (HTTP fetch step
    /// 5) go to its global. BORROWED with the CSP reporter's lifetime, as
    /// integrity_violation_reporter is: cloned with the request, dropped
    /// when the fetch is kept past its client. Null for a request whose
    /// reports nobody hears.
    coep_violation_reporter: ?CoepViolationReporter = null,

    /// Top-level navigation initiator origin
    top_level_navigation_initiator_origin: ?[]const u8 = null,
    /// OWNED serialized top-level site. Fetch's network partition key is
    /// (top-level site, second key); Crane's second key is always null.
    network_partition_key: ?[]u8 = null,

    /// Policy container ("client" or one the request owns): set it with
    /// `setPolicyContainer`, which releases one being replaced.
    policy_container: RequestPolicyContainer = .client,

    /// Referrer
    /// OWNED when it is `.url`: set it with `setReferrer`/`setReferrerUrl`,
    /// which free a URL being replaced; `deinit` frees it and `clone` copies it.
    referrer: Referrer = .client,

    /// Referrer policy
    referrer_policy: ReferrerPolicy = .empty,

    // === Mode Fields ===

    /// Request mode
    mode: RequestMode = .no_cors,

    /// Use CORS preflight flag
    use_cors_preflight: bool = false,

    /// Credentials mode
    credentials_mode: CredentialsMode = .same_origin,

    /// Use URL credentials flag
    use_url_credentials: bool = false,

    /// Cache mode
    cache_mode: CacheMode = .default,

    /// Redirect mode
    redirect_mode: RedirectMode = .follow,

    // === Integrity/Security Fields ===

    /// Subresource integrity metadata
    integrity_metadata: []const u8 = "",

    /// Cryptographic nonce for CSP. Borrowed when assigned directly; owned
    /// (and freed by `deinit`, copied by `clone`) when set with
    /// `setCryptographicNonceMetadata`.
    cryptographic_nonce_metadata: []const u8 = "",
    cryptographic_nonce_owned: bool = false,

    /// Parser metadata
    parser_metadata: ParserMetadata = .empty,

    // === Navigation Flags ===

    /// Reload navigation flag
    reload_navigation: bool = false,

    /// History navigation flag
    history_navigation: bool = false,

    /// UIR 4.1 step 2.1: this navigation was initiated by a form submission,
    /// including GET. Captured from HTML's navigation record.
    form_submission: bool = false,

    /// User activation flag
    user_activation: bool = false,

    /// Render blocking flag
    render_blocking: bool = false,

    // === Internal Bookkeeping ===

    /// Local URLs only flag
    local_urls_only: bool = false,

    /// Unsafe request flag (set by fetch()/XHR)
    unsafe_request: bool = false,

    /// URL list (first is original, last is current after redirects)
    url_list: std.ArrayListUnmanaged([]const u8),

    /// Redirect count
    redirect_count: u32 = 0,

    /// Response tainting
    response_tainting: ResponseTainting = .basic,

    /// Prevent no-cache cache-control header modification flag
    prevent_no_cache_cache_control_header_modification: bool = false,

    /// Done flag
    done: bool = false,

    /// Timing allow failed flag
    timing_allow_failed: bool = false,

    /// Which fetch this request is, for its Browser's fetch observer
    /// (network/observer.zig): unique in its Browser, set when the fetch
    /// starts with an observer present; kept across redirects (CDP's
    /// requestId). 0: none given.
    request_id: u64 = 0,
    /// The navigation this request is the fetch of (HTML navigate step 7's
    /// navigation ID: CDP's loaderId, and its navigation request's
    /// requestId); 0 for any other request.
    navigation_id: u64 = 0,
    /// The redirect-taint the hops this request's URL list no longer holds
    /// gave it: set when it is not "same-origin". Fetch computes a request's
    /// redirect-taint from its URL list; a copy that keeps only the
    /// request's current URL - a service worker's request, whose URL is the
    /// hop its fetch event shows (service_worker manager.copyRequestForWorker,
    /// as every browser's fetch event shows it) - carries here what the
    /// dropped hops made of it, so that `fetch(event.request)` of a hop after
    /// a cross-origin redirect serializes its origin as "null", as the
    /// request itself would (navigation-headers.https.html's "POST ... with
    /// ... redirect and passthrough service worker" cases). Copied by clone:
    /// `new Request(event.request)` keeps it.
    redirect_tainted: bool = false,
    /// What the hops this request's URL list no longer holds made of its
    /// `Sec-Fetch-Site` (Fetch Metadata 2.3 walks the whole URL list against
    /// the request's origin): set, as `redirect_tainted` is, on a service
    /// worker's request copy (manager.copyRequestForWorker), whose list is
    /// its hop alone - so that `fetch(event.request)` of a hop after a
    /// cross-site redirect is cross-site, as the request itself would be
    /// (whatwg/fetch#1335: the URL list goes through the service worker;
    /// navigation-headers.https.html's "... redirect and passthrough service
    /// worker" Sec-Fetch cases). Copied by clone; the Request constructor's
    /// step 13.8 resets it with the URL list.
    dropped_urls_site: SiteRelation = .same_origin,
    /// This request is a copy, made by the Request constructor with an empty
    /// init, of a top-level navigation request (mode "navigate", destination
    /// "document"): a service worker's `fetch(event.request)`. Step 12 gives
    /// the copy no destination (Sec-Fetch-Dest "empty"), yet Chrome, Firefox
    /// and Safari keep treating it as a top-level navigation for SameSite
    /// cookies (cookies.zig) - navigation-sets-cookie.https.html's "Cross-site
    /// top-level with passthrough service worker POST ..." and
    /// same-site-cookies.https.html's "cross-site, window.open with
    /// passthrough" pass in all three at wpt.fyi 23b0b89b1a. The spec has no
    /// such concept yet (whatwg/fetch#1327, "Request needs to propagate
    /// concept of 'main frame navigation'"): this stands in for it, as the
    /// browsers' behaviour. Copied by clone; step 13 (a non-empty init)
    /// clears it.
    main_frame_navigation: bool = false,

    const Self = @This();

    /// Initialize a new request with a URL.
    pub fn init(allocator: Allocator, url: []const u8) !*Self {
        const request = try allocator.create(Self);
        errdefer allocator.destroy(request);

        const owned_method = try allocator.dupe(u8, "GET");
        errdefer allocator.free(owned_method);

        const owned_url = try allocator.dupe(u8, url);
        errdefer allocator.free(owned_url);

        request.* = .{
            .allocator = allocator,
            .method = owned_method,
            .header_list = HeaderList.init(allocator),
            .url_list = .empty,
        };

        try request.url_list.append(allocator, owned_url);

        return request;
    }

    /// Set `blob_storage_key` to a copy of `key` (a serialized storage key),
    /// releasing one it replaces.
    pub fn setBlobStorageKey(self: *Self, key: []const u8) !void {
        const copy = try self.allocator.dupe(u8, key);
        if (self.blob_storage_key) |old| self.allocator.free(old);
        self.blob_storage_key = copy;
    }

    /// Set `csp_violation_location` to a copy of `location` (its URL
    /// copied), releasing one it replaces; null clears it.
    pub fn setCspViolationLocation(self: *Self, location: ?csp.violation_events.SourceLocation) !void {
        const copy: ?csp.violation_events.SourceLocation = if (location) |l| .{
            .url = try self.allocator.dupe(u8, l.url),
            .line = l.line,
            .column = l.column,
        } else null;
        if (self.csp_violation_location) |old| self.allocator.free(old.url);
        self.csp_violation_location = copy;
    }

    /// The caller lends its reference; this request takes one of its own.
    /// Null records a failed capture, rather than requesting a late lookup.
    pub fn setCapturedBlobEntry(self: *Self, entry: ?*CapturedBlobEntry) void {
        const held = if (entry) |e| e.retain() else null;
        if (self.blob_url_entry) |old| old.release();
        self.blob_url_entry = held;
        self.blob_url_captured = true;
    }

    /// Set `override_snapshot` to a copy of the given override (null when it
    /// overrides nothing), releasing one it replaces.
    pub fn setOverrideSnapshot(self: *Self, user_agent: ?[]const u8, accept_language: ?[]const u8, extra_headers: []const ExtraHeader) Allocator.Error!void {
        return self.setOverrideSnapshotWithNetwork(user_agent, accept_language, extra_headers, &.{});
    }

    pub fn setOverrideSnapshotWithNetwork(
        self: *Self,
        user_agent: ?[]const u8,
        accept_language: ?[]const u8,
        extra_headers: []const ExtraHeader,
        network_rules: []const NetworkRule,
    ) Allocator.Error!void {
        const copy = try OverrideSnapshot.createWithNetwork(self.allocator, user_agent, accept_language, extra_headers, network_rules);
        if (self.override_snapshot) |old| old.destroy(self.allocator);
        self.override_snapshot = copy;
    }

    /// Give `override_snapshot` a copy of the override's client hints
    /// (`metadata`; null: none). A snapshot holds them only with a user
    /// agent, so nothing is kept when there is none.
    pub fn setOverrideSnapshotUserAgentMetadata(self: *Self, metadata: ?*const UserAgentMetadata) Allocator.Error!void {
        const snapshot = self.override_snapshot orelse return;
        if (snapshot.user_agent == null) return;
        try snapshot.setUserAgentMetadata(self.allocator, metadata);
    }

    /// Deinitialize the request.
    pub fn deinit(self: *Self) void {
        if (self.override_snapshot) |snapshot| snapshot.destroy(self.allocator);
        if (self.blob_url_entry) |entry| entry.release();
        if (self.network_partition_key) |key| self.allocator.free(key);
        if (self.blob_storage_key) |key| self.allocator.free(key);
        self.allocator.free(self.method);
        self.header_list.deinit();

        // A URL referrer is owned - see the field's doc comment.
        if (self.referrer == .url) self.allocator.free(self.referrer.url);
        if (self.origin_owned and self.origin == .origin) self.allocator.free(self.origin.origin);
        // So is a policy container.
        if (self.policy_container == .container) self.policy_container.container.deinit();

        // Free URL list entries
        for (self.url_list.items) |url| {
            self.allocator.free(url);
        }
        self.url_list.deinit(self.allocator);

        if (self.cryptographic_nonce_owned) self.allocator.free(self.cryptographic_nonce_metadata);
        if (self.csp_violation_location) |location| self.allocator.free(location.url);

        // Free integrity_metadata if it was allocated (non-empty means it was set)
        if (self.integrity_metadata.len > 0) {
            self.allocator.free(self.integrity_metadata);
        }

        // Free body if it's a Body object we own
        if (self.body) |b| {
            switch (b) {
                .body => |body| body.deinit(),
                .bytes => {}, // bytes not owned
            }
        }

        self.allocator.destroy(self);
    }

    // === URL Accessors ===

    /// Get the request's URL (first URL in list).
    /// Spec: "A request has an associated URL (a URL)."
    pub fn getUrl(self: *const Self) []const u8 {
        return self.url_list.items[0];
    }

    /// Get the request's current URL (last URL in list).
    /// Spec: "A request has an associated current URL."
    pub fn currentUrl(self: *const Self) []const u8 {
        return self.url_list.items[self.url_list.items.len - 1];
    }

    /// Add a URL to the URL list (for redirects).
    pub fn addUrl(self: *Self, url: []const u8) !void {
        const owned = try self.allocator.dupe(u8, url);
        try self.url_list.append(self.allocator, owned);
    }

    // === Method ===

    /// Set the referrer to "no-referrer" or "client", freeing an owned URL.
    ///
    /// Spec: https://fetch.spec.whatwg.org/#concept-request-referrer
    pub fn setReferrer(self: *Self, referrer: Referrer) void {
        std.debug.assert(referrer != .url); // use setReferrerUrl
        if (self.referrer == .url) self.allocator.free(self.referrer.url);
        self.referrer = referrer;
    }

    /// Set the referrer to an owned copy of the serialized URL `url`.
    pub fn setReferrerUrl(self: *Self, url: []const u8) !void {
        const copy = try self.allocator.dupe(u8, url);
        if (self.referrer == .url) self.allocator.free(self.referrer.url);
        self.referrer = .{ .url = copy };
    }

    /// Set request's origin to `serialized` (a serialized origin, "null" for
    /// an opaque one), copied: Fetch "fetch" step 13, "set request's origin to
    /// request's client's origin".
    pub fn setOrigin(self: *Self, serialized: []const u8) !void {
        const copy = try self.allocator.dupe(u8, serialized);
        if (self.origin_owned and self.origin == .origin) self.allocator.free(self.origin.origin);
        self.origin = .{ .origin = copy };
        self.origin_owned = true;
        self.origin_nonce = null;
    }

    /// Set the request's cryptographic nonce metadata to a copy of `nonce`,
    /// which the request owns.
    pub fn setCryptographicNonceMetadata(self: *Self, nonce: []const u8) !void {
        const copy = try self.allocator.dupe(u8, nonce);
        if (self.cryptographic_nonce_owned) self.allocator.free(self.cryptographic_nonce_metadata);
        self.cryptographic_nonce_metadata = copy;
        self.cryptographic_nonce_owned = true;
    }

    /// Set the request's integrity metadata to a copy of `metadata` (owned:
    /// `deinit` frees non-empty integrity metadata).
    pub fn setIntegrityMetadata(self: *Self, metadata: []const u8) !void {
        const copy: []const u8 = if (metadata.len > 0) try self.allocator.dupe(u8, metadata) else "";
        if (self.integrity_metadata.len > 0) self.allocator.free(self.integrity_metadata);
        self.integrity_metadata = copy;
    }

    /// Give the request `container` (taken: the request owns it now),
    /// releasing a container it owned before.
    pub fn setPolicyContainer(self: *Self, container: PolicyContainer) void {
        if (self.policy_container == .container) self.policy_container.container.deinit();
        self.policy_container = .{ .container = container };
    }

    /// The referrer policy main fetch step 8 gives a request whose own is
    /// the empty string: its policy container's, or - for a request still on
    /// "client", which no client populated (a request the user agent makes
    /// for itself) - the empty string, which the default stands in for.
    pub fn policyContainerReferrerPolicy(self: *const Self) ReferrerPolicy {
        return switch (self.policy_container) {
            .client => .empty,
            .container => |c| c.referrer_policy,
        };
    }

    /// Whether request's current URL's origin is same origin with request's
    /// origin (main fetch step 12's first condition). A request whose origin
    /// is still "client" was made by the user agent itself, with no client
    /// to be cross-origin with: same origin.
    pub fn currentUrlIsSameOrigin(self: *const Self) !bool {
        const origin = switch (self.origin) {
            .client => return true,
            .origin => |o| o,
        };
        if (self.blob_url_captured and std.ascii.startsWithIgnoreCase(self.currentUrl(), "blob:")) {
            const entry = self.blob_url_entry orelse return false;
            if (!std.mem.eql(u8, origin, entry.origin)) return false;
            if (!std.mem.eql(u8, origin, "null")) return true;
            const nonce = self.origin_nonce orelse return false;
            return nonce != 0 and nonce == entry.origin_nonce;
        }
        return origins.sameOrigin(self.allocator, self.currentUrl(), origin);
    }

    /// Fetch "request's redirect-taint" is "same-origin": no hop of its URL
    /// list went to an origin neither the previous URL's nor the request's.
    /// (The same-site/cross-site distinction is not needed by anything that
    /// reads it here.)
    pub fn redirectTaintIsSameOrigin(self: *const Self) !bool {
        const origin: []const u8 = switch (self.origin) {
            .client => return true,
            .origin => |o| o,
        };
        // Hops before this request's first URL already tainted it.
        if (self.redirect_tainted) return false;
        // 1-2. Let lastURL be null, and taint "same-origin".
        var last_url: ?[]const u8 = null;
        // 3. For each url of request's URL list:
        for (self.url_list.items) |url| {
            // 3.1. If lastURL is null, then set lastURL to url and continue.
            const last = last_url orelse {
                last_url = url;
                continue;
            };
            // 3.3. If url's origin is not same origin with lastURL's origin
            //      and request's origin is not same origin with lastURL's
            //      origin, then set taint to "same-site" (or "cross-site").
            if (!try origins.sameOrigin(self.allocator, url, last) and !try origins.sameOrigin(self.allocator, origin, last)) return false;
            // 3.4. Set lastURL to url.
            last_url = url;
        }
        return true;
    }

    /// Fetch "byte-serializing a request origin": "null" when request's
    /// redirect-taint is not "same-origin", else request's origin,
    /// serialized. OWNED.
    pub fn serializeOrigin(self: *const Self, allocator: std.mem.Allocator) ![]u8 {
        if (!try self.redirectTaintIsSameOrigin()) return allocator.dupe(u8, "null");
        return switch (self.origin) {
            // No client: nothing to serialize but an opaque origin.
            .client => allocator.dupe(u8, "null"),
            .origin => |o| origins.serializedOriginOf(allocator, o),
        };
    }

    /// Set the request method.
    pub fn setMethod(self: *Self, method: []const u8) !void {
        self.allocator.free(self.method);
        self.method = try self.allocator.dupe(u8, method);
    }

    // === Predicates ===

    /// Is this a subresource request?
    /// Spec: destination is audio, audioworklet, font, image, json, manifest,
    /// paintworklet, script, style, text, track, video, xslt, or empty.
    pub fn isSubresourceRequest(self: *const Self) bool {
        return switch (self.destination) {
            .audio, .audioworklet, .font, .image, .json, .manifest, .paintworklet, .script, .style, .text, .track, .video, .xslt, .empty => true,
            else => false,
        };
    }

    /// Is this a non-subresource request?
    /// Spec: destination is document, embed, frame, iframe, object, report,
    /// serviceworker, sharedworker, or worker.
    pub fn isNonSubresourceRequest(self: *const Self) bool {
        return switch (self.destination) {
            .document, .embed, .frame, .iframe, .object, .report, .serviceworker, .sharedworker, .worker => true,
            else => false,
        };
    }

    /// Is this a navigation request?
    /// Spec: destination is document, embed, frame, iframe, or object.
    pub fn isNavigationRequest(self: *const Self) bool {
        return switch (self.destination) {
            .document, .embed, .frame, .iframe, .object => true,
            else => false,
        };
    }

    /// Is destination script-like?
    pub fn isDestinationScriptLike(self: *const Self) bool {
        return self.destination.isScriptLike();
    }

    // === Clone ===

    /// Make an initialized copy whose remaining owned fields start empty.
    /// Each allocation before the literal unwinds independently; after it,
    /// deinit can release precisely the owned parts copied so far.
    fn cloneShallow(self: *Self) !*Self {
        const partition = if (self.network_partition_key) |key| try self.allocator.dupe(u8, key) else null;
        errdefer if (partition) |key| self.allocator.free(key);
        const blob_storage_key = if (self.blob_storage_key) |key| try self.allocator.dupe(u8, key) else null;
        errdefer if (blob_storage_key) |key| self.allocator.free(key);
        const method = try self.allocator.dupe(u8, self.method);
        errdefer self.allocator.free(method);
        var cloned_headers = try self.header_list.clone(self.allocator);
        errdefer cloned_headers.deinit();
        const new_request = try self.allocator.create(Self);

        // Copy all fields
        new_request.* = .{
            .allocator = self.allocator,
            .method = method,
            .header_list = cloned_headers,
            .body = null, // Handle body separately
            .client = self.client,
            .prohibits_mixed_security_contexts = self.prohibits_mixed_security_contexts,
            .client_has_cross_site_ancestor = self.client_has_cross_site_ancestor,
            .urgent_start = self.urgent_start,
            .local_file_access = self.local_file_access,
            .reserved_client = self.reserved_client,
            .replaces_client_id = self.replaces_client_id,
            .traversable_for_user_prompts = self.traversable_for_user_prompts,
            .user_agent_client = self.user_agent_client,
            .accept_by_fetch = self.accept_by_fetch,
            .accept_language_by_fetch = self.accept_language_by_fetch,
            .keepalive = self.keepalive,
            .initiator_type = self.initiator_type,
            .service_workers_mode = self.service_workers_mode,
            .initiator = self.initiator,
            .no_cors_media_request_state = self.no_cors_media_request_state,
            .no_cors_javascript_fallback_encoding = self.no_cors_javascript_fallback_encoding,
            .destination = self.destination,
            .priority = self.priority,
            .internal_priority = self.internal_priority,
            // Copied below when it is owned.
            .origin = if (self.origin_owned) .client else self.origin,
            .origin_nonce = self.origin_nonce,
            .top_level_navigation_initiator_origin = self.top_level_navigation_initiator_origin,
            .network_partition_key = partition,
            .cookie_jar = self.cookie_jar,
            .blob_url_store = self.blob_url_store,
            .blob_url_entry = if (self.blob_url_entry) |entry| entry.retain() else null,
            .blob_url_captured = self.blob_url_captured,
            .blob_storage_key = blob_storage_key,
            .blob_top_level_self_fetch = self.blob_top_level_self_fetch,
            .network = self.network,
            .csp_violation_reporter = self.csp_violation_reporter,
            .timing_reporter = self.timing_reporter,
            .service_worker = self.service_worker,
            .document_resources = self.document_resources,
            .link_preload = self.link_preload,
            .is_favicon = self.is_favicon,
            .speculative_preload = self.speculative_preload,
            .integrity_violation_reporter = self.integrity_violation_reporter,
            .coep_violation_reporter = self.coep_violation_reporter,
            // Cloned below: each request owns its own.
            .policy_container = .client,
            // Copied below when it is an owned URL.
            .referrer = if (self.referrer == .url) .client else self.referrer,
            .referrer_policy = self.referrer_policy,
            .mode = self.mode,
            .use_cors_preflight = self.use_cors_preflight,
            .credentials_mode = self.credentials_mode,
            .use_url_credentials = self.use_url_credentials,
            .cache_mode = self.cache_mode,
            .redirect_mode = self.redirect_mode,
            // Copied below: deinit frees a non-empty one.
            .integrity_metadata = "",
            // Copied below when it is owned.
            .cryptographic_nonce_metadata = if (self.cryptographic_nonce_owned) "" else self.cryptographic_nonce_metadata,
            .parser_metadata = self.parser_metadata,
            .reload_navigation = self.reload_navigation,
            .history_navigation = self.history_navigation,
            .form_submission = self.form_submission,
            .user_activation = self.user_activation,
            .render_blocking = self.render_blocking,
            .local_urls_only = self.local_urls_only,
            .unsafe_request = self.unsafe_request,
            .url_list = .empty,
            .redirect_count = self.redirect_count,
            .response_tainting = self.response_tainting,
            .prevent_no_cache_cache_control_header_modification = self.prevent_no_cache_cache_control_header_modification,
            .done = self.done,
            .timing_allow_failed = self.timing_allow_failed,
            .request_id = self.request_id,
            .navigation_id = self.navigation_id,
            .redirect_tainted = self.redirect_tainted,
            .dropped_urls_site = self.dropped_urls_site,
            .main_frame_navigation = self.main_frame_navigation,
        };
        return new_request;
    }

    /// Clone a request.
    /// Spec: https://fetch.spec.whatwg.org/#concept-request-clone
    ///
    /// 1. Let newRequest be a copy of request, except for its body.
    /// 2. If request's body is non-null, set newRequest's body to the result
    ///    of cloning request's body.
    /// 3. Return newRequest.
    pub fn clone(self: *Self) !*Self {
        const new_request = try self.cloneShallow();
        errdefer new_request.deinit();

        // The referrer, when it is a URL, is owned per request.
        if (self.referrer == .url) try new_request.setReferrerUrl(self.referrer.url);
        // So is an origin set through `setOrigin`.
        if (self.origin_owned and self.origin == .origin) try new_request.setOrigin(self.origin.origin);
        new_request.origin_nonce = self.origin_nonce;
        // And a policy container.
        if (self.policy_container == .container) {
            // Stage the owned union payload before publishing its tag:
            // result-location initialization can expose it before try fails.
            const cloned_container = try self.policy_container.container.clone(self.allocator);
            new_request.policy_container = .{ .container = cloned_container };
        }

        // And the copied user agent override.
        if (self.override_snapshot) |snapshot| new_request.override_snapshot = try snapshot.clone(self.allocator);
        // So is non-empty integrity metadata: `deinit` frees it, and a shared
        // slice was freed twice.
        if (self.cryptographic_nonce_owned) try new_request.setCryptographicNonceMetadata(self.cryptographic_nonce_metadata);
        // And a CSP violation location's URL.
        try new_request.setCspViolationLocation(self.csp_violation_location);
        if (self.integrity_metadata.len > 0) {
            new_request.integrity_metadata = try self.allocator.dupe(u8, self.integrity_metadata);
        }

        // Clone URL list
        for (self.url_list.items) |url| {
            const owned = try self.allocator.dupe(u8, url);
            new_request.url_list.append(self.allocator, owned) catch |err| {
                self.allocator.free(owned);
                return err;
            };
        }

        // Clone body if present
        if (self.body) |b| {
            // Keep the optional body empty until its union payload exists,
            // so the request's errdefer always sees a destructible value.
            const cloned_body: RequestBody = switch (b) {
                .bytes => |bytes| .{ .bytes = bytes },
                .body => |body| .{ .body = try body.clone(self.allocator) },
            };
            new_request.body = cloned_body;
        }

        return new_request;
    }

    // === Range Header ===

    /// Add a Range header to the request.
    /// Spec: https://fetch.spec.whatwg.org/#add-range-header
    ///
    /// Parameters:
    /// - first: start of range (inclusive)
    /// - last: end of range (inclusive), null for open-ended
    pub fn addRangeHeader(self: *Self, first: u64, last: ?u64) !void {
        var buf: [64]u8 = undefined;
        const range_value = if (last) |l|
            try std.fmt.bufPrint(&buf, "bytes={d}-{d}", .{ first, l })
        else
            try std.fmt.bufPrint(&buf, "bytes={d}-", .{first});

        try self.header_list.append("Range", range_value);
    }
};

// =============================================================================
// Tests
// =============================================================================

test "InternalRequest.init creates request with URL" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com/path");
    defer request.deinit();

    try std.testing.expectEqualStrings("GET", request.method);
    try std.testing.expectEqualStrings("https://example.com/path", request.getUrl());
    try std.testing.expectEqualStrings("https://example.com/path", request.currentUrl());
    try std.testing.expectEqual(@as(usize, 1), request.url_list.items.len);
}

test "InternalRequest default values" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    try std.testing.expectEqual(RequestMode.no_cors, request.mode);
    try std.testing.expectEqual(CredentialsMode.same_origin, request.credentials_mode);
    try std.testing.expectEqual(CacheMode.default, request.cache_mode);
    try std.testing.expectEqual(RedirectMode.follow, request.redirect_mode);
    try std.testing.expectEqual(ServiceWorkersMode.all, request.service_workers_mode);
    try std.testing.expectEqual(Destination.empty, request.destination);
    try std.testing.expectEqual(false, request.keepalive);
    try std.testing.expectEqual(false, request.done);
    try std.testing.expectEqual(@as(u32, 0), request.redirect_count);
}

test "InternalRequest.setMethod" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    try request.setMethod("POST");
    try std.testing.expectEqualStrings("POST", request.method);
}

test "InternalRequest.addUrl for redirects" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com/original");
    defer request.deinit();

    try request.addUrl("https://example.com/redirected");

    try std.testing.expectEqual(@as(usize, 2), request.url_list.items.len);
    try std.testing.expectEqualStrings("https://example.com/original", request.getUrl());
    try std.testing.expectEqualStrings("https://example.com/redirected", request.currentUrl());
}

test "InternalRequest.isSubresourceRequest" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    // Empty destination is subresource
    try std.testing.expect(request.isSubresourceRequest());

    request.destination = .script;
    try std.testing.expect(request.isSubresourceRequest());

    request.destination = .document;
    try std.testing.expect(!request.isSubresourceRequest());
}

test "InternalRequest.isNavigationRequest" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    try std.testing.expect(!request.isNavigationRequest());

    request.destination = .document;
    try std.testing.expect(request.isNavigationRequest());

    request.destination = .iframe;
    try std.testing.expect(request.isNavigationRequest());

    request.destination = .worker;
    try std.testing.expect(!request.isNavigationRequest());
}

test "InternalRequest.isDestinationScriptLike" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    try std.testing.expect(!request.isDestinationScriptLike());

    request.destination = .script;
    try std.testing.expect(request.isDestinationScriptLike());

    request.destination = .worker;
    try std.testing.expect(request.isDestinationScriptLike());

    request.destination = .image;
    try std.testing.expect(!request.isDestinationScriptLike());
}

test "InternalRequest.clone" {
    const allocator = std.testing.allocator;

    const original = try InternalRequest.init(allocator, "https://example.com");
    defer original.deinit();

    try original.setMethod("POST");
    original.mode = .cors;
    original.credentials_mode = .include;
    try original.header_list.append("Content-Type", "application/json");

    const cloned = try original.clone();
    defer cloned.deinit();

    try std.testing.expectEqualStrings("POST", cloned.method);
    try std.testing.expectEqualStrings("https://example.com", cloned.getUrl());
    try std.testing.expectEqual(RequestMode.cors, cloned.mode);
    try std.testing.expectEqual(CredentialsMode.include, cloned.credentials_mode);
    try std.testing.expect(cloned.header_list.contains("Content-Type"));
}

test "InternalRequest owns a URL referrer - set, clone and deinit do not share it" {
    const allocator = std.testing.allocator;

    const original = try InternalRequest.init(allocator, "https://example.com/");
    defer original.deinit();

    // The Request constructor's `init.referrer` is a WebIDL argument the
    // binding layer frees when the constructor returns.
    const argument = try allocator.dupe(u8, "https://example.com/from");
    try original.setReferrerUrl(argument);
    allocator.free(argument);
    try std.testing.expectEqualStrings("https://example.com/from", original.referrer.url);

    // Replacing it frees the previous copy.
    try original.setReferrerUrl("https://example.com/again");

    const cloned = try original.clone();
    defer cloned.deinit();
    try std.testing.expectEqualStrings("https://example.com/again", cloned.referrer.url);
    try std.testing.expect(cloned.referrer.url.ptr != original.referrer.url.ptr);
}

test "InternalRequest.addRangeHeader" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    try request.addRangeHeader(0, 499);
    const range = try request.header_list.get(allocator, "Range");
    defer if (range) |r| allocator.free(r);
    try std.testing.expectEqualStrings("bytes=0-499", range.?);
}

test "InternalRequest.addRangeHeader open-ended" {
    const allocator = std.testing.allocator;

    const request = try InternalRequest.init(allocator, "https://example.com");
    defer request.deinit();

    try request.addRangeHeader(500, null);
    const range = try request.header_list.get(allocator, "Range");
    defer if (range) |r| allocator.free(r);
    try std.testing.expectEqualStrings("bytes=500-", range.?);
}

test "Destination.isScriptLike" {
    try std.testing.expect(Destination.script.isScriptLike());
    try std.testing.expect(Destination.worker.isScriptLike());
    try std.testing.expect(Destination.serviceworker.isScriptLike());
    try std.testing.expect(!Destination.image.isScriptLike());
    try std.testing.expect(!Destination.document.isScriptLike());
}

test "a request's origin: owned when set, copied by clone, compared with its current URL" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "http://a.test:8000/x");
    defer request.deinit();
    try std.testing.expect(try request.currentUrlIsSameOrigin()); // "client"
    try request.setOrigin("http://a.test:8000");
    try std.testing.expect(try request.currentUrlIsSameOrigin());
    try request.setOrigin("http://b.test:8000");
    try std.testing.expect(!try request.currentUrlIsSameOrigin());
    const cloned = try request.clone();
    defer cloned.deinit();
    try std.testing.expect(cloned.origin.origin.ptr != request.origin.origin.ptr);
    try std.testing.expectEqualStrings("http://b.test:8000", cloned.origin.origin);
}

test "a request origin serializes as null once a redirect went elsewhere" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "http://a.test/start");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    const plain = try request.serializeOrigin(allocator);
    defer allocator.free(plain);
    try std.testing.expectEqualStrings("http://a.test", plain);
    // a.test -> b.test: the request's own origin is a.test, the hop's
    // previous URL - so still same-origin taint.
    try request.addUrl("http://b.test/one");
    const after_one = try request.serializeOrigin(allocator);
    defer allocator.free(after_one);
    try std.testing.expectEqualStrings("http://a.test", after_one);
    // b.test -> c.test: neither the previous URL's origin nor the request's.
    try request.addUrl("http://c.test/two");
    const after_two = try request.serializeOrigin(allocator);
    defer allocator.free(after_two);
    try std.testing.expectEqualStrings("null", after_two);
}

test "a request whose dropped hops redirect-tainted it serializes its origin as null, and its clone does too" {
    const allocator = std.testing.allocator;
    // One URL, the request's origin's: untainted by its own URL list.
    const request = try InternalRequest.init(allocator, "http://a.test/hop");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    try std.testing.expect(try request.redirectTaintIsSameOrigin());
    // The hops before this URL - kept by whoever copied the request down to
    // its current URL - were tainted.
    request.redirect_tainted = true;
    try std.testing.expect(!try request.redirectTaintIsSameOrigin());
    const serialized = try request.serializeOrigin(allocator);
    defer allocator.free(serialized);
    try std.testing.expectEqualStrings("null", serialized);
    const copy = try request.clone();
    defer copy.deinit();
    try std.testing.expect(copy.redirect_tainted);
    try std.testing.expect(!try copy.redirectTaintIsSameOrigin());
}

test "a request's dropped hops' Sec-Fetch-Site relation is copied by clone" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://a.test/hop");
    defer request.deinit();
    try std.testing.expectEqual(SiteRelation.same_origin, request.dropped_urls_site);
    request.dropped_urls_site = .cross_site;
    const copy = try request.clone();
    defer copy.deinit();
    try std.testing.expectEqual(SiteRelation.cross_site, copy.dropped_urls_site);
}

test "a request owns its policy container: set, replaced, cloned, released" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://example.com/a");
    defer request.deinit();
    try std.testing.expectEqual(ReferrerPolicy.empty, request.policyContainerReferrerPolicy());

    request.setPolicyContainer(try PolicyContainer.fromResponse(allocator, "origin"));
    try std.testing.expectEqual(ReferrerPolicy.origin, request.policyContainerReferrerPolicy());
    // A second one replaces the first, which is released.
    request.setPolicyContainer(try PolicyContainer.fromResponse(allocator, "no-referrer"));

    const copy = try request.clone();
    defer copy.deinit();
    request.policy_container.container.referrer_policy = .unsafe_url;
    try std.testing.expectEqual(ReferrerPolicy.no_referrer, copy.policyContainerReferrerPolicy());
}

test "a request owns a nonce and integrity metadata set through their setters" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://example.com/s.js");
    defer request.deinit();
    try request.setCryptographicNonceMetadata("abc");
    try request.setCryptographicNonceMetadata("def");
    try request.setIntegrityMetadata("sha256-x");
    const copy = try request.clone();
    defer copy.deinit();
    try std.testing.expectEqualStrings("def", copy.cryptographic_nonce_metadata);
    try std.testing.expect(copy.cryptographic_nonce_metadata.ptr != request.cryptographic_nonce_metadata.ptr);
    try std.testing.expectEqualStrings("sha256-x", copy.integrity_metadata);
}

test "a request owns the user agent override it copied: set, replaced, cloned, released" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://example.com/page.html");
    defer request.deinit();
    // Nothing overridden: nothing copied.
    try request.setOverrideSnapshot(null, null, &.{});
    try std.testing.expect(request.override_snapshot == null);

    var name = "X-Test".*;
    var value = "one".*;
    try request.setOverrideSnapshot("Probe/1", "fr", &.{.{ .name = &name, .value = &value }});
    // A second one replaces the first, which is released.
    try request.setOverrideSnapshot("Probe/2", null, &.{.{ .name = &name, .value = &value }});
    // The copy is the request's: the caller's strings may change.
    value[0] = 'O';
    const snapshot = request.override_snapshot.?;
    try std.testing.expectEqualStrings("Probe/2", snapshot.user_agent.?);
    try std.testing.expect(snapshot.accept_language == null);
    try std.testing.expectEqualStrings("one", snapshot.extra_headers[0].value);

    // A redirect's or a service worker's clone takes its own copy.
    const copy = try request.clone();
    defer copy.deinit();
    try std.testing.expect(copy.override_snapshot.? != snapshot);
    try std.testing.expectEqualStrings("X-Test", copy.override_snapshot.?.extra_headers[0].name);
    try request.setOverrideSnapshot(null, null, &.{});
    try std.testing.expect(request.override_snapshot == null);
    try std.testing.expectEqualStrings("Probe/2", copy.override_snapshot.?.user_agent.?);
}

fn overrideSnapshotUnderAllocationFailure(allocator: Allocator) !void {
    const request = try InternalRequest.init(allocator, "https://example.com/page.html");
    defer request.deinit();
    try request.setOverrideSnapshot("Probe/1", "fr", &.{ .{ .name = "X-A", .value = "a" }, .{ .name = "X-B", .value = "b" } });
    const copy = try request.clone();
    copy.deinit();
}

test "copying a user agent override with no memory leaks nothing" {
    try std.testing.checkAllAllocationFailures(std.testing.allocator, overrideSnapshotUnderAllocationFailure, .{});
}

/// A test matcher: matches a URL containing its text. Counts its live
/// copies, so a snapshot's clone and destroy show.
const ContainsMatcher = struct {
    needle: []const u8,
    live: *usize,

    const vtable: UrlMatcher.VTable = .{ .matches = matches, .clone = clone, .destroy = destroy };

    fn make(allocator: Allocator, needle: []const u8, live: *usize) !UrlMatcher {
        const self = try allocator.create(ContainsMatcher);
        self.* = .{ .needle = needle, .live = live };
        live.* += 1;
        return .{ .ptr = self, .vtable = &vtable };
    }
    fn matches(ptr: *anyopaque, _: Allocator, url: []const u8) Allocator.Error!bool {
        const self: *ContainsMatcher = @ptrCast(@alignCast(ptr));
        return std.mem.indexOf(u8, url, self.needle) != null;
    }
    fn clone(ptr: *anyopaque, allocator: Allocator) Allocator.Error!UrlMatcher {
        const self: *ContainsMatcher = @ptrCast(@alignCast(ptr));
        return make(allocator, self.needle, self.live);
    }
    fn destroy(ptr: *anyopaque, allocator: Allocator) void {
        const self: *ContainsMatcher = @ptrCast(@alignCast(ptr));
        self.live.* -= 1;
        allocator.destroy(self);
    }
};

test "network rules: the first match wins, an empty pattern matches all, and a snapshot owns its matchers' copies" {
    const allocator = std.testing.allocator;
    var live: usize = 0;
    const api = try ContainsMatcher.make(allocator, "/api/", &live);
    defer api.destroy(allocator);
    const rules = [_]NetworkRule{
        .{ .url_pattern = "*://*/api/*", .matcher = api, .conditions = .{ .offline = true } },
        .{ .url_pattern = "", .conditions = .{ .latency_ms = 200, .download_bps = 50000 } },
    };
    try std.testing.expect((try resolveNetworkConditions(allocator, &rules, "http://a.test/api/x")).offline);
    try std.testing.expectEqual(@as(u32, 200), (try resolveNetworkConditions(allocator, &rules, "http://a.test/other")).latency_ms);

    const req = try InternalRequest.init(allocator, "http://a.test/api/x");
    defer req.deinit();
    try req.setOverrideSnapshotWithNetwork(null, null, &.{}, &rules);
    try std.testing.expect(req.override_snapshot != null);
    try std.testing.expectEqual(@as(usize, 2), live);
    const cloned = try req.clone();
    try std.testing.expectEqual(@as(usize, 3), live);
    try std.testing.expectEqual(@as(usize, 2), cloned.override_snapshot.?.network_rules.len);
    try std.testing.expectEqualStrings("*://*/api/*", cloned.override_snapshot.?.network_rules[0].url_pattern);
    try std.testing.expect(try cloned.override_snapshot.?.network_rules[0].matches(allocator, "http://b.test/api/y"));
    cloned.deinit();
    try std.testing.expectEqual(@as(usize, 2), live);
}

test "network rules: with none installed, resolving a request's conditions allocates nothing" {
    // The common case - no DevTools emulation - pays no URL parse and no
    // allocation per request (main's condition, 2:25 AM ET 2026-12-02).
    try std.testing.expectEqual(NetworkConditions{}, try resolveNetworkConditions(std.testing.failing_allocator, &.{}, "http://a.test/x"));
    // Nor does an empty pattern, which matches without a matcher.
    const all = [_]NetworkRule{.{ .conditions = .{ .offline = true } }};
    try std.testing.expect((try resolveNetworkConditions(std.testing.failing_allocator, &all, "http://a.test/x")).offline);
}
