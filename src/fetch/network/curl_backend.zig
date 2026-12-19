//! Libcurl Network Backend - WHATWG Fetch Implementation
//!
//! Production network backend using statically-compiled libcurl.
//! Implements NetworkBackend interface for HTTP/HTTPS requests.
//!
//! Spec: https://fetch.spec.whatwg.org/#http-network-fetch
//!
//! Features:
//! - HTTP/1.0, HTTP/1.1, HTTP/2 support
//! - TLS with BoringSSL, as Chrome's (kit/curl: Chrome's ClientHello and verifier)
//! - Proxy support with authentication
//! - Connection and request timeouts
//! - Response body and header collection
//! - Timing information for Resource Timing API
//! - Abort support via callback

const std = @import("std");
const log = std.log.scoped(.curl);
const Allocator = std.mem.Allocator;
const backend = @import("backend.zig");
const NetworkBackend = backend.NetworkBackend;
const NetworkRequest = backend.NetworkRequest;
const NetworkResponse = backend.NetworkResponse;
const NetworkError = backend.NetworkError;
const HttpVersion = backend.HttpVersion;
const curl = @import("curl_ffi.zig");
const curl_options = @import("curl_options");
const curl_error = @import("curl_error.zig");
const platform = @import("platform");
const kit_curl = @import("kit_curl_share");
const scheduler = @import("scheduler.zig");
const network_context = @import("network_context.zig");
const content_coding = @import("../content_coding/root.zig");

// =============================================================================
// Global State Management
// =============================================================================
//
// curl's global initialization is the process's (crane.Process holds a
// reference from its start to its end). Connections are not: each Browser's
// network context keeps its own connection shares, one per connection key
// (network_context.zig Pool), so a Browser reuses its own connections and
// never another's.

/// How many holders curl's global state has (reference counted, thread-safe).
// process-wide: libcurl's global init (curl_global_init/curl_global_cleanup) is one per process by libcurl's contract, whatever the number of Browsers; this counts its holders (crane.Process, each Browser's network) and is read and written only under global_init_mutex
var global_init_count: usize = 0;
// 0.16 removed std.Thread.Mutex. std.Io.Mutex is the replacement; the free
// functions std.Io.Threaded.mutexLock/mutexUnlock drive it where no Io value is
// in scope.
// process-wide: the lock over libcurl's one-per-process global init and global_init_count; every Browser's thread that takes or releases curl's global state takes it first
var global_init_mutex: std.Io.Mutex = .init;

/// Initialize libcurl globally.
/// Thread-safe and reference counted - can be called multiple times.
/// Must call globalCleanup() the same number of times.
pub fn globalInit() !void {
    std.Io.Threaded.mutexLockUncancelable(&global_init_mutex);
    defer std.Io.Threaded.mutexUnlock(&global_init_mutex);
    try initLocked();
}

fn initLocked() !void {
    if (global_init_count == 0) {
        const result = curl.global_init(curl.CURL_GLOBAL_DEFAULT);
        if (result != curl.CURLE_OK) {
            log.warn("curl_global_init failed with code {d}: {s}", .{ result, curl.getErrorMessage(result) });
            return error.CurlGlobalInitFailed;
        }
    }
    global_init_count += 1;
}

/// Initialize libcurl globally unless something already holds it: for a
/// transfer made with no process started (a unit test). The reference this
/// takes is held until the process exits.
pub fn ensureGlobalInit() !void {
    std.Io.Threaded.mutexLockUncancelable(&global_init_mutex);
    defer std.Io.Threaded.mutexUnlock(&global_init_mutex);
    if (global_init_count == 0) try initLocked();
}

/// Decrement global init reference count.
/// When count reaches zero, libcurl global cleanup is performed.
pub fn globalCleanup() void {
    std.Io.Threaded.mutexLockUncancelable(&global_init_mutex);
    defer std.Io.Threaded.mutexUnlock(&global_init_mutex);

    if (global_init_count > 0) {
        global_init_count -= 1;
        if (global_init_count == 0) curl.global_cleanup();
    } else {
        log.warn("globalCleanup called with the reference count already 0", .{});
    }
}

/// How many holders the global state has - `globalInit` calls not yet
/// matched by `globalCleanup`.
pub fn globalReferences() usize {
    std.Io.Threaded.mutexLockUncancelable(&global_init_mutex);
    defer std.Io.Threaded.mutexUnlock(&global_init_mutex);
    return global_init_count;
}

// =============================================================================
// LibcurlBackend Implementation
// =============================================================================

/// LibcurlBackend provides HTTP/HTTPS networking using libcurl.
///
/// Usage:
/// ```zig
/// try LibcurlBackend.globalInit();
/// defer LibcurlBackend.globalCleanup();
///
/// var backend = try LibcurlBackend.init(allocator);
/// defer backend.deinit();
///
/// const request = NetworkRequest{
///     .url = "https://example.com",
///     .method = "GET",
///     .headers = &.{},
///     .body = null,
/// };
///
/// var response = try backend.backend().send(allocator, &request);
/// defer response.deinit();
/// ```
pub const LibcurlBackend = struct {
    allocator: Allocator,

    /// Abort flag - set to true to cancel in-progress request
    aborted: std.atomic.Value(bool),

    /// How many times curl sent the request of the last `send`
    /// (`Transfer.requestsSent`): what the blocking fetch tells FetchJob
    /// (fetch.zig sendBlocking).
    requests_sent: u32 = 0,

    const Self = @This();

    /// Initialize a new LibcurlBackend.
    /// Automatically calls globalInit() if not already initialized.
    ///
    /// Cookies are not the network's: fetch sends and stores them through
    /// the user agent's jar (fetch/algorithms/cookies.zig), and curl's own
    /// cookie engine is never turned on.
    pub fn init(allocator: Allocator) !*Self {
        // curl's global state: the process's, or - with no process started -
        // taken here once.
        try ensureGlobalInit();

        const self = try allocator.create(Self);
        self.* = .{
            .allocator = allocator,
            .aborted = std.atomic.Value(bool).init(false),
        };
        return self;
    }

    /// Clean up backend resources. curl's global state is not touched:
    /// each request makes a backend, and its transfer joins its Browser's
    /// connection share (its request's network context), which outlives it.
    pub fn deinit(self: *Self) void {
        self.allocator.destroy(self);
    }

    /// Get as NetworkBackend interface.
    pub fn getBackend(self: *Self) NetworkBackend {
        return .{
            .ptr = self,
            .vtable = &vtable,
        };
    }

    // VTable implementation
    const vtable = NetworkBackend.VTable{
        .send = sendImpl,
        .abort = abortImpl,
        .supportsStreaming = supportsStreamingImpl,
        .getName = getNameImpl,
        .deinit = deinitImpl,
    };

    /// Callback context for curl write/header callbacks
    const CallbackContext = struct {
        allocator: Allocator,
        response_body: std.ArrayList(u8),
        response_headers: std.ArrayList(NetworkResponse.Header),
        raw_headers: std.ArrayList(u8),
        aborted: *std.atomic.Value(bool),

        /// Where the header block now arriving starts in `raw_headers`, and
        /// where the final one - the response's own, after any 1xx interim
        /// responses - ends, once it has. A streamed transfer hands its
        /// response on at that point, before the body.
        block_start: usize = 0,
        head_end: ?usize = null,
        /// The easy handle the callbacks read for, so the header callback
        /// can keep its connection from being reused (`noteHeaderLine`).
        easy: ?*anyopaque = null,
        /// The network thread's record of the connection of each
        /// destination that first carried an HTTP/2 request in its current
        /// turn (`SessionRace`), this transfer's destination, and whether it
        /// is making a connection of its own rather than waiting for a
        /// session: `beforeEachRequest` holds back a request whose own new
        /// connection lost that race (`join_session`). Set by the network
        /// thread before it adds the transfer (`Transfer.raceFor`).
        session_race: ?*scheduler.SessionRace = null,
        destination: []const u8 = "",
        racing: bool = false,
        /// Held back to join its destination's session: the network thread
        /// adds the transfer again, to wait for that connection.
        join_session: bool = false,
        /// The request was a HEAD: its response's Content-Length describes a
        /// body that is not sent.
        head_request: bool = false,

        /// The response's content codings, read from its final header block
        /// at the body's first bytes (`planned`), and their decoder: Fetch's
        /// "handle content codings" (HTTP-network fetch 18.1.1.1.9), run on
        /// each piece of the body as it arrives - Chromium sets up its
        /// network service's decoding source streams there too
        /// (URLRequestHttpJob::SetUpSourceStream). The body in
        /// `response_body` is decoded; `encoded_bytes` counts it as it came
        /// (18.1.1.1.8's encoded size).
        codings: content_coding.Plan = .identity,
        planned: bool = false,
        decoder: ?*content_coding.Decoder = null,
        encoded_bytes: u64 = 0,
        /// The codings could not be undone: the transfer ends as a
        /// network error (18.1.1.1.11 terminates the fetch).
        decode_failed: bool = false,
        /// Where the final response's header block starts in
        /// `raw_headers`, found by the first `finalHeaderBlock` - once the
        /// block is complete it does not move - and how many times the
        /// headers were scanned for it (a test pins one per attempt: the
        /// codings plan, the header fields and the status line all read the
        /// same block).
        final_block_start: ?usize = null,
        final_block_scans: u32 = 0,
        /// Fetch's first interim and final network-response start times
        /// (HTTP-network fetch's response loop, "While true" steps 1 and 5.1;
        /// Resource Timing's firstInterimResponseStart and
        /// finalResponseHeadersStart) for a transfer that received a 1xx
        /// interim response: made at its first 1xx status line, null for
        /// every other transfer (`InterimTiming`).
        interim: ?*InterimTiming = null,
        /// Send the request only on an HTTP/2 connection
        /// (`NetworkRequest.require_http2`; `beforeEachRequest`).
        require_http2: bool = false,
        /// The connection the request last went out on negotiated HTTP/2
        /// (ALPN "h2"), read as it went out (`beforeEachRequest`): the
        /// network thread knows from it that the destination multiplexes
        /// before any response has come (Transfer.connectionSpeaksHttp2).
        connection_http2: bool = false,
        /// How many times curl has sent the request on this transfer: its
        /// pre-request callback runs before each (`beforeEachRequest`). More
        /// than one when libcurl itself resent it - a REUSED connection's
        /// request that received nothing goes out again on a new connection
        /// (lib/transfer.c Curl_retry_request) - which is the one automatic
        /// retry RFC 9110 9.2.2 allows (FetchJob.retryEmptyResponse).
        requests_sent: u32 = 0,
        /// The TLS handshake's own cap (NetworkRequest.
        /// tls_handshake_timeout_ms, Chrome's 30 s), timed from the moment a
        /// handshake begins - kit/curl counts each in `handshakes`, through
        /// the handle's CURLOPT_PRIVATE - to the moment the request can go
        /// out (`beforeEachRequest`): `progressCallback` ends a handshake
        /// past it (`tls_timed_out`), and the network thread wakes for it
        /// (Transfer.tlsHandshakeDeadlineNs). 0: no cap. A kit that cannot
        /// see handshakes begin (kit_curl.options.handshakes_observed false:
        /// a system libcurl) leaves every handshake uncapped but for the
        /// connect cap.
        tls_cap_ns: u64 = 0,
        handshakes: kit_curl.options.Handshakes = .{},
        /// How many of `handshakes.begun` the transfer has timed, and when
        /// the one under way began (the platform's monotonic clock; 0: none
        /// under way).
        tls_seen: u32 = 0,
        tls_started_ns: u64 = 0,
        tls_timed_out: bool = false,

        // Strings that must persist until request completes (curl doesn't copy them)
        url_z: ?[:0]u8 = null,
        method_z: ?[:0]u8 = null,
        header_list: ?*curl.curl_slist = null,

        fn init(allocator: Allocator, aborted: *std.atomic.Value(bool)) CallbackContext {
            return .{
                .allocator = allocator,
                .response_body = .empty,
                .response_headers = .empty,
                .raw_headers = .empty,
                .aborted = aborted,
                .url_z = null,
                .method_z = null,
                .header_list = null,
            };
        }

        fn deinit(self: *CallbackContext) void {
            self.dropDecoder();
            self.dropInterim();
            self.response_body.deinit(self.allocator);
            for (self.response_headers.items) |header| {
                self.allocator.free(header.name);
                self.allocator.free(header.value);
            }
            self.response_headers.deinit(self.allocator);
            self.raw_headers.deinit(self.allocator);

            // Free strings that were stored for curl
            if (self.url_z) |url| self.allocator.free(url);
            if (self.method_z) |method| self.allocator.free(method);
            if (self.header_list) |list| curl.slist_free_all(list);
        }

        /// The final network-response start time (ms after the transfer
        /// started) and, when a 1xx came, the first interim one (us after it;
        /// 0 for none). curl's time to the first byte, `starttransfer_ms`,
        /// is the first response byte - libcurl sets STARTTRANSFER at the
        /// first header line it writes, a 1xx's included (lib/sendf.c
        /// cw_download_write) - so with an interim response it is the first
        /// interim start, and the final start is that plus how long after it
        /// the final status line came.
        fn responseStarts(self: *const CallbackContext, starttransfer_ms: f64) struct { final_ms: f64, first_interim_us: u32 } {
            const timing = self.interim orelse return .{ .final_ms = starttransfer_ms, .first_interim_us = 0 };
            const after = timing.final_after_first_ns orelse return .{ .final_ms = starttransfer_ms, .first_interim_us = 0 };
            const us = std.math.lossyCast(u32, starttransfer_ms * std.time.us_per_ms);
            return .{ .final_ms = starttransfer_ms + nsToMs(after), .first_interim_us = @max(us, 1) };
        }

        fn dropInterim(self: *CallbackContext) void {
            const timing = self.interim orelse return;
            self.interim = null;
            self.allocator.destroy(timing);
        }

        /// The final response's header block (`finalBlock`), scanned for
        /// once. Only called once that block is complete: at the body's
        /// first bytes, at `head`, at the end.
        fn finalHeaderBlock(self: *CallbackContext) []const u8 {
            if (self.final_block_start) |start| return self.raw_headers.items[start..];
            self.final_block_scans += 1;
            const block = finalBlock(self.raw_headers.items);
            self.final_block_start = self.raw_headers.items.len - block.len;
            return block;
        }

        fn dropDecoder(self: *CallbackContext) void {
            if (self.decoder) |decoder| decoder.destroy();
            self.decoder = null;
        }

        /// Undo the codings of `bytes`, the body's next bytes as they
        /// arrived, into `response_body`. False: the transfer must stop.
        fn receiveBody(self: *CallbackContext, bytes: []const u8) bool {
            self.encoded_bytes += bytes.len;
            if (!self.planned) {
                self.codings = codingsOfBlock(self.finalHeaderBlock());
                self.planned = true;
            }
            switch (self.codings) {
                .identity => {
                    self.response_body.appendSlice(self.allocator, bytes) catch return false;
                    return true;
                },
                .too_many => {
                    self.decode_failed = true;
                    return false;
                },
                .decode => |codings| {
                    const decoder = self.decoder orelse made: {
                        const made = content_coding.Decoder.create(self.allocator, codings.slice()) catch return false;
                        self.decoder = made;
                        break :made made;
                    };
                    decoder.push(bytes, .{ .context = self, .write = appendDecoded }) catch |err| {
                        if (err == error.InvalidData) self.decode_failed = true;
                        return false;
                    };
                    return true;
                },
            }
        }

        fn appendDecoded(context: *anyopaque, bytes: []const u8) content_coding.Error!void {
            const self: *CallbackContext = @ptrCast(@alignCast(context));
            try self.response_body.appendSlice(self.allocator, bytes);
        }
    };

    fn sendImpl(ptr: *anyopaque, allocator: Allocator, request: *const NetworkRequest) NetworkError!NetworkResponse {
        const self: *Self = @ptrCast(@alignCast(ptr));

        // Reset abort flag
        self.aborted.store(false, .seq_cst);

        // Emulated network latency for blocking fetches (async fetches use
        // NetworkScheduler's non-blocking start_at_ns hold).
        if (request.emulated_latency_ms > 0) {
            const deadline_ns = platform.monotonicNow().ns +| @as(u64, request.emulated_latency_ms) * std.time.ns_per_ms;
            while (!self.aborted.load(.seq_cst)) {
                const now_ns = platform.monotonicNow().ns;
                if (now_ns >= deadline_ns) break;
                const slice_ns = @min(deadline_ns - now_ns, 10 * std.time.ns_per_ms);
                platform.sleepThread(slice_ns);
            }
            if (self.aborted.load(.seq_cst)) return NetworkError.Aborted;
        }

        self.requests_sent = 0;
        const transfer = try Transfer.create(allocator, request, .{
            .aborted = &self.aborted,
        });
        defer transfer.destroy();

        // One attempt. A connection that cannot be made fails the fetch, as in
        // every browser (NetworkScheduler's thread: the same - no retry, no
        // backoff; libcurl itself resends a request once on a reused
        // connection that died before any response, as Chromium does, and
        // `requests_sent` counts it).
        const result = curl.easy_perform(transfer.handle);
        self.requests_sent = transfer.requestsSent();
        return transfer.finish(result);
    }

    fn configureRequest(handle: *curl.CURL, request: *const NetworkRequest, ctx: *CallbackContext) !void {
        // URL (must be null-terminated, stored in ctx to persist until request completes)
        ctx.url_z = try ctx.allocator.dupeSentinel(u8, request.url, 0);
        _ = curl.easy_setopt(handle, curl.CURLOPT_URL, ctx.url_z.?.ptr);

        // Method (stored in ctx to persist until request completes)
        //
        // HEAD is not a custom request as far as libcurl is concerned.
        // CURLOPT_CUSTOMREQUEST only rewrites the method NAME on the request
        // line - libcurl's documentation is explicit that it does not change
        // how the transfer behaves - so a "HEAD" sent that way still waits for
        // the body the response's Content-Length announces. A HEAD response
        // never carries one (RFC 9110 9.3.2), so against a server that keeps
        // the connection open - `wpt serve` does - the transfer never ended,
        // and with no transfer timeout that hung the whole process: every
        // xhr/ test that sends HEAD. CURLOPT_NOBODY is how libcurl makes a
        // HEAD request.
        ctx.head_request = std.mem.eql(u8, request.method, "HEAD");
        if (ctx.head_request) {
            _ = curl.easy_setopt(handle, curl.CURLOPT_NOBODY, @as(c_long, 1));
        } else if (!std.mem.eql(u8, request.method, "GET")) {
            ctx.method_z = try ctx.allocator.dupeSentinel(u8, request.method, 0);
            _ = curl.easy_setopt(handle, curl.CURLOPT_CUSTOMREQUEST, ctx.method_z.?.ptr);
        }

        // Request body. COPYPOSTFIELDS, so curl holds its own copy: a transfer
        // driven by the multi handle outlives the call that configured it,
        // and nothing else would keep the caller's bytes alive that long. The
        // size has to be set first - it is what makes curl copy `len` bytes
        // rather than read up to a NUL, and what makes an empty body a POST
        // of zero bytes instead of no body at all.
        if (request.body) |body| {
            _ = curl.easy_setopt(handle, curl.CURLOPT_POSTFIELDSIZE, @as(c_long, @intCast(body.len)));
            _ = curl.easy_setopt(handle, curl.c.CURLOPT_COPYPOSTFIELDS, body.ptr);
        }

        // Headers (slist is stored in ctx and freed via slist_free_all in deinit)
        // Note: curl_slist_append copies the strings, so we can free header_z after append
        //
        // The request's header list is the whole of what is sent: libcurl
        // adds headers of its own to a request with a body - a Content-Type
        // of application/x-www-form-urlencoded when none is given, and
        // `Expect: 100-continue` for a large one - and a header named with
        // nothing after its colon is how it is told not to. A header whose
        // value is empty is sent as "Name;", curl's form for an empty value:
        // "Name:" would remove it instead.
        //
        // The list arrives in Chrome's wire order (wire_order.zig, queue 247)
        // and curl sends CURLOPT_HTTPHEADER's lines in list order. Host is
        // the one field curl places itself: request.headers never holds one,
        // so on HTTP/1.1 curl writes `Host:` from the URL first, before every
        // listed line - where Chrome's BuildRequestHeaders puts it - and on
        // HTTP/2 turns it into :authority. Connection is Fetch's (step 8.20's
        // `keep-alive`) and wire_order puts it first in the list, where
        // Chrome sends it (second, after Host): the fork's
        // CURLOPT_HTTP1_CONNECTION_IN_PLACE (kit/curl options.zig) keeps it
        // there rather than in curl's last slot, H1_HD_CONNECTION ([ruling
        // net2-10]); on HTTP/2 curl drops it as a connection-specific field.
        // HTTP/2's pseudo-header fields go first in Chrome's order and
        // RFC 9218's `priority` last (the request's `priority` below). Were curl to
        // add a field of its own among them (an `Accept: */*` for a list
        // without Accept, a form Content-Type, `Expect`), the order would
        // break: tests/fetch/net2_header_order_test.zig reads the field names
        // a server receives, Host's place included.
        var has_content_type = false;
        var has_content_length = false;
        for (request.headers) |header| {
            if (std.ascii.eqlIgnoreCase(header.name, "content-type")) has_content_type = true;
            if (std.ascii.eqlIgnoreCase(header.name, "content-length")) has_content_length = true;
            const header_z = if (header.value.len == 0)
                try std.fmt.allocPrintSentinel(ctx.allocator, "{s};", .{header.name}, 0)
            else
                try std.fmt.allocPrintSentinel(ctx.allocator, "{s}: {s}", .{ header.name, header.value }, 0);
            defer ctx.allocator.free(header_z);
            ctx.header_list = curl.slist_append(ctx.header_list, header_z.ptr);
        }
        if (request.body != null) {
            if (!has_content_type) ctx.header_list = curl.slist_append(ctx.header_list, "Content-Type:");
            ctx.header_list = curl.slist_append(ctx.header_list, "Expect:");
            // A body Fetch gave no length - one made from a ReadableStream:
            // HTTP-network-or-cache fetch steps 8.5-8.9 append no
            // Content-Length - goes out with none. It goes out only on
            // HTTP/2 (`require_http2`, HTTP-network fetch step 8.3), whose
            // DATA frames end it; curl would add a length of its own from
            // the bytes it holds (lib/http.c, unless the request names
            // one). Chrome sends a request stream with neither header there
            // (ruling smalls5-3): BuildRequestHeaders marks a chunked
            // upload `Transfer-Encoding: chunked`, not a length, and
            // CreateSpdyHeadersFromHttpRequest drops transfer-encoding
            // (net/http/http_network_transaction.cc,
            // net/spdy/spdy_http_utils.cc, at 263d3deaf7ce).
            if (request.require_http2 and !has_content_length) ctx.header_list = curl.slist_append(ctx.header_list, "Content-Length:");
        }
        if (ctx.header_list != null) {
            _ = curl.easy_setopt(handle, curl.CURLOPT_HTTPHEADER, ctx.header_list);
        }

        // HTTP version. HTTP/2 is CURL_HTTP_VERSION_2TLS: h2 where ALPN
        // chooses it, HTTP/1.1 otherwise - CURL_HTTP_VERSION_2_0 would also
        // offer a cleartext request an h2c Upgrade, which no browser sends.
        const curl_http_version: c_long = switch (request.http_version) {
            .http_1_0 => curl.CURL_HTTP_VERSION_1_0,
            .http_1_1 => curl.CURL_HTTP_VERSION_1_1,
            .http_2 => curl.CURL_HTTP_VERSION_2TLS,
            .http_3 => curl.CURL_HTTP_VERSION_3,
        };
        _ = curl.easy_setopt(handle, curl.CURLOPT_HTTP_VERSION, curl_http_version);

        // curl's pre-request callback runs before each time it sends the
        // request on this transfer - once its connection is made or reused,
        // its TLS handshake done, before a byte goes out (lib/multi.c
        // state_do, again for libcurl's own resend) - so it counts them
        // (`requests_sent`), and holds a request to HTTP/2:
        // HTTP-network fetch step 8.3, a body with a null source goes out
        // only on HTTP/2, and which version a connection speaks is known
        // then (ALPN; a reused connection's session still carries the ALPN
        // it negotiated, so a reused HTTP/1.1 connection is refused the same
        // way). Refusing there ends the transfer with
        // CURLE_ABORTED_BY_CALLBACK: a network error, with nothing sent.
        // Every other request keeps falling back to HTTP/1.1.
        ctx.require_http2 = request.require_http2;
        _ = curl.easy_setopt(handle, curl.c.CURLOPT_PREREQFUNCTION, beforeEachRequest);
        _ = curl.easy_setopt(handle, curl.c.CURLOPT_PREREQDATA, @as(?*anyopaque, @ptrCast(ctx)));

        // Connection reuse is the request's network context's share
        // (CURLOPT_SHARE), set by Transfer.create - unless the request asks
        // for a new connection (NetworkRequest.force_new_connection: Fetch's
        // 421 retry), which CURLOPT_FRESH_CONNECT makes: this transfer opens
        // its own, which then joins the pool as any other. (The handle is this
        // transfer's alone - Transfer.create - so the option ends with it.)
        if (request.force_new_connection) kit_curl.options.freshConnect(handle);

        // Timeouts
        if (request.connect_timeout_ms > 0) {
            _ = curl.easy_setopt(handle, curl.CURLOPT_CONNECTTIMEOUT_MS, @as(c_long, @intCast(request.connect_timeout_ms)));
        }
        if (request.timeout_ms > 0) {
            _ = curl.easy_setopt(handle, curl.CURLOPT_TIMEOUT_MS, @as(c_long, @intCast(request.timeout_ms)));
        }

        // Emulated download/upload throughput caps (CDP Network.emulateNetworkConditions*).
        if (request.max_recv_speed_bps > 0 or request.max_send_speed_bps > 0) {
            kit_curl.options.setSpeedLimits(handle, request.max_recv_speed_bps, request.max_send_speed_bps);
        }

        // Redirects - WHATWG Fetch handles redirects manually, so disable
        _ = curl.easy_setopt(handle, curl.CURLOPT_FOLLOWLOCATION, @as(c_long, if (request.follow_redirects) 1 else 0));
        if (request.follow_redirects) {
            _ = curl.easy_setopt(handle, curl.CURLOPT_MAXREDIRS, @as(c_long, @intCast(request.max_redirects)));
        }

        // The Browser's network options - TLS verification and trust, and
        // its proxy - applied by the platform's kit (kit/curl options.zig),
        // the same way for a WebSocket handshake. The `User-Agent` is in the
        // request's own header list (HTTP-network-or-cache fetch 8.15).
        try kit_curl.options.apply(handle, ctx.allocator, .{
            .proxy = if (request.proxy) |proxy| .{
                .url = proxy.url,
                .username = proxy.username,
                .password = proxy.password,
                .no_proxy = proxy.no_proxy,
            } else null,
            .verify_peer = request.cert_options.verify_peer,
            .verify_host = request.cert_options.verify_host,
            .ca_bundle_path = request.cert_options.ca_bundle_path,
            .trust = request.cert_options.trust,
            // CURL_HTTP_VERSION_2TLS above: ALPN offers h2 (and so ALPS).
            .offers_http2 = request.http_version == .http_2,
        });
        // The TLS handshake's own cap (backend.tls_handshake_cap_ms): kit/
        // curl counts the handle's handshakes as each begins, and the
        // progress callback times the one under way.
        ctx.tls_cap_ns = @as(u64, request.tls_handshake_timeout_ms) * std.time.ns_per_ms;
        if (ctx.tls_cap_ns > 0) kit_curl.options.trackHandshakes(handle, &ctx.handshakes);

        // The request's priority (Fetch "fetch" step 15's internal priority):
        // on HTTP/2, RFC 9218's `priority` field and the HEADERS frame's
        // dependency and weight, as Chrome sends them.
        if (request.priority) |priority| kit_curl.options.setStreamUrgency(handle, priority.urgency, priority.incremental);

        // Content codings are Fetch's: the request's header list says what
        // is accepted (HTTP-network-or-cache fetch 8.20, from the content
        // coding table) and Fetch undoes them (`receiveBody`). So libcurl is
        // given no CURLOPT_ACCEPT_ENCODING: it then adds no Accept-Encoding
        // and decodes nothing - it builds its decoding stack only when that
        // option is set (lib/http.c: Content-Encoding is read only with
        // STRING_ENCODING; CURLOPT_HTTP_CONTENT_DECODING's documentation:
        // "libcurl has no default content decoding but requires you to use
        // CURLOPT_ACCEPT_ENCODING for that"), and the body arrives as it was
        // sent (tests/fetch/quick1b3_content_coding_test.zig counts its
        // encoded bytes). It decoded them before, and only those it was
        // built with: zstd was a network error (docs/lessons/architecture-a-
        // content-coding-fetch-reports-is-not-one-curl-decodes.md).

        // Verbose logging for debugging
        if (request.verbose) {
            _ = curl.easy_setopt(handle, curl.CURLOPT_VERBOSE, @as(c_long, 1));
        }

        // Callbacks
        _ = curl.easy_setopt(handle, curl.CURLOPT_WRITEFUNCTION, writeCallback);
        _ = curl.easy_setopt(handle, curl.CURLOPT_WRITEDATA, @as(*anyopaque, ctx));
        _ = curl.easy_setopt(handle, curl.CURLOPT_HEADERFUNCTION, headerCallback);
        _ = curl.easy_setopt(handle, curl.CURLOPT_HEADERDATA, @as(*anyopaque, ctx));

        // Progress callback for abort support
        _ = curl.easy_setopt(handle, curl.CURLOPT_NOPROGRESS, @as(c_long, 0));
        _ = curl.easy_setopt(handle, curl.CURLOPT_XFERINFOFUNCTION, progressCallback);
        _ = curl.easy_setopt(handle, curl.CURLOPT_XFERINFODATA, @as(*anyopaque, ctx));
    }

    fn parseHeaders(ctx: *CallbackContext) !void {
        // Parse the final response's header block into name-value pairs.
        var lines = headerLines(ctx.finalHeaderBlock());

        while (lines.next()) |line| {
            // Skip empty lines and status line
            if (line.len == 0) continue;
            if (std.mem.startsWith(u8, line, "HTTP/")) continue;

            // Find colon separator
            if (std.mem.indexOf(u8, line, ":")) |colon_pos| {
                const name = std.mem.trim(u8, line[0..colon_pos], " \t");
                const value = std.mem.trim(u8, line[colon_pos + 1 ..], " \t");

                if (name.len > 0) {
                    // The context's deinit frees the headers in its list; one
                    // not yet there is freed here when its value, or its place
                    // in the list, cannot be allocated.
                    const owned_name = try ctx.allocator.dupe(u8, name);
                    errdefer ctx.allocator.free(owned_name);
                    const owned_value = try ctx.allocator.dupe(u8, value);
                    errdefer ctx.allocator.free(owned_value);
                    try ctx.response_headers.append(ctx.allocator, .{ .name = owned_name, .value = owned_value });
                }
            }
        }
    }

    fn abortImpl(ptr: *anyopaque) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.aborted.store(true, .seq_cst);
    }

    fn supportsStreamingImpl(_: *anyopaque) bool {
        // Full streaming would require curl_multi interface
        // For now, we collect entire response
        return false;
    }

    fn getNameImpl(_: *anyopaque) []const u8 {
        return "LibcurlBackend";
    }

    fn deinitImpl(ptr: *anyopaque) void {
        const self: *Self = @ptrCast(@alignCast(ptr));
        self.deinit();
    }
};

// =============================================================================
// Transfer
// =============================================================================

/// What Resource Timing reads of the connection a transfer used: curl's DNS,
/// TCP, TLS and pre-transfer times, each in milliseconds after the transfer
/// started, with its fraction (curl's doubles are microsecond-precise, and a
/// loopback connection's phases all fall within one millisecond: floored,
/// they were all 0 - lane flaky6), and whether the transfer reused a
/// connection - it made none (CURLINFO_NUM_CONNECTS 0). The same for a whole response (`finish`)
/// and a streamed one's head (`Transfer.head`): a head that said "fresh"
/// for every connection made each reused navigation connection look like a
/// new one, timed by a second clock reading (lane flaky4).
const ConnectionMeasures = struct {
    dns_lookup_time_ms: f64,
    connect_time_ms: f64,
    app_connect_time_ms: f64,
    pretransfer_time_ms: f64,
    connection_reused: bool,

    fn of(transfer: *const Transfer) ConnectionMeasures {
        const handle = transfer.handle;
        var namelookup_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_NAMELOOKUP_TIME, &namelookup_time);
        var connect_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_CONNECT_TIME, &connect_time);
        var appconnect_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_APPCONNECT_TIME, &appconnect_time);
        var pretransfer_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_PRETRANSFER_TIME, &pretransfer_time);
        var num_connects: c_long = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_NUM_CONNECTS, &num_connects);
        return .{
            .dns_lookup_time_ms = namelookup_time * 1000,
            .connect_time_ms = connect_time * 1000,
            .app_connect_time_ms = appconnect_time * 1000,
            .pretransfer_time_ms = pretransfer_time * 1000,
            .connection_reused = num_connects == 0,
        };
    }
};

/// One HTTP transfer: an easy handle configured for a request, and everything
/// it receives until it ends.
///
/// A blocking `LibcurlBackend.send` and the event loop's `NetworkScheduler`
/// both run exactly this - `create`, one or more attempts, `finish` - so a
/// request is configured, and its response built, one way whichever of them
/// drives the handle. Heap-allocated because curl keeps pointers into it for
/// the handle's whole life: the callback context, the error buffer and the
/// abort flag.
pub const Transfer = struct {
    allocator: Allocator,
    handle: *curl.CURL,
    ctx: LibcurlBackend.CallbackContext,
    /// Where curl explains a failure; see `create`.
    error_buf: [curl.CURL_ERROR_SIZE]u8,
    /// The abort flag the callbacks check, when no backend lends one.
    own_aborted: std.atomic.Value(bool),
    /// The request's method and URL, for the diagnostics `finish` writes.
    method: []u8,
    url: []u8,
    /// How long it waited for a connection slot before its first attempt
    /// (the scheduler's, NetworkScheduler.pump), in milliseconds; its
    /// response carries it (NetworkResponse.queue_wait_ms).
    queue_wait_ms: f64 = 0,
    /// The pool of its request's connection key it joined (its share is the
    /// handle's CURLOPT_SHARE), and the context that keeps it: held until
    /// `destroy` has cleaned the handle up. Null: none (a request with no
    /// network context, or curl could not make a share).
    pool: ?*network_context.Pool = null,
    network: ?*network_context.NetworkContext = null,

    pub const Options = struct {
        /// The flag an abort sets. Null: the transfer's own.
        aborted: ?*std.atomic.Value(bool) = null,
    };

    /// Configure a transfer for `request`. Nothing is sent until the handle
    /// is performed. `request` is not needed afterwards: everything curl reads
    /// during the transfer is copied into it.
    pub fn create(allocator: Allocator, request: *const NetworkRequest, options: Options) NetworkError!*Transfer {
        // curl's global state: the process's, or - with no process started
        // (a unit test) - taken once, before any handle is made.
        ensureGlobalInit() catch return NetworkError.Unknown;
        const self = allocator.create(Transfer) catch return NetworkError.OutOfMemory;
        errdefer allocator.destroy(self);

        const method = allocator.dupe(u8, request.method) catch return NetworkError.OutOfMemory;
        errdefer allocator.free(method);
        const url = allocator.dupe(u8, request.url) catch return NetworkError.OutOfMemory;
        errdefer allocator.free(url);

        const handle = curl.easy_init() orelse {
            log.warn("{s} {s}: curl_easy_init failed (out of memory)", .{ request.method, request.url });
            return NetworkError.OutOfMemory;
        };
        errdefer curl.easy_cleanup(handle);

        self.* = .{
            .allocator = allocator,
            .handle = handle,
            .ctx = undefined,
            .error_buf = undefined,
            .own_aborted = std.atomic.Value(bool).init(false),
            .method = method,
            .url = url,
        };
        self.ctx = LibcurlBackend.CallbackContext.init(allocator, options.aborted orelse &self.own_aborted);
        self.ctx.easy = handle;
        errdefer self.ctx.deinit();

        // Give curl somewhere to explain itself.
        //
        // Without this a transport failure is a bare CURLcode, and
        // `curl_easy_strerror` only names the category: a TLS library's
        // internal failure and an expired certificate are both "SSL connect
        // error". The
        // buffer is where "ssl_handshake returned: (-0x0034) CTR_DRBG - The
        // entropy source failed" comes from. It lives in the transfer, which
        // outlives the handle. curl never clears it, so each attempt zeroes the
        // first byte; see `curl.errorBufferMessage`.
        self.error_buf[0] = 0;
        _ = curl.easy_setopt(handle, curl.CURLOPT_ERRORBUFFER, &self.error_buf);

        LibcurlBackend.configureRequest(handle, request, &self.ctx) catch {
            log.warn("{s} {s}: failed to configure the request (out of memory)", .{ request.method, request.url });
            return NetworkError.OutOfMemory;
        };

        // The pool of the request's connection key (Fetch 2.6 "obtain a
        // connection": its network partition key and credentials; the URL's
        // origin is curl's to match within it): the transfer reuses its
        // Browser's own connections of that key - which keeps sockets from
        // running out - and never another Browser's, another top-level
        // site's or another credentials class's (GH #611). A request with
        // no network context (a unit test's) opens its own. Joined last,
        // when nothing can fail any more: from here `destroy` lets it go,
        // after curl has let go of the handle.
        if (request.network) |network| {
            if (network.connectionPool(request.connection_key)) |pool| {
                self.pool = pool;
                self.network = network;
                _ = curl.easy_setopt(handle, curl.CURLOPT_SHARE, pool.curlShare());
            }
        }

        return self;
    }

    /// How many times curl sent the request on this transfer: 2 when
    /// libcurl itself resent a reused connection's request that received
    /// nothing (`CallbackContext.requests_sent`).
    pub fn requestsSent(self: *const Transfer) u32 {
        return self.ctx.requests_sent;
    }

    /// Whether the connection the request went out on negotiated HTTP/2
    /// (ALPN), known as soon as it went out - before any response
    /// (`CallbackContext.connection_http2`). Read on the thread that drives
    /// the transfer, between curl calls.
    pub fn connectionSpeaksHttp2(self: *const Transfer) bool {
        return self.ctx.connection_http2;
    }

    /// Before the network thread adds the transfer: its `race`, its
    /// destination (BORROWED for as long as it is added) and whether it
    /// makes a connection of its own (`CallbackContext.session_race`).
    pub fn raceFor(self: *Transfer, race: *scheduler.SessionRace, destination: []const u8, racing: bool) void {
        self.ctx.session_race = race;
        self.ctx.destination = destination;
        self.ctx.racing = racing;
    }

    /// Its request was held back to join its destination's session
    /// (`CallbackContext.join_session`): it is to be added again.
    pub fn joinsSession(self: *const Transfer) bool {
        return self.ctx.join_session;
    }

    /// Ready to be added again after `joinsSession`: its next connection is
    /// kept as any other.
    pub fn rejoin(self: *Transfer) void {
        self.ctx.join_session = false;
        self.ctx.connection_http2 = false;
        kit_curl.multi.setReuse(self.handle, true);
    }

    /// Release the handle and everything the transfer still holds. A
    /// response `finish` built is the caller's and is not touched.
    pub fn destroy(self: *Transfer) void {
        const allocator = self.allocator;
        curl.easy_cleanup(self.handle);
        // Only now, with curl's handle gone from the share: a pool let go
        // while a handle still counted on its share could not be closed
        // (curl_share_cleanup: CURLSHE_IN_USE).
        if (self.pool) |pool| self.network.?.releaseConnectionPool(pool);
        self.ctx.deinit();
        allocator.free(self.method);
        allocator.free(self.url);
        allocator.destroy(self);
    }

    /// When the TLS handshake under way reaches its cap (the platform's
    /// monotonic clock, ns), or null with none under way: the network thread
    /// wakes then, for the progress callback to end it
    /// (`tlsHandshakeOverCap`). Read on the thread that drives the transfer.
    pub fn tlsHandshakeDeadlineNs(self: *const Transfer) ?u64 {
        if (self.ctx.tls_cap_ns == 0 or self.ctx.tls_started_ns == 0) return null;
        return self.ctx.tls_started_ns + self.ctx.tls_cap_ns;
    }

    /// The transfer was ended at its TLS handshake's cap: a timeout, as
    /// Chrome's ERR_TIMED_OUT from SSLConnectJob's timer.
    fn tlsHandshakeTimedOut(self: *const Transfer) NetworkError {
        log.warn("{s} {s} failed: its TLS handshake took more than {d} ms (RequestTimeout)", .{ self.method, self.url, self.ctx.tls_cap_ns / std.time.ns_per_ms });
        return NetworkError.RequestTimeout;
    }

    /// Whether the response's headers are all in - the status line and
    /// header fields of the final (non-1xx) block.
    pub fn headersComplete(self: *const Transfer) bool {
        return self.ctx.head_end != null;
    }

    /// The transfer ended with its header block still open - no empty line
    /// after the last field, the connection closed instead: the block ends
    /// there, as browsers read it (an HTTP/1.0 server, a raw .asis
    /// resource). True when that leaves a response to hand on - a block
    /// that starts with a status line.
    pub fn endHeadersAtClose(self: *Transfer) bool {
        if (self.ctx.head_end != null) return true;
        const block = self.ctx.raw_headers.items[self.ctx.block_start..];
        if (statusOfBlock(block) == null) return false;
        self.ctx.head_end = self.ctx.raw_headers.items.len;
        return true;
    }

    /// The response so far, once `headersComplete`: status, headers, final
    /// URL and timing, and no body - that follows through `takeBody`. The
    /// response is the caller's.
    pub fn head(self: *Transfer) NetworkError!NetworkResponse {
        const allocator = self.allocator;
        const end = self.ctx.head_end orelse return NetworkError.ProtocolError;
        const block = self.ctx.raw_headers.items[self.ctx.block_start..end];
        // More codings than a decoder chain nests: Chromium fails the
        // request at its headers (SetUpSourceStream returns null:
        // ERR_CONTENT_DECODING_INIT_FAILED).
        if (codingsOfBlock(block) == .too_many) return NetworkError.ContentDecodingFailed;

        var headers: std.ArrayList(NetworkResponse.Header) = .empty;
        errdefer {
            for (headers.items) |header| {
                allocator.free(header.name);
                allocator.free(header.value);
            }
            headers.deinit(allocator);
        }
        var lines = headerLines(block);
        while (lines.next()) |line| {
            if (line.len == 0 or std.mem.startsWith(u8, line, "HTTP/")) continue;
            const colon = std.mem.indexOf(u8, line, ":") orelse continue;
            const name = std.mem.trim(u8, line[0..colon], " \t");
            if (name.len == 0) continue;
            const value = std.mem.trim(u8, line[colon + 1 ..], " \t");
            const owned_name = allocator.dupe(u8, name) catch return NetworkError.OutOfMemory;
            const owned_value = allocator.dupe(u8, value) catch {
                allocator.free(owned_name);
                return NetworkError.OutOfMemory;
            };
            headers.append(allocator, .{ .name = owned_name, .value = owned_value }) catch {
                allocator.free(owned_name);
                allocator.free(owned_value);
                return NetworkError.OutOfMemory;
            };
        }

        var status_code: c_long = 0;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_RESPONSE_CODE, &status_code);
        if (status_code == 0) status_code = statusOfBlock(block) orelse 0;

        var http_version_raw: c_long = 0;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_HTTP_VERSION, &http_version_raw);
        var starttransfer_time: f64 = 0;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_STARTTRANSFER_TIME, &starttransfer_time);
        var effective_url: [*c]const u8 = null;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_EFFECTIVE_URL, &effective_url);
        var primary_ip: [*c]const u8 = null;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_PRIMARY_IP, &primary_ip);
        var primary_port: c_long = 0;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_PRIMARY_PORT, &primary_port);

        // The connection is made and the request sent once the response's
        // headers are in: its measurements are all known now, and HTTP-network
        // fetch records them from this head (a navigation is streamed).
        const connection = ConnectionMeasures.of(self);
        const starts = self.ctx.responseStarts(starttransfer_time * 1000);

        const status_message = try ownedReason(allocator, block);
        errdefer if (status_message.len > 0) allocator.free(status_message);
        const owned_headers = headers.toOwnedSlice(allocator) catch return NetworkError.OutOfMemory;
        return NetworkResponse{
            .allocator = allocator,
            .status = @intCast(status_code),
            .status_message = status_message,
            .http_version = switch (http_version_raw) {
                curl.CURL_HTTP_VERSION_1_0 => .http_1_0,
                curl.CURL_HTTP_VERSION_2_0 => .http_2,
                curl.CURL_HTTP_VERSION_3 => .http_3,
                else => .http_1_1,
            },
            .headers = owned_headers,
            .body = null,
            .final_url = if (effective_url != null and !std.mem.eql(u8, std.mem.span(effective_url.?), self.url))
                allocator.dupe(u8, std.mem.span(effective_url.?)) catch null
            else
                null,
            .total_time_ms = 0,
            .time_to_first_byte_ms = starts.final_ms,
            .first_interim_response_us = starts.first_interim_us,
            .redirect_count = 0,
            .remote_ip = if (primary_ip != null) allocator.dupe(u8, std.mem.span(primary_ip.?)) catch null else null,
            .remote_port = if (primary_port > 0) @intCast(primary_port) else null,
            .dns_lookup_time_ms = connection.dns_lookup_time_ms,
            .connect_time_ms = connection.connect_time_ms,
            .app_connect_time_ms = connection.app_connect_time_ms,
            .pretransfer_time_ms = connection.pretransfer_time_ms,
            .connection_reused = connection.connection_reused,
            .queue_wait_ms = self.queue_wait_ms,
        };
    }

    /// Body bytes received and not yet taken - a streamed transfer hands them
    /// on as they arrive. Borrowed until `consumeBody`.
    pub fn bodyReceived(self: *const Transfer) []const u8 {
        return self.ctx.response_body.items;
    }

    /// How many times the response's header blocks were scanned for the
    /// final one (`CallbackContext.finalHeaderBlock`): one per attempt.
    pub fn headerBlockScans(self: *const Transfer) u32 {
        return self.ctx.final_block_scans;
    }

    /// Drop the body bytes `bodyReceived` returned; they have been handed on.
    pub fn consumeBody(self: *Transfer) void {
        self.ctx.response_body.clearRetainingCapacity();
    }

    /// The body bytes received and not yet taken, handed over whole - the
    /// buffer itself, made with this transfer's allocator, now the caller's -
    /// and the body goes on arriving into `replacement`, which must be this
    /// allocator's too (emptied here; its capacity kept). A streamed
    /// transfer's network thread hands its agent the bytes curl wrote
    /// without copying them (fetch.network.scheduler, Exchange.spare).
    pub fn takeBody(self: *Transfer, replacement: std.ArrayList(u8)) std.ArrayList(u8) {
        const taken = self.ctx.response_body;
        self.ctx.response_body = replacement;
        self.ctx.response_body.clearRetainingCapacity();
        return taken;
    }

    /// How many bytes of the body have arrived, before their content
    /// codings were undone: the body info's encoded size so far.
    pub fn encodedBodyBytes(self: *const Transfer) u64 {
        return self.ctx.encoded_bytes;
    }

    /// How a streamed transfer ended, once its last attempt ended with
    /// `result`: the same judgement `finish` makes - an abort, a transport
    /// failure, or the clean end of a close-delimited body - without building
    /// a response.
    pub fn outcome(self: *Transfer, result: curl.CURLcode) NetworkError!void {
        if (self.ctx.aborted.load(.seq_cst)) return NetworkError.Aborted;
        if (self.ctx.tls_timed_out) return self.tlsHandshakeTimedOut();
        if (self.ctx.decode_failed) return self.decodingFailed();
        if (result == curl.CURLE_OK) return;
        const end = self.ctx.head_end orelse self.ctx.raw_headers.items.len;
        var status_code: c_long = 0;
        _ = curl.easy_getinfo(self.handle, curl.CURLINFO_RESPONSE_CODE, &status_code);
        if (isCloseDelimitedEndOfBlock(result, status_code, self.ctx.raw_headers.items[self.ctx.block_start..end])) return;
        const message = curl.errorBufferMessage(&self.error_buf, result);
        // Chromium's name for it: a body cut short, or a chunked body that
        // does not parse, is told by curl's message (refineTransferError).
        const net_err = refineTransferError(curl_error.mapCurlError(result), message);
        log.warn("{s} {s} failed: curl error {d}: {s} ({s})", .{
            self.method,
            self.url,
            result,
            message,
            @errorName(net_err),
        });
        return net_err;
    }

    fn decodingFailed(self: *const Transfer) NetworkError {
        log.warn("{s} {s} failed: its body is not what its Content-Encoding says ({d} bytes arrived)", .{ self.method, self.url, self.ctx.encoded_bytes });
        return NetworkError.ContentDecodingFailed;
    }

    /// The transfer's outcome, once its last attempt ended with `result`.
    ///
    /// On success the response takes the received body and headers; the
    /// transfer keeps nothing the response needs, so it can be destroyed at
    /// once.
    pub fn finish(self: *Transfer, result: curl.CURLcode) NetworkError!NetworkResponse {
        const allocator = self.allocator;
        const handle = self.handle;
        const ctx = &self.ctx;

        // Check for abort
        if (ctx.aborted.load(.seq_cst)) return NetworkError.Aborted;
        if (ctx.tls_timed_out) return self.tlsHandshakeTimedOut();

        // Parse headers from raw header data. This has to happen before the
        // error check below, which needs the response's framing headers to tell
        // a finished close-delimited body from a truncated one.
        LibcurlBackend.parseHeaders(ctx) catch return NetworkError.OutOfMemory;

        var status_code: c_long = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_RESPONSE_CODE, &status_code);

        // The body's content codings could not be undone - or are more than
        // a chain nests, which fails even a response with no body (`head`).
        const codings = if (ctx.planned) ctx.codings else codingsOfBlock(ctx.finalHeaderBlock());
        if (ctx.decode_failed or codings == .too_many) return self.decodingFailed();

        // Check for errors
        if (result != curl.CURLE_OK) {
            if (isCloseDelimitedEnd(result, status_code, ctx.response_headers.items)) {
                log.debug("{s} {s}: treating recv error as end of close-delimited body ({d} bytes)", .{
                    self.method,
                    self.url,
                    ctx.response_body.items.len,
                });
            } else {
                // A hard transport failure, at warn: this used to be `log.debug`
                // and the WPT runner's default level is `.warn`, so a DNS
                // failure, a refused connection and a TLS handshake error all
                // printed exactly nothing.
                const message = curl.errorBufferMessage(&self.error_buf, result);
                const net_err = refineTransferError(curl_error.mapCurlError(result), message);
                log.warn("{s} {s} failed: curl error {d}: {s} ({s})", .{
                    self.method,
                    self.url,
                    result,
                    message,
                    @errorName(net_err),
                });
                return net_err;
            }
        }

        // Extract response info

        var http_version_raw: c_long = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_HTTP_VERSION, &http_version_raw);

        var total_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_TOTAL_TIME, &total_time);

        var starttransfer_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_STARTTRANSFER_TIME, &starttransfer_time);
        const starts = ctx.responseStarts(starttransfer_time * 1000);

        var redirect_count: c_long = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_REDIRECT_COUNT, &redirect_count);

        var primary_ip: [*c]const u8 = null;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_PRIMARY_IP, &primary_ip);

        var primary_port: c_long = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_PRIMARY_PORT, &primary_port);

        var effective_url: [*c]const u8 = null;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_EFFECTIVE_URL, &effective_url);

        // Resource Timing API: the connection's measurements.
        const connection = ConnectionMeasures.of(self);

        var redirect_time: f64 = 0;
        _ = curl.easy_getinfo(handle, curl.CURLINFO_REDIRECT_TIME, &redirect_time);

        log.debug("{s} {s}: {d}, {d} body bytes, {d:.3}s", .{
            self.method,
            self.url,
            status_code,
            ctx.response_body.items.len,
            total_time,
        });

        // Build response
        const http_version: HttpVersion = switch (http_version_raw) {
            curl.CURL_HTTP_VERSION_1_0 => .http_1_0,
            curl.CURL_HTTP_VERSION_1_1 => .http_1_1,
            curl.CURL_HTTP_VERSION_2_0 => .http_2,
            curl.CURL_HTTP_VERSION_3 => .http_3,
            else => .http_1_1,
        };

        // Transfer ownership of collected data. `toOwnedSlice` leaves each
        // list empty, so `destroy` has nothing of the response's to free.
        const headers = ctx.response_headers.toOwnedSlice(allocator) catch return NetworkError.OutOfMemory;
        errdefer {
            for (headers) |header| {
                allocator.free(header.name);
                allocator.free(header.value);
            }
            allocator.free(headers);
        }

        const body = if (ctx.response_body.items.len > 0)
            ctx.response_body.toOwnedSlice(allocator) catch return NetworkError.OutOfMemory
        else
            null;
        errdefer if (body) |b| allocator.free(b);

        // The final response's status line.
        const status_message = try ownedReason(allocator, ctx.finalHeaderBlock());

        // Copy strings that need to outlive curl handle
        const final_url = if (effective_url != null and
            !std.mem.eql(u8, std.mem.span(effective_url.?), self.url))
            allocator.dupe(u8, std.mem.span(effective_url.?)) catch null
        else
            null;

        const remote_ip = if (primary_ip != null)
            allocator.dupe(u8, std.mem.span(primary_ip.?)) catch null
        else
            null;

        return NetworkResponse{
            .allocator = allocator,
            .status = @intCast(status_code),
            .status_message = status_message,
            .http_version = http_version,
            .headers = headers,
            .body = body,
            .encoded_body_size = ctx.encoded_bytes,
            .final_url = final_url,
            .total_time_ms = @intFromFloat(total_time * 1000),
            .time_to_first_byte_ms = starts.final_ms,
            .first_interim_response_us = starts.first_interim_us,
            .redirect_count = @intCast(redirect_count),
            .remote_ip = remote_ip,
            .remote_port = if (primary_port > 0) @intCast(primary_port) else null,
            // Resource Timing API fields
            .dns_lookup_time_ms = connection.dns_lookup_time_ms,
            .connect_time_ms = connection.connect_time_ms,
            .app_connect_time_ms = connection.app_connect_time_ms,
            .pretransfer_time_ms = connection.pretransfer_time_ms,
            .redirect_time_ms = @intFromFloat(redirect_time * 1000),
            .connection_reused = connection.connection_reused,
            .queue_wait_ms = self.queue_wait_ms,
        };
    }
};

// =============================================================================
// Curl Callbacks
// =============================================================================

/// Write callback - called when response body data is received
fn writeCallback(data: [*]u8, size: usize, nmemb: usize, userdata: *anyopaque) callconv(.c) usize {
    const ctx: *LibcurlBackend.CallbackContext = @ptrCast(@alignCast(userdata));

    // Check abort flag
    if (ctx.aborted.load(.seq_cst)) {
        return 0; // Signal abort
    }

    const total_size = size * nmemb;
    // Decoded as it arrives (0 stops the transfer: an error).
    if (!ctx.receiveBody(data[0..total_size])) return 0;
    return total_size;
}

/// The content codings of a final header block's response (its
/// `Content-Encoding` fields). A redirect's body is never decoded: Fetch
/// follows a redirect with a `Location` itself and never reads its body,
/// as Chromium sets up no source stream for a redirect
/// (URLRequestJob::NotifyHeadersComplete handles it first).
fn codingsOfBlock(block: []const u8) content_coding.Plan {
    if (statusOfBlock(block)) |status| switch (status) {
        301, 302, 303, 307, 308 => if (blockHasField(block, "location")) return .identity,
        else => {},
    };
    return content_coding.plan(BlockFields{ .lines = headerLines(block), .name = "content-encoding" });
}

/// A transfer's failure as Chromium names it (net_error_list.h), where curl's
/// code does not say and its message does. `err` is the code's mapping
/// (curl_error.mapCurlError), `message` what curl wrote for the failure
/// (CURLOPT_ERRORBUFFER keeps the first). lib/ at the vendored curl
/// (crane-casa/curl 8300fa889e5e, curl 8.18.0):
/// - a chunked body whose framing does not parse: http_chunks.c fails it
///   with CURLE_RECV_ERROR, a reset's code, and one of its messages
///   (`isChunkFramingMessage`): ERR_INVALID_CHUNKED_ENCODING;
/// - a body cut short: CURLE_PARTIAL_FILE, which the code mapping leaves
///   unknown - of a chunked body (http_chunks.c "transfer closed with
///   outstanding read data remaining"): ERR_INCOMPLETE_CHUNKED_ENCODING; of
///   a Content-Length (sendf.c "end of response with %d bytes missing",
///   transfer.c "transfer closed with %d bytes remaining to read"):
///   ERR_CONTENT_LENGTH_MISMATCH.
/// A curl update that rewords these fails tests/fetch/
/// fw2_chunked_errors_test.zig, which sends each through the vendored curl.
fn refineTransferError(err: NetworkError, message: []const u8) NetworkError {
    if (err == NetworkError.ConnectionReset and isChunkFramingMessage(message)) return NetworkError.InvalidChunkedEncoding;
    if (err == NetworkError.Unknown) {
        if (std.mem.eql(u8, message, "transfer closed with outstanding read data remaining")) return NetworkError.IncompleteChunkedEncoding;
        if (std.mem.startsWith(u8, message, "end of response with ") and std.mem.endsWith(u8, message, " bytes missing")) return NetworkError.ContentLengthMismatch;
        if (std.mem.startsWith(u8, message, "transfer closed with ") and std.mem.endsWith(u8, message, " bytes remaining to read")) return NetworkError.ContentLengthMismatch;
    }
    return err;
}

/// curl's messages for a chunked body whose framing does not parse
/// (http_chunks.c): httpchunk_readwrite's own for a hex length too long
/// ("chunk hex-length longer than %d"), a length character that is not hex
/// ("chunk hex-length char not a hex digit: 0x%x") and a length that does
/// not parse ("invalid chunk size: '%s'"); Curl_httpchunk_read's "%s in
/// chunked-encoding" for those without one, of which the framing ones are
/// Curl_chunked_strerror's CHUNKE_TOO_LONG_HEX, CHUNKE_ILLEGAL_HEX and
/// CHUNKE_BAD_CHUNK (a chunk's data not followed by CRLF). Not
/// CHUNKE_PASSTHRU_ERROR ("Failed reading the chunked-encoded stream": the
/// writer behind the parser failed) nor CHUNKE_OUT_OF_MEMORY.
fn isChunkFramingMessage(message: []const u8) bool {
    const prefixes = [_][]const u8{ "chunk hex-length longer than ", "chunk hex-length char not a hex digit: ", "invalid chunk size: " };
    for (prefixes) |p| if (std.mem.startsWith(u8, message, p)) return true;
    const whole = [_][]const u8{
        "Too long hexadecimal number in chunked-encoding",
        "Illegal or missing hexadecimal sequence in chunked-encoding",
        "Malformed encoding found in chunked-encoding",
    };
    for (whole) |w| if (std.mem.eql(u8, message, w)) return true;
    return false;
}

test "refineTransferError: curl's messages for a body cut short and a chunked body that does not parse" {
    try std.testing.expectEqual(NetworkError.ContentLengthMismatch, refineTransferError(NetworkError.Unknown, "end of response with 95 bytes missing"));
    try std.testing.expectEqual(NetworkError.ContentLengthMismatch, refineTransferError(NetworkError.Unknown, "transfer closed with 95 bytes remaining to read"));
    try std.testing.expectEqual(NetworkError.IncompleteChunkedEncoding, refineTransferError(NetworkError.Unknown, "transfer closed with outstanding read data remaining"));
    for ([_][]const u8{
        "chunk hex-length char not a hex digit: 0x7a",
        "chunk hex-length longer than 16",
        "invalid chunk size: 'ffffffffffffffffff'",
        "Illegal or missing hexadecimal sequence in chunked-encoding",
        "Malformed encoding found in chunked-encoding",
        "Too long hexadecimal number in chunked-encoding",
    }) |message| try std.testing.expectEqual(NetworkError.InvalidChunkedEncoding, refineTransferError(NetworkError.ConnectionReset, message));
    // A reset stays a reset; the parser's writer failing is no framing error;
    // another unknown failure stays unknown.
    try std.testing.expectEqual(NetworkError.ConnectionReset, refineTransferError(NetworkError.ConnectionReset, "Recv failure: Connection reset by peer"));
    try std.testing.expectEqual(NetworkError.ConnectionReset, refineTransferError(NetworkError.ConnectionReset, "Failed reading the chunked-encoded stream"));
    try std.testing.expectEqual(NetworkError.ConnectionReset, refineTransferError(NetworkError.ConnectionReset, "Out of memory in chunked-encoding"));
    try std.testing.expectEqual(NetworkError.Unknown, refineTransferError(NetworkError.Unknown, "HTTP/2 stream 1 was reset"));
}

fn blockHasField(block: []const u8, name: []const u8) bool {
    var fields: BlockFields = .{ .lines = headerLines(block), .name = name };
    return fields.next() != null;
}

/// A header block's values of the field `name`, in order.
const BlockFields = struct {
    lines: HeaderLines,
    name: []const u8,

    pub fn next(self: *BlockFields) ?[]const u8 {
        while (self.lines.next()) |line| {
            if (std.mem.startsWith(u8, line, "HTTP/")) continue;
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " \t"), self.name)) continue;
            return std.mem.trim(u8, line[colon + 1 ..], " \t");
        }
        return null;
    }
};

test "a block's codings: its Content-Encoding fields, but none for a redirect Fetch follows" {
    const gzip_br = codingsOfBlock("HTTP/1.1 200 OK\r\ncontent-encoding: gzip\r\nContent-Encoding:br\r\n\r\n");
    try std.testing.expectEqualSlices(content_coding.Coding, &.{ .gzip, .br }, gzip_br.decode.slice());
    try std.testing.expect(codingsOfBlock("HTTP/1.1 302 Found\r\nLocation: /x\r\nContent-Encoding: gzip\r\n\r\n") == .identity);
    try std.testing.expect(codingsOfBlock("HTTP/1.1 302 Found\r\nContent-Encoding: gzip\r\n\r\n") == .decode);
    try std.testing.expect(codingsOfBlock("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\n\r\n") == .identity);
}

/// Header callback - called for each header line received
fn headerCallback(data: [*]u8, size: usize, nmemb: usize, userdata: *anyopaque) callconv(.c) usize {
    const ctx: *LibcurlBackend.CallbackContext = @ptrCast(@alignCast(userdata));

    // Check abort flag
    if (ctx.aborted.load(.seq_cst)) {
        return 0; // Signal abort
    }

    const total_size = size * nmemb;
    const starts_block = ctx.raw_headers.items.len == ctx.block_start;
    ctx.raw_headers.appendSlice(ctx.allocator, data[0..total_size]) catch {
        return 0; // Signal error
    };
    if (starts_block) noteStatusLine(ctx, data[0..total_size]);
    noteHeaderLine(ctx, data[0..total_size]);
    return total_size;
}

/// The interim response timing of a transfer that received a 1xx: the
/// monotonic clock from its first 1xx status line - the response's first
/// byte - and how long after it the final status line came. Allocated only
/// then: every transfer without one carries one null pointer.
const InterimTiming = struct {
    since_first: platform.Stopwatch,
    final_after_first_ns: ?u64 = null,
};

/// A header block's first line has arrived: when it is the status line of
/// the first 1xx interim response, start its InterimTiming; when it is the
/// final response's after one, note how long after (HTTP-network fetch's
/// response loop: step 1 sets the final network-response start time at each
/// response's first byte, and step 5.1, for a status in the range 100 to
/// 199, the first interim one when it is still 0). Timing is best effort: a
/// failed allocation leaves the transfer timed as one with no interim
/// response.
fn noteStatusLine(ctx: *LibcurlBackend.CallbackContext, line: []const u8) void {
    if (ctx.head_end != null) return;
    const status = statusOfBlock(line) orelse return;
    if (status >= 100 and status < 200) {
        if (ctx.interim != null) return;
        const timing = ctx.allocator.create(InterimTiming) catch return;
        timing.* = .{ .since_first = platform.Stopwatch.start() };
        ctx.interim = timing;
    } else if (ctx.interim) |timing| {
        timing.final_after_first_ns = timing.since_first.read();
    }
}

fn nsToMs(ns: u64) f64 {
    return @as(f64, @floatFromInt(ns)) / std.time.ns_per_ms;
}

/// Keep track of where header blocks end. curl hands every block it reads -
/// a 1xx interim response's as well as the final one - to the header
/// callback, line by line, each ended by an empty line. An interim block is
/// skipped; the first other one is the response's.
fn noteHeaderLine(ctx: *LibcurlBackend.CallbackContext, line: []const u8) void {
    if (ctx.head_end != null) return;
    if (!std.mem.eql(u8, line, "\r\n") and !std.mem.eql(u8, line, "\n")) return;
    const block = ctx.raw_headers.items[ctx.block_start..];
    if (statusOfBlock(block)) |status| {
        if (status >= 100 and status < 200) {
            ctx.block_start = ctx.raw_headers.items.len;
            return;
        }
        if (!ctx.head_request and announcesBodyItHasNot(status, block)) {
            if (ctx.easy) |easy| kit_curl.options.forbidReuse(easy);
        }
    }
    ctx.head_end = ctx.raw_headers.items.len;
}

/// A final response that has no body - 204, 205, 304 (RFC 9110 15.3.5,
/// 15.3.6, 15.4.5) - whose header block says `Content-Length` greater than
/// 0. Some servers send that many bytes anyway (wpt serve's redirect.py for
/// a 304). curl, rightly, reads none and keeps the connection; the bytes
/// then arrive ahead of the next response on it, which curl refuses as an
/// "Invalid status line" - xhr/send-redirect.htm, 12 of 72 runs under eight
/// runner processes. Browsers parse past such junk instead: Chromium finds
/// the status line up to 4 bytes in (HttpUtil::LocateStartOfStatusLine,
/// slop 4), Firefox skips up to MAX_INVALID_RESPONSE_BODY_SIZE of it
/// (nsHttpTransaction::LocateHttpStart). curl cannot, so Crane does not
/// reuse that one connection: the outcome is the same, and nothing fails.
/// The one observable difference: the next request to the destination
/// opens a new connection where a browser would reuse one, so its connect
/// times are not zero. A response to HEAD is not one of these: its
/// Content-Length describes the body a GET would get (the caller checks).
fn announcesBodyItHasNot(status: u16, block: []const u8) bool {
    if (status != 204 and status != 205 and status != 304) return false;
    var lines = headerLines(block);
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        if (!std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " \t"), "content-length")) continue;
        const length = std.fmt.parseInt(u64, std.mem.trim(u8, line[colon + 1 ..], " \t\r"), 10) catch return true;
        if (length > 0) return true;
    }
    return false;
}

test "a bodyless response that announces a body is told apart" {
    try std.testing.expect(announcesBodyItHasNot(304, "HTTP/1.1 304 Not Modified\r\nContent-Length: 4\r\n\r\n"));
    try std.testing.expect(announcesBodyItHasNot(204, "HTTP/1.1 204 No Content\r\ncontent-length:12\r\n\r\n"));
    try std.testing.expect(!announcesBodyItHasNot(304, "HTTP/1.1 304 Not Modified\r\nContent-Length: 0\r\n\r\n"));
    try std.testing.expect(!announcesBodyItHasNot(304, "HTTP/1.1 304 Not Modified\r\nETag: x\r\n\r\n"));
    try std.testing.expect(!announcesBodyItHasNot(200, "HTTP/1.1 200 OK\r\nContent-Length: 4\r\n\r\n"));
}

/// The final response's header block in `raw`, every block curl read: the
/// last one that is not a 1xx interim response - curl hands over interim
/// blocks, and the blocks of redirects it follows, before it.
fn finalBlock(raw: []const u8) []const u8 {
    var found: ?usize = null;
    var i: usize = 0;
    while (std.mem.indexOfPos(u8, raw, i, "HTTP/")) |at| : (i = at + 1) {
        if (at != 0 and raw[at - 1] != '\n') continue;
        const status = statusOfBlock(raw[at..]) orelse continue;
        if (status < 100 or status >= 200) found = at;
    }
    return raw[found orelse 0 ..];
}

test "the final block is the last response that is not 1xx" {
    const raw = "HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 302 Found\r\nLocation: /b\r\n\r\nHTTP/1.1 200 OK\r\nA: 1\r\n\r\n";
    try std.testing.expectEqualStrings("HTTP/1.1 200 OK\r\nA: 1\r\n\r\n", finalBlock(raw));
    try std.testing.expectEqualStrings("HTTP/1.0 200 MEH\nX: HTTP/9\n\n", finalBlock("HTTP/1.0 200 MEH\nX: HTTP/9\n\n"));
    try std.testing.expectEqualStrings("", finalBlock(""));
}

/// A header block's lines, each without its line ending. RFC 9112 2.2: a
/// recipient MAY take a bare LF as a line terminator (ignoring a preceding
/// CR) - and browsers do - so a server that ends lines with LF alone (an
/// HTTP/1.0 server, a raw .asis resource) has headers too.
fn headerLines(block: []const u8) HeaderLines {
    return .{ .inner = std.mem.splitScalar(u8, block, '\n') };
}

const HeaderLines = struct {
    inner: std.mem.SplitIterator(u8, .scalar),

    fn next(self: *HeaderLines) ?[]const u8 {
        const line = self.inner.next() orelse return null;
        return if (line.len > 0 and line[line.len - 1] == '\r') line[0 .. line.len - 1] else line;
    }
};

test "a header block's lines end with CRLF or with LF alone" {
    var crlf = headerLines("HTTP/1.1 200 OK\r\nA: 1\r\n\r\n");
    try std.testing.expectEqualStrings("HTTP/1.1 200 OK", crlf.next().?);
    try std.testing.expectEqualStrings("A: 1", crlf.next().?);
    try std.testing.expectEqualStrings("", crlf.next().?);
    var lf = headerLines("HTTP/1.0 200 MEH\nHEYA:\t\nHEYA: \x0b\x0c\n\n");
    try std.testing.expectEqualStrings("HTTP/1.0 200 MEH", lf.next().?);
    try std.testing.expectEqualStrings("HEYA:\t", lf.next().?);
    try std.testing.expectEqualStrings("HEYA: \x0b\x0c", lf.next().?);
    try std.testing.expectEqualStrings("", lf.next().?);
}

/// The reason-phrase on a header block's status line - everything after
/// "HTTP-version SP status-code SP" (RFC 9112 4) up to the line's end - or
/// empty when it has none.
fn reasonOfBlock(block: []const u8) []const u8 {
    if (!std.mem.startsWith(u8, block, "HTTP/")) return "";
    const line_end = std.mem.indexOfScalar(u8, block, '\n') orelse block.len;
    const line = std.mem.trimEnd(u8, block[0..line_end], "\r");
    const after_version = (std.mem.indexOfScalar(u8, line, ' ') orelse return "") + 1;
    const after_code = std.mem.indexOfScalarPos(u8, line, after_version, ' ') orelse return "";
    return line[after_code + 1 ..];
}

/// The status line's reason-phrase, owned by `allocator` (empty: nothing to
/// free).
fn ownedReason(allocator: std.mem.Allocator, block: []const u8) NetworkError![]const u8 {
    const reason = reasonOfBlock(block);
    if (reason.len == 0) return "";
    return allocator.dupe(u8, reason) catch NetworkError.OutOfMemory;
}

test "the reason-phrase is the status line after its code, whatever it holds" {
    try std.testing.expectEqualStrings("OK", reasonOfBlock("HTTP/1.1 200 OK\r\nA: b\r\n\r\n"));
    try std.testing.expectEqualStrings("HOUSTON WE HAVE A", reasonOfBlock("HTTP/1.1 503 HOUSTON WE HAVE A\r\n\r\n"));
    try std.testing.expectEqualStrings("", reasonOfBlock("HTTP/1.1 204 \r\n\r\n"));
    try std.testing.expectEqualStrings("", reasonOfBlock("HTTP/2 200\r\n\r\n"));
    try std.testing.expectEqualStrings(" two  spaces", reasonOfBlock("HTTP/1.1 200  two  spaces\r\n"));
    try std.testing.expectEqualStrings("", reasonOfBlock("garbage"));
}

/// CURLOPT_PREREQFUNCTION, before each time curl sends a transfer's request:
/// whether its connection negotiated h2 is recorded
/// (`CallbackContext.connection_http2`); a request that must go out on
/// HTTP/2 (`NetworkRequest.require_http2`) goes on only when it did; one that
/// goes out is counted (`CallbackContext.requests_sent`). `clientp` is the
/// transfer's callback context, whose `easy` is its handle (both set by
/// `Transfer.create` before the request is configured).
fn beforeEachRequest(clientp: ?*anyopaque, _: [*c]u8, _: [*c]u8, _: c_int, _: c_int) callconv(.c) c_int {
    const ctx: *LibcurlBackend.CallbackContext = @ptrCast(@alignCast(clientp.?));
    // The connection is made, its TLS handshake done: the TLS cap stops.
    ctx.tls_seen = ctx.handshakes.begun;
    ctx.tls_started_ns = 0;
    ctx.connection_http2 = negotiatedHttp2(@ptrCast(ctx.easy.?));
    // Two handshakes of a burst to one destination can finish in the same
    // turn of the network thread, before it hears of either (scheduler.zig
    // NetworkThread.joinSession runs after the turn): the first connection
    // whose ALPN chose h2 carries the destination's requests, and a request
    // about to go out on another new connection of the same race is held
    // back - its connection not kept - to become a stream of the first.
    // Chromium closes such a connection too (HttpStreamFactory::Job::
    // OnSpdySessionAvailable: connection_->ResetAndCloseSocket()).
    var joins = false;
    if (ctx.connection_http2) if (ctx.session_race) |race| {
        const connection = kit_curl.multi.connectionId(ctx.easy.?);
        if (!race.claim(ctx.destination, connection) and ctx.racing) {
            ctx.join_session = true;
            kit_curl.multi.setReuse(ctx.easy.?, false);
            joins = true;
        }
    };
    const goes = !joins and (!ctx.require_http2 or ctx.connection_http2);
    if (goes) ctx.requests_sent +|= 1;
    return if (goes) curl.c.CURL_PREREQFUNC_OK else curl.c.CURL_PREREQFUNC_ABORT;
}

/// Whether `handle`'s connection negotiated HTTP/2: ALPN chose "h2" in its
/// TLS handshake. curl does not report the version before a response
/// arrives (CURLINFO_HTTP_VERSION reads the response's status line), so the
/// TLS library's own session is asked - kit/curl's tls_session.zig, which
/// knows the library's types (BoringSSL's since queue 276). A connection
/// with no TLS cannot be HTTP/2: there is no h2c here.
fn negotiatedHttp2(handle: *curl.CURL) bool {
    return kit_curl.tls_session.negotiatedHttp2(handle);
}

test "libcurl speaks HTTP/2 when the build asked for it" {
    // build.zig's -Dhttp2 turns on USE_NGHTTP2 in a libcurl whose own
    // build decides from its config header; a curl bump that changes that
    // would drop HTTP/2 without a word. This is the word.
    if (!curl_options.http2) return error.SkipZigTest;
    const info = curl.c.curl_version_info(curl.c.CURLVERSION_NOW);
    try std.testing.expect(info != null);
    try std.testing.expect(info.*.features & curl.c.CURL_VERSION_HTTP2 != 0);
}

/// The status code on a header block's status line, if it has one.
fn statusOfBlock(block: []const u8) ?u16 {
    if (!std.mem.startsWith(u8, block, "HTTP/")) return null;
    const line_end = std.mem.indexOfScalar(u8, block, '\n') orelse block.len;
    var parts = std.mem.tokenizeScalar(u8, block[0..line_end], ' ');
    _ = parts.next() orelse return null;
    const code = parts.next() orelse return null;
    return std.fmt.parseInt(u16, std.mem.trim(u8, code, " \r"), 10) catch null;
}

/// Progress callback - used for abort detection
fn progressCallback(
    userdata: *anyopaque,
    _: c_longlong, // dltotal
    _: c_longlong, // dlnow
    _: c_longlong, // ultotal
    _: c_longlong, // ulnow
) callconv(.c) c_int {
    const ctx: *LibcurlBackend.CallbackContext = @ptrCast(@alignCast(userdata));

    // Return non-zero to abort transfer
    if (ctx.aborted.load(.seq_cst)) {
        return 1;
    }
    if (tlsHandshakeOverCap(ctx)) {
        ctx.tls_timed_out = true;
        return 1;
    }
    return 0;
}

/// Whether the TLS handshake under way has taken longer than its cap. curl
/// runs the progress callback for every handle of a multi handle each time
/// it is performed - while connecting too (lib/multi.c multi_runsingle calls
/// Curl_pgrsUpdate whenever the handle has a connection) - so a handshake
/// kit/curl counted since the last call is timed from this call: the same
/// curl_multi_perform as its SSL callback, before the network thread waits
/// again (Transfer.tlsHandshakeDeadlineNs bounds that wait). Chrome's
/// SSLConnectJob::DoSSLConnect does the same with its timer: reset to
/// kSSLHandshakeTimeout as the handshake starts.
fn tlsHandshakeOverCap(ctx: *LibcurlBackend.CallbackContext) bool {
    if (ctx.tls_cap_ns == 0) return false;
    const now = platform.monotonicNow().ns;
    if (ctx.handshakes.begun != ctx.tls_seen) {
        ctx.tls_seen = ctx.handshakes.begun;
        ctx.tls_started_ns = now;
        return false;
    }
    if (ctx.tls_started_ns == 0) return false;
    return now -| ctx.tls_started_ns >= ctx.tls_cap_ns;
}

/// Whether a curl receive error is really the clean end of a body whose only
/// terminator was the server closing the connection.
///
/// RFC 9112 §6.3 case 7: a response carrying neither `Content-Length` nor
/// `Transfer-Encoding: chunked` runs until the connection closes, and that
/// close *is* the terminator rather than a failure. curl's TLS backends - the
/// mbedTLS one until queue 276, the OpenSSL one over BoringSSL since
/// (lib/vtls/openssl.c ossl_recv: "Connection closed abruptly") - surface
/// the resulting EOF as `CURLE_RECV_ERROR` instead of a clean
/// end-of-stream, so a fully-received response comes back as a transport error.
/// Only TLS connections are affected - the plain-HTTP path already reads such
/// responses to completion - which is why `.https.` WPT tests failed against
/// `wpt serve`, whose Python `BaseHTTP` server sends no framing headers at all.
///
/// This deliberately does not paper over a truncated *framed* response. If the
/// server announced a length or used chunked encoding, then the terminator it
/// promised never arrived, bytes are missing, and the error stands.
///
/// `isCloseDelimitedEndOfBlock` is the same judgement over a raw header block,
/// for a streamed transfer, whose headers are not parsed into a list.
fn isCloseDelimitedEndOfBlock(code: curl.CURLcode, status_code: c_long, block: []const u8) bool {
    if (code != curl.CURLE_RECV_ERROR) return false;
    if (status_code == 0) return false;
    var lines = headerLines(block);
    while (lines.next()) |line| {
        const colon = std.mem.indexOf(u8, line, ":") orelse continue;
        const name = std.mem.trim(u8, line[0..colon], " \t");
        if (std.ascii.eqlIgnoreCase(name, "content-length")) return false;
        if (std.ascii.eqlIgnoreCase(name, "transfer-encoding")) return false;
    }
    return true;
}

fn isCloseDelimitedEnd(
    code: curl.CURLcode,
    status_code: c_long,
    headers: []const NetworkResponse.Header,
) bool {
    if (code != curl.CURLE_RECV_ERROR) return false;

    // curl reports 0 when it never parsed a status line, so there is no
    // response to salvage no matter how the connection ended.
    if (status_code == 0) return false;

    for (headers) |header| {
        if (std.ascii.eqlIgnoreCase(header.name, "content-length")) return false;
        if (std.ascii.eqlIgnoreCase(header.name, "transfer-encoding")) return false;
    }

    return true;
}

// =============================================================================
// Tests
// =============================================================================

test "isCloseDelimitedEnd - a close-delimited body ends at EOF, not in error" {
    // No Content-Length and no chunked encoding: the connection close is the
    // terminator, so curl's receive error is the end of the body.
    const headers = [_]NetworkResponse.Header{
        .{ .name = "Content-Type", .value = "text/html" },
    };
    try std.testing.expect(isCloseDelimitedEnd(curl.CURLE_RECV_ERROR, 200, &headers));
}

test "isCloseDelimitedEnd - a framed body that stops early is still truncated" {
    // Content-Length promised a length; not reaching it means bytes went
    // missing, which must stay an error.
    const with_length = [_]NetworkResponse.Header{
        .{ .name = "Content-Length", .value = "1024" },
    };
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_RECV_ERROR, 200, &with_length));

    // Same for chunked, whose terminator is the zero-length chunk.
    const chunked = [_]NetworkResponse.Header{
        .{ .name = "Transfer-Encoding", .value = "chunked" },
    };
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_RECV_ERROR, 200, &chunked));
}

test "isCloseDelimitedEnd - header names are matched case-insensitively" {
    const lower = [_]NetworkResponse.Header{
        .{ .name = "content-length", .value = "7" },
    };
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_RECV_ERROR, 200, &lower));

    const mixed = [_]NetworkResponse.Header{
        .{ .name = "TrAnSfEr-EnCoDiNg", .value = "Chunked" },
    };
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_RECV_ERROR, 200, &mixed));
}

test "isCloseDelimitedEnd - only a receive error can be an end of body" {
    const headers = [_]NetworkResponse.Header{
        .{ .name = "Content-Type", .value = "text/html" },
    };
    // A connection that never opened has no body to have finished.
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_COULDNT_CONNECT, 0, &headers));
    // Nor does a request that timed out mid-flight.
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_OPERATION_TIMEDOUT, 200, &headers));
}

test "isCloseDelimitedEnd - a response that never arrived is not complete" {
    // curl reports status 0 when no status line was ever parsed. There is no
    // response to salvage, whatever the error was.
    const headers = [_]NetworkResponse.Header{};
    try std.testing.expect(!isCloseDelimitedEnd(curl.CURLE_RECV_ERROR, 0, &headers));
}

test "LibcurlBackend - init and deinit" {
    const allocator = std.testing.allocator;

    try globalInit();
    defer globalCleanup();

    const back = try LibcurlBackend.init(allocator);
    defer back.deinit();

    try std.testing.expectEqualStrings("LibcurlBackend", back.getBackend().getName());
    try std.testing.expect(!back.getBackend().supportsStreaming());
}

test "LibcurlBackend - global init reference counting" {
    // First init
    try globalInit();
    try std.testing.expectEqual(@as(usize, 1), global_init_count);

    // Second init
    try globalInit();
    try std.testing.expectEqual(@as(usize, 2), global_init_count);

    // First cleanup
    globalCleanup();
    try std.testing.expectEqual(@as(usize, 1), global_init_count);

    // Second cleanup
    globalCleanup();
    try std.testing.expectEqual(@as(usize, 0), global_init_count);
}

test "LibcurlBackend - abort flag" {
    const allocator = std.testing.allocator;

    try globalInit();
    defer globalCleanup();

    const back = try LibcurlBackend.init(allocator);
    defer back.deinit();

    // Initially not aborted
    try std.testing.expect(!back.aborted.load(.seq_cst));

    // Abort
    back.getBackend().abort();

    // Now aborted
    try std.testing.expect(back.aborted.load(.seq_cst));
}

test "LibcurlBackend - CallbackContext init and deinit" {
    const allocator = std.testing.allocator;

    try globalInit();
    defer globalCleanup();

    const back = try LibcurlBackend.init(allocator);
    defer back.deinit();

    // Create callback context
    var ctx = LibcurlBackend.CallbackContext.init(allocator, &back.aborted);
    defer ctx.deinit();

    // Verify empty state
    try std.testing.expectEqual(@as(usize, 0), ctx.response_body.items.len);
    try std.testing.expectEqual(@as(usize, 0), ctx.response_headers.items.len);
    try std.testing.expectEqual(@as(usize, 0), ctx.raw_headers.items.len);
}

test "LibcurlBackend - CallbackContext accumulates data" {
    const allocator = std.testing.allocator;

    try globalInit();
    defer globalCleanup();

    const back = try LibcurlBackend.init(allocator);
    defer back.deinit();

    var ctx = LibcurlBackend.CallbackContext.init(allocator, &back.aborted);
    defer ctx.deinit();

    // Simulate body data accumulation
    try ctx.response_body.appendSlice(allocator, "Hello, ");
    try ctx.response_body.appendSlice(allocator, "World!");

    try std.testing.expectEqualStrings("Hello, World!", ctx.response_body.items);

    // Simulate header data accumulation
    try ctx.raw_headers.appendSlice(allocator, "HTTP/1.1 200 OK\r\n");
    try ctx.raw_headers.appendSlice(allocator, "Content-Type: text/plain\r\n");

    try std.testing.expect(std.mem.startsWith(u8, ctx.raw_headers.items, "HTTP/1.1 200 OK"));
}

test "LibcurlBackend - parseHeaders frees the header it was making when an allocation fails" {
    // `finish` maps a failed parse to OutOfMemory, and the transfer's end
    // frees the headers the context holds - but not a name whose value, or
    // whose place in the list, could not be allocated (lane fixes1: a
    // tests-fetch run leaked a 12-byte header name this way).
    const Parse = struct {
        /// One parse of a two-header block with `allocator`, as `finish`
        /// makes it: what it took is the context's, freed by its deinit.
        fn with(allocator: std.mem.Allocator) !void {
            var aborted = std.atomic.Value(bool).init(false);
            var ctx = LibcurlBackend.CallbackContext.init(allocator, &aborted);
            defer ctx.deinit();
            try ctx.raw_headers.appendSlice(allocator, "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nX-Second: two\r\n\r\n");
            try LibcurlBackend.parseHeaders(&ctx);
            try std.testing.expectEqual(@as(usize, 2), ctx.response_headers.items.len);
        }
    };
    try std.testing.checkAllAllocationFailures(std.testing.allocator, Parse.with, .{});
}

test "LibcurlBackend - supportsStreaming returns false" {
    const allocator = std.testing.allocator;

    try globalInit();
    defer globalCleanup();

    const back = try LibcurlBackend.init(allocator);
    defer back.deinit();

    // LibcurlBackend uses easy interface, not streaming
    try std.testing.expect(!back.getBackend().supportsStreaming());
}

test "LibcurlBackend - multiple init/cleanup cycles" {
    const allocator = std.testing.allocator;

    // Cycle 1
    {
        try globalInit();
        defer globalCleanup();

        const back = try LibcurlBackend.init(allocator);
        defer back.deinit();

        try std.testing.expectEqualStrings("LibcurlBackend", back.getBackend().getName());
    }

    // Verify cleanup happened
    try std.testing.expectEqual(@as(usize, 0), global_init_count);

    // Cycle 2
    {
        try globalInit();
        defer globalCleanup();

        const back = try LibcurlBackend.init(allocator);
        defer back.deinit();

        try std.testing.expect(!back.aborted.load(.seq_cst));
    }

    try std.testing.expectEqual(@as(usize, 0), global_init_count);
}

test "LibcurlBackend - a refused connection is mapped, not swallowed" {
    // Port 9 (discard) on loopback: refused immediately, no DNS lookup and no
    // external network. The point is that a hard transport failure comes back as
    // a NetworkError the caller can act on - and that the warn-level line
    // naming it now exists, where every diagnostic on this path used to be
    // log.debug and the WPT runner's default level is .warn, so a DNS failure,
    // a refused connection and a TLS handshake error printed nothing at all.
    const allocator = std.testing.allocator;

    try globalInit();
    defer globalCleanup();

    const back = try LibcurlBackend.init(allocator);
    defer back.deinit();

    const request = NetworkRequest{
        .url = "http://127.0.0.1:9/",
        .method = "GET",
        .headers = &.{},
        .body = null,
        .connect_timeout_ms = 2_000,
    };

    try std.testing.expectError(
        NetworkError.ConnectionRefused,
        back.getBackend().send(allocator, &request),
    );
}

test "LibcurlBackend - concurrent global init" {
    // Test that multiple inits increment correctly
    try globalInit();
    try globalInit();
    try globalInit();

    try std.testing.expectEqual(@as(usize, 3), global_init_count);

    globalCleanup();
    try std.testing.expectEqual(@as(usize, 2), global_init_count);

    globalCleanup();
    globalCleanup();

    try std.testing.expectEqual(@as(usize, 0), global_init_count);
}
