//! The fetch algorithm as a job that can wait for the network.
//!
//! Fetch's algorithms call one another - fetch, main fetch, HTTP fetch,
//! HTTP-network-or-cache fetch, HTTP-network fetch, and for a redirect
//! HTTP-redirect fetch and main fetch again - and only HTTP-network fetch ever
//! waits, for the network to answer. Written as nested calls, that wait can
//! only be a blocking one. So the algorithms are written in halves around it
//! (`mainFetchStart`/`mainFetchFinish`, `httpNetworkOrCacheFetchStart`,
//! `httpNetworkFetchFinish`, `httpFetchFinish`, `httpRedirectFetchStart`/
//! `httpRedirectFetchFinish`), and this job is the call stack between them: it
//! runs the algorithms until they need the network, says so, and carries on
//! from the network's answer.
//!
//! Who answers is the caller's business. `fetch()` in `fetch.zig` performs
//! each request at once, blocking - navigation and synchronous XHR need that.
//! `AsyncFetch` in `async_fetch.zig` hands it to the network scheduler and
//! resumes the job from the event loop. Both run this job, so there is one
//! fetch algorithm whichever way the network is waited for.

const std = @import("std");
const platform = @import("platform");
const Allocator = std.mem.Allocator;
const internal_response = @import("../internal/response.zig");
const InternalResponse = internal_response.InternalResponse;
const internal_request = @import("../internal/request.zig");
const InternalRequest = internal_request.InternalRequest;
const fetch_params_mod = @import("../internal/fetch_params.zig");
const FetchParams = fetch_params_mod.FetchParams;
const FetchController = @import("../internal/fetch_controller.zig").FetchController;
const FetchTimingInfo = @import("../internal/fetch_timing.zig").FetchTimingInfo;
const ServiceWorkerTimingInfo = @import("../internal/fetch_timing.zig").ServiceWorkerTimingInfo;
const network = @import("../network/root.zig");
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const BodyPipe = @import("../internal/body_pipe.zig").BodyPipe;
const Body = @import("../internal/body.zig").Body;
const main_fetch = @import("main_fetch.zig");
const http_fetch = @import("http_fetch.zig");
const orb = @import("orb.zig");
const scheme_fetch = @import("scheme_fetch.zig");
const service_worker_fetch = @import("../internal/service_worker_fetch.zig");
const document_resources = @import("../internal/document_resources.zig");
const cache_transaction = @import("../cache/transaction.zig");
const origins = @import("../internal/origins.zig");
const load_priority = @import("../internal/load_priority.zig");

/// Error types for fetch.
pub const FetchError = error{
    OutOfMemory,
    NetworkError,
    AbortError,
};

/// Fetch result containing the response and timing info.
pub const FetchResult = struct {
    response: *InternalResponse,
    timing_info: FetchTimingInfo,
    /// The request's referrer as main fetch left it - step 9's "determine
    /// request's referrer", redone for each redirect - when it is a URL;
    /// null for "no-referrer" (or "client", which main fetch never leaves).
    /// HTML "create and initialize a Document object" step 14 sets a
    /// navigation's new document's referrer from it. Owned, by the
    /// response's allocator; null unless FetchOptions.report_referrer.
    referrer: ?[]u8 = null,

    pub fn deinit(self: *FetchResult) void {
        if (self.referrer) |r| self.response.allocator.free(r);
        self.referrer = null;
        self.response.deinit();
        self.timing_info.deinit();
    }
};

/// Callback type for process response.
pub const ProcessResponseCallback = *const fn (response: *InternalResponse) void;

/// Options for the fetch operation.
pub const FetchOptions = struct {
    /// Process response callback
    process_response: ?ProcessResponseCallback = null,
    /// Use CORS mode
    use_cors: bool = false,
    /// Cross-origin isolated capability
    cross_origin_isolated_capability: bool = false,
    /// Hand the request's final referrer back in FetchResult.referrer. Only
    /// a caller that frees its result with FetchResult.deinit asks: the
    /// others take the response and timing info apart and would leak it.
    report_referrer: bool = false,
    /// The client processes the next manual redirect of a navigate request
    /// itself - HTML's navigation ("create navigation params by fetching"
    /// step 21): HTTP fetch step 6 "manual" hands it the redirect response and
    /// keeps the next manual redirect steps. Any other client of a navigate
    /// request with redirect mode "manual" - a navigation preload's - gets
    /// an opaque-redirect filtered response, which is what browsers hand a
    /// preload (navigation-preload/redirect.https.html).
    follows_manual_redirects: bool = false,
    /// A blocking fetch on a worker's thread (a service worker's
    /// importScripts): its agent's own observer slot (AgentFetches.observer,
    /// BORROWED for the fetch), which the job asks first - as AsyncFetch's
    /// jobs do - so the worker's DevTools sessions hear of the request and
    /// may hold it (devtools worker_fetch_observer.zig; lane cdpworker1
    /// F3c2a). Null: the Browser's observer alone, on its own thread.
    agent_observer: ?*const ?network.observer.Observer = null,
    /// The agent's engine's ParseText(sourceText, Script), for HTTP fetch
    /// step 4.4's opaque-response-safelist check (orb.zig): a blocking
    /// fetch's agent's (a worker's importScripts). Null: none - the check's
    /// fallback.
    script_parser: ?orb.ScriptParser = null,
};

pub const FetchJob = struct {
    allocator: Allocator,
    request: *InternalRequest,
    /// Whether `destroy` frees `request`. A blocking fetch borrows its
    /// caller's; one that outlives the call that started it owns its own.
    owns_request: bool,
    options: FetchOptions,
    timing_info: FetchTimingInfo,
    controller: *FetchController,
    params: *FetchParams,
    /// How many recursive main fetches deep the algorithm is: 0 is fetch's
    /// own main fetch, and each redirect followed is one more.
    depth: u32 = 0,
    /// The request HTTP-network fetch is waiting on the network for, and when
    /// it was handed over.
    network_request: ?NetworkRequest = null,
    network_start_time: f64 = 0,
    /// The Browser's fetch observer heard this fetch begin, and heard it end
    /// (loading_finished or loading_failed): a job destroyed between the two
    /// was canceled, and says so.
    /// Its agent's own observer slot (AgentFetches.observer), asked before
    /// the Browser's: a worker's fetches report to the worker's DevTools
    /// sessions. AsyncFetch sets it; a blocking fetch has it when its caller
    /// named one (FetchOptions.agent_observer).
    agent_observer: ?*const ?network.observer.Observer = null,
    observed_start: bool = false,
    observed_end: bool = false,
    /// The observer heard the response handed over (response_received) with
    /// its body still arriving: the driver reports that body's end
    /// (`observeBodyEnd`) whoever holds the response by then - a streamed
    /// response is the client's once handed over (`takeResult`), so the job
    /// no longer has it when its body ends.
    observed_handover: bool = false,
    /// The driver reported body bytes to the observer (`observeData`): a
    /// body whole at its handover is not reported again.
    observed_data: bool = false,
    /// Whether `network_request` is a CORS-preflight fetch's: its answer
    /// decides whether the request itself goes out.
    network_request_is_preflight: bool = false,
    /// Whether `network_request` is HTTP-network-or-cache fetch's own retry
    /// of the request it sent - with credentials (steps 15.4, 16.5) or on a
    /// new connection (17.2): the same request to its observer, which held
    /// it once already (Chrome's net stack restarts such a transaction
    /// under the URLLoader the interceptor sees once).
    network_request_is_retry: bool = false,
    /// The next HTTP-network-or-cache fetch run is such a retry.
    retrying: bool = false,
    /// Whether the current network request was already sent again after its
    /// connection closed with no response (`retryEmptyResponse`: once).
    empty_response_retried: bool = false,
    /// How many times the network sent the request of the last `.network`
    /// step - its driver's word (`noteRequestsSent`), read and cleared by
    /// `resumeNetwork`: more than one when libcurl itself resent a reused
    /// connection's request that received nothing, which is the one retry
    /// (`retryEmptyResponse`). 0: not told (an observer's answer, a request
    /// never sent).
    network_requests_sent: u32 = 0,
    /// HTTP-network-or-cache fetch's use of the HTTP cache while the network
    /// answers `network_request` (steps 11.3-11.5 run on the answer).
    cache_transaction: ?cache_transaction.Transaction = null,
    /// The driver can wait for a response of the request's cache key that
    /// another fetch is bringing (the `.http_cache` step; GitHub #570):
    /// AsyncFetch's can, asking every turn of its loop. The blocking driver
    /// (fetch.zig: a synchronous XHR, a worker's script) cannot - the
    /// response may be its own thread's to bring - and so never waits.
    can_wait_for_http_cache: bool = false,
    /// The `.http_cache` step's record (the job's reference), until it
    /// settles or a bound passes (`httpCacheReady`).
    cache_wait: ?*cache_transaction.InFlight = null,
    /// When the job began to wait, on the driver's clock (ms): the bound in
    /// all (`InFlight.wait_ms`) runs from the first wait of the job's, across
    /// any record it waits on next.
    cache_wait_since_ms: ?i64 = null,
    /// The record's progress when the job last saw it change, and when: the
    /// body's bound (`InFlight.stall_ms`) runs from there.
    cache_wait_progress: u32 = 0,
    cache_wait_progress_ms: ?i64 = null,
    /// A bound passed: the job asks the network from here, waiting no more.
    cache_wait_given_up: bool = false,
    /// The agent's engine's ParseText(sourceText, Script), for HTTP fetch
    /// step 4.4's opaque-response-safelist check (orb.ScriptParser):
    /// AsyncFetch gives its AgentFetches' (AgentFetches.script_parser), a
    /// blocking fetch its caller's (FetchOptions.script_parser). Null: none,
    /// the check's fallback.
    script_parser: ?orb.ScriptParser = null,
    /// HTTP fetch step 4.4's response, while the opaque-response-safelist
    /// check waits for its body still arriving (the `.opaque_response`
    /// step), and what it waits for: `.first_bytes` or `.whole_body`. OWNED.
    orb_response: ?*InternalResponse = null,
    orb_need: orb.Next = .first_bytes,
    /// The first bytes' answer, when the bytes so far settled every
    /// signature before orb.first_bytes_limit of them came
    /// (orb.checkFirstBytesPrefix), and how many bytes that check last saw.
    orb_prefix_answer: ?orb.Next = null,
    orb_prefix_seen: usize = 0,
    /// The check's step 15 (orb.WholeBody): the body taken from the
    /// response's pipe as it arrives, so the transfer never waits on a
    /// reader that does not read (body_pipe.zig's high-water mark), decoded
    /// and parsed as it comes; past orb.whole_body_cap, blocked unread.
    orb_whole: ?orb.WholeBody = null,
    /// The check ran out of memory while the driver asked: its resume says so.
    orb_out_of_memory: bool = false,
    /// The HTTP cache's store of the response step 4.4 decides about, held
    /// until its answer (cache/transaction.zig `AfterNetwork.hold`; [ruling
    /// orb1-3]): committed when the check let it through, dropped when it
    /// blocked it or the job went first.
    held_store: ?cache_transaction.Transaction = null,
    /// Set once the job is `.done`.
    response: ?*InternalResponse = null,
    /// Main fetch step 23's response, owned until its full body is checked.
    pending_response: ?*InternalResponse = null,
    is_authentication_fetch: bool = false,
    /// HTTP-network-or-cache fetch's isNewConnectionFetch for the run in
    /// progress: true once a 421 sent it again on a new connection (step 17).
    is_new_connection_fetch: bool = false,
    authentication_realm: ?[]u8 = null,
    /// A challenge whose prompt is asked (the `.auth` step) until
    /// `resumeAuth` - its response and realm, and the challenger's origin
    /// the step names. OWNED.
    pending_prompt: ?http_fetch.Prompt = null,
    prompt_origin: ?[]u8 = null,
    /// What a prompt answered (Fetch.continueWithAuth ProvideCredentials):
    /// the authentication fetch's credentials, and step 16.4's
    /// proxy-authentication entry. OWNED.
    prompted: ?OwnedCredentials = null,
    proxy_credentials: ?OwnedCredentials = null,
    /// The answer to the next prompt, given before Fetch reached it: the
    /// driver asked as the challenge arrived (`promptFor`,
    /// `answerPromptEarly`), and the prompt takes it at once. OWNED.
    early_answer: ?EarlyAnswer = null,
    /// HTTP fetch step 3's call to a service worker, while its answer is
    /// awaited (the job's reference), with step 3.3's serviceWorkerStartTime
    /// and whether step 4 would make a CORS-preflight request.
    service_worker_call: ?*service_worker_fetch.Call = null,
    service_worker_start_time: f64 = 0,
    service_worker_preflight: bool = false,
    /// Handle Fetch 13.3.4: the call races the network ("race-network-and-
    /// fetch-handler"). The event loop's driver (AsyncFetch) fetches
    /// `raceRequest()` beside it and resumes with the race's winner as the
    /// service worker's answer. Stated deviation: the blocking driver
    /// (fetch.zig) does not race - it waits for the fetch event's answer
    /// alone, as for a "fetch-event" source.
    service_worker_race: bool = false,
    /// HTTP fetch step 4's makeCORSPreflight, while the `.request_body` step
    /// waits for a stream body's bytes (`resumeRequestBody`).
    request_body_preflight: bool = false,
    /// Fetch step 11's preloaded response candidate: the document resource
    /// whose response answers this fetch at main fetch step 12 (the job's
    /// reference), until it is served. Its makeCORSPreflight, should the
    /// blocking driver give up on it (`abandonDocumentResource`).
    document_entry: ?*document_resources.Entry = null,
    document_preflight: bool = false,
    /// The fetch was answered from its document's resources: it reports no
    /// Resource Timing entry of its own (document_resources.zig).
    served_from_document: bool = false,
    /// The entry this fetch's response fills for its document - a preload's,
    /// or a loaded resource's (the job's reference), until the response is
    /// handed over whole (`keepForDocument`).
    document_registration: ?*document_resources.Entry = null,
    /// The client takes the response with its whole body (AsyncFetch.start):
    /// only such a response is kept for the document.
    keeps_whole_body: bool = false,
    /// The driver can wait for a preloaded response candidate still pending
    /// (the `.document_resource` step): AsyncFetch's can, on the event loop
    /// that brings the candidate's response; the blocking driver (fetch.zig:
    /// a synchronous XHR) cannot, since nothing on its thread runs until it
    /// returns. Fetch step 11 tells the document's route (`Route.consume`).
    /// False unless the driver says it can: a driver that cannot wait is the
    /// answer that never hangs.
    can_wait_for_document_resource: bool = false,
    /// The entry this fetch filled was upgraded to render-blocking before it
    /// was let go (`upgradesRenderBlocking`).
    render_blocking_upgraded: bool = false,
    /// Fetch response handover step 4's report timing steps, waiting for the
    /// end of the body of the response handed over (`handOverTiming`).
    deferred_timing: ?DeferredTiming = null,
    /// The body's sizes, when it ended before the handover that reports it.
    body_sizes: ?BodySizes = null,
    /// When the network read the end of the response now arriving (ms on
    /// the monotonic clock, getCurrentTimeMs's): fetch response handover
    /// step 4.1's unsafeEndTime. Set by the network side (AsyncFetch, from
    /// the Browser's network thread's stamp) and cleared at each transfer's
    /// start; null for a response no transfer brought (the HTTP cache, a
    /// service worker), which is stamped when its end is processed, as
    /// before. Every browser stamps responseEnd where its network reads the
    /// body's end: Chrome 158, Firefox 126 and Safari 27.0.1 all put it 1-3
    /// ms after startTime while a 300 ms busy loop ran (lane netthread1's
    /// probe, 2026-11-30; [ruling netthread1-1] (3)).
    network_end_ms: ?f64 = null,
    /// The fetch controller's next manual redirect steps (HTTP fetch step 6
    /// "manual", a navigation): HTTP-redirect fetch given fetchParams and
    /// the redirect response handed over - `processNextManualRedirect`.
    /// Null when the response handed over is no such redirect.
    next_manual_redirect: ?ManualRedirect = null,

    /// What the next manual redirect steps keep of the redirect response.
    const ManualRedirect = struct {
        /// A copy of the redirect response but its body: what HTTP-redirect
        /// fetch reads (status, headers, URL list). OWNED.
        response: *InternalResponse,
        /// Its location URL given the request's current URL's fragment,
        /// serialized - null for failure. OWNED.
        location: ?[]u8,
    };

    /// What the job needs next.
    pub const Step = union(enum) {
        /// HTTP-network fetch's request, for the network to answer. Hand the
        /// answer to `resumeNetwork`. Borrowed from the job until then.
        network: NetworkStep,
        /// HTTP fetch step 3: a service worker handles the request. Wait for
        /// the call's answer (`take` from the event loop, `wait` blocking),
        /// give a response its body (its relay's), and hand it to
        /// `resumeServiceWorker`. Borrowed from the job until then.
        service_worker: *service_worker_fetch.Call,
        /// Main fetch step 23 needs the whole response body. Resume with
        /// resumeBody once its pipe has ended (finished or failed).
        body,
        /// HTTP fetch step 4.4: the opaque-response-safelist check reads the
        /// response's body still arriving - its first 8096 bytes, or for its
        /// step 15 all of it (orb.zig). Ask `opaqueResponseReady` - which
        /// takes what step 15 reads as it comes - and resume with
        /// `resumeOpaqueResponse` once it is.
        opaque_response,
        /// HTTP fetch step 4 sends a request whose stream body is still
        /// arriving through its pipe (fetch()'s body handed on as it came,
        /// for a service worker that then fell back - or never handled it).
        /// The network layer sends a body of bytes, so they are all read
        /// first, as fetch() reads a stream body it sends straight to the
        /// network: resume with resumeRequestBody once the pipe has ended.
        request_body,
        /// Main fetch step 12: the preloaded response candidate is
        /// "pending" - its document resource's fetch is under way. Resume
        /// with resumeDocumentResource once it is not
        /// (`documentResourceReady`).
        document_resource,
        /// HTTP-network-or-cache fetch step 26: the HTTP cache has no
        /// response to answer with, but one for the request's key is on its
        /// way - another fetch's (fetch/cache/transaction.zig, RFC 9111 4's
        /// collapsed requests). Resume with resumeHttpCache once
        /// `httpCacheReady`. Only a driver that can wait gets it
        /// (`can_wait_for_http_cache`).
        http_cache,
        /// HTTP-network-or-cache fetch prompts the end user for a username
        /// and password (a 401's or a 407's challenge): resume with
        /// `resumeAuth` and the answer - `.default` when nobody answers.
        auth: AuthStep,
        /// Fetch has its response; `takeResult` hands it over.
        done,
    };

    /// Cookies are not the network's business: HTTP-network-or-cache fetch
    /// has put them in `request` already, and HTTP-network fetch stores the
    /// answer's (algorithms/cookies.zig).
    pub const NetworkStep = struct {
        request: *const NetworkRequest,
    };

    /// A username and password a prompt gave, OWNED by the job.
    pub const OwnedCredentials = struct {
        username: []u8,
        password: []u8,

        fn of(allocator: Allocator, username: []const u8, password: []const u8) Allocator.Error!OwnedCredentials {
            const user = try allocator.dupe(u8, username);
            errdefer allocator.free(user);
            return .{ .username = user, .password = try allocator.dupe(u8, password) };
        }

        fn deinit(self: OwnedCredentials, allocator: Allocator) void {
            allocator.free(self.username);
            allocator.free(self.password);
        }

        fn borrowed(self: OwnedCredentials) http_fetch.Credentials {
            return .{ .username = self.username, .password = self.password };
        }
    };

    /// A prompt's answer given early (`answerPromptEarly`), OWNED.
    const EarlyAnswer = union(enum) {
        default,
        cancel,
        provide: OwnedCredentials,

        fn deinit(self: EarlyAnswer, allocator: Allocator) void {
            switch (self) {
                .provide => |c| c.deinit(allocator),
                else => {},
            }
        }

        fn borrowed(self: *const EarlyAnswer) network.observer.AuthAnswer {
            return switch (self.*) {
                .default => .default,
                .cancel => .cancel,
                .provide => |c| .{ .provide = .{ .username = c.username, .password = c.password } },
            };
        }
    };

    /// A challenge a network answer carries that HTTP-network-or-cache
    /// fetch will prompt for (`promptFor`). OWNED.
    pub const OwnedChallenge = struct {
        source: @FieldType(network.observer.AuthChallenge, "source"),
        origin: []u8,
        realm: []u8,

        pub fn challenge(self: *const OwnedChallenge) network.observer.AuthChallenge {
            return .{ .source = self.source, .origin = self.origin, .scheme = "basic", .realm = self.realm };
        }

        pub fn deinit(self: OwnedChallenge, allocator: Allocator) void {
            allocator.free(self.origin);
            allocator.free(self.realm);
        }
    };

    /// HTTP-network-or-cache fetch's prompt (steps 15.3.2, 16.4): ask for
    /// a username and password for `challenge` - a host's handler
    /// (network/observer.zig `intercept_auth`), or nobody - and hand the
    /// answer to `resumeAuth`. Borrowed from the job until then.
    pub const AuthStep = struct {
        challenge: network.observer.AuthChallenge,
    };

    /// A service worker's answer, as `resumeServiceWorker` takes it: a
    /// response's body is attached by the driver (a pipe its relay fills, or
    /// the relay's bytes), so the response is all there is.
    pub const ServiceWorkerAnswer = union(enum) {
        fallback,
        /// The worker's timing, the fetch event having fallen back to the
        /// network (service_worker_fetch.Call.Answer.timing_info).
        timing_info: ServiceWorkerTimingInfo,
        network_error,
        /// Taken.
        response: *InternalResponse,
    };

    /// A job fetching `request`. With `owns_request`, the job frees it.
    pub fn create(allocator: Allocator, request: *InternalRequest, owns_request: bool, options: FetchOptions) FetchError!*FetchJob {
        const self = allocator.create(FetchJob) catch return FetchError.OutOfMemory;
        errdefer allocator.destroy(self);

        // Step 7-8: Create fetch controller and params
        const controller = FetchController.init(allocator) catch return FetchError.OutOfMemory;
        errdefer controller.deinit();

        self.* = .{
            .allocator = allocator,
            .request = request,
            .owns_request = owns_request,
            .options = options,
            // Step 6: Let timingInfo be a new fetch timing info
            .timing_info = FetchTimingInfo.init(allocator),
            .controller = controller,
            .params = undefined,
            .agent_observer = options.agent_observer,
            .script_parser = options.script_parser,
        };
        self.params = FetchParams.init(allocator, request, controller, &self.timing_info) catch {
            self.timing_info.deinit();
            return FetchError.OutOfMemory;
        };
        return self;
    }

    pub fn destroy(self: *FetchJob) void {
        const allocator = self.allocator;
        // A fetch its observer saw begin and never saw end: canceled (its
        // client went, or it was aborted).
        if (self.observed_start and !self.observed_end) {
            self.observed_end = true;
            if (self.observer()) |o| if (o.loading_failed) |failed| failed(o.context, self.request, "net::ERR_ABORTED", true);
        }
        if (self.authentication_realm) |realm| allocator.free(realm);
        if (self.pending_prompt) |prompt| prompt.deinit(allocator);
        if (self.prompt_origin) |origin| allocator.free(origin);
        if (self.prompted) |c| c.deinit(allocator);
        if (self.proxy_credentials) |c| c.deinit(allocator);
        if (self.early_answer) |a| a.deinit(allocator);
        if (self.network_request) |request| http_fetch.freeNetworkRequest(allocator, request);
        if (self.cache_transaction) |*transaction| transaction.deinit();
        // The opaque-response-safelist check never answered: its response
        // is not stored, and its body goes - stopping its transfer.
        self.releaseHeldStore(false);
        if (self.orb_response) |response| response.deinit();
        // Its parse, if one runs, is released (engine.scriptStreamRelease).
        if (self.orb_whole) |*whole| whole.deinit();
        // Waiting for another fetch's response: the hold goes, the writer
        // is untouched.
        if (self.cache_wait) |record| record.release();
        // A service worker still answering: its answer is freed when it comes.
        if (self.service_worker_call) |call| {
            call.abandon();
            call.release();
        }
        if (self.response) |response| response.deinit();
        if (self.pending_response) |response| response.deinit();
        self.dropManualRedirect();
        // A document resource not served, or never filled: its entry is
        // let go - one this fetch was to fill has no response.
        if (self.document_entry) |entry| entry.release();
        if (self.document_registration) |entry| {
            entry.abandon();
            entry.release();
        }
        // A body that never ended: nothing is reported.
        self.dropDeferredTiming();
        self.params.deinit();
        self.controller.deinit();
        self.timing_info.deinit();
        if (self.owns_request) self.request.deinit();
        allocator.destroy(self);
    }

    /// Run fetch until it needs the network or has its response.
    ///
    /// Per Fetch spec §4:
    /// 1. Let request be the request argument
    /// 2. If request's client is non-null and is not a secure context...
    /// 3. Let taskDestination be null
    /// 4. Let crossOriginIsolatedCapability be false
    /// 5. If useParallelQueue is true, set taskDestination to parallel queue
    /// 6. Let timingInfo be a new fetch timing info
    /// 7. Let fetchParams be a new fetch params
    /// 8. Set fetchParams's items
    /// 9. If request's body is a byte sequence, convert to Body
    /// 10. If request's window is "client", set to current global object
    /// 11. If request's origin is "client", set to current origin
    /// 12. If all requests are local, set local-URLs-only
    /// 13. If response is null, main fetch
    /// 14. Return response
    pub fn start(self: *FetchJob) FetchError!Step {
        // Record start time
        self.timing_info.start_time = http_fetch.getCurrentTimeMs();
        // Fetch step 7: resource timing preserves the request's blocking
        // decision, including when the timing info later becomes opaque.
        self.timing_info.render_blocking = self.request.render_blocking;

        // Set options
        self.params.cross_origin_isolated_capability = self.options.cross_origin_isolated_capability;
        if (self.options.process_response) |callback| {
            self.params.process_response = callback;
        }

        // Step 11: a preloaded response candidate from the Window client's
        // document - or, the document keeping nothing that answers it, the
        // entry this fetch fills for the document. Before steps 12 and 14
        // add Accept and Accept-Language, as the spec orders them: step 11's
        // "the unsafe-request flag is not set or request's header list is
        // empty" reads the headers the caller set, so an XMLHttpRequest with
        // no author request headers consumes a preload (GH #395:
        // preload/preload-xhr.html fetched the resource twice).
        self.consumeDocumentResource();

        // Step 12: a request whose header list does not contain `Accept`
        // gets one, before main fetch - and so before a service worker sees
        // the request (fetch-event.https.html "Service Worker headers in the
        // request of a fetch event": Chrome, Firefox and Safari all pass).
        if (!self.request.header_list.contains("Accept")) {
            self.request.header_list.append("Accept", acceptValue(self.request)) catch return FetchError.OutOfMemory;
            self.request.accept_by_fetch = true;
        }

        // TODO(step 13: WebDriver BiDi emulated language).
        // Step 14: supply a default only when the caller supplied none,
        // including an explicitly empty value: "an appropriate header
        // value". A tab's Accept-Language override (a host's emulation,
        // http_fetch.userAgentOverrideOf) stands for the platform's list,
        // with q-values as Chrome gives it (EmulationHandler::ApplyOverrides
        // and InspectorEmulationAgent::PrepareRequest send
        // GenerateAcceptLanguageHeader of the override as given).
        if (!self.request.header_list.contains("Accept-Language")) {
            const value = defaultAcceptLanguage(self.allocator, http_fetch.userAgentOverrideOf(self.request).accept_language) catch return FetchError.OutOfMemory;
            if (value) |v| {
                defer self.allocator.free(v);
                self.request.header_list.append("Accept-Language", v) catch return FetchError.OutOfMemory;
                self.request.accept_language_by_fetch = true;
            }
        }

        // Step 15: "If request's internal priority is null, then use
        // request's priority, initiator, destination, and render-blocking in
        // an implementation-defined manner to set request's internal priority
        // to an implementation-defined object." Chrome 157's model
        // (fetch.internal.load_priority): a table lookup, no allocation - its
        // inputs those four, the initiator type (a beacon, a ping) and HTML's
        // favicon mark. HTML sets it first for a classic script, whose
        // async or defer Blink reads too (script_request.zig).
        if (self.request.internal_priority == null) {
            self.request.internal_priority = load_priority.forRequest(self.request);
        }

        // A tab's DevTools extra headers (CDP Network.setExtraHTTPHeaders;
        // lane mcp1) join each request of its documents here, before main
        // fetch - so before CORS: a non-safelisted one makes a cross-origin
        // request's preflight name it. Chrome's point, reproduced (BSD;
        // algorithm only): Blink's InspectorNetworkAgent::PrepareRequest
        // (third_party/blink/renderer/core/inspector/inspector_network_agent.cc)
        // sets them in the renderer before the network service's CORS
        // loader sees the request, and navigations get them browser-side in
        // NetworkHandler::ApplyOverrides (content/browser/devtools/protocol/
        // network_handler.cc); Chrome 157's record is
        // tests/devtools/mcp1_extra_headers_test.zig. Each replaces a
        // same-name header (SetHeader); a "Referer" one is the request's
        // referrer instead, with policy unsafe-url (Blink: kAlways). A
        // worker's own requests get none: the reader has none for a worker
        // client (Chrome's page session does not reach them).
        for (http_fetch.userAgentOverrideOf(self.request).extra_headers) |header| {
            if (std.ascii.eqlIgnoreCase(header.name, "Referer")) {
                self.request.setReferrerUrl(header.value) catch return FetchError.OutOfMemory;
                self.request.referrer_policy = .unsafe_url;
                continue;
            }
            self.request.header_list.set(header.name, header.value) catch return FetchError.OutOfMemory;
        }

        // The Browser's fetch observer hears the fetch begin (Blink's
        // probe::WillSendRequest), and names it.
        self.observeWillSend();

        // Step 17: main fetch - for every scheme. Its step 12 decides
        // between scheme fetch (data:, about:, blob:, with the tainting and
        // filtering that come with it) and HTTP fetch, and turns any other
        // scheme into a network error; step 20 gives HEAD a null body. A
        // local scheme used to skip it, so a data: response came back
        // unfiltered - type "default", not "basic".
        return self.mainFetch();
    }

    /// The request the last `.network` step asked for, while it waits.
    pub fn pendingNetworkRequest(self: *const FetchJob) ?*const NetworkRequest {
        return if (self.network_request) |*r| r else null;
    }

    /// Change the waiting network request as its observer asked
    /// (Fetch.continueRequest's url, method, headers, postData): what the
    /// network is sent, not what the page sees. The new strings are the
    /// request's own (`owned_values`, freed with it).
    pub fn overrideNetworkRequest(self: *FetchJob, overrides: network.observer.Overrides) Allocator.Error!void {
        const request = &(self.network_request orelse return);
        const allocator = self.allocator;
        var owned: std.ArrayList([]const u8) = .empty;
        defer owned.deinit(allocator);
        errdefer for (owned.items) |v| allocator.free(v);
        if (overrides.url) |url| {
            const copy = try allocator.dupe(u8, url);
            try owned.append(allocator, copy);
            request.url = copy;
        }
        if (overrides.method) |method| {
            const copy = try allocator.dupe(u8, method);
            try owned.append(allocator, copy);
            request.method = copy;
        }
        if (overrides.body) |body| {
            const copy = try allocator.dupe(u8, body);
            try owned.append(allocator, copy);
            request.body = copy;
        }
        var new_headers: ?[]NetworkRequest.Header = null;
        if (overrides.headers) |headers| {
            const list = try allocator.alloc(NetworkRequest.Header, headers.len);
            errdefer allocator.free(list);
            for (headers, 0..) |h, i| {
                const name = try allocator.dupe(u8, h.name);
                try owned.append(allocator, name);
                const value = try allocator.dupe(u8, h.value);
                try owned.append(allocator, value);
                list[i] = .{ .name = name, .value = value };
            }
            new_headers = list;
        }
        errdefer if (new_headers) |list| allocator.free(list);
        // A new body, or a new header list: Content-Length is measured again
        // from the body that is sent - HTTP-network-or-cache fetch steps
        // 8.5-8.9 on the request as the network gets it. Chrome computes it
        // where it sends the request (net/http/http_network_transaction.cc
        // BuildRequestHeaders: the upload data stream's size), after DevTools
        // changed the request: a fetch POST of 'abc' continued with postData
        // "hello world" reached the server with `Content-Length: 11`, and
        // requestWillBeSentExtraInfo said 11 (lane netnav2 probe,
        // 2026-11-28, Chrome 157.0.8103.51). A request with no body keeps
        // what step 8.7 gave it.
        if (request.body) |sent| if (overrides.body != null or overrides.headers != null) {
            const base = new_headers orelse request.headers;
            var kept: usize = 0;
            for (base) |h| {
                if (!std.ascii.eqlIgnoreCase(h.name, "Content-Length")) kept += 1;
            }
            const list = try allocator.alloc(NetworkRequest.Header, kept + 1);
            errdefer allocator.free(list);
            const value = try std.fmt.allocPrint(allocator, "{d}", .{sent.len});
            errdefer allocator.free(value);
            try owned.append(allocator, value);
            var i: usize = 0;
            for (base) |h| {
                if (std.ascii.eqlIgnoreCase(h.name, "Content-Length")) continue;
                list[i] = h;
                i += 1;
            }
            list[i] = .{ .name = "Content-Length", .value = value };
            if (new_headers) |old| allocator.free(old);
            new_headers = list;
        };
        // Every new string joins the request's owned values.
        const values = try allocator.alloc([]const u8, request.owned_values.len + owned.items.len);
        @memcpy(values[0..request.owned_values.len], request.owned_values);
        @memcpy(values[request.owned_values.len..], owned.items);
        allocator.free(request.owned_values);
        request.owned_values = values;
        owned.clearRetainingCapacity();
        if (new_headers) |list| {
            allocator.free(request.headers);
            request.headers = list;
        }
    }

    /// The fetch's observer, if any: its agent's own (a worker's DevTools
    /// relay's, AgentFetches.observer), else the Browser's
    /// (network/observer.zig, on the Browser's thread only). Asked again at
    /// every hook call; never kept.
    pub fn observer(self: *const FetchJob) ?*const network.observer.Observer {
        if (self.agent_observer) |slot| if (slot.*) |*o| return o;
        return network.observer.of(self.request);
    }

    fn observeWillSend(self: *FetchJob) void {
        const o = self.observer() orelse return;
        if (self.depth == 0) if (o.bypass_cache) |bypass| {
            if (bypass(o.context, self.request)) self.request.cache_mode = .no_store;
        };
        const will_send = o.will_send_request orelse return;
        const id = will_send(o.context, self.request);
        if (self.request.request_id == 0) self.request.request_id = id;
        self.observed_start = true;
    }

    /// A response handed over: response_received, and loading_finished when
    /// its body is all there already - else the driver reports the body's
    /// end (`observeBodyEnd`). A network error: loading_failed.
    fn observeHandover(self: *FetchJob, response: *const InternalResponse) void {
        const o = self.observer() orelse return;
        if (response.response_type == .@"error") {
            self.observed_end = true;
            if (o.loading_failed) |failed| failed(o.context, self.request, response.net_error.text(), response.aborted);
            return;
        }
        if (o.response_received) |received| received(o.context, self.request, response);
        self.observed_handover = true;
        if (!bodyArriving(response)) {
            // A body whole at its handover (scheme fetch's, the HTTP cache's,
            // the blocking driver's, a fulfilled one): its bytes, unless the
            // driver reported them as they came.
            if (!self.observed_data) if (o.data_received) |data| {
                const internal = response.internal orelse response;
                if (internal.body orelse response.body) |b| if (b.pipe == null and b.getBytes().len > 0) data(o.context, self.request, b.getBytes());
            };
            self.observed_end = true;
            if (o.loading_finished) |finished| finished(o.context, self.request, if (response.body) |b| b.length orelse 0 else 0);
        }
    }

    /// Whether the request the last `.network` step asked for is a
    /// CORS-preflight request's (its observer hears nothing of it: Chrome
    /// reports a preflight as no request of the page's).
    pub fn isPreflight(self: *const FetchJob) bool {
        return self.network_request_is_preflight;
    }

    /// Whether the waiting request is HTTP-network-or-cache fetch's retry
    /// of one it sent already (`network_request_is_retry`).
    pub fn isRetry(self: *const FetchJob) bool {
        return self.network_request_is_retry;
    }

    /// The challenge HTTP-network-or-cache fetch will prompt for when it
    /// reads `head` - the network's answer to the waiting request, asked
    /// as it arrives (http_fetch.wouldPrompt) - so the driver can ask whoever
    /// answers prompts BEFORE anything holds the response: Chrome raises
    /// OnAuthRequired (DevTools' Fetch.authRequired) before the response
    /// reaches its interceptor's response stage. Null: no prompt. OWNED by
    /// the job's allocator.
    pub fn promptFor(self: *FetchJob, head: *const NetworkResponse) Allocator.Error!?OwnedChallenge {
        if (self.network_request_is_preflight) return null;
        const found = (try http_fetch.wouldPrompt(self.allocator, self.params, self.networkOrCacheOptions(), head.status, head.headers)) orelse return null;
        const origin = origins.serializedOriginOf(self.allocator, self.request.currentUrl()) catch |err| {
            self.allocator.free(found.realm);
            return switch (err) {
                error.OutOfMemory => error.OutOfMemory,
                else => null,
            };
        };
        return .{ .source = if (found.source == .proxy) .proxy else .server, .origin = origin, .realm = found.realm };
    }

    /// The answer to the prompt `promptFor` foresaw, given now: the prompt
    /// takes it when Fetch reaches it (no `.auth` step then).
    pub fn answerPromptEarly(self: *FetchJob, answer: network.observer.AuthAnswer) Allocator.Error!void {
        const early: EarlyAnswer = switch (answer) {
            .default => .default,
            .cancel => .cancel,
            .provide => |given| .{ .provide = try OwnedCredentials.of(self.allocator, given.username, given.password) },
        };
        if (self.early_answer) |old| old.deinit(self.allocator);
        self.early_answer = early;
    }

    /// The driver hands the waiting network request to the network now:
    /// its observer hears the headers it goes with (request_sent).
    pub fn observeRequestSent(self: *FetchJob) void {
        if (self.network_request_is_preflight) return;
        // From here a request for the same cache key waits for this one's
        // response (cache Transaction.requestSent) - after a DevTools hold
        // at the request stage, which the driver has asked by now.
        if (self.cache_transaction) |*transaction| transaction.requestSent();
        const request = if (self.network_request) |*r| r else return;
        const o = self.observer() orelse return;
        if (o.request_sent) |sent| sent(o.context, self.request, request);
    }

    /// The network answered the waiting request with `head`, as it came:
    /// its observer hears it (response_head_received).
    pub fn observeResponseHead(self: *FetchJob, head: *const NetworkResponse) void {
        if (self.network_request_is_preflight) return;
        const o = self.observer() orelse return;
        if (o.response_head_received) |received| received(o.context, self.request, head);
    }

    /// More of the response's body, as the driver delivers it (the
    /// network's, a service worker's): its observer hears the bytes
    /// (data_received).
    pub fn observeData(self: *FetchJob, bytes: []const u8) void {
        if (self.network_request_is_preflight or bytes.len == 0) return;
        const o = self.observer() orelse return;
        const received = o.data_received orelse return;
        self.observed_data = true;
        received(o.context, self.request, bytes);
    }

    /// The driver's word that the handed-over response's body ended, with
    /// `encoded_length` bytes as they came over the network, or failed for
    /// `failure` (its reason: DevTools' errorText).
    /// Nothing before the handover: a body main fetch waits for whole (step
    /// 23) is reported at its handover (`observeHandover`), after
    /// response_received, as Chrome orders them.
    pub fn observeBodyEnd(self: *FetchJob, encoded_length: u64, failure: ?internal_response.NetError) void {
        if (self.observed_end or !self.observed_handover) return;
        self.observed_end = true;
        const o = self.observer() orelse return;
        if (failure) |reason| {
            if (o.loading_failed) |f| f(o.context, self.request, reason.text(), false);
        } else if (o.loading_finished) |finished| finished(o.context, self.request, encoded_length);
    }

    /// The driver's word, before it hands the network's answer to
    /// `resumeNetwork`, of how many times the network sent the request
    /// (curl_backend `Transfer.requestsSent`).
    pub fn noteRequestsSent(self: *FetchJob, count: u32) void {
        self.network_requests_sent = count;
    }

    /// Carry on from the network's answer to the request the last `.network`
    /// step asked for.
    pub fn resumeNetwork(self: *FetchJob, result: NetworkError!NetworkResponse) FetchError!Step {
        const allocator = self.allocator;
        const requests_sent = self.network_requests_sent;
        self.network_requests_sent = 0;
        // A proxy that could not be reached: the same request again through
        // the next proxy of its URL's list (fallBackToNextProxy). Otherwise a
        // connection that closed with no response byte: the request once
        // more, on a new connection, when the browsers' majority would
        // (retryEmptyResponse).
        if (result) |_| {} else |err| {
            if (self.fallBackToNextProxy(err) or self.retryEmptyResponse(err, requests_sent)) {
                return .{ .network = .{ .request = &self.network_request.? } };
            }
        }
        const request = self.network_request orelse unreachable; // no request was asked for
        self.network_request = null;
        // Kept until the cache has read its headers (the Vary data).
        defer http_fetch.freeNetworkRequest(allocator, request);
        var transaction = self.cache_transaction;
        self.cache_transaction = null;
        defer if (transaction) |*t| t.deinit();

        var network_response = result catch |err| switch (err) {
            NetworkError.OutOfMemory => return FetchError.OutOfMemory,
            else => return self.transportFailed(err),
        };
        defer network_response.deinit();
        if (self.network_request_is_preflight) return self.corsPreflightAnswered(&network_response);

        const response = http_fetch.httpNetworkFetchFinish(allocator, self.params, &network_response, self.network_start_time, null) catch |err| {
            return self.httpFetchFailed(err);
        };
        return self.httpNetworkOrCacheFetchReturned(try self.cacheAfterNetwork(&transaction, &request, response));
    }

    /// Carry on from the network's answer to the request the last `.network`
    /// step asked for, as soon as its headers are in: `head` is the response
    /// without a body, whose ownership passes in, and `body` the pipe the
    /// body arrives through, which passes in too. The response fetch hands
    /// on reads its body from the pipe - unless it is not the one handed on
    /// (a redirect followed, a network error), when the pipe goes with it
    /// and, with no reader left, stops the transfer.
    pub fn resumeNetworkHead(self: *FetchJob, head: NetworkResponse, body: *BodyPipe) FetchError!Step {
        const allocator = self.allocator;
        const request = self.network_request orelse unreachable; // no request was asked for
        self.network_request = null;
        // Kept until the cache has read its headers (the Vary data).
        defer http_fetch.freeNetworkRequest(allocator, request);
        var transaction = self.cache_transaction;
        self.cache_transaction = null;
        defer if (transaction) |*t| t.deinit();

        var network_response = head;
        defer network_response.deinit();
        if (self.network_request_is_preflight) {
            // A preflight's body is nobody's: letting the pipe go stops it.
            body.release();
            return self.corsPreflightAnswered(&network_response);
        }

        const response = http_fetch.httpNetworkFetchFinish(allocator, self.params, &network_response, self.network_start_time, body) catch |err| {
            return self.httpFetchFailed(err);
        };
        return self.httpNetworkOrCacheFetchReturned(try self.cacheAfterNetwork(&transaction, &request, response));
    }

    /// HTTP-network-or-cache fetch steps 11.3-11.5 for `response`,
    /// forwardResponse to `sent`: invalidation, a 304's stored response, the
    /// store - `response` itself without a transaction. The store of a
    /// response HTTP fetch step 4.4 may block is held for its answer: the
    /// transaction moves to the job (`held_store`), out of `transaction`.
    fn cacheAfterNetwork(self: *FetchJob, transaction: *?cache_transaction.Transaction, sent: *const NetworkRequest, response: *InternalResponse) FetchError!*InternalResponse {
        const t = if (transaction.*) |*t| t else return response;
        const handed = t.afterNetworkWith(self.allocator, self.request, .{ .added = sent.headers }, response, cache_transaction.clockNow(), .{
            .hold = http_fetch.safelistCheckMayApply(self.request),
        }) catch {
            response.deinit();
            return FetchError.OutOfMemory;
        };
        if (t.isHolding()) {
            self.releaseHeldStore(true);
            self.held_store = t.*;
            transaction.* = null;
        }
        return handed;
    }

    /// The held store's answer: published (`keep`) or dropped. Nothing held:
    /// nothing to do.
    fn releaseHeldStore(self: *FetchJob, keep: bool) void {
        var held = self.held_store orelse return;
        self.held_store = null;
        if (keep) held.commit();
        held.deinit();
    }

    /// The result, once the job is `.done`. Called once.
    pub fn takeResult(self: *FetchJob) FetchResult {
        const response = self.response orelse unreachable; // the job is not done
        self.response = null;
        // A redirect of a navigation followed by hand: the fetch goes on, and
        // its timing info with it, to the response that ends it.
        if (self.next_manual_redirect != null) {
            return .{ .response = response, .timing_info = FetchTimingInfo.init(self.allocator) };
        }
        const timing_info = self.timing_info;
        self.timing_info = FetchTimingInfo.init(self.allocator);
        // Out of memory, the referrer is left out (null): the document gets
        // the empty string, as for no referrer.
        const referrer: ?[]u8 = if (!self.options.report_referrer) null else switch (self.request.referrer) {
            .url => |url| response.allocator.dupe(u8, url) catch null,
            .no_referrer, .client => null,
        };
        return .{ .response = response, .timing_info = timing_info, .referrer = referrer };
    }

    /// Whether the response handed over is a navigation's redirect, with
    /// the fetch controller's next manual redirect steps set.
    pub fn hasNextManualRedirect(self: *const FetchJob) bool {
        return self.next_manual_redirect != null;
    }

    /// The location URL of the redirect handed over (HTML "create
    /// navigation params by fetching" step 21.14's locationURL); null when
    /// there is no next manual redirect, or the location is failure.
    pub fn nextManualRedirectUrl(self: *const FetchJob) ?[]const u8 {
        const next = self.next_manual_redirect orelse return null;
        return next.location;
    }

    /// Fetch "process the next manual redirect": the controller's next
    /// manual redirect steps - HTTP-redirect fetch given fetchParams and the
    /// redirect response - and main fetch, one deeper, as far as it can go:
    /// the next hop's request, with every per-request check main fetch makes
    /// (as a redirect that is followed gets), and HTTP fetch step 3 - its
    /// service worker - again.
    pub fn processNextManualRedirect(self: *FetchJob) FetchError!Step {
        const next = self.next_manual_redirect orelse return FetchError.NetworkError;
        self.next_manual_redirect = null;
        if (next.location) |location| self.allocator.free(location);
        // The observer sees the redirect a navigation follows by hand, as
        // one fetch follows itself (redirect_received, then will_send).
        if (self.observer()) |o| if (o.redirect_received) |on_redirect| on_redirect(o.context, self.request, next.response);
        const redirected = http_fetch.httpRedirectFetchStart(self.allocator, self.params, next.response) catch |err| {
            return self.httpFetchFailed(err);
        };
        switch (redirected) {
            // A network error: a location that is failure or not HTTP(S), too
            // many redirects, a body that cannot be sent again.
            .response => |r| return self.mainFetchFetched(r),
            .recursive_main_fetch => {
                self.depth += 1;
                self.observeWillSend();
                return self.mainFetch();
            },
            .manual_redirect => |r| return self.manualRedirect(r),
        }
    }

    /// HTTP fetch step 6 "manual" for a navigation: `response` (taken) is
    /// HTTP fetch's response, and the next manual redirect steps keep a copy
    /// of it. A redirect with no `Location` has no location URL - HTML takes
    /// it as the response that ends the navigation's fetch - so it keeps no
    /// steps either.
    fn manualRedirect(self: *FetchJob, response: *InternalResponse) FetchError!Step {
        const allocator = self.allocator;
        // A client that does not follow them: an opaque-redirect.
        if (!self.options.follows_manual_redirects) {
            response.response_type = .opaqueredirect;
            return self.mainFetchFetched(response);
        }
        const location: ?[]u8 = http_fetch.locationUrl(allocator, response, self.request.currentUrl()) catch |err| switch (err) {
            error.OutOfMemory => {
                response.deinit();
                return FetchError.OutOfMemory;
            },
            error.InvalidLocation => null,
        };
        const has_location = location != null or hasLocationHeader(response);
        if (!has_location) return self.mainFetchFetched(response);
        const kept = manualRedirectCopy(allocator, response) catch {
            if (location) |l| allocator.free(l);
            response.deinit();
            return FetchError.OutOfMemory;
        };
        self.dropManualRedirect();
        self.next_manual_redirect = .{ .response = kept, .location = location };
        return self.mainFetchFetched(response);
    }

    fn hasLocationHeader(response: *const InternalResponse) bool {
        for (response.header_list.iterator()) |header| {
            if (std.ascii.eqlIgnoreCase(header.name, "Location")) return true;
        }
        return false;
    }

    /// What HTTP-redirect fetch reads of a redirect response: its status,
    /// type, headers and URL list - not its body.
    fn manualRedirectCopy(allocator: Allocator, response: *const InternalResponse) Allocator.Error!*InternalResponse {
        const copy = try InternalResponse.init(allocator);
        errdefer copy.deinit();
        copy.response_type = response.response_type;
        copy.status = response.status;
        copy.header_list.deinit();
        copy.header_list = try response.header_list.clone(allocator);
        for (response.url_list.items) |url| try copy.addUrl(url);
        return copy;
    }

    fn dropManualRedirect(self: *FetchJob) void {
        const next = self.next_manual_redirect orelse return;
        self.next_manual_redirect = null;
        next.response.deinit();
        if (next.location) |location| self.allocator.free(location);
    }

    /// Main fetch, at the current depth, as far as it can go.
    fn mainFetch(self: *FetchJob) FetchError!Step {
        const allocator = self.allocator;
        const begun = main_fetch.mainFetchStart(allocator, self.params, self.depth > 0) catch {
            return FetchError.OutOfMemory;
        };
        const make_cors_preflight = switch (begun) {
            .response => |response| return self.mainFetchFetched(response),
            .http_fetch => false,
            .http_fetch_with_cors_preflight => true,
        };
        // Step 12's first statement: the preloaded response candidate, not
        // the network (nor a service worker).
        if (self.document_entry != null) {
            self.document_preflight = make_cors_preflight;
            return self.serveDocumentResource();
        }
        return self.httpFetchStep(make_cors_preflight);
    }

    /// Main fetch step 12's HTTP fetch, from step 3 - a service worker -
    /// then step 4, the network.
    fn httpFetchStep(self: *FetchJob, make_cors_preflight: bool) FetchError!Step {
        // HTTP fetch step 3: a service worker, before any request goes out
        // (a preflight is the network's, step 4.1).
        const handled = http_fetch.handleFetchStart(self.params) catch |err| return self.httpFetchFailed(err);
        if (handled) |started| {
            self.service_worker_call = started.call;
            self.service_worker_start_time = started.start_time;
            self.service_worker_preflight = make_cors_preflight;
            self.service_worker_race = started.race;
            return .{ .service_worker = started.call };
        }
        return self.httpFetchFromNetwork(make_cors_preflight);
    }

    /// Fetch step 11, at the fetch's start, while its client is alive: the
    /// document's preload with this request's preload key - or a resource of
    /// the loading document that answers it - becomes the preloaded
    /// response candidate (`document_entry`). Otherwise a request the
    /// document keeps (a preload's, a loading document's subresource whose
    /// whole body its client reads) gets the entry it fills
    /// (`document_registration`). The route is read here alone.
    fn consumeDocumentResource(self: *FetchJob) void {
        const route = self.request.document_resources orelse return;
        self.request.document_resources = null;
        if (!document_resources.step11Applies(self.request)) return;
        if (route.consume(route.context, self.request, self.can_wait_for_document_resource)) |entry| {
            self.document_entry = entry;
            return;
        }
        if (!self.keeps_whole_body) return;
        self.document_registration = route.register(route.context, self.request);
    }

    /// Main fetch step 12, "preloaded response candidate is non-null":
    /// "wait until it is not pending" (`.document_resource`), then its
    /// response is main fetch's.
    fn serveDocumentResource(self: *FetchJob) FetchError!Step {
        const entry = self.document_entry orelse return self.httpFetchStep(self.document_preflight);
        if (entry.state == .pending) return .document_resource;
        self.document_entry = null;
        defer entry.release();
        // Its fetch went with no response: this one fetches the resource.
        if (entry.state == .abandoned) return self.httpFetchStep(self.document_preflight);
        const response = entry.responseFor(self.allocator) catch return FetchError.OutOfMemory;
        self.served_from_document = true;
        return self.mainFetchFetched(response);
    }

    /// Whether the preloaded response candidate is no longer pending.
    pub fn documentResourceReady(self: *const FetchJob) bool {
        const entry = self.document_entry orelse return true;
        return entry.state != .pending;
    }

    /// Carry on from the `.document_resource` step.
    pub fn resumeDocumentResource(self: *FetchJob) FetchError!Step {
        return self.serveDocumentResource();
    }

    /// The `.document_resource` step, for a driver that cannot wait (the
    /// blocking fetch): the candidate is let go, and the request is fetched.
    /// Fetch step 11 told the route it cannot wait, so a route answers it no
    /// pending candidate (dom.document_resources `consume`); this is the
    /// fallback for one that would.
    pub fn abandonDocumentResource(self: *FetchJob) FetchError!Step {
        if (self.document_entry) |entry| {
            if (entry.state != .pending) return self.serveDocumentResource();
            entry.release();
            self.document_entry = null;
        }
        return self.httpFetchStep(self.document_preflight);
    }

    /// The response handed over, with its whole body (a collected fetch's,
    /// `result`): the entry this fetch fills for its document takes a copy -
    /// HTML "preload" step 11.5 ("set entry's response to response"), or the
    /// document's reuse of what it loaded. A failed fetch fails it.
    pub fn keepForDocument(self: *FetchJob, result: *const (FetchError!FetchResult)) void {
        const entry = self.document_registration orelse return;
        self.document_registration = null;
        self.render_blocking_upgraded = entry.upgrade_render_blocking;
        defer entry.release();
        const fetched = result.* catch return entry.abandon();
        const copy = fetched.response.clone() catch return entry.abandon();
        entry.fulfill(copy);
    }

    /// Whether the request's body is a stream whose bytes are still
    /// arriving through its pipe (`.request_body`).
    pub fn requestBodyArriving(self: *const FetchJob) bool {
        const b = self.request.body orelse return false;
        return switch (b) {
            .bytes => false,
            .body => |body| body.pipe != null,
        };
    }

    /// Carry on from the `.request_body` step: the request body's pipe has
    /// ended. A body that arrived whole is sent as its bytes - still a body
    /// with no source, a stream's, which HTTP-network fetch sends only on
    /// HTTP/2 (step 8.3) - and one that failed is a network error: the
    /// network never gets a body that ended in error. A pipe still open (a
    /// driver that cannot wait, fetch.zig's) is a network error too.
    pub fn resumeRequestBody(self: *FetchJob) FetchError!Step {
        const b = self.request.body orelse return self.httpFetchFromNetwork(self.request_body_preflight);
        const body = switch (b) {
            .bytes => return self.httpFetchFromNetwork(self.request_body_preflight),
            .body => |body| body,
        };
        const pipe = body.pipe orelse return self.httpFetchFromNetwork(self.request_body_preflight);
        if (pipe.state != .closed) {
            body.pipe = null;
            pipe.release();
            return self.mainFetchFetched(try networkError(self.allocator));
        }
        body.settlePipe() catch return FetchError.OutOfMemory;
        // The network takes the bytes whole, but the body keeps the null
        // length a ReadableStream's body has ("extract a body"): settling the
        // pipe recorded the bytes it read as a length, which
        // HTTP-network-or-cache fetch steps 8.5-8.9 sent as Content-Length.
        // Chrome sends a request stream with no length (ruling smalls5-3;
        // curl_backend tells curl not to add one either).
        body.length = null;
        return self.httpFetchFromNetwork(self.request_body_preflight);
    }

    /// HTTP fetch step 3.5.4: "If request's body is non-null, then cancel
    /// request's body with undefined" - the service worker answered, and the
    /// request's own branch of a stream body (the worker read its tee's other
    /// branch, service_worker_fetch.Upload) goes. A byte body has nothing to
    /// cancel.
    fn cancelRequestBody(self: *FetchJob) void {
        const b = self.request.body orelse return;
        const body = switch (b) {
            .bytes => return,
            .body => |body| body,
        };
        const pipe = body.pipe orelse return;
        body.pipe = null;
        pipe.release();
    }

    /// Carry on from a service worker's answer to the `.service_worker`
    /// step: HTTP fetch step 3.5 - or 3.6, a service worker timing info, or
    /// nothing: step 4, the network.
    pub fn resumeServiceWorker(self: *FetchJob, answer: ServiceWorkerAnswer) FetchError!Step {
        const call = self.service_worker_call orelse unreachable; // no service worker was asked
        self.service_worker_call = null;
        self.service_worker_race = false;
        call.release();
        // 3.5.4: a response (a network error is one) ends the request's
        // body; the network (step 4) sends it.
        switch (answer) {
            .fallback, .timing_info => {},
            .network_error, .response => self.cancelRequestBody(),
        }
        switch (answer) {
            .fallback => return self.httpFetchFromNetwork(self.service_worker_preflight),
            .timing_info => |timing| {
                http_fetch.serviceWorkerFallback(self.params, timing, self.service_worker_start_time);
                return self.httpFetchFromNetwork(self.service_worker_preflight);
            },
            .network_error => return self.mainFetchFetched(try networkError(self.allocator)),
            .response => |response| {
                const next = http_fetch.serviceWorkerResponse(self.allocator, self.params, response, self.service_worker_start_time) catch |err| {
                    return self.httpFetchFailed(err);
                };
                switch (next) {
                    .response => |r| return self.mainFetchFetched(r),
                    .recursive_main_fetch => {
                        // HTTP-redirect fetch steps 20-22 for the service
                        // worker's redirect: main fetch again, one deeper.
                        self.depth += 1;
                        return self.mainFetch();
                    },
                    .manual_redirect => |r| return self.manualRedirect(r),
                }
            },
        }
    }

    /// Whether the `.service_worker` step's call races the network (Handle
    /// Fetch 13.3.4).
    pub fn serviceWorkerRaces(self: *const FetchJob) bool {
        return self.service_worker_call != null and self.service_worker_race;
    }

    /// Handle Fetch 13.3.4.5.2's "fetch given request", for the race's
    /// network side: a clone of the request (OWNED by the caller) as it is
    /// now - its URL list, its client's cookie jar and network. Its
    /// service-workers mode is "none": the spec's request would reach Handle
    /// Fetch again, and Chromium's race request bypasses the worker
    /// (ServiceWorkerMainResourceLoader::StartRaceNetworkRequest). It reports
    /// nothing of its own - the raced fetch reports the one Resource Timing
    /// entry - and checks no integrity: the raced fetch's main fetch step 23
    /// does, for whichever answer wins.
    pub fn raceRequest(self: *FetchJob) FetchError!*InternalRequest {
        const copy = self.request.clone() catch return FetchError.OutOfMemory;
        copy.service_workers_mode = .none;
        copy.service_worker = null;
        copy.reserved_client = null;
        copy.initiator_type = null;
        copy.timing_reporter = null;
        if (copy.integrity_metadata.len != 0) {
            copy.allocator.free(copy.integrity_metadata);
            copy.integrity_metadata = "";
        }
        return copy;
    }

    /// HTTP fetch step 4, from the network: a CORS-preflight first when
    /// `make_cors_preflight` asks for one (4.1), then HTTP-network-or-cache
    /// fetch.
    fn httpFetchFromNetwork(self: *FetchJob, make_cors_preflight: bool) FetchError!Step {
        const allocator = self.allocator;
        // A stream body whose bytes are still arriving: wait for them all
        // (`.request_body`).
        if (self.requestBodyArriving()) {
            self.request_body_preflight = make_cors_preflight;
            return .request_body;
        }
        // 4.2. "If request's redirect mode is "follow", then set request's
        // service-workers mode to "none"": redirects from the network are
        // not exposed to a service worker - the recursive main fetch of one
        // goes to the network too.
        if (self.request.redirect_mode == .follow) self.request.service_workers_mode = .none;
        if (!make_cors_preflight) return self.httpNetworkOrCacheFetch();

        // HTTP fetch step 4.1, with makeCORSPreflight: a CORS-preflight fetch
        // first, when the request needs one. Its answer arrives through
        // `resumeNetwork`/`resumeNetworkHead`, which hand it to
        // `corsPreflightAnswered`.
        const needed = http_fetch.corsPreflightNeeded(allocator, self.request) catch return FetchError.OutOfMemory;
        if (!needed) return self.httpNetworkOrCacheFetch();
        const conditions = http_fetch.networkConditionsOf(allocator, self.request) catch return FetchError.OutOfMemory;
        if (conditions.offline) {
            const failed = internal_response.networkErrorWith(allocator, .internet_disconnected) catch return FetchError.OutOfMemory;
            return self.mainFetchFetched(failed);
        }
        const preflight = http_fetch.corsPreflightFetchStart(allocator, self.request) catch |err| {
            return self.httpFetchFailed(err);
        };
        self.network_request = preflight;
        self.network_request_is_preflight = true;
        self.empty_response_retried = false;
        self.network_start_time = http_fetch.getCurrentTimeMs();
        // A CORS-preflight request never carries credentials: its
        // credentials mode is "same-origin" and its tainting "cors".
        return .{ .network = .{ .request = &self.network_request.? } };
    }

    /// CORS-preflight fetch steps 7-8, once the network answered the
    /// preflight: a network error, or on to HTTP fetch step 4.3.
    fn corsPreflightAnswered(self: *FetchJob, network_response: *const NetworkResponse) FetchError!Step {
        self.network_request_is_preflight = false;
        const allowed = http_fetch.corsPreflightFetchFinish(self.allocator, self.request, network_response) catch {
            return FetchError.OutOfMemory;
        };
        if (!allowed) return self.httpFetchFailed(http_fetch.HttpFetchError.CorsError);
        return self.httpNetworkOrCacheFetch();
    }

    /// HTTP fetch step 4.3: HTTP-network-or-cache fetch, as far as it can go.
    /// Main fetch passes HTTP fetch no options.
    /// HTTP-network-or-cache fetch's options for the run in progress.
    fn networkOrCacheOptions(self: *const FetchJob) http_fetch.HttpFetchOptions {
        return .{
            .is_authentication_fetch = self.is_authentication_fetch,
            .authentication_realm = self.authentication_realm,
            .is_new_connection_fetch = self.is_new_connection_fetch,
            .prompted = if (self.prompted) |c| c.borrowed() else null,
            .proxy_credentials = if (self.proxy_credentials) |c| c.borrowed() else null,
            .may_wait_for_cache = self.can_wait_for_http_cache and !self.cache_wait_given_up,
        };
    }

    fn httpNetworkOrCacheFetch(self: *FetchJob) FetchError!Step {
        const allocator = self.allocator;
        const network_start = http_fetch.httpNetworkOrCacheFetchStart(allocator, self.params, self.networkOrCacheOptions()) catch |err| {
            return self.httpFetchFailed(err);
        };
        switch (network_start) {
            .response => |response| {
                // Answered without the network: from the HTTP cache.
                if (response.response_type != .@"error") if (self.observer()) |o| if (o.served_from_cache) |served| served(o.context, self.request);
                return self.httpNetworkOrCacheFetchReturned(response);
            },
            .network => |needed| {
                self.network_request = needed.request;
                self.network_request_is_retry = self.retrying;
                self.retrying = false;
                self.empty_response_retried = false;
                self.cache_transaction = needed.cache;
                self.network_start_time = http_fetch.getCurrentTimeMs();
                return .{ .network = .{ .request = &self.network_request.? } };
            },
            .wait => |record| {
                self.cache_wait = record;
                // A new record's body bound starts from its own progress.
                self.cache_wait_progress_ms = null;
                return .http_cache;
            },
        }
    }

    /// The `.http_cache` step: whether to go on - the response the job
    /// waits for was stored or never will be, or a bound passed: in all
    /// `InFlight.wait_ms` since the job began to wait, or, once its headers
    /// are in, `InFlight.stall_ms` without a byte of its body (a writer
    /// whose own reader stopped reading pauses its transfer). `now_ms` is
    /// the driver's monotonic clock - the bounds' only clock, so a test
    /// drives them with its own numbers. The driver asks once a turn.
    pub fn httpCacheReady(self: *FetchJob, now_ms: i64) bool {
        const record = self.cache_wait orelse return true;
        if (record.isSettled()) return true;
        const since = self.cache_wait_since_ms orelse blk: {
            self.cache_wait_since_ms = now_ms;
            break :blk now_ms;
        };
        if (now_ms - since >= record.wait_ms) return self.giveUpCacheWait();
        if (!record.hasHead()) return false;
        const progress = record.progressCount();
        const seen = self.cache_wait_progress_ms orelse {
            self.cache_wait_progress = progress;
            self.cache_wait_progress_ms = now_ms;
            return false;
        };
        if (progress != self.cache_wait_progress) {
            self.cache_wait_progress = progress;
            self.cache_wait_progress_ms = now_ms;
            return false;
        }
        if (now_ms - seen >= record.stall_ms) return self.giveUpCacheWait();
        return false;
    }

    fn giveUpCacheWait(self: *FetchJob) bool {
        self.cache_wait_given_up = true;
        return true;
    }

    /// Carry on from the `.http_cache` step: HTTP-network-or-cache fetch
    /// again - the cache answers now, or the request goes to the network
    /// (and, given up, waits no more).
    pub fn resumeHttpCache(self: *FetchJob) FetchError!Step {
        if (self.cache_wait) |record| record.release();
        self.cache_wait = null;
        return self.httpNetworkOrCacheFetch();
    }

    /// The `.http_cache` step, for a driver that cannot wait: never given
    /// (`can_wait_for_http_cache` is false), so only a give-up - the
    /// network.
    pub fn abandonHttpCache(self: *FetchJob) FetchError!Step {
        self.cache_wait_given_up = true;
        return self.resumeHttpCache();
    }

    /// HTTP fetch, once HTTP-network-or-cache fetch has returned `response`.
    fn httpNetworkOrCacheFetchReturned(self: *FetchJob, network_response: *InternalResponse) FetchError!Step {
        // The rest of HTTP-network-or-cache fetch (steps 15-17: a 401, a
        // 407, a 421).
        const finished = http_fetch.httpNetworkOrCacheFetchFinish(self.allocator, self.params, self.networkOrCacheOptions(), network_response) catch |err| {
            return self.httpFetchFailed(err);
        };
        return self.networkOrCacheFinished(finished);
    }

    /// Steps 15.3.2-15.4 and 16.4-16.5 with the prompt's answer: the
    /// challenge's response handed on (`.default`, `.cancel`), or the
    /// request sent again with the credentials given (`.provide`: an
    /// authentication fetch for a 401, the proxy-authentication entry for a
    /// 407).
    pub fn resumeAuth(self: *FetchJob, answer: network.observer.AuthAnswer) FetchError!Step {
        const allocator = self.allocator;
        const prompt = self.pending_prompt orelse return FetchError.NetworkError; // no prompt was asked
        self.pending_prompt = null;
        if (self.prompt_origin) |origin| allocator.free(origin);
        self.prompt_origin = null;
        const http_answer: http_fetch.PromptAnswer = switch (answer) {
            .default => .none,
            .cancel => .cancel,
            .provide => |given| blk: {
                const owned = OwnedCredentials.of(allocator, given.username, given.password) catch {
                    prompt.deinit(allocator);
                    return FetchError.OutOfMemory;
                };
                const slot = if (prompt.source == .proxy) &self.proxy_credentials else &self.prompted;
                if (slot.*) |old| old.deinit(allocator);
                slot.* = owned;
                break :blk .{ .credentials = owned.borrowed() };
            },
        };
        const source = prompt.source;
        const finished = http_fetch.promptAnswered(allocator, self.params, self.networkOrCacheOptions(), prompt, http_answer) catch |err| {
            return self.httpFetchFailed(err);
        };
        // 16.5: a 407's retry is "HTTP-network-or-cache fetch given
        // fetchParams" - no authentication fetch; its entry goes as
        // Proxy-Authorization (step 8.22).
        if (source == .proxy) switch (finished) {
            .authentication_retry => |realm| {
                allocator.free(realm);
                self.retrying = true;
                return self.httpNetworkOrCacheFetch();
            },
            else => {},
        };
        return self.networkOrCacheFinished(finished);
    }

    /// HTTP fetch, from what the end of HTTP-network-or-cache fetch decided.
    fn networkOrCacheFinished(self: *FetchJob, finished: http_fetch.HttpNetworkFinish) FetchError!Step {
        // A response HTTP fetch step 4.4 will not see - a challenge prompted
        // for, a request sent again - is stored as it would have been.
        if (finished != .response) self.releaseHeldStore(true);
        const response = switch (finished) {
            .response => |r| r,
            .prompt => |prompt| {
                // Steps 15.3.2 / 16.4: the prompt - whoever can answer is
                // asked (the driver's `.auth` step), nobody: `.default`.
                const origin = origins.serializedOriginOf(self.allocator, self.request.currentUrl()) catch {
                    prompt.deinit(self.allocator);
                    return FetchError.OutOfMemory;
                };
                if (self.pending_prompt) |old| old.deinit(self.allocator);
                if (self.prompt_origin) |old| self.allocator.free(old);
                self.pending_prompt = prompt;
                self.prompt_origin = origin;
                // Answered already, as the challenge arrived.
                if (self.early_answer) |early| {
                    self.early_answer = null;
                    defer early.deinit(self.allocator);
                    return self.resumeAuth(early.borrowed());
                }
                return .{ .auth = .{ .challenge = .{
                    .source = if (prompt.source == .proxy) .proxy else .server,
                    .origin = origin,
                    .scheme = "basic",
                    .realm = prompt.realm,
                } } };
            },
            .authentication_retry => |realm| {
                if (self.authentication_realm) |old| self.allocator.free(old);
                self.authentication_realm = realm;
                self.is_authentication_fetch = true;
                // Step 15.4's run is given fetchParams and true: its
                // isNewConnectionFetch is the default, false.
                self.is_new_connection_fetch = false;
                self.retrying = true;
                // The normal network step: both drivers schedule it in the
                // same way as the first request, never inside a curl callback.
                return self.httpNetworkOrCacheFetch();
            },
            .new_connection_retry => {
                // Step 17.2: HTTP-network-or-cache fetch again, given
                // fetchParams, isAuthenticationFetch, and true - on a new
                // connection, scheduled as the first request was.
                self.is_new_connection_fetch = true;
                self.retrying = true;
                return self.httpNetworkOrCacheFetch();
            },
        };
        // The observer sees a redirect before HTTP-redirect fetch lets the
        // response go (Network.requestWillBeSent's redirectResponse).
        if (isRedirectStatus(response.status) and self.request.redirect_mode == .follow) {
            if (self.observer()) |o| if (o.redirect_received) |on_redirect| on_redirect(o.context, self.request, response);
        }
        // Step 4.4: the opaque-response-safelist check - which may read the
        // body still arriving first (`.opaque_response`).
        const check = http_fetch.safelistCheckFor(self.allocator, self.request, response, self.script_parser) catch |err| {
            response.deinit();
            self.releaseHeldStore(false);
            return self.httpFetchFailed(err);
        };
        switch (check) {
            .allowed, .blocked => return self.safelistAnswered(response, check == .allowed),
            .first_bytes, .whole_body => {
                // A request with integrity metadata gets a network error for
                // an opaque response at main fetch step 23 whatever the
                // check answers - its body cannot be checked for integrity
                // - so waiting for that body would only delay it: answered
                // as blocked now. The same outcome either way (a network
                // error, nothing stored), and the transfer stops at the
                // headers, as it did before the check existed.
                if (self.request.integrity_metadata.len != 0) return self.safelistAnswered(response, false);
                self.orb_response = response;
                self.orb_need = .first_bytes;
                if (check == .whole_body) self.beginWholeBody(response) catch {
                    self.orb_response = null;
                    response.deinit();
                    self.releaseHeldStore(false);
                    return FetchError.OutOfMemory;
                };
                return .opaque_response;
            },
        }
    }

    /// The `.opaque_response` step: whether the check can go on. For its
    /// first bytes: the body ended or brought orb.first_bytes_limit bytes, or
    /// the bytes so far settle every signature (orb.checkFirstBytesPrefix) -
    /// step 15 then starts here, with no turn of the driver's own. For step
    /// 15: its answer is known (orb.WholeBody: the body taken from the pipe
    /// as it comes, and parsed as it comes when the engine streams). A body
    /// that trickles forever is answered as soon as its bytes allow
    /// ([rulings orb1-17, orb1-18]; web-platform-tests/wpt#66863). The driver
    /// asks once a turn.
    pub fn opaqueResponseReady(self: *FetchJob) bool {
        const response = self.orb_response orelse return true;
        if (self.orb_need == .first_bytes) {
            const pipe = arrivingPipe(response) orelse return true;
            if (pipe.state != .open or pipe.buffered.items.len >= orb.first_bytes_limit) return true;
            const have = pipe.buffered.items;
            if (have.len == self.orb_prefix_seen) return false;
            self.orb_prefix_seen = have.len;
            const said = orb.checkFirstBytesPrefix(self.allocator, self.request, response, have) catch return self.orbOutOfMemory();
            const next = said orelse return false;
            if (next != .whole_body and next != .first_bytes) {
                self.orb_prefix_answer = next;
                return true;
            }
            self.beginWholeBody(response) catch return self.orbOutOfMemory();
        }
        return self.wholeBodyReady(arrivingPipe(response));
    }

    fn orbOutOfMemory(self: *FetchJob) bool {
        self.orb_out_of_memory = true;
        return true;
    }

    /// Step 15 from here: its body is read from the pipe's first byte - or,
    /// for a body that is all there, at once.
    fn beginWholeBody(self: *FetchJob, response: *const InternalResponse) Allocator.Error!void {
        var whole = try orb.WholeBody.init(self.allocator, self.request, response, self.script_parser);
        errdefer whole.deinit();
        if (arrivingPipe(response) == null) {
            if (response.body) |b| try whole.feed(b.getBytes());
            try whole.endOfBody();
        }
        self.orb_whole = whole;
        self.orb_need = .whole_body;
    }

    /// Step 15's wait: the pipe's bytes taken into the check, and whether
    /// its answer is known.
    fn wholeBodyReady(self: *FetchJob, arriving: ?*BodyPipe) bool {
        const whole = if (self.orb_whole) |*w| w else return true;
        if (arriving) |pipe| {
            if (pipe.hasBytes()) {
                const bytes = pipe.take() catch return self.orbOutOfMemory();
                defer self.allocator.free(bytes);
                whole.feed(bytes) catch return self.orbOutOfMemory();
            }
            switch (pipe.state) {
                .open => {},
                .closed => whole.endOfBody() catch return self.orbOutOfMemory(),
                .errored => whole.failed(),
            }
        }
        return (whole.answer() catch return self.orbOutOfMemory()) != null;
    }

    /// Carry on from the `.opaque_response` step: the check's next phase
    /// with what the body brought - its answer, or `.opaque_response` again
    /// for the whole body (step 15).
    pub fn resumeOpaqueResponse(self: *FetchJob) FetchError!Step {
        const allocator = self.allocator;
        const response = self.orb_response orelse return FetchError.NetworkError; // nothing waited
        self.orb_response = null;
        if (self.orb_out_of_memory) return self.orbFailed(response);
        const pipe = arrivingPipe(response);
        switch (self.orb_need) {
            .first_bytes => {
                // "Obtain a copy of the first bytes of response": the
                // response's own reader has taken nothing yet, so its pipe
                // holds every byte from the first - a clone's view, read
                // without disturbing it. A body that failed before
                // orb.first_bytes_limit bytes is failure; one that ended,
                // what it brought. The bytes so far may have answered
                // already (`opaqueResponseReady`).
                const next = if (self.orb_prefix_answer) |known| known else blk: {
                    const bytes: ?[]const u8 = if (pipe) |p| have: {
                        const have = p.buffered.items;
                        if (have.len >= orb.first_bytes_limit) break :have have[0..orb.first_bytes_limit];
                        break :have if (p.state == .errored) null else have;
                    } else if (response.body) |b| b.getBytes()[0..@min(b.getBytes().len, orb.first_bytes_limit)] else "";
                    break :blk orb.checkFirstBytes(allocator, self.request, response, bytes) catch return self.orbFailed(response);
                };
                self.orb_prefix_answer = null;
                switch (next) {
                    .allowed, .blocked => return self.safelistAnswered(response, next == .allowed),
                    .first_bytes, .whole_body => {
                        // Step 15: the whole body, taken from here on.
                        self.orb_response = response;
                        self.beginWholeBody(response) catch {
                            self.orb_response = null;
                            return self.orbFailed(response);
                        };
                        if (self.opaqueResponseReady()) return self.resumeOpaqueResponse();
                        return .opaque_response;
                    },
                }
            },
            .allowed, .blocked, .whole_body => {
                const whole = if (self.orb_whole) |*w| w else {
                    // A body that came whole: checked at once.
                    const body: []const u8 = if (response.body) |b| b.getBytes() else "";
                    const allowed = orb.checkWholeBody(allocator, self.request, response, if (body.len > orb.whole_body_cap) null else body, self.script_parser) catch return self.orbFailed(response);
                    return self.safelistAnswered(response, allowed);
                };
                const allowed = (whole.answer() catch return self.orbFailed(response)) orelse {
                    // Asked before its answer: it waits on.
                    self.orb_response = response;
                    return .opaque_response;
                };
                // Step 15's steps 1-5: the response's body is the bytes it
                // brought ("set response's body to the body of the result of
                // safely extracting bytes") - all of them, as an allowed
                // answer comes only at the body's end.
                if (allowed and pipe != null) {
                    const whole_body = Body.fromBytes(allocator, whole.bytes()) catch return self.orbFailed(response);
                    if (response.body) |old| old.deinit();
                    response.body = whole_body;
                }
                whole.deinit();
                self.orb_whole = null;
                return self.safelistAnswered(response, allowed);
            },
        }
    }

    /// The check could not finish (out of memory): `response` goes, nothing
    /// is stored, and the fetch fails.
    fn orbFailed(self: *FetchJob, response: *InternalResponse) FetchError!Step {
        response.deinit();
        if (self.orb_whole) |*whole| whole.deinit();
        self.orb_whole = null;
        self.releaseHeldStore(false);
        return FetchError.OutOfMemory;
    }

    /// The pipe `response`'s body arrives through, if any.
    fn arrivingPipe(response: *const InternalResponse) ?*BodyPipe {
        const body = response.body orelse return null;
        return body.pipe;
    }

    /// HTTP fetch from step 4.4's answer for `response` (taken): the held
    /// store committed and the rest of HTTP fetch (steps 4.5-6), or dropped
    /// and the response blocked (http_fetch.safelistBlocked).
    fn safelistAnswered(self: *FetchJob, response: *InternalResponse, allowed: bool) FetchError!Step {
        self.releaseHeldStore(allowed);
        const next = (if (allowed)
            http_fetch.httpFetchFinish(self.allocator, self.params, .{}, response)
        else
            http_fetch.safelistBlocked(self.allocator, self.params, response)) catch |err| {
            return self.httpFetchFailed(err);
        };
        return self.httpFetchReturned(next);
    }

    /// HTTP fetch's response, a redirect to follow, or a navigation's manual
    /// redirect.
    fn httpFetchReturned(self: *FetchJob, next: http_fetch.HttpFetchNext) FetchError!Step {
        switch (next) {
            .response => |r| return self.mainFetchFetched(r),
            .manual_redirect => |r| return self.manualRedirect(r),
            .recursive_main_fetch => {
                self.is_authentication_fetch = false;
                self.is_new_connection_fetch = false;
                if (self.authentication_realm) |realm| self.allocator.free(realm);
                self.authentication_realm = null;
                // A prompt's answer was for that URL's challenge.
                if (self.prompted) |c| c.deinit(self.allocator);
                self.prompted = null;
                // HTTP-redirect fetch steps 20-22: main fetch again, one deeper.
                self.depth += 1;
                // The same fetch goes on to the new URL.
                self.observeWillSend();
                return self.mainFetch();
            },
        }
    }

    /// Preserve the known transport failure for HTML 9.2.2 step 15.2's
    /// retry decision. Policy, scheme and CORS errors keep the default;
    /// a failed preflight is not a retryable event-stream connection either.
    /// Chrome's proxy fallback (net/proxy_resolution/
    /// configured_proxy_resolution_service.cc ReconsiderProxyAfterError ->
    /// ProxyList::Fallback, for the connection errors net::
    /// CanFalloverToNextProxy names - a response, a 407 included, is none):
    /// the proxy the request went through is marked bad for its retry delay
    /// (ProxyRetryInfo, NetworkContext.proxyFailed) and the request takes the
    /// next proxy of its URL's list - direct:// when listed. False: it went
    /// direct, the error is no such failure, or no proxy is left.
    fn fallBackToNextProxy(self: *FetchJob, err: NetworkError) bool {
        switch (err) {
            NetworkError.DnsResolutionFailed,
            NetworkError.ConnectionRefused,
            NetworkError.ConnectionTimeout,
            NetworkError.ConnectionReset,
            NetworkError.EmptyResponse,
            NetworkError.NetworkUnreachable,
            NetworkError.HostUnreachable,
            => {},
            else => return false,
        }
        const request = if (self.network_request) |*r| r else return false;
        const proxy = request.proxy orelse return false;
        if (proxy.url.len == 0) return false;
        const context = request.network orelse return false;
        const next = context.proxyFailed(request.url, proxy.url) orelse return false;
        request.proxy = .{ .url = next, .no_proxy = proxy.no_proxy };
        return true;
    }

    /// The methods a request on a FRESH connection that closed with no
    /// response byte is sent again for: the safe methods Fetch can send
    /// (Gecko's nsHttpRequestHead::IsSafeMethod is GET, HEAD, OPTIONS and
    /// TRACE; TRACE is a forbidden method). See `retryEmptyResponse`.
    fn resentOnEmptyClose(method: []const u8) bool {
        return std.mem.eql(u8, method, "GET") or
            std.mem.eql(u8, method, "HEAD") or
            std.mem.eql(u8, method, "OPTIONS");
    }

    /// A request whose connection closed before any response byte
    /// (`EmptyResponse`) is sent once more, on a new connection.
    ///
    /// User ruling 2026-11-28 (golden rule 2, the majority mechanism by
    /// mechanism; relayed by main). The browsers split. Probe, lane netnav2
    /// 2026-11-28 (a raw socket server logging every connection; Chrome
    /// 157.0.8103.51, Firefox 161.0, Safari 27.0), attempts for a request
    /// whose connection closed with no response byte:
    ///
    ///   case                      Chrome  Firefox  Safari
    ///   GET/HEAD/OPTIONS, fresh      1       10       4
    ///   PUT, fresh                   1        1       1
    ///   DELETE or PATCH, fresh       1       10       1
    ///   POST, fresh                  1        1       1
    ///   GET, reused keep-alive       resent on a new connection in all three
    ///   POST, reused keep-alive      Chrome resent, Safari not
    ///
    /// Chromium (net/http/http_network_transaction.cc HandleIOError ->
    /// ShouldResendRequest, at cba22be200dd) resends only on a "proven"
    /// connection - reused or a preconnect (http_basic_state.cc
    /// IsConnectionReused: kReusedIdle or kUnusedIdle) - whatever the method;
    /// Gecko (netwerk/protocol/http/nsHttpTransaction.cpp Close(), at
    /// f6fd4acd62d4) restarts when nothing was received and the method is
    /// safe, the request was not really sent, or the connection was reused,
    /// up to network.http.request.max-attempts (10); Safari's are CFNetwork's
    /// (closed source, the probe is the evidence). So:
    /// 1. A REUSED connection's request that received nothing is sent again
    ///    whatever its method (Chrome, Firefox): libcurl does it below this
    ///    layer (Curl_retry_request), pinned by
    ///    tests/fetch/net_nav1_empty_response_retry_test.zig.
    /// 2. A FRESH connection's request is sent again for GET, HEAD and
    ///    OPTIONS (Firefox, Safari) - never PUT, DELETE, PATCH or POST
    ///    (Chrome and Safari; Firefox for PUT and POST) - and only when its
    ///    body can be sent again (a ReadableStream's cannot: Gecko's
    ///    Restart() refuses "streaming request body already started").
    /// 3. How often: 0, 9 and 3 resends - no majority - so the spec: RFC 9110
    ///    9.2.2, "A client SHOULD NOT automatically retry a failed automatic
    ///    retry": once. libcurl's resend in (1) is that one (ruling
    ///    smalls5-2): when the network sent the request more than once
    ///    (`requests_sent`, curl's pre-request callback counting each), the
    ///    failure is its resend's, on the new connection, and it is not sent
    ///    a third time - as Chromium, whose resend goes only to a proven
    ///    connection (HandleIOError -> ShouldResendRequest,
    ///    `stream_->IsConnectionReused() && !HasReceivedResponse()`, at
    ///    263d3deaf7ce), stops when the new connection closes empty too.
    /// A proxy's failure is the proxy list's (fallBackToNextProxy), and a
    /// request already on a forced new connection (step 17's 421 retry) is
    /// not sent again.
    fn retryEmptyResponse(self: *FetchJob, err: NetworkError, requests_sent: u32) bool {
        if (err != NetworkError.EmptyResponse) return false;
        if (self.empty_response_retried) return false;
        if (requests_sent > 1) return false;
        const request = if (self.network_request) |*r| r else return false;
        if (request.proxy) |proxy| if (proxy.url.len > 0) return false;
        if (request.force_new_connection) return false;
        if (!resentOnEmptyClose(request.method)) return false;
        if (self.request.body) |body| if (body == .body and body.body.source == .none) return false;
        self.empty_response_retried = true;
        self.network_request_is_retry = true;
        request.force_new_connection = true;
        return true;
    }

    fn transportFailed(self: *FetchJob, err: NetworkError) FetchError!Step {
        const response = try networkError(self.allocator);
        if (!self.network_request_is_preflight) response.network_error_cause = .transport;
        response.net_error = internal_response.NetError.fromNetwork(err);
        return self.mainFetchFetched(response);
    }

    /// Main fetch, when the HTTP fetch it ran failed: a network error is its
    /// response.
    fn httpFetchFailed(self: *FetchJob, err: http_fetch.HttpFetchError) FetchError!Step {
        switch (err) {
            http_fetch.HttpFetchError.OutOfMemory => return FetchError.OutOfMemory,
            http_fetch.HttpFetchError.NetworkError,
            http_fetch.HttpFetchError.CorsError,
            => return self.mainFetchFetched(try networkError(self.allocator)),
        }
    }

    /// Main fetch at the current depth, once its step 12 fetch has produced
    /// `response`: the rest of it, and of every HTTP-redirect fetch and HTTP
    /// fetch waiting on it, out to fetch itself.
    fn mainFetchFetched(self: *FetchJob, response: *InternalResponse) FetchError!Step {
        // Main fetch 12, CORS-with-preflight branch, step 3: every network
        // error clears these entries, including the actual request's failure.
        // Success never computes the branch predicate or touches the store.
        if ((response.response_type == .@"error" or response.status == 0) and self.request.response_tainting == .cors) {
            const request = self.request;
            const with_preflight = request.use_cors_preflight or (request.unsafe_request and blk: {
                if (!main_fetch.isCorsSafelistedMethod(request.method)) break :blk true;
                const names = @import("../internal/validation.zig").getCORSUnsafeRequestHeaderNames(self.allocator, &request.header_list) catch {
                    response.deinit();
                    return FetchError.OutOfMemory;
                };
                defer {
                    for (names) |name| self.allocator.free(name);
                    self.allocator.free(names);
                }
                break :blk names.len > 0;
            });
            if (with_preflight) http_fetch.clearPreflightEntries(self.allocator, request) catch {
                response.deinit();
                return FetchError.OutOfMemory;
            };
        }
        var r = response;
        while (self.depth > 0) {
            // A recursive main fetch returns its response to the HTTP-redirect
            // fetch that ran it, which returns it to HTTP fetch, which returns
            // it to the main fetch one level out.
            r = main_fetch.mainFetchFinish(self.params, true, r);
            self.depth -= 1;
            r = http_fetch.httpRedirectFetchFinish(self.allocator, self.params, r) catch {
                return FetchError.OutOfMemory;
            };
        }
        const final_response = main_fetch.mainFetchFinish(self.params, false, r);
        // Main fetch step 23 precedes handover only when integrity is set.
        // Recursive redirect fetches return at step 13, above this branch.
        if (self.request.integrity_metadata.len != 0) {
            if (!main_fetch.integrityBodyEligible(final_response))
                return self.finish(main_fetch.mainFetchIntegrity(self.params, final_response));
            self.pending_response = final_response;
            return .body;
        }
        return self.finish(final_response);
    }

    /// Resume main fetch step 23 after the complete body (or its error).
    /// Timing and process_response remain in finish, after verification.
    pub fn resumeBody(self: *FetchJob) FetchError!Step {
        const response = self.pending_response orelse return FetchError.NetworkError;
        self.pending_response = null;
        return self.finish(main_fetch.mainFetchIntegrity(self.params, response));
    }

    /// Fetch's steps after main fetch returned `response`.
    fn finish(self: *FetchJob, response: *InternalResponse) Step {
        // A navigation's redirect followed by hand: handed over to HTML,
        // whose navigation goes on with the next manual redirect. The fetch
        // is not over - its end time, Server-Timing, resource timing entry
        // and process response are the response's that ends it, as for a
        // redirect fetch follows itself.
        if (self.next_manual_redirect != null) {
            self.body_sizes = null;
            self.response = response;
            return .done;
        }
        // Record end time: the network's reading of the body's end, when a
        // transfer brought this response (`network_end_ms`) - not one the
        // HTTP cache served on its own, after a redirect a transfer brought.
        self.timing_info.end_time = if (response.cache_state == .local) http_fetch.getCurrentTimeMs() else self.endTimeMs();

        // Fetch response handover step 2, before either resource reporting
        // or handing full timing info to navigation. The internal response
        // still has its headers: consumers apply the response filter later.
        // Expose in non-secure contexts too, as Fetch permits and Blink does;
        // reportTiming's opaque timing info removes metrics without TAO.
        // getDecodeSplit allocates nothing when the header is absent.
        if (response.response_type != .@"error") {
            if (response.header_list.getDecodeSplit(self.allocator, "Server-Timing") catch null) |headers| {
                self.timing_info.server_timing_headers = .{ .items = @constCast(headers), .capacity = headers.len, .pointer_stability = .{} };
            }
        }

        // Fetch response handover step 4: the report timing steps - now, or
        // at the end of a body still arriving.
        self.handOverTiming(response);

        // Call process response callback if set
        if (self.options.process_response) |callback| {
            callback(response);
        }

        self.observeHandover(response);
        self.response = response;
        return .done;
    }

    /// Fetch's redirect statuses (HTTP fetch step 6: 301, 302, 303, 307, 308).
    fn isRedirectStatus(status: u16) bool {
        return switch (status) {
            301, 302, 303, 307, 308 => true,
            else => false,
        };
    }

    /// Fetch "fetch response handover" step 4 for `response`, the response
    /// handed over: the report timing steps run from processResponseEndOfBody
    /// - at the end of the body. A body all there already (collected, or
    /// none) is reported now; one still arriving keeps what the steps read of
    /// the response, and the timing info as it is now, until the driver
    /// reports its end (`bodyEnded`) - Chromium's point in time, the loader's
    /// end, the body received or failed (resource_fetcher.cc
    /// HandleLoaderFinish / HandleLoaderError), not the consumer's read of
    /// its last chunk (stated). A job that goes before then reports nothing.
    ///
    /// Spec: https://fetch.spec.whatwg.org/#fetch-finale
    fn handOverTiming(self: *FetchJob, response: *const InternalResponse) void {
        if (!self.reportsTiming()) return;
        var facts = self.timingFacts(response);
        if (self.body_sizes == null and bodyArriving(response)) {
            const copy = cloneTimingInfo(&self.timing_info) catch {
                facts.deinit(self.allocator);
                return;
            };
            self.dropDeferredTiming();
            self.deferred_timing = .{ .facts = facts, .timing_info = copy };
            return;
        }
        defer facts.deinit(self.allocator);
        if (self.body_sizes) |sizes| facts.setSizes(sizes);
        self.body_sizes = null;
        self.reportFacts(&facts, &self.timing_info);
    }

    /// The driver's word that the body of the response handed over has
    /// ended - finished, failed, or with no reader left - with `sizes`, what
    /// arrived of it: the report timing steps run now (handover step 4.1's
    /// unsafeEndTime is this moment), once. Before the handover that reports
    /// it (main fetch step 23 waiting for an integrity check's body, a
    /// race's network body), the sizes wait for it.
    pub fn bodyEnded(self: *FetchJob, sizes: BodySizes) void {
        var deferred = self.deferred_timing orelse {
            self.body_sizes = sizes;
            return;
        };
        self.deferred_timing = null;
        defer deferred.deinit(self.allocator);
        deferred.timing_info.end_time = self.endTimeMs();
        deferred.facts.setSizes(sizes);
        self.reportFacts(&deferred.facts, &deferred.timing_info);
    }

    /// Fetch response handover step 4.1's unsafeEndTime: the network's
    /// reading of the body's end when a transfer brought it, else now.
    fn endTimeMs(self: *const FetchJob) f64 {
        return self.network_end_ms orelse http_fetch.getCurrentTimeMs();
    }

    /// Whether the job waits for its body's end: a report deferred to it, or
    /// main fetch step 23 waiting for the whole body.
    pub fn awaitsBodyEnd(self: *const FetchJob) bool {
        return self.deferred_timing != null or self.pending_response != null;
    }

    fn dropDeferredTiming(self: *FetchJob) void {
        if (self.deferred_timing) |*deferred| deferred.deinit(self.allocator);
        self.deferred_timing = null;
    }

    /// Whether this fetch's entry - a preload's - was consumed by a
    /// render-blocking fetch while it was in flight. The entry is let go once
    /// the response is handed over, so a preload whose report comes after
    /// its body's end keeps its answer in `render_blocking_upgraded`.
    fn upgradesRenderBlocking(self: *const FetchJob) bool {
        if (self.render_blocking_upgraded) return true;
        const entry = self.document_registration orelse return false;
        return entry.upgrade_render_blocking;
    }

    /// 4.2.1 and 4.3: a request whose report timing steps run - one with an
    /// initiator type, whose client's global hears it, and an HTTP(S) URL.
    fn reportsTiming(self: *const FetchJob) bool {
        const request = self.request;
        // A fetch its document's resources answered: the resource has its
        // entry, its first fetch's (document_resources.zig).
        if (self.served_from_document) return false;
        if (request.initiator_type == null or request.timing_reporter == null) return false;
        const url = request.getUrl();
        return std.mem.startsWith(u8, url, "http:") or std.mem.startsWith(u8, url, "https:");
    }

    /// Whether `response`'s body is still arriving through its pipe.
    fn bodyArriving(response: *const InternalResponse) bool {
        const internal = response.internal orelse response;
        const body = internal.body orelse response.body orelse return false;
        const pipe = body.pipe orelse return false;
        return pipe.state == .open;
    }

    /// 4.2.3-4.2.7 for `response`: what the report reads of it.
    fn timingFacts(self: *FetchJob, response: *const InternalResponse) TimingFacts {
        const request = self.request;
        // 4.2.3-4.2.4. cacheState and bodyInfo.
        var facts: TimingFacts = .{
            .cache_state = switch (response.cache_state) {
                .empty => "",
                .local => "local",
                .validated => "validated",
            },
            .body_info = response.body_info,
            .timing_allow_passed = response.timing_allow_passed,
        };
        // The body info's strings are the response's, which is its client's
        // once handed over: kept as copies.
        facts.body_info.content_type = "";
        facts.body_info.content_encoding = "";
        if (response.body_info.content_encoding.len > 0) {
            if (self.allocator.dupe(u8, response.body_info.content_encoding)) |owned| {
                facts.content_encoding = owned;
                facts.body_info.content_encoding = owned;
            } else |_| {}
        }
        const opaque_response = response.response_type == .@"opaque" or response.response_type == .opaqueredirect;
        // 4.2.5. A response whose timing allow passed flag is not set (a
        // network error too) is reported with an opaque timing info
        // (`reportFacts`) and no cache state.
        if (!response.timing_allow_passed) {
            facts.cache_state = "";
            // Body sizes are CORS-protected, not TAO-protected (whatwg/fetch
            // PR #1556, 2023-01-25): a CORS response's body info stays, and
            // only the opaque filters below hide it. Firefox 157 ships it
            // (resource-timing/body-size-cross-origin.https.html 6/6; Chrome
            // 154 4/6, Safari 27 3/6 at wpt.fyi cc74d2669f). Golden rule 2 as
            // refined 2026-10-17: a newer spec one browser ships wins
            // (gr2audit D4).
        }
        // 4.2.4 reads the filtered response's body info. Both opaque and
        // opaque-redirect filters hide it, including a same-origin manual
        // redirect whose request tainting is still basic - and, stated, a
        // service worker's CORS response whose timing allow check failed
        // (`bodyInfoHidden`).
        if (bodyInfoHidden(response, request.response_tainting) and response.response_type != .@"error") {
            facts.body_info = .{};
            facts.hides_body = true;
        }
        // A network error has no body to size.
        if (response.response_type == .@"error") facts.hides_body = true;
        // 4.2.6-4.2.7. responseStatus and the minimized content type, unless
        // this is a navigation redirected across origins.
        if (request.mode != .navigate or response.redirect_taint == .same_origin) {
            // 4.2.7.1 reads the filtered response's status, not its
            // internal response. TAO exposes timing, never an opaque
            // response's status (including same-origin manual redirects).
            // Navigation responses remain basic for their document. Their
            // parent's resource timing must also mask a cross-origin final
            // URL or redirect history, independently of TAO. Chrome and
            // Firefox pass response-status-code.{no-cors,cross-origin-redirect}
            // (wpt.fyi 0f26972422); Fetch #1602 is still open. Follow that
            // majority, as Chromium NavigationRequest does for parent timing.
            // Read the request's existing history: response.redirect_taint
            // has not been populated by main fetch step 17 in Crane.
            const navigation_status_visible = request.mode != .navigate or
                ((request.currentUrlIsSameOrigin() catch false) and
                    (request.redirectTaintIsSameOrigin() catch false));
            facts.response_status = if (opaque_response or !navigation_status_visible) 0 else response.status;
            // The content encoding is a response detail too: hidden with the
            // status for a navigation to another origin or back through one,
            // as Chromium hides it - NavigationRequest gives such a
            // navigation ParentResourceTimingAccess::
            // kReportWithoutResponseDetails, DocumentLoader then reports an
            // opaque response for the parent, and CreateResourceTimingInfo
            // (resource_timing_utils.cc) sets response_status, content_type
            // and content_encoding only when allow_response_details. Chrome
            // 157 is the one engine that ships contentEncoding: 29/29 on
            // resource-timing/content-encoding.https.html (Firefox 159 0/29,
            // Safari 27.2 NOTRUN), whose "content-encoding should be empty
            // for iframes having cross origin redirects" Crane lost once a
            // streamed response had its content encoding (lane loadpath1).
            if (!navigation_status_visible) facts.body_info.content_encoding = "";
            // 4.2.7.2-4.2.7.3: the minimized content type - hidden with the
            // status, as Chromium hides it (allow_response_details, above):
            // resource-timing/content-type.html's cross-origin iframe and
            // "... iframes having cross origin redirects" / "... any
            // non-same-origin redirect": Chrome 157 and Firefox 160 pass,
            // Safari 27.2 does not (wpt.fyi 2358bd4835) - golden rule 2, the
            // majority; Fetch's own condition is the redirect taint, which
            // Crane's response does not carry (response.redirect_taint,
            // above).
            if (!opaque_response and navigation_status_visible) {
                if (@import("../internal/mime.zig").extractMimeType(self.allocator, &response.header_list) catch null) |mime_type| {
                    var parsed = mime_type;
                    defer parsed.deinit();
                    facts.content_type = @import("mimesniff").minimizeSupportedMimeType(self.allocator, &parsed) catch null;
                    if (facts.content_type) |c| facts.body_info.content_type = c;
                }
            }
        } else {
            // A navigation whose response is redirect-tainted: no response
            // details, its content encoding included (above).
            facts.body_info.content_encoding = "";
        }
        return facts;
    }

    /// 4.2.2, 4.2.5 and 4.2.8: mark resource timing with `facts` and
    /// `timing_info` (made opaque when the timing allow check failed), given
    /// the request's client's global - its timing reporter.
    fn reportFacts(self: *FetchJob, facts: *const TimingFacts, timing_info: *const FetchTimingInfo) void {
        const request = self.request;
        const reporter = request.timing_reporter orelse return;
        const initiator_type = request.initiator_type orelse return;
        var opaque_timing: ?FetchTimingInfo = null;
        defer if (opaque_timing) |*o| o.deinit();
        var reported: *const FetchTimingInfo = timing_info;
        // A preload a render-blocking fetch consumed while it was in flight
        // reports "blocking" (document_resources.Entry.
        // upgrade_render_blocking, Chrome's
        // MakePreloadedResourceBlockIfNeeded) - a shallow copy, borrowed for
        // the report.
        var upgraded: FetchTimingInfo = undefined;
        if (self.upgradesRenderBlocking() and !timing_info.render_blocking) {
            upgraded = timing_info.*;
            upgraded.render_blocking = true;
            reported = &upgraded;
        }
        if (!facts.timing_allow_passed) {
            opaque_timing = @import("../internal/fetch_timing.zig").createOpaqueTimingInfo(self.allocator, reported);
            reported = &opaque_timing.?;
        }
        // 4.2.8. Mark resource timing (the reporter's global does).
        reporter.report(reporter.context, &.{
            .timing_info = reported,
            .url = request.getUrl(),
            .initiator_type = initiator_type,
            .cache_state = facts.cache_state,
            .body_info = facts.body_info,
            .response_status = facts.response_status,
            .timing_allow_passed = facts.timing_allow_passed,
        });
    }
};

/// Whether the report timing steps hide `response`'s body info (fetch
/// response handover step 4.2.4 reads the FILTERED response's): an opaque,
/// opaque-redirect or error response's is hidden. A CORS response's stays -
/// body sizes are CORS-protected, not TAO-protected (whatwg/fetch #1556) -
/// except, stated, a service worker's CORS response whose timing allow
/// check failed, for a client whose own request was not a CORS request
/// (`client_tainting`, the client request's response tainting - the worker
/// put another origin's response in its place): Chrome and Firefox hide its
/// sizes
/// (service-workers/.../resource-timing-cross-origin-server-timing.https.html
/// cases 1-6, wpt.fyi df642c4142; Safari fails earlier), Chromium's
/// ServiceWorkerSubresourceLoader leaving its timing_allow_passed false, and
/// WPT still expects 0. A spec change no browser ships on this path is not
/// yet adopted (the user's ruling of 2026-10-18 on setHeaderValue; the
/// integrator's ruling B for lane sw1-b6). A service worker's response is
/// the one carrying a service worker timing info. A client whose request
/// was itself a CORS request keeps the sizes #1556 gives it
/// (resource-timing-bodySize.https.html's passthrough, cors cases, which
/// Chrome alone fails).
pub fn bodyInfoHidden(response: *const InternalResponse, client_tainting: internal_request.ResponseTainting) bool {
    return switch (response.response_type) {
        .@"opaque", .opaqueredirect, .@"error" => true,
        .cors => response.service_worker_timing_info != null and !response.timing_allow_passed and client_tainting != .cors,
        .basic, .default => false,
    };
}

/// What the driver measured of a body, at its end (FetchJob.bodyEnded): the
/// network hands its body over decoded, and a service worker's relay its
/// bytes as written, so the encoded and decoded sizes are equal there.
pub const BodySizes = struct {
    encoded: u64,
    decoded: u64,
};

/// What the report timing steps read of a response (Fetch response handover
/// 4.2.3-4.2.7), taken when it is handed over. OWNED (`deinit`).
const TimingFacts = struct {
    cache_state: []const u8,
    body_info: @import("../internal/fetch_timing.zig").ResponseBodyInfo,
    response_status: u16 = 0,
    timing_allow_passed: bool,
    /// An opaque filter hides the body info: no sizes either.
    hides_body: bool = false,
    /// Owned copies of the body info's strings.
    content_type: ?[]const u8 = null,
    content_encoding: ?[]const u8 = null,

    fn setSizes(self: *TimingFacts, sizes: BodySizes) void {
        if (self.hides_body) return;
        self.body_info.encoded_size = sizes.encoded;
        self.body_info.decoded_size = sizes.decoded;
    }

    fn deinit(self: *TimingFacts, allocator: Allocator) void {
        if (self.content_type) |c| allocator.free(c);
        if (self.content_encoding) |c| allocator.free(c);
        self.* = undefined;
    }
};

/// A report waiting for its body's end: the facts, and the timing info as it
/// was handed over (`takeResult` gives the job's own to the client).
const DeferredTiming = struct {
    facts: TimingFacts,
    timing_info: FetchTimingInfo,

    fn deinit(self: *DeferredTiming, allocator: Allocator) void {
        self.facts.deinit(allocator);
        self.timing_info.deinit();
    }
};

/// A copy of `info` that owns its own Server-Timing headers.
fn cloneTimingInfo(info: *const FetchTimingInfo) Allocator.Error!FetchTimingInfo {
    var copy = info.*;
    copy.server_timing_headers = .empty;
    errdefer copy.deinit();
    for (info.server_timing_headers.items) |header| try copy.addServerTimingHeader(header);
    return copy;
}

fn networkError(allocator: Allocator) FetchError!*InternalResponse {
    return internal_response.networkError(allocator) catch FetchError.OutOfMemory;
}

/// The `Accept-Language` value for a comma-separated language list, OWNED:
/// Chrome's net::HttpUtil::GenerateAcceptLanguageHeader (net/http/
/// http_util.cc, BSD; reproduced, not copied) - the list's non-empty items
/// in order, the first as it is (q=1.0 implied), each later one with
/// ";q=0.N", N starting at 9 and going down by one to 1, where it stays
/// ("it does not make sense to have 'q=0'"). Items are taken as given (no
/// white space trimmed: the function assumes a list from preferences).
fn generateAcceptLanguageHeader(allocator: std.mem.Allocator, list: []const u8) std.mem.Allocator.Error![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);
    var qvalue10: u32 = 10;
    var items = std.mem.tokenizeScalar(u8, list, ',');
    while (items.next()) |language| {
        if (qvalue10 == 10) {
            try out.appendSlice(allocator, language);
        } else {
            try out.print(allocator, ",{s};q=0.{d}", .{ language, qvalue10 });
        }
        if (qvalue10 > 1) qvalue10 -= 1;
    }
    return out.toOwnedSlice(allocator);
}

test "Accept-Language from a language list: Chrome's GenerateAcceptLanguageHeader q-values" {
    const allocator = std.testing.allocator;
    const cases = [_][2][]const u8{
        .{ "en-US,en", "en-US,en;q=0.9" },
        .{ "de-DE", "de-DE" },
        .{ "de-DE,,de", "de-DE,de;q=0.9" },
        .{ "a,b,c,d,e,f,g,h,i,j,k,l", "a,b;q=0.9,c;q=0.8,d;q=0.7,e;q=0.6,f;q=0.5,g;q=0.4,h;q=0.3,i;q=0.2,j;q=0.1,k;q=0.1,l;q=0.1" },
        .{ "", "" },
    };
    for (cases) |case| {
        const value = try generateAcceptLanguageHeader(allocator, case[0]);
        defer allocator.free(value);
        try std.testing.expectEqualStrings(case[1], value);
    }
}

/// Fetch "fetch" step 14's default `Accept-Language` value, OWNED, or null
/// for none. A tab's Accept-Language override (a host's emulation,
/// http_fetch.userAgentOverrideOf) stands for the platform's list, with
/// q-values as Chrome gives it (EmulationHandler::ApplyOverrides and
/// InspectorEmulationAgent::PrepareRequest send GenerateAcceptLanguageHeader
/// of the override as given). Otherwise the platform's whole list with
/// q-values, as the browsers' majority sends it: Chrome "en-US,en;q=0.9" and
/// Safari "en-US,en;q=0.9" (Firefox "en-US,en;q=0.5") for an en-US user -
/// the same list navigator.languages reports. Also what a CORS preflight and
/// a WebSocket handshake send (Chrome's network stack adds its default to
/// every request: url_request_http_job.cc AddExtraHeaders; queue 247).
pub fn defaultAcceptLanguage(allocator: std.mem.Allocator, override_language: ?[]const u8) error{OutOfMemory}!?[]u8 {
    if (override_language) |language| {
        const value = try generateAcceptLanguageHeader(allocator, language);
        if (value.len > 0) return value;
        allocator.free(value); // an empty override leaves the platform's list
    }
    const languages: ?[]platform.Str = platform.preferredLanguages(allocator) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => null, // A platform without preferences may omit this default.
    };
    const preferred = languages orelse return null;
    defer allocator.free(preferred);
    defer for (preferred) |language| allocator.free(language.slice());
    var list: std.ArrayList(u8) = .empty;
    defer list.deinit(allocator);
    for (preferred, 0..) |language, i| {
        if (i > 0) try list.append(allocator, ',');
        try list.appendSlice(allocator, language.slice());
    }
    const value = try generateAcceptLanguageHeader(allocator, list.items);
    if (value.len > 0) return value;
    allocator.free(value);
    return null;
}

/// The image formats an `Accept` value names, as far as this build decodes
/// them (queue 247, [ruling net2-7] Q3).
pub const ImageFormats = struct {
    jxl: bool = false,
    avif: bool = false,
    webp: bool = false,
    apng: bool = false,
    svg: bool = false,
};

/// Fetch "fetch" steps 12.2-12.3's values ("user agents should set value to
/// the first matching statement"): Chrome 157's strings, listing only the
/// image formats this build decodes ([ruling net2-7] Q3: a server must never
/// pick a format Crane cannot use). Chrome builds its own the same way, from
/// the decoders it was built with (blink/common/loader/network_utils.cc
/// ImageAcceptHeader, ENABLE_JXL_DECODER / ENABLE_DAV1D_DECODER), and with
/// every one of them it is exactly Chrome's:
///   document "text/html,application/xhtml+xml,application/xml;q=0.9,
///             image/jxl,image/avif,image/webp,image/apng,*/*;q=0.8"
///             (Chrome's ends ",application/signed-exchange;v=b3;q=0.7":
///             Crane has no signed exchanges, so it never says it takes one)
///   image    "image/jxl,image/avif,image/webp,image/apng,image/svg+xml,
///             image/*,*/*;q=0.8"
///   style, json, text: network_utils.cc kStylesheetAcceptHeader,
///             kJsonAcceptHeader, kTextAcceptHeader - Fetch's own values.
pub fn acceptFor(destination: internal_request.Destination, prefetch: bool, formats: ImageFormats) []const u8 {
    const index = @as(usize, @intFromBool(formats.jxl)) | @as(usize, @intFromBool(formats.avif)) << 1 |
        @as(usize, @intFromBool(formats.webp)) << 2 | @as(usize, @intFromBool(formats.apng)) << 3 | @as(usize, @intFromBool(formats.svg)) << 4;
    // 12.2. A prefetch: the document `Accept` header value.
    if (prefetch) return accept_tables.document[index];
    return switch (destination) {
        .document, .frame, .iframe => accept_tables.document[index],
        .image => accept_tables.image[index],
        .json => "application/json,*/*;q=0.5",
        .style => "text/css,*/*;q=0.1",
        .text => "text/plain,*/*;q=0.5",
        else => "*/*",
    };
}

/// acceptFor's document and image values for each of the 32 sets of image
/// formats, made at compile time (bit 0 jxl, 1 avif, 2 webp, 3 apng, 4 svg).
const accept_tables = blk: {
    var document: [32][]const u8 = undefined;
    var image: [32][]const u8 = undefined;
    for (0..32) |index| {
        var listed: []const u8 = "";
        if (index & 1 != 0) listed = listed ++ "image/jxl,";
        if (index & 2 != 0) listed = listed ++ "image/avif,";
        if (index & 4 != 0) listed = listed ++ "image/webp,";
        if (index & 8 != 0) listed = listed ++ "image/apng,";
        document[index] = "text/html,application/xhtml+xml,application/xml;q=0.9," ++ listed ++ "*/*;q=0.8";
        image[index] = listed ++ (if (index & 16 != 0) "image/svg+xml," else "") ++ "image/*,*/*;q=0.8";
    }
    break :blk .{ .document = document, .image = image };
};

/// The image formats this build's platform decodes (the image_decoding
/// capability: its imageMimeTypeSupported), for acceptFor.
fn decodableImageFormats() ImageFormats {
    if (platform.capabilities.image_decoding == .unsupported) return .{};
    const has = struct {
        fn mime(essence: []const u8) bool {
            return platform.imageMimeTypeSupported(.from(essence));
        }
    }.mime;
    return .{ .jxl = has("image/jxl"), .avif = has("image/avif"), .webp = has("image/webp"), .apng = has("image/apng"), .svg = has("image/svg+xml") };
}

test "Accept: Chrome 157's strings when every image format decodes" {
    const all: ImageFormats = .{ .jxl = true, .avif = true, .webp = true, .apng = true, .svg = true };
    const chrome_document = "text/html,application/xhtml+xml,application/xml;q=0.9,image/jxl,image/avif,image/webp,image/apng,*/*;q=0.8";
    try std.testing.expectEqualStrings(chrome_document, acceptFor(.document, false, all));
    try std.testing.expectEqualStrings(chrome_document, acceptFor(.iframe, false, all));
    try std.testing.expectEqualStrings(chrome_document, acceptFor(.empty, true, all));
    try std.testing.expectEqualStrings("image/jxl,image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8", acceptFor(.image, false, all));
    try std.testing.expectEqualStrings("text/css,*/*;q=0.1", acceptFor(.style, false, all));
    try std.testing.expectEqualStrings("application/json,*/*;q=0.5", acceptFor(.json, false, all));
    try std.testing.expectEqualStrings("text/plain,*/*;q=0.5", acceptFor(.text, false, all));
    try std.testing.expectEqualStrings("*/*", acceptFor(.script, false, all));
}

test "Accept: only the image formats this build decodes, and never signed exchanges" {
    // The kit's decoders today: PNG and APNG, BMP, GIF, JPEG, SVG - no JPEG XL, AVIF or WebP.
    const kit: ImageFormats = .{ .apng = true, .svg = true };
    try std.testing.expectEqualStrings("text/html,application/xhtml+xml,application/xml;q=0.9,image/apng,*/*;q=0.8", acceptFor(.document, false, kit));
    try std.testing.expectEqualStrings("image/apng,image/svg+xml,image/*,*/*;q=0.8", acceptFor(.image, false, kit));
    try std.testing.expectEqualStrings("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", acceptFor(.document, false, .{}));
    try std.testing.expectEqualStrings("image/*,*/*;q=0.8", acceptFor(.image, false, .{}));
}

/// Fetch "fetch" steps 12.1-12.3: the `Accept` value for `request` - 12.2
/// for a prefetch, 12.3 by destination, 12.1's `*/*` otherwise (acceptFor).
fn acceptValue(request: *const InternalRequest) []const u8 {
    const prefetch = request.initiator == .prefetch;
    // Only a document's and an image's values name image formats: ask the
    // platform for those alone (every other request, fetch()'s and XHR's
    // among them, skips the five lookups).
    const formats: ImageFormats = switch (request.destination) {
        .document, .frame, .iframe, .image => decodableImageFormats(),
        else => if (prefetch) decodableImageFormats() else .{},
    };
    return acceptFor(request.destination, prefetch, formats);
}

/// Extract scheme from URL string.
pub fn extractScheme(url_str: []const u8) []const u8 {
    const colon_pos = std.mem.indexOf(u8, url_str, ":");
    if (colon_pos) |pos| {
        return url_str[0..pos];
    }
    return "";
}

const TestTimingReports = struct {
    count: usize = 0,
    url: [64]u8 = undefined,
    url_len: usize = 0,
    initiator: ?internal_request.InitiatorType = null,
    status: u16 = 0,
    start_time: f64 = 0,
    render_blocking: bool = false,

    fn report(context: *anyopaque, timing: *const internal_request.TimingReport) void {
        const self: *TestTimingReports = @ptrCast(@alignCast(context));
        self.count += 1;
        self.render_blocking = timing.timing_info.render_blocking;
        @memcpy(self.url[0..timing.url.len], timing.url);
        self.url_len = timing.url.len;
        self.initiator = timing.initiator_type;
        self.status = timing.response_status;
        self.start_time = timing.timing_info.start_time;
    }
};

fn testAnswer(status: u16) NetworkResponse {
    return .{
        .allocator = std.testing.allocator,
        .status = status,
        .http_version = .http_1_1,
        .headers = std.testing.allocator.alloc(NetworkResponse.Header, 0) catch unreachable,
        .body = null,
        .final_url = null,
        .total_time_ms = 0,
        .time_to_first_byte_ms = 0,
        .redirect_count = 0,
        .remote_ip = null,
        .remote_port = null,
    };
}

/// A Window client's document as Fetch step 11 reaches it: one entry, which
/// a request consumes or the next request fills.
const TestDocument = struct {
    entry: ?*document_resources.Entry = null,
    preload: bool = false,
    /// What the last consumer said of waiting (`Route.consume`).
    offered_can_wait: ?bool = null,
    /// Answer a pending entry to a consumer that cannot wait, as no route of
    /// Crane's does: the blocking driver's fallback for one that would.
    answers_pending_anyway: bool = false,

    fn route(self: *TestDocument) internal_request.DocumentResourcesRoute {
        return .{ .context = self, .consume = consume, .register = register };
    }

    fn consume(context: *anyopaque, request: *const InternalRequest, can_wait: bool) ?*document_resources.Entry {
        const self: *TestDocument = @ptrCast(@alignCast(context));
        self.offered_can_wait = can_wait;
        const entry = self.entry orelse return null;
        // A consumer that cannot wait leaves a pending entry where it is
        // (dom.document_resources `consume`).
        if (!can_wait and entry.state == .pending and !self.answers_pending_anyway) return null;
        if (request.render_blocking and entry.state == .pending) entry.upgrade_render_blocking = true;
        return entry.retain();
    }

    fn register(context: *anyopaque, request: *const InternalRequest) ?*document_resources.Entry {
        const self: *TestDocument = @ptrCast(@alignCast(context));
        _ = request;
        if (self.entry != null) return null;
        self.entry = document_resources.Entry.create(std.testing.allocator, self.preload) catch return null;
        return self.entry.?.retain();
    }

    fn deinit(self: *TestDocument) void {
        if (self.entry) |entry| entry.release();
    }
};

fn documentRequest(document: *TestDocument, reports: *TestTimingReports) !*InternalRequest {
    const request = try InternalRequest.init(std.testing.allocator, "https://a.test/s.css");
    try request.setOrigin("https://a.test");
    request.mode = .no_cors;
    request.destination = .style;
    request.initiator_type = .link;
    request.timing_reporter = .{ .context = reports, .report = &TestTimingReports.report };
    request.document_resources = document.route();
    return request;
}

test "Fetch step 11: a preload's response answers a later request of its key, with no network step and no timing report of its own" {
    const allocator = std.testing.allocator;
    var document: TestDocument = .{ .preload = true };
    defer document.deinit();
    var reports: TestTimingReports = .{};
    // The preload: its whole response, handed over, fills the entry.
    const preload = try documentRequest(&document, &reports);
    defer preload.deinit();
    preload.link_preload = true;
    const producer = try FetchJob.create(allocator, preload, false, .{});
    defer producer.destroy();
    producer.keeps_whole_body = true;
    try std.testing.expect(try producer.start() == .network);
    // A render-blocking request consumes it while it is in flight: its
    // pending entry, which then waits.
    const sheet = try documentRequest(&document, &reports);
    defer sheet.deinit();
    sheet.render_blocking = true;
    const consumer = try FetchJob.create(allocator, sheet, false, .{});
    defer consumer.destroy();
    consumer.can_wait_for_document_resource = true;
    try std.testing.expect(try consumer.start() == .document_resource);
    try std.testing.expect(!consumer.documentResourceReady());

    try std.testing.expect(try producer.resumeNetwork(testAnswer(200)) == .done);
    var produced: FetchError!FetchResult = producer.takeResult();
    producer.keepForDocument(&produced);
    if (produced) |*r| r.deinit() else |_| {}
    // The preload's report: once, and "blocking" (Chrome's upgrade).
    try std.testing.expectEqual(@as(usize, 1), reports.count);
    try std.testing.expect(reports.render_blocking);

    try std.testing.expect(consumer.documentResourceReady());
    try std.testing.expect(try consumer.resumeDocumentResource() == .done);
    var result = consumer.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(@as(u16, 200), result.response.status);
    // The consumer reported nothing.
    try std.testing.expectEqual(@as(usize, 1), reports.count);
    // The route is read at the start alone.
    try std.testing.expect(sheet.document_resources == null);
}

test "a request whose candidate's fetch went with no response fetches the resource itself" {
    const allocator = std.testing.allocator;
    var document: TestDocument = .{};
    defer document.deinit();
    var reports: TestTimingReports = .{};
    const first = try documentRequest(&document, &reports);
    defer first.deinit();
    const producer = try FetchJob.create(allocator, first, false, .{});
    producer.keeps_whole_body = true;
    try std.testing.expect(try producer.start() == .network);
    const second = try documentRequest(&document, &reports);
    defer second.deinit();
    const consumer = try FetchJob.create(allocator, second, false, .{});
    defer consumer.destroy();
    consumer.can_wait_for_document_resource = true;
    try std.testing.expect(try consumer.start() == .document_resource);
    // The first fetch is terminated (its element removed): no response.
    producer.destroy();
    try std.testing.expectEqual(document_resources.Entry.State.abandoned, document.entry.?.state);
    try std.testing.expect(try consumer.resumeDocumentResource() == .network);
    try std.testing.expect(try consumer.resumeNetwork(testAnswer(200)) == .done);
    var result = consumer.takeResult();
    defer result.deinit();
    // It fetched, so it reports.
    try std.testing.expectEqual(@as(usize, 1), reports.count);
}

test "a job that cannot wait tells Fetch step 11 so, leaves a pending candidate to its document and fetches (GH #395)" {
    const allocator = std.testing.allocator;
    var document: TestDocument = .{};
    defer document.deinit();
    var reports: TestTimingReports = .{};
    document.entry = try document_resources.Entry.create(allocator, true);
    const request = try documentRequest(&document, &reports);
    defer request.deinit();
    // The blocking driver's job (fetch.zig): it has not said it can wait.
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    try std.testing.expect(try job.start() == .network);
    try std.testing.expectEqual(@as(?bool, false), document.offered_can_wait);
    // The candidate is still its document's, for a consumer that can wait.
    try std.testing.expectEqual(@as(u32, 1), document.entry.?.refs);
}

test "Fetch step 11 reads the header list before steps 12 and 14 add Accept and Accept-Language: an XHR's request consumes a preload (GH #395)" {
    const allocator = std.testing.allocator;
    var document: TestDocument = .{};
    defer document.deinit();
    var reports: TestTimingReports = .{};
    document.entry = try document_resources.Entry.create(allocator, true);
    {
        // An XMLHttpRequest's request: the unsafe-request flag set, mode
        // "cors", no author request headers - step 11 applies to it.
        const xhr = try documentRequest(&document, &reports);
        defer xhr.deinit();
        xhr.unsafe_request = true;
        xhr.mode = .cors;
        xhr.destination = .empty;
        xhr.initiator_type = .xmlhttprequest;
        const job = try FetchJob.create(allocator, xhr, false, .{});
        defer job.destroy();
        job.can_wait_for_document_resource = true;
        try std.testing.expect(try job.start() == .document_resource);
        try std.testing.expectEqual(@as(?bool, true), document.offered_can_wait);
    }
    document.offered_can_wait = null;
    {
        // One with an author request header does not ("the unsafe-request
        // flag is not set or request's header list is empty").
        const xhr = try documentRequest(&document, &reports);
        defer xhr.deinit();
        xhr.unsafe_request = true;
        xhr.mode = .cors;
        xhr.destination = .empty;
        xhr.initiator_type = .xmlhttprequest;
        try xhr.header_list.append("X-Test", "1");
        const job = try FetchJob.create(allocator, xhr, false, .{});
        defer job.destroy();
        job.can_wait_for_document_resource = true;
        try std.testing.expect(try job.start() != .document_resource);
        try std.testing.expectEqual(@as(?bool, null), document.offered_can_wait);
    }
}

test "the blocking driver does not wait for a pending candidate a route answers anyway: it fetches" {
    const allocator = std.testing.allocator;
    var document: TestDocument = .{ .answers_pending_anyway = true };
    defer document.deinit();
    var reports: TestTimingReports = .{};
    document.entry = try document_resources.Entry.create(allocator, false);
    const request = try documentRequest(&document, &reports);
    defer request.deinit();
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    try std.testing.expect(try job.start() == .document_resource);
    try std.testing.expect(try job.abandonDocumentResource() == .network);
}

test "fetch response handover: a request with an initiator type reports its timing to its client's global, once" {
    const allocator = std.testing.allocator;
    var reports: TestTimingReports = .{};
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.initiator_type = .fetch;
    request.timing_reporter = .{ .context = &reports, .report = &TestTimingReports.report };
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    const step = try job.start();
    try std.testing.expect(step == .network);
    const done = try job.resumeNetwork(testAnswer(204));
    try std.testing.expect(done == .done);
    try std.testing.expectEqual(@as(usize, 1), reports.count);
    try std.testing.expectEqualStrings("http://a.test/x", reports.url[0..reports.url_len]);
    try std.testing.expectEqual(internal_request.InitiatorType.fetch, reports.initiator.?);
    try std.testing.expectEqual(@as(u16, 204), reports.status);
    try std.testing.expect(reports.start_time > 0);
}

test "fetch response handover: no initiator type, or a scheme that is not HTTP(S), reports nothing" {
    const allocator = std.testing.allocator;
    var reports: TestTimingReports = .{};
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        request.timing_reporter = .{ .context = &reports, .report = &TestTimingReports.report };
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        _ = try job.start();
        _ = try job.resumeNetwork(testAnswer(200));
    }
    {
        const request = try InternalRequest.init(allocator, "data:,hello");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        request.initiator_type = .fetch;
        request.timing_reporter = .{ .context = &reports, .report = &TestTimingReports.report };
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        try std.testing.expect(try job.start() == .done);
    }
    try std.testing.expectEqual(@as(usize, 0), reports.count);
}

test "fetch result: the request's referrer as main fetch determined it" {
    const allocator = std.testing.allocator;
    // Same origin, the default policy (strict-origin-when-cross-origin): the
    // referrer stripped for use as a referrer - its fragment gone.
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        try request.setReferrerUrl("http://a.test/page?q=1#frag");
        const job = try FetchJob.create(allocator, request, false, .{ .report_referrer = true });
        defer job.destroy();
        try std.testing.expect(try job.start() == .network);
        try std.testing.expect(try job.resumeNetwork(testAnswer(200)) == .done);
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expectEqualStrings("http://a.test/page?q=1", result.referrer.?);
    }
    // Cross origin, the same policy: the referrer's origin only.
    {
        const request = try InternalRequest.init(allocator, "http://b.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        try request.setReferrerUrl("http://a.test/page?q=1");
        const job = try FetchJob.create(allocator, request, false, .{ .report_referrer = true });
        defer job.destroy();
        try std.testing.expect(try job.start() == .network);
        try std.testing.expect(try job.resumeNetwork(testAnswer(200)) == .done);
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expectEqualStrings("http://a.test/", result.referrer.?);
    }
    // "no-referrer", and a policy that sends none: no referrer.
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        request.setReferrer(.no_referrer);
        const job = try FetchJob.create(allocator, request, false, .{ .report_referrer = true });
        defer job.destroy();
        _ = try job.start();
        _ = try job.resumeNetwork(testAnswer(200));
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expect(result.referrer == null);
    }
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        try request.setReferrerUrl("http://a.test/page");
        request.referrer_policy = .no_referrer;
        const job = try FetchJob.create(allocator, request, false, .{ .report_referrer = true });
        defer job.destroy();
        _ = try job.start();
        _ = try job.resumeNetwork(testAnswer(200));
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expect(result.referrer == null);
    }
    // Not asked for: none, whatever the request's referrer - the callers that
    // take a result apart without FetchResult.deinit never see one to free.
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        try request.setReferrerUrl("http://a.test/page");
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        _ = try job.start();
        _ = try job.resumeNetwork(testAnswer(200));
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expect(result.referrer == null);
    }
}

/// A route's owner for the tests: Handle Fetch hands every request to a
/// "service worker" (or to none), and the test answers as the worker would.
const TestServiceWorkers = struct {
    handles: bool = true,
    asked: u32 = 0,
    /// The worker side's reference to the last call.
    call: ?*service_worker_fetch.Call = null,

    fn route(self: *TestServiceWorkers) internal_request.ServiceWorkerRoute {
        return .{ .context = self, .client = 7, .handle = handle };
    }

    fn handle(context: *anyopaque, request: *const InternalRequest, client: u64) std.mem.Allocator.Error!service_worker_fetch.Route.Start {
        const self: *TestServiceWorkers = @ptrCast(@alignCast(context));
        _ = request;
        std.debug.assert(client == 7);
        self.asked += 1;
        if (!self.handles) return .network;
        const call = try service_worker_fetch.Call.create(std.testing.allocator);
        self.call = call;
        return .{ .call = call };
    }

    /// The worker answers the last call and lets go of it.
    fn answer(self: *TestServiceWorkers, value: service_worker_fetch.Call.Answer) void {
        const call = self.call.?;
        self.call = null;
        call.answer(value);
        call.release();
    }
};

fn testServiceWorkerResponse(status: u16) !*InternalResponse {
    const response = try InternalResponse.init(std.testing.allocator);
    response.status = status;
    return response;
}

test "HTTP fetch step 3: Handle Fetch returning null goes to the network, and the network's redirects never reach a service worker" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{ .handles = false };
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.service_worker = workers.route();
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    try std.testing.expect(try job.start() == .network);
    try std.testing.expectEqual(@as(u32, 1), workers.asked);
    // Step 4.2: a request that follows redirects is "none" from here: the
    // recursive main fetch of a redirect the network answers asks no one.
    try std.testing.expectEqual(internal_request.ServiceWorkersMode.none, request.service_workers_mode);

    // A request whose mode is "none" never asks.
    const other = try InternalRequest.init(allocator, "http://a.test/y");
    defer other.deinit();
    try other.setOrigin("http://a.test");
    other.service_worker = workers.route();
    other.service_workers_mode = .none;
    const other_job = try FetchJob.create(allocator, other, false, .{});
    defer other_job.destroy();
    try std.testing.expect(try other_job.start() == .network);
    try std.testing.expectEqual(@as(u32, 1), workers.asked);
}

test "HTTP fetch step 3.5: a service worker's response is fetch's, with no network step and its start time recorded" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.service_worker = workers.route();
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    const step = try job.start();
    try std.testing.expect(step == .service_worker);
    workers.answer(.{ .response = .{ .response = try testServiceWorkerResponse(201) } });
    const answer = step.service_worker.take().?;
    const done = try job.resumeServiceWorker(.{ .response = answer.response.response });
    try std.testing.expect(done == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(@as(u16, 201), result.response.status);
    // Main fetch step 14 filtered the service worker's new Response().
    try std.testing.expectEqual(internal_response.ResponseType.basic, result.response.response_type);
    try std.testing.expect(result.timing_info.final_service_worker_start_time > 0);
}

test "HTTP fetch step 3: a fallback answer goes to the network; a network error answer is fetch's" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        request.service_worker = workers.route();
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        const step = try job.start();
        workers.answer(.fallback);
        _ = step.service_worker.take().?;
        try std.testing.expect(try job.resumeServiceWorker(.fallback) == .network);
        try std.testing.expect(try job.resumeNetwork(testAnswer(200)) == .done);
    }
    {
        const request = try InternalRequest.init(allocator, "http://a.test/x");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        request.service_worker = workers.route();
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        const step = try job.start();
        workers.answer(.network_error);
        _ = step.service_worker.take().?;
        try std.testing.expect(try job.resumeServiceWorker(.network_error) == .done);
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expectEqual(internal_response.ResponseType.@"error", result.response.response_type);
    }
}

/// A stream body's producer that counts its cancels (fetch()'s UploadPump in
/// production): the request's body still arriving through a pipe.
const StreamBody = struct {
    cancels: u32 = 0,
    source: *@import("../internal/body_pipe.zig").PipeSource = undefined,

    fn cancel(context: *anyopaque) void {
        const self: *StreamBody = @ptrCast(@alignCast(context));
        self.cancels += 1;
    }

    /// Give `request` a POST body of no source whose bytes arrive through a
    /// pipe of this source.
    fn attach(self: *StreamBody, request: *InternalRequest) !void {
        const allocator = std.testing.allocator;
        self.source = try @import("../internal/body_pipe.zig").PipeSource.create(allocator);
        self.source.producer = .{ .context = self, .cancel = cancel };
        const pipe = try self.source.branch();
        const body = try @import("../internal/body.zig").Body.fromPipe(allocator, pipe);
        try request.setMethod("POST");
        request.body = .{ .body = body };
    }
};

test "HTTP fetch step 4 waits for a stream request body still arriving, then sends its bytes" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://a.test/x");
    defer request.deinit();
    try request.setOrigin("https://a.test");
    var stream: StreamBody = .{};
    try stream.attach(request);
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    try std.testing.expect(try job.start() == .request_body);
    try std.testing.expect(job.requestBodyArriving());
    stream.source.push("ab");
    stream.source.push("cd");
    stream.source.finish();
    const step = try job.resumeRequestBody();
    try std.testing.expect(step == .network);
    try std.testing.expectEqualStrings("abcd", step.network.request.body.?);
    // Still a stream's body: no source (HTTP-network fetch step 8.3).
    try std.testing.expect(request.body.?.body.source == .none);
    try std.testing.expect(step.network.request.require_http2);
    // And a null length, read whole or not ("extract a body": a
    // ReadableStream's length is null), so HTTP-network-or-cache fetch steps
    // 8.5-8.9 append no Content-Length (GH #23 c, ruling smalls5-3).
    try std.testing.expect(request.body.?.body.length == null);
    for (step.network.request.headers) |header| try std.testing.expect(!std.ascii.eqlIgnoreCase(header.name, "Content-Length"));
    try std.testing.expectEqual(@as(u32, 0), stream.cancels);
}

test "a stream request body that fails before it has arrived is a network error" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "https://a.test/x");
    defer request.deinit();
    try request.setOrigin("https://a.test");
    var stream: StreamBody = .{};
    try stream.attach(request);
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    try std.testing.expect(try job.start() == .request_body);
    stream.source.push("a");
    stream.source.fail(.{ .kind = .network });
    try std.testing.expect(try job.resumeRequestBody() == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(internal_response.ResponseType.@"error", result.response.response_type);
}

test "HTTP fetch step 3.5.4: a service worker's response cancels the request's stream body; a fallback keeps it for the network" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    {
        const request = try InternalRequest.init(allocator, "https://a.test/x");
        defer request.deinit();
        try request.setOrigin("https://a.test");
        request.service_worker = workers.route();
        var stream: StreamBody = .{};
        try stream.attach(request);
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        const step = try job.start();
        try std.testing.expect(step == .service_worker);
        workers.answer(.{ .response = .{ .response = try testServiceWorkerResponse(200) } });
        const answer = step.service_worker.take().?;
        try std.testing.expect(try job.resumeServiceWorker(.{ .response = answer.response.response }) == .done);
        // The request's branch went, its last reader: the stream's producer
        // is cancelled.
        try std.testing.expectEqual(@as(u32, 1), stream.cancels);
        try std.testing.expect(!job.requestBodyArriving());
        var result = job.takeResult();
        result.deinit();
    }
    {
        const request = try InternalRequest.init(allocator, "https://a.test/x");
        defer request.deinit();
        try request.setOrigin("https://a.test");
        request.service_worker = workers.route();
        var stream: StreamBody = .{};
        try stream.attach(request);
        const job = try FetchJob.create(allocator, request, false, .{});
        defer job.destroy();
        const step = try job.start();
        workers.answer(.fallback);
        _ = step.service_worker.take().?;
        // Step 4: the network, once the body has arrived.
        try std.testing.expect(try job.resumeServiceWorker(.fallback) == .request_body);
        try std.testing.expectEqual(@as(u32, 0), stream.cancels);
        stream.source.push("z");
        stream.source.finish();
        const sent = try job.resumeRequestBody();
        try std.testing.expectEqualStrings("z", sent.network.request.body.?);
    }
}

test "HTTP fetch step 3.5.7: a response the request may not use is a network error" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.mode = .same_origin;
    request.service_worker = workers.route();
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    const step = try job.start();
    const cors = try testServiceWorkerResponse(200);
    cors.response_type = .cors;
    workers.answer(.{ .response = .{ .response = cors } });
    const answer = step.service_worker.take().?;
    try std.testing.expect(try job.resumeServiceWorker(.{ .response = answer.response.response }) == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(internal_response.ResponseType.@"error", result.response.response_type);
}

test "a service worker's redirect is followed by main fetch again, which asks the service worker again" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.service_worker = workers.route();
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    const first = try job.start();
    const redirect = try testServiceWorkerResponse(302);
    // Response.redirect() makes an absolute Location: a service worker's
    // response has no URL to resolve a relative one against.
    try redirect.header_list.append("Location", "http://a.test/y");
    workers.answer(.{ .response = .{ .response = redirect } });
    const answer = first.service_worker.take().?;
    const second = try job.resumeServiceWorker(.{ .response = answer.response.response });
    try std.testing.expect(second == .service_worker);
    try std.testing.expectEqual(@as(u32, 2), workers.asked);
    try std.testing.expectEqualStrings("http://a.test/y", request.currentUrl());
    workers.answer(.{ .response = .{ .response = try testServiceWorkerResponse(200) } });
    const final = second.service_worker.take().?;
    try std.testing.expect(try job.resumeServiceWorker(.{ .response = final.response.response }) == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(@as(usize, 2), result.response.url_list.items.len);
}

test "a fetch ended while a service worker answers abandons the call: the late answer is freed" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.service_worker = workers.route();
    const job = try FetchJob.create(allocator, request, false, .{});
    try std.testing.expect(try job.start() == .service_worker);
    job.destroy();
    try std.testing.expect(workers.call.?.isAbandoned());
    workers.answer(.{ .response = .{ .response = try testServiceWorkerResponse(200) } });
}

fn testRedirect(status: u16, location: []const u8) NetworkResponse {
    var answer = testAnswer(status);
    std.testing.allocator.free(answer.headers);
    answer.headers = std.testing.allocator.alloc(NetworkResponse.Header, 1) catch unreachable;
    answer.headers[0] = .{
        .name = std.testing.allocator.dupe(u8, "Location") catch unreachable,
        .value = std.testing.allocator.dupe(u8, location) catch unreachable,
    };
    return answer;
}

test "HTTP fetch step 6 manual, a navigation: the redirect response itself is handed over, and the next manual redirect runs the next hop" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.mode = .navigate;
    request.destination = .iframe;
    request.redirect_mode = .manual;
    const job = try FetchJob.create(allocator, request, false, .{ .follows_manual_redirects = true });
    defer job.destroy();
    try std.testing.expect(try job.start() == .network);
    try std.testing.expect(try job.resumeNetwork(testRedirect(302, "/y")) == .done);
    {
        var hop = job.takeResult();
        defer hop.deinit();
        // Not an opaque-redirect: the response, which HTML reads.
        try std.testing.expectEqual(@as(u16, 302), hop.response.status);
        try std.testing.expect(hop.response.response_type != .opaqueredirect);
    }
    try std.testing.expectEqualStrings("http://a.test/y", job.nextManualRedirectUrl().?);
    // Process the next manual redirect: the next hop's request goes out.
    try std.testing.expect(try job.processNextManualRedirect() == .network);
    try std.testing.expectEqualStrings("http://a.test/y", request.currentUrl());
    try std.testing.expectEqual(@as(u32, 1), request.redirect_count);
    try std.testing.expect(try job.resumeNetwork(testAnswer(200)) == .done);
    try std.testing.expect(job.nextManualRedirectUrl() == null);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(@as(u16, 200), result.response.status);
    try std.testing.expectEqual(@as(usize, 2), result.response.url_list.items.len);
}

test "HTTP fetch step 6 manual, not a navigation: an opaque-redirect, with no next manual redirect" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.mode = .same_origin;
    request.redirect_mode = .manual;
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    _ = try job.start();
    try std.testing.expect(try job.resumeNetwork(testRedirect(302, "/y")) == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(internal_response.ResponseType.opaqueredirect, result.response.response_type);
    try std.testing.expect(!job.hasNextManualRedirect());
}

test "a navigation's manual redirect with no Location is the response, with nothing to follow" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.mode = .navigate;
    request.destination = .iframe;
    request.redirect_mode = .manual;
    const job = try FetchJob.create(allocator, request, false, .{ .follows_manual_redirects = true });
    defer job.destroy();
    _ = try job.start();
    try std.testing.expect(try job.resumeNetwork(testAnswer(302)) == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(@as(u16, 302), result.response.status);
    try std.testing.expect(!job.hasNextManualRedirect());
}

test "an uncontrolled navigation's redirect chain followed by hand ends where following it ends: final URL, URL list, redirect count, timing" {
    const allocator = std.testing.allocator;
    var finals: [2]struct { url: [64]u8 = undefined, url_len: usize = 0, hops: usize = 0, redirects: u32 = 0, redirect_end: bool = false } = .{ .{}, .{} };
    for ([_]internal_request.RedirectMode{ .follow, .manual }, 0..) |mode, i| {
        const request = try InternalRequest.init(allocator, "http://a.test/one");
        defer request.deinit();
        try request.setOrigin("http://a.test");
        request.mode = .navigate;
        request.destination = .iframe;
        request.redirect_mode = mode;
        const job = try FetchJob.create(allocator, request, false, .{ .follows_manual_redirects = true });
        defer job.destroy();
        try std.testing.expect(try job.start() == .network);
        var step = try job.resumeNetwork(testRedirect(302, "http://b.test/two"));
        if (mode == .manual) {
            try std.testing.expect(step == .done);
            var hop = job.takeResult();
            hop.deinit();
            step = try job.processNextManualRedirect();
        }
        try std.testing.expect(step == .network);
        step = try job.resumeNetwork(testRedirect(301, "/three"));
        if (mode == .manual) {
            try std.testing.expect(step == .done);
            var hop = job.takeResult();
            hop.deinit();
            step = try job.processNextManualRedirect();
        }
        try std.testing.expect(step == .network);
        try std.testing.expect(try job.resumeNetwork(testAnswer(200)) == .done);
        var result = job.takeResult();
        defer result.deinit();
        const final_url = result.response.url().?;
        @memcpy(finals[i].url[0..final_url.len], final_url);
        finals[i].url_len = final_url.len;
        finals[i].hops = result.response.url_list.items.len;
        finals[i].redirects = request.redirect_count;
        finals[i].redirect_end = result.timing_info.redirect_end_time > 0;
    }
    try std.testing.expectEqualStrings(finals[0].url[0..finals[0].url_len], finals[1].url[0..finals[1].url_len]);
    try std.testing.expectEqualStrings("http://b.test/three", finals[1].url[0..finals[1].url_len]);
    try std.testing.expectEqual(finals[0].hops, finals[1].hops);
    try std.testing.expectEqual(@as(usize, 3), finals[1].hops);
    try std.testing.expectEqual(finals[0].redirects, finals[1].redirects);
    try std.testing.expectEqual(finals[0].redirect_end, finals[1].redirect_end);
}

test "a service worker sees every hop of a navigation followed by hand; its own redirect is a hop too" {
    const allocator = std.testing.allocator;
    var workers: TestServiceWorkers = .{};
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.mode = .navigate;
    request.destination = .iframe;
    request.redirect_mode = .manual;
    request.service_worker = workers.route();
    const job = try FetchJob.create(allocator, request, false, .{ .follows_manual_redirects = true });
    defer job.destroy();
    const first = try job.start();
    try std.testing.expect(first == .service_worker);
    // The worker answers with Response.redirect(): handed over as it is.
    const redirect = try testServiceWorkerResponse(302);
    try redirect.header_list.append("Location", "http://a.test/y");
    workers.answer(.{ .response = .{ .response = redirect } });
    const answer = first.service_worker.take().?;
    try std.testing.expect(try job.resumeServiceWorker(.{ .response = answer.response.response }) == .done);
    {
        var hop = job.takeResult();
        defer hop.deinit();
        try std.testing.expectEqual(@as(u16, 302), hop.response.status);
    }
    // The next hop asks the worker again; it falls back; the network's 302
    // is a hop of its own, which the worker sees in turn.
    const second = try job.processNextManualRedirect();
    try std.testing.expect(second == .service_worker);
    try std.testing.expectEqual(@as(u32, 2), workers.asked);
    workers.answer(.fallback);
    _ = second.service_worker.take().?;
    try std.testing.expect(try job.resumeServiceWorker(.fallback) == .network);
    try std.testing.expectEqual(internal_request.ServiceWorkersMode.all, request.service_workers_mode);
    try std.testing.expect(try job.resumeNetwork(testRedirect(302, "http://a.test/z")) == .done);
    {
        var hop = job.takeResult();
        defer hop.deinit();
    }
    const third = try job.processNextManualRedirect();
    try std.testing.expect(third == .service_worker);
    try std.testing.expectEqual(@as(u32, 3), workers.asked);
    try std.testing.expectEqualStrings("http://a.test/z", request.currentUrl());
    workers.answer(.{ .response = .{ .response = try testServiceWorkerResponse(200) } });
    const final = third.service_worker.take().?;
    try std.testing.expect(try job.resumeServiceWorker(.{ .response = final.response.response }) == .done);
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(@as(u16, 200), result.response.status);
}

test "a hop main fetch blocks when the fetch follows it (mixed content) is blocked the same when the navigation follows it by hand" {
    const allocator = std.testing.allocator;
    for ([_]internal_request.RedirectMode{ .follow, .manual }) |mode| {
        const request = try InternalRequest.init(allocator, "https://a.test/x");
        defer request.deinit();
        try request.setOrigin("https://a.test");
        request.mode = .navigate;
        request.destination = .iframe;
        request.redirect_mode = mode;
        request.prohibits_mixed_security_contexts = true;
        const job = try FetchJob.create(allocator, request, false, .{ .follows_manual_redirects = true });
        defer job.destroy();
        try std.testing.expect(try job.start() == .network);
        var step = try job.resumeNetwork(testRedirect(302, "http://b.test/y"));
        if (mode == .manual) {
            try std.testing.expect(step == .done);
            var hop = job.takeResult();
            hop.deinit();
            step = try job.processNextManualRedirect();
        }
        // Main fetch step 4's mixed content check, for the next hop: no
        // request goes out, a network error is the answer.
        try std.testing.expect(step == .done);
        var result = job.takeResult();
        defer result.deinit();
        try std.testing.expectEqual(internal_response.ResponseType.@"error", result.response.response_type);
    }
}

test "a navigate request whose client follows no manual redirects (a navigation preload's) gets an opaque-redirect" {
    const allocator = std.testing.allocator;
    const request = try InternalRequest.init(allocator, "http://a.test/x");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.mode = .navigate;
    request.destination = .iframe;
    request.redirect_mode = .manual;
    const job = try FetchJob.create(allocator, request, false, .{});
    defer job.destroy();
    _ = try job.start();
    try std.testing.expect(try job.resumeNetwork(testRedirect(302, "/y")) == .done);
    try std.testing.expect(!job.hasNextManualRedirect());
    var result = job.takeResult();
    defer result.deinit();
    try std.testing.expectEqual(internal_response.ResponseType.opaqueredirect, result.response.response_type);
}
