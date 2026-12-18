//! One HTTP-network-or-cache fetch's use of the HTTP cache (Fetch 4.6): the
//! lookup before the network (steps 24-26), and after it the invalidation,
//! the 304 and the store (steps 11.3-11.5). Chromium's name for it:
//! HttpCache::Transaction.
//!
//! `begin` runs where step 26 does - after steps 8.11-8.21 have made
//! httpRequest's header list, which a Vary-nominated field may be in (Origin,
//! Cookie, User-Agent...) - and says what happens next: the stored response
//! is the response, the network is asked (with the validators to send, when
//! revalidating), or only-if-cached found nothing. `afterNetwork` takes the
//! network's response.
//!
//! A response whose body is still arriving is stored when its body has
//! ended (Blink and Gecko store at the end too): a `Writer` observes the
//! body's PipeSource - each chunk, then the end - and publishes the stored
//! response once the body finished; a failure, an abort or every reader
//! leaving drops it. It is no reader of the body, so it never holds the
//! network back or keeps it going.
//!
//! A request for a key whose response is on its way waits for it (GitHub
//! #570, [ruling hc1-1]; http_cache.zig `InFlight`): a GET whose request is
//! out registers (`requestSent`) until its response is stored or never will
//! be, and `begin` answers a request it would send to the network `.wait`
//! while one is registered - then the request begins again, and finds the
//! response stored, or asks the network. RFC 9111 4 allows it ("collapse
//! requests"); Fetch's step 26.1 leaves "selecting a response" to it. The
//! three engines:
//! - Chromium queues every transaction for an active entry behind the one in
//!   its headers phase, up to 20 s (net/http/http_cache_transaction.cc
//!   DoAddToEntry, AddCacheLockTimeoutHandler; on ERR_CACHE_LOCK_TIMEOUT
//!   "The cache is busy, bypass it for this transaction"), then lets a GET
//!   join the entry's shared Writers and read the body as it arrives
//!   (http_cache.cc ProcessDoneHeadersQueue, CanTransactionJoinExisting-
//!   Writers); the network transaction outlives the writer that started it
//!   while any other remains (http_cache_writers.cc RemoveTransaction).
//! - Gecko holds every consumer while the entry's headers are written
//!   (cache2/CacheEntry.cpp InvokeCallback), then reads a resumable entry
//!   concurrently and waits for a non-resumable one to finish
//!   (nsHttpChannel::OnCacheEntryCheck, RECHECK_AFTER_WRITE_FINISHED) - but
//!   a navigation, which goes to the network - bounded by 20 s in all
//!   (network.cache.entry_wait_timeout_ms) and by a writer suspended 5 s
//!   (network.cache.suspended_writer_delay_ms).
//! - WebKit never waits (NetworkProcess/cache/NetworkCache.cpp
//!   Cache::retrieve): each request goes to the network.
//! Crane waits for the end - Gecko's non-resumable case, for navigations
//! too - and does not join: a joiner is handed the response at its headers
//! and reads the body as the writer's transfer brings it, but that transfer
//! is its writer's fetch's, on its writer's agent's scheduler, and ends when
//! that fetch's client aborts or its agent ends (a worker terminated, a tab
//! closed) - failing every joiner's body halfway, with no Range request to
//! resume it (no partial content is stored; Gecko joins only a resumable
//! entry). A waiter has been handed nothing: when the writer fails, it asks
//! the network. A response that needs validation is waited for to its end
//! too when it has a validator, and its waiter then revalidates it (GitHub
//! #588; `store`); with none, its waiters ask the network at its headers
//! (GitHub #583). Navigations wait too: consuming the response a prefetch is
//! bringing is what a prefetch is for (preload/prefetch-document.html), and
//! the bounds (`Config.in_flight_wait_ms`, `in_flight_stall_ms`) cap the
//! wait.
//!
//! A response HTTP fetch has still to check is stored on hold (GitHub #569,
//! [ruling orb1-3]): HTTP fetch step 4.4's opaque-response-safelist check
//! (whatwg/fetch#1755; algorithms/orb.zig) runs on the response this step
//! returns, after its store, and may block it - and it decides only once it
//! has read the body's first 8096 bytes or its end (all of it, for its step
//! 15). A response the fetch blocks must never be served from the cache: a
//! `.hold` store (`afterNetworkWith`) keeps its entry unpublished - and its
//! in-flight record unsettled, so its waiters keep waiting - until the fetch
//! `commit`s it (the check allowed it) or drops it (`deinit`: blocked, or the
//! fetch went first). The PR is silent on the cache; the engines keep a
//! blocked response out: Chromium aborts the request before the cache
//! entry is complete (services/network/url_loader.cc URLLoader::
//! BlockResponseForOrb: AbortAndCloseConnection), Gecko dooms an entry it
//! wrote whole (nsHttpChannel::CloseCacheEntry). A hold publishes nothing
//! it may have to take back, where a doom after the publish leaves a moment
//! in which another agent's waiter, on another thread, is served the
//! response.
//!
//! Spec: https://fetch.spec.whatwg.org/#http-network-or-cache-fetch
//!       https://www.rfc-editor.org/rfc/rfc9111 (sections cited per step)

const std = @import("std");
const Allocator = std.mem.Allocator;
const invariant = @import("invariant");
const internal_request = @import("../internal/request.zig");
const InternalRequest = internal_request.InternalRequest;
const CacheMode = internal_request.CacheMode;
const internal_response = @import("../internal/response.zig");
const InternalResponse = internal_response.InternalResponse;
const Body = @import("../internal/body.zig").Body;
const body_pipe = @import("../internal/body_pipe.zig");
const http_cache = @import("http_cache.zig");
const HttpCache = http_cache.HttpCache;
pub const InFlight = http_cache.InFlight;
const WriteOutcome = http_cache.WriteOutcome;
const stored_response = @import("stored_response.zig");
const StoredResponse = stored_response.StoredResponse;
const HeaderView = @import("header_view.zig").HeaderView;
const Directives = @import("cache_control.zig").Directives;
const freshness = @import("freshness.zig");
const http_fetch = @import("../algorithms/http_fetch.zig");
const content_coding = @import("../content_coding/root.zig");

pub const Transaction = struct {
    /// The request's Browser's cache. BORROWED: the network context it is on
    /// outlives every fetch of the Browser.
    cache: *HttpCache,
    /// The key. BORROWED from the request, which outlives the transaction.
    partition: []const u8,
    url: []const u8,
    /// The key's third part: the request's includeCredentials (steps
    /// 8.3-8.4; http_cache.zig says why the cache keys on it).
    credentialed: bool,
    method: Method,
    /// The cache mode after steps 8.16 and 25.
    mode: CacheMode,
    /// Step 5's storedResponse, while the network decides about it (one
    /// reference). Null when there is none.
    stored: ?*StoredResponse = null,
    /// Step 7's revalidatingFlag.
    revalidating: bool = false,
    /// RFC 9111 4.2.3's request_time.
    request_time: i64,
    /// Its request's address: whose registration is whose (a fetch never
    /// waits for its own response).
    owner: usize,
    /// Its registration while its request is out (`requestSent`): the
    /// writer's reference to the record waiters wait on, settled when its
    /// response is stored or will not be - here, or by the body's `Writer`.
    in_flight: ?*InFlight = null,
    /// `afterNetworkWith(.hold)`'s store, until `commit` or `deinit`: a
    /// whole body's entry, unpublished (the transaction's reference), or the
    /// Writer of a body still arriving, which publishes nothing until then.
    held_entry: ?*StoredResponse = null,
    held_writer: ?*Writer = null,
    /// How its write ended, as `afterNetwork` found it: told to the cache
    /// when the write settles (`endWrite`; GitHub #583's `ReuseMemo`).
    outcome: WriteOutcome = .unknown,

    pub const Method = enum { get, other_safe, unsafe };

    /// What `afterNetworkWith` may do beyond `afterNetwork`.
    pub const AfterNetwork = struct {
        /// HTTP fetch will check the response before it is handed on (the
        /// opaque-response-safelist check): its store waits for `commit`.
        hold: bool = false,
    };

    /// What `beginWith` may do beyond `begin`.
    pub const Options = struct {
        /// The caller can wait for a response on its way (`Begin.wait`):
        /// a fetch on an event loop, which asks again every turn. A blocking
        /// fetch cannot - the response may be its own thread's to bring.
        may_wait: bool = false,
    };

    pub const Begin = union(enum) {
        /// The cache has nothing to do with this request: no cache, no
        /// network partition key (step 25: "no-store"), cache mode
        /// "no-store", a request directive no-store, a range request, or a
        /// safe method other than GET.
        bypass,
        /// Step 26.2.2.3 (or 26.2.2.2's otherwise): the stored response is
        /// the response, its cache state "local". OWNED.
        response: *InternalResponse,
        /// Step 11.1: only-if-cached and no usable stored response.
        network_error,
        /// Step 11: to the network, then `afterNetwork`. The validators to
        /// send, if any, are BORROWED from the transaction's stored
        /// response, which it holds until `deinit`.
        network: Network,
        /// Step 26.1, collapsed (RFC 9111 4): the cache has no response it
        /// may answer with, but one for the key is on its way - another
        /// fetch's request is out. Wait until the record `isSettled` (or a
        /// bound in it passes), then begin again. OWNED: one reference.
        wait: *InFlight,
    };

    pub const Network = struct {
        transaction: Transaction,
        if_none_match: ?[]const u8 = null,
        if_modified_since: ?[]const u8 = null,
    };

    /// Steps 24-26 for `request`, whose httpRequest header list is
    /// `headers`, at `now` (seconds since the epoch).
    pub fn begin(allocator: Allocator, request: *const InternalRequest, headers: HeaderView, now: i64) Allocator.Error!Begin {
        return beginWith(allocator, request, headers, now, .{});
    }

    /// `begin`, with `options`.
    pub fn beginWith(allocator: Allocator, request: *const InternalRequest, headers: HeaderView, now: i64, options: Options) Allocator.Error!Begin {
        // 24-25: the HTTP cache partition of the request's network partition
        // key; none - no cache, or no key - is "no-store" (and 11.3 has no
        // cache to invalidate). A request without a key never shares a
        // partition (docs/lessons/architecture-a-missing-partition-key-is-
        // not-a-shared-cache-partition.md).
        const network = request.network orelse return .bypass;
        const cache = network.http_cache orelse return .bypass;
        const partition = request.network_partition_key orelse return .bypass;
        const method = methodOf(request.method);
        var transaction: Transaction = .{
            .cache = cache,
            .partition = partition,
            .url = http_cache.keyUrl(request.currentUrl()),
            .credentialed = http_fetch.httpNetworkFetchUsesCookies(request),
            .method = method,
            .mode = effectiveMode(request),
            .request_time = now,
            .owner = @intFromPtr(request),
        };
        // What this cache never answers, only-if-cached included: then there
        // is no stored response to use - a network error (11.1) - rather
        // than the network.
        const unanswerable: Begin = if (transaction.mode == .only_if_cached) .network_error else .bypass;
        switch (method) {
            // RFC 9111 4: "A cache MUST write through requests with methods
            // that are unsafe" - and invalidate after (11.3).
            .unsafe => return .{ .network = .{ .transaction = transaction } },
            // Only GET is stored or looked up: Chromium and Gecko key GET.
            // A stored GET answering HEAD (RFC 9111 4.3.5's freshening by
            // HEAD too) is not done here.
            .other_safe => return unanswerable,
            .get => {},
        }
        // Partial content is neither stored nor served (stated: RFC 9111
        // 3.3-3.4 are not implemented, and Fetch 4.6's note says it "is not
        // widely supported by browser caches").
        if (headers.contains("Range")) return unanswerable;
        const directives = requestDirectives(headers);
        // "no-store": "Fetch behaves as if there is no HTTP cache at all".
        if (transaction.mode == .no_store) return .bypass;
        // A request no-store directive likewise (RFC 9111 5.2.1.5): Firefox
        // 158 and Safari 27 pass fetch/http-cache/cc-request.any.html
        // "doesn't reuse fresh response when request contains
        // Cache-Control: no-store", Chrome 155 fails it (wpt.fyi 23b0b89b1a)
        // - the majority (golden rule 2).
        if (directives.no_store) return unanswerable;
        // 26: "If httpRequest's cache mode is neither "no-store" nor
        // "reload"" - reload goes to the network and stores (11.5).
        if (transaction.mode == .reload) return .{ .network = .{ .transaction = transaction } };

        // 26.1: select a stored response, possibly needing validation - and
        // the response on its way for the key, which a request that would
        // otherwise ask the network waits for (RFC 9111 4's collapsed
        // requests; the module's comment says when).
        const found = cache.select(partition, transaction.url, transaction.credentialed, options.may_wait and waitsForWrites(transaction.mode, directives));
        // Never its own: a 401's or a 421's retry runs this step again with
        // the request whose response it registered.
        var in_flight: ?*InFlight = found.in_flight;
        if (in_flight) |f| if (f.owner == transaction.owner) {
            f.release();
            in_flight = null;
        };
        var waiting = false;
        defer if (in_flight) |f| if (!waiting) f.release();
        const stored = found.stored orelse {
            if (in_flight) |f| {
                waiting = true;
                f.noteWaiter();
                return .{ .wait = f };
            }
            if (transaction.mode == .only_if_cached) return .network_error;
            return .{ .network = .{ .transaction = transaction } };
        };
        // RFC 9111 4.1: a stored response whose Vary fields do not match
        // needs validation in every mode, and only its ETag can vouch for it
        // - a date cannot speak for another variant. Chromium's
        // HttpCache::Transaction::RequiresValidation (vary_mismatch_ ->
        // VALIDATION_SYNCHRONOUS, ahead of LOAD_SKIP_CACHE_VALIDATION) and
        // ConditionalizeRequest ("Can't rely on last-modified if vary is
        // different"). only-if-cached cannot validate: a network error.
        if (!stored.varyMatches(headers)) {
            // The response on its way may be this request's variant.
            if (in_flight) |f| {
                stored.release();
                waiting = true;
                f.noteWaiter();
                return .{ .wait = f };
            }
            if (transaction.mode == .only_if_cached) {
                stored.release();
                return .network_error;
            }
            const etag = stored.header("ETag") orelse {
                stored.release();
                return .{ .network = .{ .transaction = transaction } };
            };
            transaction.stored = stored;
            transaction.revalidating = true;
            return .{ .network = .{ .transaction = transaction, .if_none_match = etag } };
        }
        // 26.2.2.1: "If storedResponse is a stale response, then set the
        // revalidatingFlag" - stale, or not to be reused without validation.
        if (needsValidation(stored, directives, transaction.mode, now)) {
            // 26.2.2.2: unless the mode is force-cache or only-if-cached,
            // which use it as it is ("not paying attention to staleness").
            if (transaction.mode != .force_cache and transaction.mode != .only_if_cached) {
                // A revalidation (or a fetch) of the key is out already: its
                // answer freshens or replaces this one.
                if (in_flight) |f| {
                    stored.release();
                    waiting = true;
                    f.noteWaiter();
                    return .{ .wait = f };
                }
                transaction.stored = stored;
                transaction.revalidating = true;
                // RFC 9111 4.3.1: the entity tag (MUST) and the
                // Last-Modified value (SHOULD) of the response validated.
                return .{ .network = .{
                    .transaction = transaction,
                    .if_none_match = stored.header("ETag"),
                    .if_modified_since = stored.header("Last-Modified"),
                } };
            }
        }
        // 26.2.2.3: "set response to storedResponse and set response's cache
        // state to "local"".
        defer stored.release();
        return .{ .response = try responseOf(allocator, stored, request, .local) };
    }

    /// Steps 11.3-11.5 for `response`, HTTP-network fetch's forwardResponse
    /// (taken) to the request sent with `sent`'s header list, received at
    /// `now`: the response HTTP-network-or-cache fetch goes on with.
    pub fn afterNetwork(self: *Transaction, allocator: Allocator, request: *const InternalRequest, sent: HeaderView, response: *InternalResponse, now: i64) Allocator.Error!*InternalResponse {
        return self.afterNetworkWith(allocator, request, sent, response, now, .{});
    }

    /// `afterNetwork`, with `options`. A `.hold` store is published by
    /// `commit` and dropped by `deinit`: the caller keeps the transaction
    /// until one of them (`isHolding`).
    pub fn afterNetworkWith(self: *Transaction, allocator: Allocator, request: *const InternalRequest, sent: HeaderView, response: *InternalResponse, now: i64, options: AfterNetwork) Allocator.Error!*InternalResponse {
        // The response is in: unless its body's Writer took the
        // registration (`store`) or the store is held, it settles on the way
        // out - after a publish, a replace or an invalidation, so a waiter
        // looking again finds what this left.
        if (self.in_flight) |f| f.noteHead();
        defer if (self.held_entry == null) self.endWrite();
        const network_error = response.response_type == .@"error" or response.status == 0;
        // 11.3: "If httpRequest's method is unsafe and forwardResponse's
        // status is in the range 200 to 399, inclusive, invalidate
        // appropriate stored responses in httpCache ... and set
        // storedResponse to null." RFC 9111 4.4 MUSTs the target URI; the
        // Location and Content-Location URIs it MAYs are not invalidated:
        // Chrome 155 and Safari 27 fail all of fetch/http-cache/
        // invalidate.any.html's Location and Content-Location cases, Firefox
        // 158 passes them (wpt.fyi 23b0b89b1a) - the majority (golden rule
        // 2; RFC 9111 made them MAY from 7234's MUST). An unknown method is
        // unsafe (Firefox and Safari invalidate for one; Chrome does not).
        if (self.method == .unsafe) {
            if (!network_error and response.status >= 200 and response.status <= 399) {
                self.cache.invalidate(self.partition, self.url);
            }
            self.dropStored();
            return response;
        }
        if (self.method != .get or network_error) return response;

        // 11.4: "If the revalidatingFlag is set and forwardResponse's status
        // is 304": the stored response's header list updated from the 304's
        // (RFC 9111 4.3.4, 3.2) - in the cache too - and it is the response,
        // its cache state "validated".
        if (self.revalidating and response.status == 304) {
            if (self.stored) |stored| {
                if (validatorsAgree(stored, response)) {
                    const updated = try stored.freshened(self.cache.allocator, response.header_list.iterator(), self.request_time, now);
                    defer updated.release();
                    updated.retain();
                    // Not if an unsafe request's invalidation doomed this
                    // revalidation meanwhile (GitHub #571).
                    self.cache.replaceWrite(stored, updated, self.in_flight);
                    self.outcome = if (needsValidation(updated, .{}, .default, now)) .not_reusable else .reusable;
                    const validated = try responseOf(allocator, updated, request, .validated);
                    // The 304's body is nobody's: its pipe goes with it.
                    response.deinit();
                    self.dropStored();
                    return validated;
                }
                // A 304 whose validator disagrees with the stored one does
                // not update it (RFC 9111 4.3.4's first two filters); Gecko
                // (nsHttpChannel::ProcessNotModified) dooms such an entry.
                self.cache.invalidate(self.partition, self.url);
            }
        }
        self.dropStored();

        // 11.5: "Store httpRequest and forwardResponse in httpCache, as per
        // the "Storing Responses in Caches" chapter of HTTP Caching."
        if (self.mode == .no_store or self.mode == .only_if_cached) return response;
        const headers = response.header_list.iterator();
        if (!storable(response.status, headers)) {
            self.outcome = .not_reusable;
            return response;
        }
        try self.store(sent, response, now, options.hold);
        return response;
    }

    /// Whether a `.hold` store waits for `commit` or `deinit`.
    pub fn isHolding(self: *const Transaction) bool {
        return self.held_entry != null or self.held_writer != null;
    }

    /// HTTP fetch let the held response through: its store goes ahead - a
    /// whole body's entry is published now, a body still arriving's at its
    /// end (now, if it has ended) - and its registration settles with it.
    pub fn commit(self: *Transaction) void {
        self.releaseHeld(true);
    }

    /// Publish (`keep`) or drop what the store holds, settling its
    /// registration.
    fn releaseHeld(self: *Transaction, keep: bool) void {
        if (self.held_entry) |entry| {
            self.held_entry = null;
            // Kept: not if an unsafe request's invalidation doomed the write
            // meanwhile (GitHub #571). Dropped: HTTP fetch blocked the
            // response for its requester, which says nothing of the key's
            // next one.
            if (keep) self.cache.publishWrite(entry, self.in_flight) else {
                entry.release();
                self.outcome = .unknown;
            }
            // After the publish: a waiter looking again finds it stored.
            self.endWrite();
        }
        if (self.held_writer) |writer| {
            self.held_writer = null;
            writer.release(keep);
        }
    }

    /// The reference the transaction still holds, if any, goes - and its
    /// registration settles: its request ended with no response to store
    /// (the fetch was terminated, or its transport failed). A held store
    /// is dropped: HTTP fetch blocked it, or never said it may go.
    pub fn deinit(self: *Transaction) void {
        self.releaseHeld(false);
        self.endWrite();
        self.dropStored();
    }

    /// The driver handed the request to the network (FetchJob.
    /// observeRequestSent): a GET whose response may be stored registers, so
    /// that a request for its key meanwhile waits for it rather than asking
    /// the network too. Registered after a DevTools request-stage hold, as
    /// Chromium's interceptor sits above its cache: a held request holds no
    /// one else. Once; a resend (another proxy, an empty reply) keeps it.
    pub fn requestSent(self: *Transaction) void {
        if (self.in_flight != null or self.method != .get) return;
        if (self.mode == .no_store or self.mode == .only_if_cached) return;
        self.in_flight = self.cache.beginWrite(self.partition, self.url, self.credentialed, self.owner);
    }

    /// Its registration, if any, ends, with how its write ended
    /// (`outcome`: the cache's `ReuseMemo` hears it).
    fn endWrite(self: *Transaction) void {
        const outcome = self.outcome;
        self.outcome = .unknown;
        const f = self.in_flight orelse return;
        self.in_flight = null;
        self.cache.endWriteAs(f, outcome);
    }

    fn dropStored(self: *Transaction) void {
        if (self.stored) |s| s.release();
        self.stored = null;
    }

    /// Store `response` now if its body is all there - or nobody will read
    /// it (a redirect HTTP fetch follows) - or once it has ended.
    fn store(self: *Transaction, sent: HeaderView, response: *InternalResponse, now: i64, hold: bool) Allocator.Error!void {
        const cache = self.cache;
        const limit = cache.maxEntryBytes();
        // Too big to store: a response the key's next request cannot use.
        self.outcome = .not_reusable;
        // No memory says nothing of the key's next response.
        errdefer self.outcome = .unknown;
        if (declaredLength(response)) |length| if (length > limit) return;
        const coding = filteredContentCoding(response.header_list.iterator());
        // A redirect with a Location: HTTP fetch follows it or hands on a
        // filtered response with no body (opaque-redirect; a navigation
        // reads its location only), so its body is never read - stored now
        // without one, as Chromium ends the cache entry of a redirect it
        // follows without reading the body.
        const redirect = isRedirectStatus(response.status) and response.header_list.contains("Location");
        // A null body status's body is made null by main fetch (step 20):
        // stored now without one too, or the writer would see it cancelled.
        const bodiless = redirect or isNullBodyStatus(response.status);
        // A body made from a file-backed Blob has no bytes here to store (a
        // network response never has one; lane blobsrc2, finding 3c): stored,
        // it would be an empty body under the file's length.
        if (response.body) |b| if (b.lazy != null) {
            self.outcome = .unknown;
            return;
        };
        const pipe: ?*body_pipe.BodyPipe = if (response.body) |b| b.pipe else null;
        // A pipe that is no longer open at the head failed or was cancelled:
        // there is no whole body to store.
        if (!bodiless and pipe != null and pipe.?.state != .open) {
            self.outcome = .unknown;
            return;
        }
        const arriving = pipe != null and !bodiless;
        const bytes: []const u8 = if (bodiless or arriving) "" else if (response.body) |b| b.getBytes() else "";
        if (bytes.len > limit) return;
        const entry = try StoredResponse.create(cache.allocator, .{
            .partition = self.partition,
            .url = self.url,
            .credentialed = self.credentialed,
            .status = response.status,
            .status_message = response.status_message,
            .headers = response.header_list.iterator(),
            .body = bytes,
            .body_info = .{ .encoded_size = bytes.len, .decoded_size = bytes.len, .content_encoding = coding },
            .request = sent,
            .request_time = self.request_time,
            .response_time = now,
        });
        // A response a request could not use without validation - no-cache,
        // stale on arrival (max-age=0, or no freshness at all), Vary: * - is
        // waited for in vain: its waiters ask the network now (the deferred
        // `endWrite`), rather than at its body's end, and its key is
        // remembered if one did (GitHub #583). It is still stored, to be
        // revalidated.
        const usable = entry.varyMatches(sent) and !needsValidation(entry, .{}, .default, now);
        // Unless it carries a validator its waiters' requests can revalidate
        // it with (GitHub #588): they wait for its write to end and begin
        // again, finding it stored and sending a conditional request, which
        // a 304 answers with the stored body (`begin`'s step 26.2.2.1). Gecko
        // waits so, for the end of the write, then revalidates
        // (nsHttpChannel::OnCacheEntryCheck: a validation "must wait for the
        // current writer to close the output stream first" -
        // RECHECK_AFTER_WRITE_FINISHED; FIREFOX_161_0_1_RELEASE); Chromium
        // sends the conditional request at the writer's headers and, on a
        // 304, joins the writer to read the body as it arrives
        // (http_cache_transaction.cc BeginCacheValidation ->
        // ConditionalizeRequest; http_cache.cc ProcessDoneHeadersQueue ->
        // AddTransactionToWriters; 159.0.8154.60); WebKit's cache never
        // waits, and both requests go unconditionally (NetworkCache.cpp
        // Cache::retrieve, WebKit 39f132066f2b). Crane never joins a writer
        // (the module's comment; [ruling hc1-1]), so Chromium's head start
        // would buy only the conditional request's round trip, at the price
        // of a new wait after the network's answer and a third request when
        // the writer fails after the 304. Gecko's order reuses the wait
        // there is, its bounds and its doom handling ([ruling net10-1]); it
        // costs the waiter that one round trip when the body is slow. The
        // next pair of the key revalidates side by side: the key is
        // remembered (`reports` .not_reusable; [ruling net10-2]). The
        // validator is the one `begin` would send: an ETag, or a
        // Last-Modified for a request the response's Vary fields match
        // (only an ETag vouches for another variant). Measured (lane net10, 2026-12-18; an ETag and
        // nothing else, a 1 MB body over 2 s, a 304 after 500 ms): Chrome
        // 159 2116 ms, Firefox 161 3068 ms for the pair, one 200 and one
        // 304 each; Safari 27.3 two 200s.
        const revalidatable = !usable and
            (entry.header("ETag") != null or (entry.varyMatches(sent) and entry.header("Last-Modified") != null));
        if (!arriving) {
            self.outcome = if (usable) .reusable else .not_reusable;
            // Held: published by `commit` - not if an unsafe request's
            // invalidation doomed the write meanwhile - its registration
            // settled with it.
            if (hold) {
                self.held_entry = entry;
                return;
            }
            // Not if an unsafe request's invalidation doomed the write.
            return cache.publishWrite(entry, self.in_flight);
        }
        const reports: ?WriteOutcome = if (usable) .reusable else if (revalidatable) .not_reusable else null;
        const writer = Writer.attach(cache, entry, pipe.?.source, limit, coding, self.in_flight, reports, hold) catch {
            self.outcome = .unknown;
            return entry.release();
        };
        // Unusable and with no validator: its waiters go now. Either way
        // the Writer keeps the registration to the body's end - an
        // invalidation meanwhile dooms what it would store (GitHub #571) -
        // and, usable or revalidatable, settles it there and says how it
        // ended; a held Writer not before `commit` or `deinit` either.
        if (self.in_flight) |f| if (reports == null) cache.settleWrite(f, .not_reusable);
        self.in_flight = null;
        self.outcome = .unknown;
        if (hold) self.held_writer = writer;
    }
};

/// The cache's clock: RFC 9111's "now", seconds since the epoch - the wall
/// clock, which a response's Date and Expires are read against.
pub fn clockNow() i64 {
    return @import("platform").wallSeconds();
}

/// Writes a body still arriving into its stored response, and publishes it
/// once the body finished (Chromium: HttpCache::Writers). It observes the
/// body's PipeSource without being one of its readers.
pub const Writer = struct {
    cache: *HttpCache,
    entry: *StoredResponse,
    bytes: std.ArrayListUnmanaged(u8) = .empty,
    limit: usize,
    content_encoding: []const u8,
    /// The body grew past the entry cap, or a copy failed: nothing is
    /// stored.
    abandoned: bool = false,
    /// Its write's registration (the writer's reference), until the body
    /// ends - or is abandoned, when nothing will be stored: what its
    /// waiters wait on, and what an invalidation dooms.
    in_flight: ?*InFlight,
    /// The response is one a request could use, or one a request can
    /// revalidate (`Transaction.store`; GitHub #588): the Writer settles its
    /// waiters at the body's end and tells the cache how its write ended -
    /// a publish as this outcome (`.reusable`, or `.not_reusable` for a
    /// response that needs validation), an abandon as `.not_reusable`, a
    /// failure as `.unknown`. Null: the transaction settled it at the
    /// headers.
    reports: ?WriteOutcome,
    /// Its transaction's store is held (`Transaction.afterNetworkWith`):
    /// nothing is published, and the Writer is not freed, until the
    /// transaction's `release` - a body that ends first waits for it
    /// (`ended`). The transaction holds the Writer's pointer until then.
    held: bool = false,
    /// How the body ended while held: true complete, false not.
    ended: ?bool = null,
    /// Released without a keep: nothing is stored, however the body ends.
    dropped: bool = false,

    /// Observe `source` for `entry` (its reference taken on success), and
    /// on success take `in_flight`'s reference too, if any. `reports`: the
    /// Writer tells the cache how the write ended, a publish as that
    /// outcome. A `held` Writer is its transaction's until `release`.
    pub fn attach(cache: *HttpCache, entry: *StoredResponse, source: *body_pipe.PipeSource, limit: usize, content_encoding: []const u8, in_flight: ?*InFlight, reports: ?WriteOutcome, held: bool) Allocator.Error!*Writer {
        std.debug.assert(source.observer == null);
        const self = try cache.allocator.create(Writer);
        cache.retain();
        self.* = .{ .cache = cache, .entry = entry, .limit = limit, .content_encoding = content_encoding, .in_flight = in_flight, .reports = reports, .held = held };
        source.observer = .{ .context = self, .data = data, .end = end };
        return self;
    }

    /// Its transaction's word on a held store: publish (`keep`) or not. A
    /// body that has ended is finished now; one still arriving is from here
    /// the Writer's own, finished at its end - and a dropped one stores
    /// nothing, its waiters sent to the network at once.
    fn release(self: *Writer, keep: bool) void {
        invariant.assert(self.held, @src());
        self.held = false;
        if (self.ended) |complete| return self.finish(complete and keep);
        if (!keep) {
            // Nothing will be stored, and its waiters ask the network now:
            // the block was its requester's, so it says nothing of the
            // key's next response.
            self.dropped = true;
            self.abandoned = true;
            self.bytes.clearAndFree(self.cache.allocator);
            self.endWrite(.unknown);
        }
    }

    fn data(context: *anyopaque, chunk: []const u8) void {
        const self: *Writer = @ptrCast(@alignCast(context));
        if (self.abandoned) return;
        if (self.in_flight) |f| f.noteData();
        if (self.bytes.items.len + chunk.len > self.limit) return self.abandon();
        self.bytes.appendSlice(self.cache.allocator, chunk) catch self.abandon();
    }

    fn abandon(self: *Writer) void {
        self.abandoned = true;
        self.bytes.clearAndFree(self.cache.allocator);
        // Nothing will be stored: its waiters ask the network now, and the
        // key is remembered if one did - the next body may be as big.
        self.endWrite(.not_reusable);
    }

    /// Its registration, if any, ends - with `outcome` when the Writer
    /// `reports`. Once.
    fn endWrite(self: *Writer, outcome: WriteOutcome) void {
        const f = self.in_flight orelse return;
        self.in_flight = null;
        self.cache.endWriteAs(f, if (self.reports != null) outcome else .unknown);
    }

    fn end(context: *anyopaque, complete: bool) void {
        const self: *Writer = @ptrCast(@alignCast(context));
        // Held: its transaction finishes it (`release`).
        if (self.held) {
            self.ended = complete;
            return;
        }
        self.finish(complete and !self.dropped);
    }

    /// The body ended (`publish`: whole, and to be stored): store it or
    /// not, settle the registration, and go.
    fn finish(self: *Writer, publish: bool) void {
        const cache = self.cache;
        defer {
            // After the publish: a waiter looking again finds it stored. A
            // write that failed says nothing of the key's next response.
            self.endWrite(.unknown);
            cache.allocator.destroy(self);
            cache.release();
        }
        if (!publish or self.abandoned) {
            self.bytes.deinit(cache.allocator);
            return self.entry.release();
        }
        const length = self.bytes.items.len;
        const owned = self.bytes.toOwnedSlice(cache.allocator) catch {
            self.bytes.deinit(cache.allocator);
            return self.entry.release();
        };
        self.entry.setBody(owned, .{ .encoded_size = length, .decoded_size = length, .content_encoding = self.content_encoding }) catch {
            return self.entry.release();
        };
        // Not if an unsafe request's invalidation doomed the write (GitHub
        // #571). The registration ends after the publish, so its waiters
        // find the response stored.
        cache.publishWrite(self.entry, self.in_flight);
        self.endWrite(self.reports orelse .unknown);
    }
};

/// Fetch 4.6 steps 8.16 and 25's cache mode, as httpRequest has it.
fn effectiveMode(request: *const InternalRequest) CacheMode {
    // 8.16: a "default" request the author made conditional is "no-store".
    if (request.cache_mode == .default) {
        for ([_][]const u8{ "If-Modified-Since", "If-None-Match", "If-Unmodified-Since", "If-Match", "If-Range" }) |name| {
            if (request.header_list.contains(name)) return .no_store;
        }
    }
    return request.cache_mode;
}

/// Whether a request in cache `mode` with request `directives` may wait for
/// a response on its way (`Begin.wait`): one the cache could answer with
/// what arrives - "default", "force-cache" or "only-if-cached" - unless it
/// revalidates whatever is stored (a request no-cache, max-age=0 or an
/// unreadable max-age), when waiting saves no request (Gecko's
/// OnCacheEntryCheck likewise revalidates at once, mDidReval, rather than
/// RECHECK_AFTER_WRITE_FINISHED). "no-cache" mode revalidates; "reload"
/// and "no-store" never look.
fn waitsForWrites(mode: CacheMode, directives: Directives) bool {
    switch (mode) {
        .default, .force_cache, .only_if_cached => {},
        else => return false,
    }
    if (directives.no_cache) return false;
    return switch (directives.max_age) {
        .value => |max| max != 0,
        .invalid => false,
        .absent => true,
    };
}

fn methodOf(method: []const u8) Transaction.Method {
    if (std.mem.eql(u8, method, "GET")) return .get;
    // RFC 9110 9.2.1's safe methods; anything else - unknown ones included
    // - is unsafe (RFC 9111 4.4: "including methods whose safety is
    // unknown").
    for ([_][]const u8{ "HEAD", "OPTIONS", "TRACE" }) |safe| {
        if (std.mem.eql(u8, method, safe)) return .other_safe;
    }
    return .unsafe;
}

/// The request's Cache-Control directives (RFC 9111 5.2.1) - the author's
/// and the `max-age=0` Fetch's "no-cache" mode appends (step 8.17). With no
/// Cache-Control, `Pragma: no-cache` is read as no-cache (RFC 7234 5.4; RFC
/// 9111 5.4 deprecates Pragma without a rule of its own).
fn requestDirectives(headers: HeaderView) Directives {
    var directives: Directives = .{};
    var lines = headers.iterate("Cache-Control");
    var any = false;
    while (lines.next()) |line| {
        directives.add(line);
        any = true;
    }
    if (!any) {
        var pragmas = headers.iterate("Pragma");
        while (pragmas.next()) |pragma| {
            var tokens = std.mem.splitScalar(u8, pragma, ',');
            while (tokens.next()) |token| {
                if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, token, " \t"), "no-cache")) directives.no_cache = true;
            }
        }
    }
    return directives;
}

/// Whether `stored` may not answer without validation (RFC 9111 4): stale
/// (4.2), or a no-cache response directive (5.2.2.4), or a request whose
/// directives refuse it (5.2.1): no-cache, a max-age it is older than, a
/// min-fresh it cannot meet - a max-stale may accept a stale one, unless
/// must-revalidate or no-cache forbid serving it stale (4.2.4). These
/// request directives are honoured as Firefox 158 and Safari 27 do: both
/// pass every case of fetch/http-cache/cc-request.any.html but the 504 one,
/// Chrome 155 fails max-age=1, max-stale and min-fresh (wpt.fyi
/// 23b0b89b1a) - the majority (golden rule 2).
fn needsValidation(stored: *const StoredResponse, request: Directives, mode: CacheMode, now: i64) bool {
    const response = stored.facts.directives;
    if (response.no_cache or request.no_cache or mode == .no_cache) return true;
    const lifetime = stored.lifetime();
    const age = stored.currentAge(now);
    switch (request.max_age) {
        // "max-age=0" always validates: the RFC's "age less than or equal to
        // 0" would let a response stored this very second (ages are whole
        // seconds) through, but Fetch's "no-cache" mode is that header
        // (step 8.17) and promises a conditional request whenever a response
        // is stored; Chromium's kForceValidateHeaders likewise always
        // validates on it (net/http/http_cache_util.cc: LOAD_VALIDATE_CACHE).
        .value => |max| if (max == 0 or age > max) return true,
        // An unreadable max-age asks for the strictest.
        .invalid => return true,
        .absent => {},
    }
    switch (request.min_fresh) {
        .value => |min| if (lifetime < age +| min) return true,
        .invalid, .absent => {},
    }
    if (lifetime > age) return false;
    // Stale: acceptable only if the client said so and the origin allows.
    if (response.must_revalidate) return true;
    const max_stale = request.max_stale orelse return true;
    return switch (max_stale) {
        .any => false,
        .seconds => |seconds| age - lifetime > seconds,
    };
}

/// RFC 9111 3: whether a response with `status` and `headers` (to a GET,
/// whose request did not say no-store) may be stored.
fn storable(status: u16, headers: []const stored_response.Header) bool {
    // "the response status code is final" - and not 206 or 304, which this
    // cache does not understand (no partial content; a 304 only updates).
    if (status < 200 or status == 206 or status == 304) return false;
    const facts = freshness.Facts.fromHeaders(status, headers);
    const d = facts.directives;
    // "the no-store cache directive is not present in the response" - which
    // must-understand overrides for a status the cache understands
    // (5.2.2.3).
    if (d.no_store and !d.must_understand) return false;
    // "the response contains at least one of": public, private (this cache
    // is not shared), Expires, max-age, or a heuristically cacheable status.
    return d.public or d.private or facts.hasExplicitFreshness() or freshness.heuristicallyCacheable(status);
}

/// RFC 9111 4.3.4: whether a 304 may update `stored`. A validator the 304
/// carries must match the stored one - its ETag by the weak comparison
/// (RFC 9110 8.8.3.2: a strong validator matches only itself, a weak one
/// its opaque tag), its Last-Modified exactly; one it lacks says nothing.
/// Chromium updates the stored response on every 304 to its own validation
/// request; Gecko (nsHttpChannel::ProcessNotModified) refuses one whose
/// validators disagree - a 304 without them, as cors/304.htm's server sends,
/// updates in both.
fn validatorsAgree(stored: *const StoredResponse, response: *const InternalResponse) bool {
    if (response.header_list.getFirstValue("ETag")) |etag| {
        const own = stored.header("ETag") orelse return false;
        if (!std.mem.eql(u8, opaqueTag(etag), opaqueTag(own))) return false;
    }
    if (response.header_list.getFirstValue("Last-Modified")) |modified| {
        const own = stored.header("Last-Modified") orelse return false;
        if (!std.mem.eql(u8, std.mem.trim(u8, modified, " \t"), std.mem.trim(u8, own, " \t"))) return false;
    }
    return true;
}

fn opaqueTag(etag: []const u8) []const u8 {
    const trimmed = std.mem.trim(u8, etag, " \t");
    return if (std.mem.startsWith(u8, trimmed, "W/")) trimmed[2..] else trimmed;
}

/// Fetch's null body status: 101, 103, 204, 205, 304 (final ones only
/// reach the cache; 304 is never stored).
fn isNullBodyStatus(status: u16) bool {
    return switch (status) {
        101, 103, 204, 205, 304 => true,
        else => false,
    };
}

fn isRedirectStatus(status: u16) bool {
    return switch (status) {
        301, 302, 303, 307, 308 => true,
        else => false,
    };
}

/// The Content-Length a response declares, when it declares one.
fn declaredLength(response: *const InternalResponse) ?u64 {
    const value = response.header_list.getFirstValue("Content-Length") orelse return null;
    return std.fmt.parseInt(u64, std.mem.trim(u8, value, " \t"), 10) catch null;
}

/// HTTP-network fetch 18.1.1.1.2-6's filtered coding of `headers`, from
/// the content coding table (content_coding.zig) - the one Fetch decodes
/// with and reports from: a static string.
fn filteredContentCoding(headers: []const stored_response.Header) []const u8 {
    return content_coding.filteredCoding(content_coding.headerFields(headers));
}

/// A response made from `stored` for `request` - its URL the request's
/// current URL (step 12: httpRequest's URL list), its status, headers and
/// body the stored response's, its body info the one stored alongside it
/// (11.5.2's note), its cache state `state`. OWNED by the caller.
fn responseOf(allocator: Allocator, stored: *const StoredResponse, request: *const InternalRequest, state: internal_response.CacheState) Allocator.Error!*InternalResponse {
    const response = try InternalResponse.init(allocator);
    errdefer response.deinit();
    try response.addUrl(request.currentUrl());
    response.status = stored.status;
    if (stored.status_message.len > 0) try response.setStatusMessage(stored.status_message);
    for (stored.headers) |h| try response.header_list.append(h.name, h.value);
    // The body's source is its own bytes, never the stored response's: the
    // stored response may go before the body does.
    const body = try Body.fromBytes(allocator, stored.body.bytes);
    body.source = .{ .bytes = body.data.items };
    response.body = body;
    response.body_info.encoded_size = stored.body_info.encoded_size;
    response.body_info.decoded_size = stored.body_info.decoded_size;
    response.body_info.content_encoding = stored.body_info.content_encoding;
    response.cache_state = state;
    return response;
}
