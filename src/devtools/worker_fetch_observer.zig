//! The Network events of a worker's own requests (lane cdpworker1 batch
//! F3c1, GH #87), made on the worker's thread for the worker's sessions with
//! Network enabled. Each worker target is its own Network client in Chrome:
//! its requests report on its session, and the page's sessions get none of
//! them - except a dedicated worker's two ExtraInfo events, which Chrome
//! attributes to the worker's page under the same requestId. Chrome for
//! Testing 157.0.8103.78, raw-CDP probe tmp/probes/cdpworker1/probe4.mjs ->
//! result-chrome-4.txt:
//! - requestWillBeSent has no frameId, loaderId "", the worker script's URL
//!   as documentURL and the request's type ("Fetch" for fetch());
//!   responseReceived, dataReceived, loadingFinished and loadingFailed follow
//!   under its requestId;
//! - a dedicated worker's requestWillBeSentExtraInfo and
//!   responseReceivedExtraInfo go to its page's sessions, a service worker's
//!   to its own, and a shared worker's request has none;
//! - a request still in flight when its worker ends reports nothing more.
//!
//! The relay installs this observer on its worker agent's fetches
//! (AgentFetches.observer) as it opens, on the worker's thread, and clears it
//! at the worker's end before anything of the relay goes (WorkerRelay
//! `ending`). Every hook runs on the worker's thread with the relay as its
//! context: the Browser's observer, whose hooks run on the Browser's thread,
//! is never asked there (NetworkContext.observerHere, GH #114). The events
//! are built as a page's are (network_events.zig). A dedicated worker's
//! ExtraInfo goes to its page through its owner's loop: a task carrying only
//! owned bytes and ids, which finds the page's sessions when it runs on the
//! Browser's thread, or is dropped (`PageExtraInfo`).
//!
//! Request ids: "<n>.<counter>" as Chrome prints them, `n` the relay's
//! 100000 + id - never a page's (fetch_observer prints a page request's with
//! the Browser's token mod 100000).

const std = @import("std");
const Allocator = std.mem.Allocator;
const fetch = @import("fetch");
const protocol = @import("protocol/root.zig");
const json_rpc = @import("json_rpc.zig");
const events = @import("network_events.zig");
const fetch_observer = @import("fetch_observer.zig");
const WorkerRelay = @import("worker_relay.zig").WorkerRelay;
const WorkerSession = @import("worker_session.zig").WorkerSession;
const TombstoneGuard = @import("infra").tombstones.TombstoneGuard;

const observer = fetch.network.observer;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const N = protocol.Network;

/// What the relay keeps of one request in flight, on the worker's thread.
const Info = struct {
    /// A redirect's response, from redirect_received to the next hop's
    /// will_send_request. OWNED.
    redirect: ?events.Head = null,
    redirect_extra_info: bool = false,
    /// The current hop's response came over the network (its ExtraInfo
    /// went).
    extra_info: bool = false,
    /// responseReceived went; bytes before it are announced with it.
    response_seen: bool = false,
    pending_data: u64 = 0,

    fn deinit(self: *Info, allocator: Allocator) void {
        if (self.redirect) |*r| r.deinit(allocator);
        self.redirect = null;
    }
};

/// The relay's requests in flight (WorkerRelay.net), on the worker's thread.
pub const State = struct {
    next_request: u64 = 1,
    requests: std.AutoHashMapUnmanaged(u64, Info) = .empty,
    /// Its tombstones, bounded (infra.tombstones; tools/lint_tombstones.zig).
    requests_guard: TombstoneGuard = .{},

    pub fn deinit(self: *State, allocator: Allocator) void {
        var it = self.requests.valueIterator();
        while (it.next()) |info| info.deinit(allocator);
        self.requests.deinit(allocator);
        self.* = .{};
    }
};

/// The worker agent's observer for `relay` (AgentFetches.observer).
/// Interception is batch F3c2's.
pub fn observerFor(relay: *WorkerRelay) observer.Observer {
    return .{
        .context = relay,
        .will_send_request = willSendRequest,
        .redirect_received = redirectReceived,
        .served_from_cache = servedFromCache,
        .request_sent = requestSent,
        .response_head_received = responseHeadReceived,
        .response_received = responseReceived,
        .data_received = dataReceived,
        .loading_finished = loadingFinished,
        .loading_failed = loadingFailed,
        .bypass_cache = bypassCache,
    };
}

fn relayOf(context: *anyopaque) *WorkerRelay {
    return @ptrCast(@alignCast(context));
}

fn idPrefix(relay: *const WorkerRelay) u64 {
    return 100000 + relay.id;
}

/// The Network.RequestId text of the worker's request `id`.
pub fn requestIdText(relay: *const WorkerRelay, id: u64, buffer: *[48]u8) []const u8 {
    return std.fmt.bufPrint(buffer, "{d}.{d}", .{ idPrefix(relay), id }) catch "";
}

/// The request id `text` names, if `requestIdText` could have printed it for
/// `relay`.
pub fn parseRequestId(relay: *const WorkerRelay, text: []const u8) ?u64 {
    const dot = std.mem.indexOfScalar(u8, text, '.') orelse return null;
    const prefix = std.fmt.parseInt(u64, text[0..dot], 10) catch return null;
    if (prefix != idPrefix(relay)) return null;
    return std.fmt.parseInt(u64, text[dot + 1 ..], 10) catch null;
}

/// The relay's sessions with Network enabled.
fn sessionsOn(relay: *WorkerRelay, out: []*WorkerSession) []*WorkerSession {
    var n: usize = 0;
    for (relay.sessions.items) |s| {
        if (!s.network.enabled) continue;
        if (n == out.len) break;
        out[n] = s;
        n += 1;
    }
    return out[0..n];
}

fn endRequest(relay: *WorkerRelay, id: u64) void {
    const state = &relay.net;
    var removed = state.requests.fetchRemove(id) orelse return;
    state.requests_guard.noteRemoval(&state.requests);
    removed.value.deinit(relay.allocator);
}

fn willSendRequest(context: *anyopaque, request: *const InternalRequest) u64 {
    const relay = relayOf(context);
    const state = &relay.net;
    const id = if (request.request_id != 0) request.request_id else blk: {
        const n = state.next_request;
        state.next_request += 1;
        break :blk n;
    };
    state.requests_guard.beforeInsert(&state.requests);
    const entry = state.requests.getOrPut(relay.allocator, id) catch return id;
    if (!entry.found_existing) entry.value_ptr.* = .{};
    const info = entry.value_ptr;
    // A redirect's next hop: its response goes with this event.
    var redirect = info.redirect;
    info.redirect = null;
    defer if (redirect) |*r| r.deinit(relay.allocator);
    const redirect_extra_info = info.redirect_extra_info;
    info.redirect_extra_info = false;
    info.extra_info = false;
    info.response_seen = false;
    info.pending_data = 0;

    var buffer: [16]*WorkerSession = undefined;
    const list = sessionsOn(relay, &buffer);
    if (list.len == 0) return id;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const post_bytes = events.postBytesOf(request);
    var id_buffer: [48]u8 = undefined;
    const request_id = requestIdText(relay, id, &id_buffer);
    for (list) |s| {
        // The session keeps the request's record for getRequestPostData
        // and its body to come.
        if (s.network.resources) |*res| res.requestWillBeSent(id, 0, post_bytes) catch {};
        const n_request = events.requestOf(arena, request, s.network.max_post_data_size) catch continue;
        // No frameId, loaderId "", the worker script's URL as documentURL
        // (result-chrome-4.txt).
        s.emit(N.requestWillBeSent, .{
            .requestId = request_id,
            .loaderId = "",
            .documentURL = relay.script_url,
            .request = n_request,
            .timestamp = events.monotonicSeconds(),
            .wallTime = events.wallSeconds(),
            .initiator = .{ .type = .script },
            .redirectHasExtraInfo = redirect_extra_info,
            .redirectResponse = if (redirect) |*r| r.toResponse(0) else null,
            .type = events.resourceTypeOf(request),
            .hasUserGesture = request.user_activation,
        });
    }
    return id;
}

fn redirectReceived(context: *anyopaque, request: *const InternalRequest, response: *const InternalResponse) void {
    const relay = relayOf(context);
    const info = relay.net.requests.getPtr(request.request_id) orelse return;
    const head = events.Head.of(relay.allocator, response) catch return;
    if (info.redirect) |*old| old.deinit(relay.allocator);
    info.redirect = head;
    info.redirect_extra_info = info.extra_info;
}

fn servedFromCache(context: *anyopaque, request: *const InternalRequest) void {
    const relay = relayOf(context);
    var buffer: [16]*WorkerSession = undefined;
    var id_buffer: [48]u8 = undefined;
    for (sessionsOn(relay, &buffer)) |s| {
        s.emit(N.requestServedFromCache, .{ .requestId = requestIdText(relay, request.request_id, &id_buffer) });
    }
}

/// Network.requestWillBeSentExtraInfo: the headers as they went over the
/// network (fetch_observer's requestSent, the same event).
fn requestSent(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest) void {
    const relay = relayOf(context);
    if (relay.kind == .shared) return;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var headers: std.json.ObjectMap = .empty;
    for (network_request.headers) |h| events.putHeader(arena, &headers, h.name, h.value) catch return;
    if (events.headerOf(&headers, "host") == null) if (events.hostOf(network_request.url)) |host| events.putHeader(arena, &headers, "Host", host) catch return;
    events.sortHeaders(&headers);
    var id_buffer: [48]u8 = undefined;
    extraInfo(relay, request, N.requestWillBeSentExtraInfo, .{
        .requestId = requestIdText(relay, request.request_id, &id_buffer),
        .associatedCookies = &.{},
        .headers = .{ .object = headers },
        .connectTiming = .{ .requestTime = events.monotonicSeconds() },
    });
}

/// Network.responseReceivedExtraInfo: the network's head as it came.
fn responseHeadReceived(context: *anyopaque, request: *const InternalRequest, network_response: *const fetch.network.NetworkResponse) void {
    const relay = relayOf(context);
    if (relay.kind == .shared) return;
    if (relay.net.requests.getPtr(request.request_id)) |info| info.extra_info = true;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var headers: std.json.ObjectMap = .empty;
    for (network_response.headers) |h| events.putHeader(arena, &headers, h.name, h.value) catch return;
    events.sortHeaders(&headers);
    var id_buffer: [48]u8 = undefined;
    extraInfo(relay, request, N.responseReceivedExtraInfo, .{
        .requestId = requestIdText(relay, request.request_id, &id_buffer),
        .blockedCookies = &.{},
        .headers = .{ .object = headers },
        .resourceIPAddressSpace = events.addressSpaceOf(network_response.remote_ip),
        .statusCode = network_response.status,
    });
}

/// An ExtraInfo event where Chrome sends it: a service worker's own
/// sessions; a dedicated worker's page (`PageExtraInfo`).
fn extraInfo(relay: *WorkerRelay, request: *const InternalRequest, comptime E: type, params: E.Params) void {
    switch (relay.kind) {
        .shared => {},
        .service => {
            var buffer: [16]*WorkerSession = undefined;
            for (sessionsOn(relay, &buffer)) |s| s.emit(E, params);
        },
        .dedicated => PageExtraInfo.post(relay, request, E.method, json_rpc.encodeParams(relay.allocator, E, params) catch return),
    }
}

fn responseReceived(context: *anyopaque, request: *const InternalRequest, response: *const InternalResponse) void {
    const relay = relayOf(context);
    const info = relay.net.requests.getPtr(request.request_id);
    if (info) |i| i.response_seen = true;
    var buffer: [16]*WorkerSession = undefined;
    const list = sessionsOn(relay, &buffer);
    if (list.len == 0) return;
    var head = events.Head.of(relay.allocator, response) catch return;
    defer head.deinit(relay.allocator);
    var id_buffer: [48]u8 = undefined;
    const request_id = requestIdText(relay, request.request_id, &id_buffer);
    // A shared worker's request has no ExtraInfo (result-chrome-4.txt).
    const has_extra_info = relay.kind != .shared and if (info) |i| i.extra_info else false;
    const pending = if (info) |i| i.pending_data else 0;
    if (info) |i| i.pending_data = 0;
    const static_data = events.isStaticData(request);
    for (list) |s| {
        if (s.network.resources) |*res| res.responseReceived(request.request_id, head.mime_type, head.charset) catch {};
        if (static_data) s.emit(N.requestServedFromCache, .{ .requestId = request_id });
        s.emit(N.responseReceived, .{
            .requestId = request_id,
            .loaderId = "",
            .timestamp = events.monotonicSeconds(),
            .type = events.resourceTypeOf(request),
            .response = head.toResponse(0),
            .hasExtraInfo = has_extra_info,
        });
        if (pending > 0) s.emit(N.dataReceived, .{ .requestId = request_id, .timestamp = events.monotonicSeconds(), .dataLength = @intCast(pending), .encodedDataLength = 0 });
    }
}

fn dataReceived(context: *anyopaque, request: *const InternalRequest, bytes: []const u8) void {
    const relay = relayOf(context);
    const info = relay.net.requests.getPtr(request.request_id);
    const announce = if (info) |i| i.response_seen else true;
    if (!announce) info.?.pending_data += bytes.len;
    var buffer: [16]*WorkerSession = undefined;
    var id_buffer: [48]u8 = undefined;
    for (sessionsOn(relay, &buffer)) |s| {
        if (s.network.resources) |*res| res.addData(request.request_id, bytes);
        if (announce) s.emit(N.dataReceived, .{
            .requestId = requestIdText(relay, request.request_id, &id_buffer),
            .timestamp = events.monotonicSeconds(),
            .dataLength = @intCast(bytes.len),
            .encodedDataLength = 0,
        });
    }
}

fn loadingFinished(context: *anyopaque, request: *const InternalRequest, encoded_length: u64) void {
    const relay = relayOf(context);
    endRequest(relay, request.request_id);
    var buffer: [16]*WorkerSession = undefined;
    var id_buffer: [48]u8 = undefined;
    const reported_length: u64 = if (events.isStaticData(request)) 0 else encoded_length;
    for (sessionsOn(relay, &buffer)) |s| {
        if (s.network.resources) |*res| res.finished(request.request_id);
        s.emit(N.loadingFinished, .{
            .requestId = requestIdText(relay, request.request_id, &id_buffer),
            .timestamp = events.monotonicSeconds(),
            .encodedDataLength = @floatFromInt(reported_length),
        });
    }
}

fn loadingFailed(context: *anyopaque, request: *const InternalRequest, error_text: []const u8, canceled: bool) void {
    const relay = relayOf(context);
    endRequest(relay, request.request_id);
    var buffer: [16]*WorkerSession = undefined;
    var id_buffer: [48]u8 = undefined;
    for (sessionsOn(relay, &buffer)) |s| {
        s.emit(N.loadingFailed, .{
            .requestId = requestIdText(relay, request.request_id, &id_buffer),
            .timestamp = events.monotonicSeconds(),
            .type = events.resourceTypeOf(request),
            .errorText = if (canceled) "net::ERR_ABORTED" else error_text,
            .canceled = if (canceled) true else null,
        });
    }
}

/// Network.setCacheDisabled on one of the worker's sessions sends its
/// requests past the HTTP cache.
fn bypassCache(context: *anyopaque, request: *const InternalRequest) bool {
    _ = request;
    const relay = relayOf(context);
    for (relay.sessions.items) |s| {
        if (s.network.enabled and s.network.cache_disabled) return true;
    }
    return false;
}

/// A dedicated worker's ExtraInfo event on its way to its page's sessions,
/// from the worker's thread to its owner's loop. It carries only owned bytes
/// and ids - the event's params, encoded, the page's tab id and the
/// Browser's network context (Browser memory, alive while the Browser's
/// loop runs) - never a pointer into the worker. When it runs, on the
/// Browser's thread, the page's sessions are found afresh: the observer the
/// Browser's DevTools installed there (NetworkContext.observerHere), its
/// tab's sessions with Network enabled. A page that ended, a server that
/// stopped, an owner that is a worker (a nested worker's loop: no observer
/// there) - it is dropped (main's condition for F3c1, after #111's lesson).
const PageExtraInfo = struct {
    allocator: Allocator,
    network: *fetch.network.NetworkContext,
    tab: u64,
    method: []const u8,
    /// OWNED.
    params: []u8,

    /// The worker's thread. Takes `params`.
    fn post(relay: *WorkerRelay, request: *const InternalRequest, comptime method: []const u8, params: []u8) void {
        const allocator = relay.allocator;
        const network = request.network orelse return allocator.free(params);
        const link = relay.link orelse return allocator.free(params);
        const self = allocator.create(PageExtraInfo) catch return allocator.free(params);
        self.* = .{ .allocator = allocator, .network = network, .tab = relay.tab, .method = method, .params = params };
        // A closed owner loop drops it (TaskSink.post).
        _ = link.owner_sink.post(.{ .run = run, .drop = drop, .data = self, .source = .internal });
    }

    fn run(data: ?*anyopaque) void {
        const self: *PageExtraInfo = @ptrCast(@alignCast(data.?));
        defer drop(data);
        const o = self.network.observerHere() orelse return;
        const side = fetch_observer.sideOf(o.context) orelse return;
        fetch_observer.emitToTab(side, self.tab, self.method, self.params);
    }

    fn drop(data: ?*anyopaque) void {
        const self: *PageExtraInfo = @ptrCast(@alignCast(data.?));
        self.allocator.free(self.params);
        self.allocator.destroy(self);
    }
};
