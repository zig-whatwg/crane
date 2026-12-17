//! XHR Fetch Integration
//!
//! WHATWG XHR Spec: https://xhr.spec.whatwg.org/#the-send()-method step 6
//! WHATWG Fetch Spec: https://fetch.spec.whatwg.org/
//!
//! Builds the `req` of send() step 6 out of the XHR state, runs the real fetch
//! algorithm, and drives the `processResponse` / `processBodyChunk` /
//! `processEndOfBody` sequence from the result.
//!
//! ## What this replaced
//!
//! `simulateFetch`: a mock that appended the string "Mock response from Fetch
//! integration (fetch_integration.zig)" to received bytes and never touched the
//! network. Nothing called it either - `XMLHttpRequest.call_send` set the send
//! flag and returned, so the whole `algorithms/` tree was unreachable.
//!
//! ## Two ways to wait, one set of steps
//!
//! A synchronous request waits for the network: `fetch` runs
//! `fetch.algorithms.fetch`, which returns a finished response - the same call
//! `src/html/navigation/fetch_integration.zig` makes. An asynchronous one does
//! not: the WebIDL impl builds the request with `createRequest`, runs it on the
//! event loop (`fetch.algorithms.AsyncFetch`), and hands the outcome to
//! `processFetchResult` from a task. `fetch` is those same two around the
//! blocking fetch, so what a response does to the XHR is written once.
//!
//! An asynchronous request's body is read as it arrives: the impl's
//! `PendingFetch` reads the response's body pipe from a task each time it has
//! news, one `processBodyChunk` per piece, which fires `progress` at most
//! once per ~50 ms window (`response.zig`'s throttle). A blocking fetch - a
//! synchronous request, or a realm with no event loop - has its body whole
//! when it returns, so nothing is left to read.

const std = @import("std");
const Allocator = std.mem.Allocator;
const xhr_root = @import("../root.zig");
const XMLHttpRequestState = xhr_root.state_machine.XMLHttpRequestState;
const ResponseProcessor = @import("response.zig").ResponseProcessor;
const UploadTracker = @import("upload.zig").UploadTracker;
const clock = @import("clock");

// Fetch infrastructure - use module import to avoid cross-module file conflicts
const fetch_mod = @import("fetch");
const InternalRequest = fetch_mod.internal.InternalRequest;
const InternalResponse = fetch_mod.internal.InternalResponse;

const log = std.log.scoped(.xhr_fetch);

/// Run the fetch for this XHR, waiting for it, and drive the response
/// processor.
///
/// Spec: send() steps 6 through 11.10 (async) / 12 (sync).
pub fn fetch(
    state: *XMLHttpRequestState,
    body: ?[]const u8,
    processor: *ResponseProcessor,
    upload_tracker: ?*UploadTracker,
) !void {
    const allocator = state.allocator;

    // Step 6: Let req be a new request, initialized from this's state.
    const request = try createRequest(allocator, state, body);
    defer request.deinit();

    var elapsed_timer = clock.Timer.start();

    // Steps 11.7-11.8: processRequestBodyChunkLength and
    // processRequestEndOfBody. The transfer is not observable from here, so
    // the whole body counts as transmitted the moment the fetch returns.
    // Firing these BEFORE the fetch would be a lie about ordering, so they run
    // in `processFetchResult`, once the request has actually gone out.

    // On a worker's thread its agent's own observer hears the fetch, and its
    // page's sessions may hold it (Chrome pauses a dedicated worker's
    // synchronous XHR on its page's session: lane cdp2 F3c2b, probe7 step 4).
    const result = fetch_mod.algorithms.fetch(allocator, request, .{ .agent_observer = state.agent_observer });
    if (result) |_| {} else |err| {
        log.warn("fetch failed for {s}: {s}", .{ request.currentUrl(), @errorName(err) });
    }
    // A blocking fetch's body is all there: nothing is left to read.
    const rest = try processFetchResult(state, body, result, elapsed_timer.read() / std.time.ns_per_ms, processor, upload_tracker);
    std.debug.assert(rest == null);
}

/// What the fetch's outcome does to this XHR: send() from the point req's
/// fetch has its response. The response, if there is one, passes to the XHR
/// state. `elapsed_ms` is how long a synchronous request's fetch took, for its
/// timeout; null for an asynchronous one, whose timeout the caller enforces
/// as the fetch runs.
///
/// A body that is all there is read here, to its end. A body still arriving
/// - an asynchronous fetch hands the response on at its headers - is handed
/// back, for the caller to read as it comes (step 11.9.13, "incrementally
/// read"), feeding each piece to `processor`; null means nothing is left to
/// read. The pipe is the response's, which the XHR state now owns.
pub fn processFetchResult(
    state: *XMLHttpRequestState,
    body: ?[]const u8,
    fetch_result: fetch_mod.algorithms.FetchError!fetch_mod.algorithms.FetchResult,
    elapsed_ms: ?u64,
    processor: *ResponseProcessor,
    upload_tracker: ?*UploadTracker,
) !?*fetch_mod.internal.BodyPipe {
    var result = fetch_result catch |err| {
        // The fetch algorithm reports transport failure IN-BAND, as a response
        // whose type is "error" - an error return here means it could not even
        // get that far.
        if (err == error.AbortError) {
            processor.handleAbort();
        } else {
            processor.handleNetworkError();
        }
        return null;
    };
    // The response outlives this function - the XHR state takes it. Only the
    // timing info is ours to free, so do NOT call `result.deinit()`, which
    // would free both.
    result.timing_info.deinit();
    const response = result.response;

    // Step 12.4 / step 11.12.2: the timed out flag.
    //
    // An asynchronous request is timed out on time, by the WebIDL impl, which
    // ends its fetch at the deadline; one whose fetch ended first was not timed
    // out, however late its task runs - a long task can hold the task past the
    // deadline after the response is in. A synchronous one cannot be timed out
    // on time - nothing runs while it waits - so its flag is applied after the
    // fact, from the elapsed time, and it reports `timeout` late.
    if (state.timeout > 0) {
        if (elapsed_ms != null and elapsed_ms.? >= state.timeout) {
            response.deinit();
            state.timed_out_flag = true;
            processor.handleTimeout();
            return null;
        }
    }

    // Step 11.9.1: Set this's response to response - the filtered response
    // main fetch made (a CORS response shows only its exposed headers). The
    // state owns it now.
    response.applyFilter();
    state.setResponse(response);

    // Step 11.9.2: handle the in-band network error before reporting a
    // successful upload. The error steps dispatch upload errors themselves.
    if (state.isNetworkError()) {
        processor.handleNetworkError();
        return null;
    }

    // Steps 11.7-11.8: the request body is fully transmitted by now.
    if (upload_tracker) |tracker| {
        if (body) |b| _ = tracker.onChunk(b.len);
        // processRequestEndOfBody step 1: set the upload complete flag.
        state.upload_complete_flag = true;
        // Steps 2-5: progress, load and loadend at the upload object - but only
        // while the upload listener flag is set, which is what `fireComplete`
        // checks by having been given a sink at all.
        if (state.upload_listener_flag) tracker.fireComplete();
    } else {
        state.upload_complete_flag = true;
    }

    // Step 12, a synchronous request: processResponseConsumeBody appends the
    // whole body to the received bytes, and "handle response end-of-body" is
    // the only step that fires anything - readystatechange at done, load and
    // loadend (its step 6 skips progress for a sync request). The
    // headers-received and loading transitions, with their readystatechange
    // and progress events, belong to the asynchronous path alone; running a
    // sync request through them fired two readystatechange events and a
    // progress event that no browser fires.
    if (state.synchronous_flag) {
        if (response.body) |response_body| {
            const bytes = response_body.getBytes();
            if (bytes.len > 0) try state.received_bytes.appendSlice(state.allocator, bytes);
        }
        processor.processResponseEndOfBody();
        return null;
    }

    // Steps 11.9.3-11.9.9: move to headers received and read the length.
    if (!processor.processResponse()) return null;

    // Re-read the response rather than unwrapping the one from before
    // `processResponse`: that call fires `readystatechange`, and a listener is
    // free to call `abort()` or `open()`, either of which sets the response to
    // a network error - which here means NULL. `processResponse` returning true
    // already rules that out via the state check, so this is belt and braces
    // against a `.?` that would panic rather than fail a subtest.
    const response_now = state.response orelse return null;

    // Step 11.9.7: If this's response's body is null, run handle response
    // end-of-body and return. A 204/304 legitimately has no body.
    const response_body = response_now.body orelse {
        processor.processResponseEndOfBody();
        return null;
    };

    // Step 11.9.13: incrementally read the body - the caller's, as it
    // arrives, when it is still arriving.
    if (response_body.pipe) |pipe| return pipe;

    // A body that is all here: one chunk.
    const bytes = response_body.getBytes();
    if (bytes.len > 0) {
        try processor.processResponseBodyChunk(bytes);
    }

    // Step 11.9.11: processEndOfBody.
    processor.processResponseEndOfBody();
    return null;
}

/// Build `req` from the XHR state.
///
/// Spec: https://xhr.spec.whatwg.org/#the-send()-method step 6
pub fn createRequest(
    allocator: Allocator,
    state: *XMLHttpRequestState,
    body: ?[]const u8,
) !*InternalRequest {
    // URL: this's request URL. `InternalRequest.init` takes it - the earlier
    // code called a one-argument `init` that does not exist and then `addUrl`,
    // which would have left url_list[0] empty.
    const url = state.request_url orelse return error.InvalidStateError;
    const request = try InternalRequest.init(allocator, url);
    errdefer request.deinit();
    if (state.blob_url_captured) request.setCapturedBlobEntry(state.blob_url_entry);

    // method: this's request method.
    if (state.request_method) |method| {
        try request.setMethod(method);
    }

    // header list: this's author request headers.
    for (state.author_request_headers.iterator()) |header| {
        try request.header_list.append(header.name, header.value);
    }

    // unsafe-request flag: set.
    request.unsafe_request = true;

    // client: this's relevant settings object. "Populate request from
    // client" gives the request its origin (Fetch "fetch" step 13), resolves
    // the "client" referrer to its source - which main fetch step 9
    // determines the request's referrer from - and hands it the cookie jar.
    try fetch_mod.internal.populateRequestFromClient(request, state.client);

    // body: this's request body. Borrowed - `InternalRequest.deinit` frees only
    // the `.body` arm of the union, never `.bytes`.
    if (body) |b| {
        if (b.len > 0) request.body = .{ .bytes = b };
    }

    // mode: "cors".
    request.mode = .cors;

    // use-CORS-preflight flag: set if this's upload listener flag is set.
    request.use_cors_preflight = state.upload_listener_flag;

    // credentials mode: "include" if this's cross-origin credentials is true,
    // otherwise "same-origin".
    request.credentials_mode = if (state.cross_origin_credentials) .include else .same_origin;

    // Step 6: use-URL-credentials is set when the parsed request URL has
    // credentials. Fetch waits for a challenge before sending them.
    if (std.Uri.parse(url)) |uri| {
        request.use_url_credentials = (if (uri.user) |user| !user.isEmpty() else false) or
            (if (uri.password) |password| !password.isEmpty() else false);
    } else |_| {}

    // initiator type: "xmlhttprequest".
    request.initiator_type = .xmlhttprequest;

    return request;
}

// =============================================================================
// Tests
// =============================================================================

test "createRequest - mirrors send() step 6" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    state.request_method = try allocator.dupe(u8, "POST");
    state.request_url = try allocator.dupe(u8, "http://example.com/api");
    try state.author_request_headers.append("X-Test", "1");
    state.cross_origin_credentials = true;
    state.upload_listener_flag = true;

    const request = try createRequest(allocator, &state, "payload");
    defer request.deinit();

    try std.testing.expectEqualStrings("POST", request.method);
    try std.testing.expectEqualStrings("http://example.com/api", request.getUrl());
    try std.testing.expect(request.unsafe_request);
    try std.testing.expectEqual(fetch_mod.internal.RequestMode.cors, request.mode);
    try std.testing.expect(request.use_cors_preflight);
    try std.testing.expectEqual(fetch_mod.internal.CredentialsMode.include, request.credentials_mode);
    try std.testing.expectEqualStrings("payload", request.body.?.bytes);
    try std.testing.expectEqualStrings("1", request.header_list.getFirstValue("x-test").?);
}

test "createRequest - same-origin credentials by default, and no body arm for an empty body" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    state.request_method = try allocator.dupe(u8, "GET");
    state.request_url = try allocator.dupe(u8, "http://example.com/");

    const request = try createRequest(allocator, &state, "");
    defer request.deinit();

    try std.testing.expectEqual(fetch_mod.internal.CredentialsMode.same_origin, request.credentials_mode);
    try std.testing.expect(!request.use_cors_preflight);
    try std.testing.expect(request.body == null);
}

fn testRoute(_: *anyopaque, _: *const InternalRequest) ?*fetch_mod.internal.document_resources.Entry {
    return null;
}
fn testConsume(_: *anyopaque, _: *const InternalRequest, _: bool) ?*fetch_mod.internal.document_resources.Entry {
    return null;
}

test "createRequest - the request reaches its Window client's document's preloads (Fetch step 11, GH #395)" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    state.request_method = try allocator.dupe(u8, "GET");
    state.request_url = try allocator.dupe(u8, "http://example.com/preload/resources/dummy.xml");
    var document: u8 = 0;
    try state.setClient(.{ .origin = "http://example.com", .document_resources = .{ .context = &document, .consume = &testConsume, .register = &testRoute } });

    const request = try createRequest(allocator, &state, null);
    defer request.deinit();

    // "client: this's relevant settings object": a Window's, whose document's
    // map of preloaded resources Fetch step 11 consumes a preload from.
    const route = request.document_resources orelse return error.TestExpectedRoute;
    try std.testing.expect(route.context == @as(*anyopaque, &document));
}

test "createRequest - no request URL is an InvalidStateError, not a crash" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    try std.testing.expectError(error.InvalidStateError, createRequest(allocator, &state, null));
}
