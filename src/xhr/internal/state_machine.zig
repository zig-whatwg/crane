//! XMLHttpRequest State Machine
//!
//! WHATWG XHR Standard: https://xhr.spec.whatwg.org/#states
//!
//! The XMLHttpRequest object has an associated state, which is one of:
//! - UNSENT (0)
//! - OPENED (1)
//! - HEADERS_RECEIVED (2)
//! - LOADING (3)
//! - DONE (4)

const std = @import("std");
const Allocator = std.mem.Allocator;

// Fetch Standard types for spec compliance
// Using the fetch module (wired in build.zig)
const fetch = @import("fetch");
const InternalResponse = fetch.internal.InternalResponse;
const HeaderList = fetch.internal.HeaderList;
const FetchController = fetch.internal.FetchController;
const networkError = fetch.internal.networkError;

// MIME types for response handling
const mimesniff = @import("mimesniff");
const MimeType = mimesniff.MimeType;

// The seam through which the algorithms reach JavaScript.
const event_support = @import("event_support.zig");
const EventSink = event_support.EventSink;

/// XMLHttpRequest ready states
///
/// Spec: https://xhr.spec.whatwg.org/#states
pub const ReadyState = enum(u16) {
    UNSENT = 0,
    OPENED = 1,
    HEADERS_RECEIVED = 2,
    LOADING = 3,
    DONE = 4,
};

/// Response type enum
///
/// Spec: https://xhr.spec.whatwg.org/#dom-xmlhttprequest-responsetype
pub const ResponseType = enum {
    empty, // "" - text or document based on MIME
    text, // "text" - text string
    arraybuffer, // "arraybuffer" - ArrayBuffer
    blob, // "blob" - Blob
    document, // "document" - Document
    json, // "json" - parsed JSON

    /// Convert from string value (as used in WebIDL)
    pub fn fromString(s: []const u8) ?ResponseType {
        if (s.len == 0) return .empty;
        if (std.mem.eql(u8, s, "text")) return .text;
        if (std.mem.eql(u8, s, "arraybuffer")) return .arraybuffer;
        if (std.mem.eql(u8, s, "blob")) return .blob;
        if (std.mem.eql(u8, s, "document")) return .document;
        if (std.mem.eql(u8, s, "json")) return .json;
        return null;
    }

    /// Convert to string value (as used in WebIDL)
    pub fn toString(self: ResponseType) []const u8 {
        return switch (self) {
            .empty => "",
            .text => "text",
            .arraybuffer => "arraybuffer",
            .blob => "blob",
            .document => "document",
            .json => "json",
        };
    }
};

/// Response object state (for caching parsed response)
///
/// Spec: "response object" - An object, failure, or null
pub const ResponseObject = union(enum) {
    null_value,
    failure,
    text: []const u8,
    array_buffer: []const u8,
    blob: []const u8, // Blob data (type stored separately)
    json: []const u8, // Parsed JSON string (actual parsing is JS-side)
    // document: *Document, // TODO: When DOM is implemented
};

/// XMLHttpRequest internal state
///
/// Spec: https://xhr.spec.whatwg.org/#xmlhttprequest
///
/// Each XMLHttpRequest object has the following associated state:
pub const XMLHttpRequestState = struct {
    // =========================================================================
    // Ready state
    // =========================================================================

    /// Ready state (UNSENT, OPENED, HEADERS_RECEIVED, LOADING, DONE)
    /// Spec: "state" - one of unsent, opened, headers received, loading, done
    ready_state: ReadyState,

    // =========================================================================
    // Flags
    // =========================================================================

    /// Send flag - set when send() has been invoked
    /// Spec: "send() flag"
    send_flag: bool,

    /// Upload complete flag
    /// Spec: "upload complete flag"
    upload_complete_flag: bool,

    /// Upload listener flag - true if upload has event listeners
    /// Spec: "upload listener flag"
    upload_listener_flag: bool,

    /// Timed out flag - set when request times out
    /// Spec: "timed out flag"
    timed_out_flag: bool,

    /// Synchronous flag - true for synchronous requests
    /// Spec: "synchronous flag"
    synchronous_flag: bool,

    // =========================================================================
    // Request state
    // =========================================================================

    /// Request method (GET, POST, etc.)
    /// Spec: "request method"
    request_method: ?[]const u8,

    /// Request URL (parsed)
    /// Spec: "request URL"
    request_url: ?[]const u8,

    /// The blob entry in open()'s parsed URL, retained independently of the
    /// store mapping. A known missing entry must not resolve again at send().
    blob_url_entry: ?*fetch.internal.request.CapturedBlobEntry = null,
    blob_url_captured: bool = false,

    /// Author request headers (using Fetch's HeaderList for spec compliance)
    /// Spec: "author request headers" - A header list
    author_request_headers: HeaderList,

    /// Request body
    /// Spec: "request body" - initially null
    request_body: ?[]const u8,

    // =========================================================================
    // Response state
    // =========================================================================

    /// Response (from Fetch)
    /// Spec: "response" - A response, initially a network error
    response: ?*InternalResponse,

    /// Received bytes (accumulated response body)
    /// Spec: "received bytes" - A byte sequence, initially empty
    received_bytes: std.ArrayListUnmanaged(u8),

    /// Response object (cached parsed response)
    /// Spec: "response object" - An object, failure, or null
    response_object: ResponseObject,

    /// Fetch controller
    /// Spec: "fetch controller" - A fetch controller, initially a new fetch controller
    fetch_controller: ?*FetchController,

    /// Override MIME type
    /// Spec: "override MIME type" - A MIME type or null
    override_mime_type: ?MimeType,

    // =========================================================================
    // Configuration
    // =========================================================================

    /// Timeout in milliseconds (0 = no timeout)
    /// Spec: "timeout" - An unsigned integer, initially 0
    timeout: u32,

    /// Cross-origin credentials flag (CORS)
    /// Spec: "cross-origin credentials" - A boolean, initially false
    cross_origin_credentials: bool,

    /// Response type
    /// Spec: "response type" - One of the empty string, "arraybuffer", etc.
    response_type: ResponseType,

    // =========================================================================
    // Internal
    // =========================================================================

    /// Allocator for memory management
    allocator: Allocator,

    /// The XHR object's "API base URL", used by open() to resolve a relative
    /// URL. Borrowed, never owned - the impl owns the string and keeps it alive
    /// for the duration of the open() call.
    ///
    /// Spec: https://xhr.spec.whatwg.org/#the-open()-method step 6 -
    /// "parsing url with this's relevant settings object's API base URL".
    base_url: ?[]const u8,

    /// How the algorithms fire events. Null in unit tests; installed by
    /// `src/webidl/impls/XMLHttpRequest.zig` when there is a JS object to fire
    /// at. See `event_support.EventSink`.
    event_sink: ?EventSink,

    /// This XHR's relevant settings object as send()'s request's client,
    /// recorded when send() runs: what "populate request from client"
    /// applies once the request exists. Its strings are owned copies, and so
    /// is its policy container (a clone, allocated); every other field is
    /// the client's, borrowed (`setClient`).
    client: fetch.internal.RequestClient,

    /// A blocking send's fetch: its agent's own fetch observer slot
    /// (fetch.algorithms.AgentFetches.observer, BORROWED for the fetch) -
    /// a worker's, whose DevTools hear of a synchronous request and whose
    /// page's sessions may hold it (lane cdp2 F3c2b). Set by the WebIDL impl
    /// as send() blocks; null asks the Browser's observer alone.
    agent_observer: ?*const ?fetch.network.observer.Observer = null,

    /// Initialize state
    ///
    /// Spec: Constructor steps set initial values
    pub fn init(allocator: Allocator) XMLHttpRequestState {
        return .{
            // Ready state
            .ready_state = .UNSENT,

            // Flags (all initially unset)
            .send_flag = false,
            .upload_complete_flag = false,
            .upload_listener_flag = false,
            .timed_out_flag = false,
            .synchronous_flag = false,

            // Request state
            .request_method = null,
            .request_url = null,
            .author_request_headers = HeaderList.init(allocator),
            .request_body = null,

            // Response state (response is initially a network error per spec)
            .response = null, // Will be set to network error on first access if needed
            .received_bytes = .empty,
            .response_object = .null_value,
            .fetch_controller = null,
            .override_mime_type = null,

            // Configuration
            .timeout = 0,
            .cross_origin_credentials = false,
            .response_type = .empty,

            // Internal
            .allocator = allocator,
            .base_url = null,
            .event_sink = null,
            .client = .{},
        };
    }

    /// The client's fields `setClient` keeps its own copy of: its strings,
    /// which a RequestClient lends only for the call that applies it, and
    /// its policy container, which may be gone by the time the request is
    /// made. Every other field is taken as the client has it.
    const owned_client_fields = [_][]const u8{ "origin", "referrer_source", "top_level_site", "storage_key", "top_level_creation_url", "policy_container" };

    comptime {
        // A string RequestClient gains is lent for the call: setClient must
        // copy it, or the whole-client copy would keep a borrowed slice.
        for (std.meta.fields(fetch.internal.RequestClient)) |field| {
            const T = switch (@typeInfo(field.type)) {
                .optional => |o| o.child,
                else => field.type,
            };
            const is_slice = switch (@typeInfo(T)) {
                .pointer => |p| p.size == .slice,
                else => false,
            };
            if (!is_slice) continue;
            for (owned_client_fields) |name| {
                if (std.mem.eql(u8, name, field.name)) break;
            } else @compileError("XMLHttpRequestState.setClient: RequestClient." ++ field.name ++ " is a slice the client lends only for the call: copy it in setClient and free it in freeClient");
        }
    }

    /// Record `client` (see `client`): the whole client, so that no field
    /// is dropped - a field-by-field copy here dropped every field added to
    /// RequestClient after it was written: the document's map of preloaded
    /// resources (Fetch step 11, GH #395: an XHR never consumed a preload),
    /// the cross-site ancestor bit and the SRI and COEP violation reporters -
    /// with its own copies of `owned_client_fields`. The borrowed routes are
    /// read only while send() makes its request, right after this call: the
    /// document's preloads at the fetch's start, as fetch()'s are.
    pub fn setClient(self: *XMLHttpRequestState, client: fetch.internal.RequestClient) !void {
        const origin: ?[]const u8 = if (client.origin) |o| try self.allocator.dupe(u8, o) else null;
        errdefer if (origin) |o| self.allocator.free(o);
        const referrer_source: ?[]const u8 = if (client.referrer_source) |r| try self.allocator.dupe(u8, r) else null;
        errdefer if (referrer_source) |r| self.allocator.free(r);
        const top_level_site = if (client.top_level_site) |site| try self.allocator.dupe(u8, site) else null;
        errdefer if (top_level_site) |site| self.allocator.free(site);
        // What a blob: request obtains its blob for (scheme fetch "blob"):
        // the client's storage key, and its creation URL if it is a
        // top-level Window - copies, as the request may outlive them.
        const storage_key = if (client.storage_key) |key| try self.allocator.dupe(u8, key) else null;
        errdefer if (storage_key) |key| self.allocator.free(key);
        const top_level_creation_url = if (client.top_level_creation_url) |url| try self.allocator.dupe(u8, url) else null;
        errdefer if (top_level_creation_url) |url| self.allocator.free(url);
        // The policy container is the settings object's, which may be gone by
        // the time the request is made: keep a clone.
        const policy_container: ?*fetch.internal.PolicyContainer = if (client.policy_container) |container| blk: {
            const copy = try self.allocator.create(fetch.internal.PolicyContainer);
            errdefer self.allocator.destroy(copy);
            copy.* = try container.clone(self.allocator);
            break :blk copy;
        } else null;
        self.freeClient();
        // Every other field as the client has it: borrowed with the client's
        // lifetime (the cookie jar, the Browser's blob URL store and network,
        // the CSP, timing, SRI and COEP reporters, the service worker and
        // document routes) or a value (Mixed Content 4.3's answer, the
        // cross-site ancestor bit).
        var copy = client;
        copy.origin = origin;
        copy.referrer_source = referrer_source;
        copy.top_level_site = top_level_site;
        copy.storage_key = storage_key;
        copy.top_level_creation_url = top_level_creation_url;
        copy.policy_container = policy_container;
        self.client = copy;
    }

    pub fn clearCapturedBlob(self: *XMLHttpRequestState) void {
        if (self.blob_url_entry) |entry| entry.release();
        self.blob_url_entry = null;
        self.blob_url_captured = false;
    }

    fn freeClient(self: *XMLHttpRequestState) void {
        if (self.client.top_level_site) |site| self.allocator.free(site);
        if (self.client.storage_key) |key| self.allocator.free(key);
        if (self.client.top_level_creation_url) |url| self.allocator.free(url);
        if (self.client.origin) |o| self.allocator.free(o);
        if (self.client.referrer_source) |r| self.allocator.free(r);
        if (self.client.policy_container) |container| {
            const owned: *fetch.internal.PolicyContainer = @constCast(container);
            owned.deinit();
            self.allocator.destroy(owned);
        }
        self.client = .{};
    }

    /// Clean up state
    pub fn deinit(self: *XMLHttpRequestState) void {
        self.freeClient();
        self.clearCapturedBlob();
        // Free request state
        if (self.request_method) |m| self.allocator.free(m);
        if (self.request_url) |u| self.allocator.free(u);
        if (self.request_body) |b| self.allocator.free(b);

        // Free author request headers (using Fetch's HeaderList)
        self.author_request_headers.deinit();

        // Free response
        if (self.response) |r| r.deinit();

        // Free received bytes
        self.received_bytes.deinit(self.allocator);

        // Free response object data if allocated
        switch (self.response_object) {
            .text => |t| self.allocator.free(t),
            .array_buffer => |a| self.allocator.free(a),
            .blob => |b| self.allocator.free(b),
            .json => |j| self.allocator.free(j),
            else => {},
        }

        // Free fetch controller
        if (self.fetch_controller) |fc| fc.deinit();

        // Free override MIME type
        if (self.override_mime_type) |*m| m.deinit();
    }

    /// Change ready state
    ///
    /// Spec: When the ready state changes, fire readystatechange event
    /// Note: Event firing is handled by caller (requires access to XHR instance)
    pub fn changeState(self: *XMLHttpRequestState, new_state: ReadyState) void {
        if (self.ready_state != new_state) {
            self.ready_state = new_state;
            // Event firing handled by caller
        }
    }

    /// Reset state (called by open())
    ///
    /// Spec: Step 11 of open() - "Set variables associated with the object"
    pub fn reset(self: *XMLHttpRequestState) void {
        self.clearCapturedBlob();
        // Clear request state
        if (self.request_method) |m| {
            self.allocator.free(m);
            self.request_method = null;
        }
        if (self.request_url) |u| {
            self.allocator.free(u);
            self.request_url = null;
        }
        if (self.request_body) |b| {
            self.allocator.free(b);
            self.request_body = null;
        }

        // Empty author request headers
        // Spec: "Empty this's author request headers"
        self.author_request_headers.deinit();
        self.author_request_headers = HeaderList.init(self.allocator);

        // Set response to network error
        // Spec: "Set this's response to a network error"
        if (self.response) |r| r.deinit();
        self.response = null; // Will be set to network error on access

        // Clear received bytes
        // Spec: "Set this's received bytes to the empty byte sequence"
        self.received_bytes.clearRetainingCapacity();

        // Set response object to null
        // Spec: "Set this's response object to null"
        switch (self.response_object) {
            .text => |t| self.allocator.free(t),
            .array_buffer => |a| self.allocator.free(a),
            .blob => |b| self.allocator.free(b),
            .json => |j| self.allocator.free(j),
            else => {},
        }
        self.response_object = .null_value;

        // Reset flags
        // Spec: "Unset this's send() flag"
        self.send_flag = false;
        // Spec: "Unset this's upload listener flag"
        self.upload_listener_flag = false;
        // Note: upload complete flag, timed out flag are reset on send()
        self.upload_complete_flag = false;
        self.timed_out_flag = false;

        // Note: override_mime_type is NOT reset per spec:
        // "Override MIME type is not overridden here as the overrideMimeType()
        // method can be invoked before the open() method."
    }

    /// Get the response, creating a network error if null
    ///
    /// Per spec, response is "initially a network error"
    pub fn getResponse(self: *XMLHttpRequestState) !*InternalResponse {
        if (self.response) |r| {
            return r;
        }
        // Create network error on first access
        const err_response = try networkError(self.allocator);
        self.response = err_response;
        return err_response;
    }

    /// Check if response is a network error
    pub fn isNetworkError(self: *const XMLHttpRequestState) bool {
        if (self.response) |r| {
            return r.response_type == .@"error";
        }
        return true; // null response is treated as network error
    }

    /// Request error steps, step 3: "Set xhr's response to a network error."
    ///
    /// Spec: https://xhr.spec.whatwg.org/#request-error-steps
    ///
    /// There is no separate "error flag" in the XHR Standard - it was removed,
    /// and an earlier version of this module carried one anyway, which is why
    /// `response.zig` referenced a field that did not exist. Every "did this
    /// fail?" question is answered by the response itself: `isNetworkError()`
    /// for the transport, `response_object == .failure` for a conversion that
    /// threw. A null response reads back as a network error, so clearing it is
    /// all this step needs.
    pub fn setResponseToNetworkError(self: *XMLHttpRequestState) void {
        if (self.response) |r| r.deinit();
        self.response = null;
    }

    /// Take ownership of a response produced by the fetch algorithm.
    ///
    /// Spec: https://xhr.spec.whatwg.org/#handle-response - "Set xhr's response
    /// to response."
    pub fn setResponse(self: *XMLHttpRequestState, new_response: *InternalResponse) void {
        if (self.response) |r| {
            if (r == new_response) return;
            r.deinit();
        }
        self.response = new_response;
    }
};

test "State - initialization" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    try std.testing.expectEqual(ReadyState.UNSENT, state.ready_state);
    try std.testing.expect(!state.send_flag);
    try std.testing.expect(!state.synchronous_flag);
    try std.testing.expectEqual(@as(u32, 0), state.timeout);
    try std.testing.expect(!state.cross_origin_credentials);
    try std.testing.expectEqual(ResponseType.empty, state.response_type);
}

test "State - change state" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    state.changeState(.OPENED);
    try std.testing.expectEqual(ReadyState.OPENED, state.ready_state);

    state.changeState(.HEADERS_RECEIVED);
    try std.testing.expectEqual(ReadyState.HEADERS_RECEIVED, state.ready_state);

    state.changeState(.LOADING);
    try std.testing.expectEqual(ReadyState.LOADING, state.ready_state);

    state.changeState(.DONE);
    try std.testing.expectEqual(ReadyState.DONE, state.ready_state);
}

test "State - reset" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    // Set some state
    state.request_method = try allocator.dupe(u8, "POST");
    state.request_url = try allocator.dupe(u8, "http://example.com");
    state.send_flag = true;
    state.timed_out_flag = true;

    // Reset
    state.reset();

    // Verify cleared
    try std.testing.expect(state.request_method == null);
    try std.testing.expect(state.request_url == null);
    try std.testing.expect(!state.send_flag);
    try std.testing.expect(!state.timed_out_flag);
}

test "State - author request headers" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    // Add headers using Fetch's HeaderList
    try state.author_request_headers.append("Content-Type", "application/json");
    try state.author_request_headers.append("Accept", "application/json");

    try std.testing.expect(state.author_request_headers.contains("Content-Type"));
    try std.testing.expect(state.author_request_headers.contains("Accept"));
    try std.testing.expectEqual(@as(usize, 2), state.author_request_headers.len());

    // Reset should clear headers
    state.reset();
    try std.testing.expect(!state.author_request_headers.contains("Content-Type"));
    try std.testing.expectEqual(@as(usize, 0), state.author_request_headers.len());
}

test "State - response type conversion" {
    try std.testing.expectEqual(ResponseType.empty, ResponseType.fromString("").?);
    try std.testing.expectEqual(ResponseType.text, ResponseType.fromString("text").?);
    try std.testing.expectEqual(ResponseType.arraybuffer, ResponseType.fromString("arraybuffer").?);
    try std.testing.expectEqual(ResponseType.blob, ResponseType.fromString("blob").?);
    try std.testing.expectEqual(ResponseType.document, ResponseType.fromString("document").?);
    try std.testing.expectEqual(ResponseType.json, ResponseType.fromString("json").?);
    try std.testing.expect(ResponseType.fromString("invalid") == null);

    try std.testing.expectEqualStrings("", ResponseType.empty.toString());
    try std.testing.expectEqualStrings("text", ResponseType.text.toString());
    try std.testing.expectEqualStrings("arraybuffer", ResponseType.arraybuffer.toString());
}

test "State - isNetworkError" {
    const allocator = std.testing.allocator;

    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    // Initially null response is treated as network error
    try std.testing.expect(state.isNetworkError());

    // getResponse creates a network error
    _ = try state.getResponse();
    try std.testing.expect(state.isNetworkError());
}

test "State - setClient keeps its own clone of the client's policy container" {
    const allocator = std.testing.allocator;
    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();

    var container = try fetch.internal.PolicyContainer.fromResponse(allocator, "no-referrer");
    defer container.deinit();
    try state.setClient(.{ .origin = "https://example.com", .policy_container = &container });
    // A clone: a later change to the client's does not reach it.
    container.referrer_policy = .unsafe_url;
    try std.testing.expect(state.client.policy_container.? != &container);
    try std.testing.expectEqual(fetch.internal.ReferrerPolicy.no_referrer, state.client.policy_container.?.referrer_policy);

    // A second send() replaces it - the first clone is freed, not leaked -
    // and a client with none leaves none.
    try state.setClient(.{ .policy_container = &container });
    try std.testing.expectEqual(fetch.internal.ReferrerPolicy.unsafe_url, state.client.policy_container.?.referrer_policy);
    try state.setClient(.{});
    try std.testing.expect(state.client.policy_container == null);
}

fn testReport(_: *anyopaque, _: *const fetch.internal.CspViolation) void {}

fn testRoute(_: *anyopaque, _: *const fetch.internal.InternalRequest) ?*fetch.internal.document_resources.Entry {
    return null;
}
fn testConsume(_: *anyopaque, _: *const fetch.internal.InternalRequest, _: bool) ?*fetch.internal.document_resources.Entry {
    return null;
}
fn testIntegrityReport(_: *anyopaque, _: *const fetch.internal.request.IntegrityViolation) void {}
fn testCoepReport(_: *anyopaque, _: *const fetch.internal.request.CoepViolation) void {}

test "State - setClient keeps every field of the client it does not copy: the document's preloads, the cross-site ancestor bit and the SRI and COEP reporters (GH #395)" {
    const allocator = std.testing.allocator;
    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();
    var document: u8 = 0;
    var global: u8 = 0;
    try state.setClient(.{
        .has_cross_site_ancestor = true,
        .document_resources = .{ .context = &document, .consume = &testConsume, .register = &testRoute },
        .integrity_violation_reporter = .{ .context = &global, .report = &testIntegrityReport },
        .coep_violation_reporter = .{ .context = &global, .report = &testCoepReport },
    });
    // Fetch step 11 reaches the client's document's map of preloaded
    // resources through it: an XHR that follows a link rel=preload of its
    // key is answered by the preload (preload/preload-xhr.html).
    const route = state.client.document_resources orelse return error.TestExpectedRoute;
    try std.testing.expect(route.context == @as(*anyopaque, &document));
    try std.testing.expect(state.client.has_cross_site_ancestor);
    const integrity = state.client.integrity_violation_reporter orelse return error.TestExpectedIntegrityReporter;
    try std.testing.expect(integrity.context == @as(*anyopaque, &global));
    const coep = state.client.coep_violation_reporter orelse return error.TestExpectedCoepReporter;
    try std.testing.expect(coep.context == @as(*anyopaque, &global));
    // A client with none leaves none.
    try state.setClient(.{});
    try std.testing.expect(state.client.document_resources == null);
    try std.testing.expect(!state.client.has_cross_site_ancestor);
    try std.testing.expect(state.client.integrity_violation_reporter == null);
    try std.testing.expect(state.client.coep_violation_reporter == null);
}

test "State - setClient keeps the client's CSP violation reporter" {
    const allocator = std.testing.allocator;
    var state = XMLHttpRequestState.init(allocator);
    defer state.deinit();
    var global: u8 = 0;
    try state.setClient(.{ .csp_violation_reporter = .{ .context = &global, .report = &testReport } });
    try std.testing.expect(state.client.csp_violation_reporter.?.context == @as(*anyopaque, &global));
    try state.setClient(.{});
    try std.testing.expect(state.client.csp_violation_reporter == null);
}
