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
//!
//! Interception (batch F3c2a): a service worker's requests are held on its
//! own sessions with Fetch enabled - Chrome's FetchHandler, the page's, on
//! the worker's target (tmp/probes/cdpworker1/result-chrome-5.txt,
//! result-chrome-5e-held-fixed.txt): interception-job-<n>.<hop>, frameId the
//! worker's target id, networkId its Network requestId, resourceType the
//! interceptor's (fetch() "XHR", an import "Script"). A shared worker's are
//! held on the browser session in Chrome (result-chrome-6.txt; queue 202),
//! never on its own, and a dedicated worker's on its page's.
//!
//! A dedicated worker's (batch F3c2b, ruling cdp2-2; probe
//! tmp/probes/cdp2/probe7.mjs, probe8.mjs -> result-probe7-chrome-1.txt,
//! result-probe8-chrome-1.txt): its requests pause on its PAGE's sessions
//! whose Fetch patterns take them - those on its context's WorkerDoor
//! (fetch_interception.PageInterceptor), read here under the door's lock -
//! with frameId the page's frame that made the worker's chain, networkId the
//! worker's Network requestId, a job from the context's one counter. The
//! hold stays in this relay's table (F3c2a's lifetime), where the page
//! session's decision finds it (fetch_interception.decide); the requestPaused
//! goes to the page session from this thread, with the door's lock held, so
//! the session is alive (its entry goes before it can be freed). A nested
//! worker's own script graph is not held (Chrome holds no nested worker's
//! script: probe7 step 7).
//!
//! The browser sessions (batch F3c2c, [ruling cdp2-9]; probes
//! tmp/probes/cdp2/probe9*.mjs): after a worker's own targets' sessions, a
//! browser session whose Fetch was enabled before the worker started holds
//! its requests - a shared worker's (never on its own session), a dedicated
//! worker's after its page's, a service worker's after its own - each under
//! a job of the browser session's own, with the server's one list
//! (fetch_interception.BrowserFetch) locked: `holdRequest` asks every holder
//! in Chrome's order.
//! The relay's `Holds` - its sessions' patterns and its held requests - are
//! locked: the devtools thread answers every Fetch command of a worker
//! session (domains/fetch.zig WorkerHandlers), so a detach or a disable
//! takes effect while the worker's thread waits in a held importScripts; a
//! blocking fetch's hold is decided there, an event loop fetch's on the
//! worker's thread (its inspector channel). "Terminate a worker" aborts a
//! blocking hold (`workerTerminated`, WorkerLink's terminate listener), and
//! nothing is held once the worker is closing. No auth stage: HTTP-network-
//! or-cache fetch prompts only for a request with a traversable for user
//! prompts (Fetch 4.5 step 14), which a worker's has not.

const std = @import("std");
const Allocator = std.mem.Allocator;
const fetch = @import("fetch");
const protocol = @import("protocol/root.zig");
const json_rpc = @import("json_rpc.zig");
const events = @import("network_events.zig");
const fetch_observer = @import("fetch_observer.zig");
const fetch_interception = @import("fetch_interception.zig");
const fetch_domain = @import("domains/fetch.zig");
const dispatch = @import("dispatch.zig");
const ids = @import("ids.zig");
const WorkerRelay = @import("worker_relay.zig").WorkerRelay;
const WorkerSession = @import("worker_session.zig").WorkerSession;
const TombstoneGuard = @import("infra").tombstones.TombstoneGuard;

const observer = fetch.network.observer;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const N = protocol.Network;
const F = protocol.Fetch;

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
    /// Its interception job (assigned at its first hold, under the holds'
    /// lock) and the redirects it followed: "interception-job-<job>.<hop>".
    job: u64 = 0,
    hop: u32 = 0,
    /// A browser session's own job for it, and that session (compared):
    /// each interceptor in a chain has its own job, as Chrome's (probe9 step
    /// 9: the page's job-5.0, then the browser's job-6.0; [ruling cdp2-9] Q3)
    /// - the same at the browser session's response stage.
    browser_job: u64 = 0,
    browser_holder: ?*const anyopaque = null,

    fn deinit(self: *Info, allocator: Allocator) void {
        if (self.redirect) |*r| r.deinit(allocator);
        self.redirect = null;
    }
};

/// The relay's requests in flight (WorkerRelay.net), on the worker's thread.
pub const State = struct {
    next_request: u64 = 1,
    /// A dedicated or shared worker's main script request (its first request
    /// with a worker's destination), once it started: its page's sessions
    /// hear of it under the worker's target id (`pageScriptEvent`).
    main_script: u64 = 0,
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
pub fn observerFor(relay: *WorkerRelay) observer.Observer {
    return .{
        .intercept_request = interceptRequest,
        .intercept_response = interceptResponse,
        .interception_dropped = interceptionDropped,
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

    if (mainScriptStarts(relay, request, id)) pageScriptRequest(relay, request);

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
            .type = networkTypeOf(relay, request),
            .hasUserGesture = request.user_activation,
        });
    }
    return id;
}

/// Whether `request` (its id `id`) is the start of the relay's main script:
/// a dedicated or shared worker's first request with a worker's
/// destination - HTML's "run a worker" fetch (a module worker's static
/// imports come after it, with the same destination). Recorded.
fn mainScriptStarts(relay: *WorkerRelay, request: *const InternalRequest, id: u64) bool {
    if (relay.kind == .service or relay.net.main_script != 0) return false;
    switch (request.destination) {
        .worker, .sharedworker => {},
        else => return false,
    }
    relay.net.main_script = id;
    return true;
}

fn isMainScript(relay: *const WorkerRelay, request: *const InternalRequest) bool {
    return relay.net.main_script != 0 and relay.net.main_script == request.request_id;
}

/// The Network requestId `request` goes by where its events go: a main
/// script's is the worker's target id (Chrome names the browser's script
/// fetch by the worker's DevTools token, its target id:
/// devtools_instrumentation.cc OnWorkerMainScriptRequestWillBeSent and
/// MaybeAssignResourceRequestId; probe10 W1-W2), any other the relay's own.
fn networkIdOf(relay: *const WorkerRelay, request: *const InternalRequest, main: bool, buffer: *[48]u8) []const u8 {
    if (main) if (relay.target_id) |id| {
        @memcpy(buffer[0..id.text.len], &id.text);
        return buffer[0..id.text.len];
    };
    return requestIdText(relay, request.request_id, buffer);
}

/// A dedicated or shared worker's main script starts: its page's sessions
/// - the frame that made the worker, a shared worker's creator - hear
/// Network.requestWillBeSent (Chrome: devtools_instrumentation.cc
/// OnWorkerMainScriptRequestWillBeSent, called by worker_script_fetcher.cc
/// with the worker's ancestor frame, dispatches NetworkHandler::RequestSent
/// with the worker's token as requestId, loaderId "", initiator Other;
/// Chromium 461c62b66d, BSD-3, reproduced, not copied). Its two ExtraInfo
/// events follow from the network (`extraInfo`); no responseReceived or
/// loadingFinished - nothing else reports the browser's script fetch to the
/// frame (probe10 W1, W2, W4: the same three for a 404). A nested worker's
/// creator is a worker, whose loop has no page observer: nothing (W3). The
/// frame's network idleness does not count it: it is no page's request
/// (fetch_observer's, W5).
fn pageScriptRequest(relay: *WorkerRelay, request: *const InternalRequest) void {
    const target = relay.target_id orelse return;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    const n_request = events.requestOf(arena_state.allocator(), request, 0) catch return;
    var frame_buffer: [32]u8 = ids.frameId(relay.door.browser_token, relay.frame).text;
    const params: N.requestWillBeSent.Params = .{
        .requestId = &target.text,
        .loaderId = "",
        .documentURL = n_request.url,
        .request = n_request,
        .timestamp = events.monotonicSeconds(),
        .wallTime = events.wallSeconds(),
        .initiator = .{ .type = .other },
        .redirectHasExtraInfo = false,
        .type = .Script,
        .frameId = &frame_buffer,
        .hasUserGesture = request.user_activation,
    };
    PageExtraInfo.post(relay, request, N.requestWillBeSent.method, json_rpc.encodeParams(relay.allocator, N.requestWillBeSent, params) catch return);
}

fn redirectReceived(context: *anyopaque, request: *const InternalRequest, response: *const InternalResponse) void {
    const relay = relayOf(context);
    const info = relay.net.requests.getPtr(request.request_id) orelse return;
    const head = events.Head.of(relay.allocator, response) catch return;
    if (info.redirect) |*old| old.deinit(relay.allocator);
    info.redirect = head;
    info.redirect_extra_info = info.extra_info;
    info.hop += 1;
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
    const main = isMainScript(relay, request);
    if (relay.kind == .shared and !main) return;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var headers: std.json.ObjectMap = .empty;
    for (network_request.headers) |h| events.putHeader(arena, &headers, h.name, h.value) catch return;
    if (events.headerOf(&headers, "host") == null) if (events.hostOf(network_request.url)) |host| events.putHeader(arena, &headers, "Host", host) catch return;
    events.sortHeaders(&headers);
    var id_buffer: [48]u8 = undefined;
    extraInfo(relay, request, main, N.requestWillBeSentExtraInfo, .{
        .requestId = networkIdOf(relay, request, main, &id_buffer),
        .associatedCookies = &.{},
        .headers = .{ .object = headers },
        .connectTiming = .{ .requestTime = events.monotonicSeconds() },
    });
}

/// Network.responseReceivedExtraInfo: the network's head as it came.
fn responseHeadReceived(context: *anyopaque, request: *const InternalRequest, network_response: *const fetch.network.NetworkResponse) void {
    const relay = relayOf(context);
    const main = isMainScript(relay, request);
    if (relay.kind == .shared and !main) return;
    if (relay.net.requests.getPtr(request.request_id)) |info| info.extra_info = true;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    var headers: std.json.ObjectMap = .empty;
    for (network_response.headers) |h| events.putHeader(arena, &headers, h.name, h.value) catch return;
    events.sortHeaders(&headers);
    var id_buffer: [48]u8 = undefined;
    extraInfo(relay, request, main, N.responseReceivedExtraInfo, .{
        .requestId = networkIdOf(relay, request, main, &id_buffer),
        .blockedCookies = &.{},
        .headers = .{ .object = headers },
        .resourceIPAddressSpace = events.addressSpaceOf(network_response.remote_ip),
        .statusCode = network_response.status,
    });
}

/// An ExtraInfo event where Chrome sends it: a service worker's own
/// sessions; a dedicated worker's page (`PageExtraInfo`); a dedicated or
/// shared worker's MAIN SCRIPT's, its page's (`main`: the network service
/// reports the browser's script fetch to its ancestor frame).
fn extraInfo(relay: *WorkerRelay, request: *const InternalRequest, main: bool, comptime E: type, params: E.Params) void {
    if (main) return PageExtraInfo.post(relay, request, E.method, json_rpc.encodeParams(relay.allocator, E, params) catch return);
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
            .type = networkTypeOf(relay, request),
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
    relay.holds.table.forget(request.request_id);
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
    relay.holds.table.forget(request.request_id);
    var buffer: [16]*WorkerSession = undefined;
    var id_buffer: [48]u8 = undefined;
    for (sessionsOn(relay, &buffer)) |s| {
        s.emit(N.loadingFailed, .{
            .requestId = requestIdText(relay, request.request_id, &id_buffer),
            .timestamp = events.monotonicSeconds(),
            .type = networkTypeOf(relay, request),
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

/// A worker's Network event on its way to its page's sessions - a dedicated
/// worker's ExtraInfo, a dedicated or shared worker's main script's events
/// (`pageScriptRequest`) - from the worker's thread to its owner's loop. It carries only owned bytes
/// and ids - the event's params, encoded, the page's tab id and the
/// Browser's network context (Browser memory, alive while the Browser's
/// loop runs) - never a pointer into the worker. When it runs, on the
/// Browser's thread, the page's sessions are found afresh: the fetch listener
/// the Browser's DevTools set there (browser.FetchDispatch.listenerHere), its
/// tab's sessions with Network enabled. A page that ended, a server that
/// stopped, an owner that is a worker (a nested worker's loop: no observer
/// there) - it is dropped (main's condition for F3c1, after #111's lesson).
const PageExtraInfo = struct {
    allocator: Allocator,
    network: *fetch.network.NetworkContext,
    /// The page's tab - 0 for a shared worker, whose page is its creator's
    /// frame's (`frame`), found when the task runs.
    tab: u64,
    frame: u64,
    method: []const u8,
    /// OWNED.
    params: []u8,

    /// The worker's thread. Takes `params`.
    fn post(relay: *WorkerRelay, request: *const InternalRequest, comptime method: []const u8, params: []u8) void {
        const allocator = relay.allocator;
        const network = request.network orelse return allocator.free(params);
        const link = relay.link orelse return allocator.free(params);
        const self = allocator.create(PageExtraInfo) catch return allocator.free(params);
        self.* = .{ .allocator = allocator, .network = network, .tab = relay.tab, .frame = relay.frame, .method = method, .params = params };
        // To the page's Browser's loop: a dedicated worker's owner's, a
        // shared worker's creator's (WorkerRelay.report_sink) - not its
        // link's owner loop when the Profile hosts the worker, a thread with
        // no observer (lane conc1 B6a-1, [ruling conc1-47]). A closed loop -
        // that Browser ended - drops it (TaskSink.post): the sink is
        // counted, never freed while the relay holds it. Every later
        // request of a shared worker reports on its own target's sessions,
        // on its own thread, as Chrome's do (result-chrome-4.txt), whichever
        // Browser made it.
        _ = (relay.report_sink orelse link.owner_sink).post(.{ .run = run, .drop = drop, .data = self, .source = .internal });
    }

    fn run(data: ?*anyopaque) void {
        const self: *PageExtraInfo = @ptrCast(@alignCast(data.?));
        defer drop(data);
        // The Browser's fetch observer here is its own dispatcher; DevTools
        // is its listener (browser.FetchDispatch, GitHub #529).
        const o = @import("browser").FetchDispatch.listenerHere(self.network) orelse return;
        const side = fetch_observer.sideOf(o.context) orelse return;
        const tab = if (self.tab != 0) self.tab else tabOfFrame(side, self.frame) orelse return;
        fetch_observer.emitToTab(side, tab, self.method, self.params);
    }

    /// The tab of navigable `frame` of the side's Browser, while it stands.
    fn tabOfFrame(side: *@import("browser_side.zig").BrowserSide, frame: u64) ?u64 {
        const browser = side.browser orelse return null;
        const navigables = @import("dom").browser_state.existingNavigablesIn(browser.scope) orelse return null;
        const bc = navigables.byId(frame) orelse return null;
        if (bc.is_closed) return null;
        return bc.getTop().id;
    }

    fn drop(data: ?*anyopaque) void {
        const self: *PageExtraInfo = @ptrCast(@alignCast(data.?));
        self.allocator.free(self.params);
        self.allocator.destroy(self);
    }
};

// ============================================================================
// Interception (batch F3c2a)
// ============================================================================

/// A worker's Fetch interception, its relay's (WorkerRelay.holds): every
/// field is read and written under `table`'s lock - by the devtools thread
/// (Fetch.enable, disable, the decisions, a detach), the worker's thread
/// (holding a request, its end) and a terminating thread (`workerTerminated`).
pub const Holds = struct {
    /// Its held requests, and the lock.
    table: fetch_interception.Table = .{},
    /// The sessions with Fetch enabled, in the order they enabled it, each
    /// with its patterns. The list is the relay's allocator's.
    sessions: std.ArrayListUnmanaged(Enabled) = .empty,
    /// Nothing more is held: the worker was terminated or is ending.
    closed: bool = false,

    pub fn deinit(self: *Holds, allocator: Allocator) void {
        for (self.sessions.items) |e| fetch_domain.freePatterns(e.allocator, e.patterns);
        self.sessions.deinit(allocator);
        self.table.deinit(allocator);
    }

    fn find(self: *Holds, session: *const WorkerSession) ?usize {
        for (self.sessions.items, 0..) |e, i| if (e.session == session) return i;
        return null;
    }
};

/// A session's Fetch.enable.
const Enabled = struct {
    /// Attached (or attaching) to the worker: the worker's thread sends it
    /// Fetch.requestPaused. Its entry goes before its detach is posted
    /// (Server.freeSession), so it is alive whenever the worker's thread
    /// finds it here.
    session: *WorkerSession,
    /// The patterns' allocator (the session's).
    allocator: Allocator,
    /// OWNED.
    patterns: []fetch_domain.Pattern,
    handle_auth: bool,

    fn takes(self: Enabled, url: []const u8, resource_type: N.ResourceType, stage: fetch_domain.PatternStage) bool {
        for (self.patterns) |p| {
            if (p.stage == stage and fetch_interception.patternTakes(p, url, resource_type)) return true;
        }
        return false;
    }
};

/// Devtools thread: Fetch.enable on `session` - its patterns (taken, OWNED
/// by the session's allocator) replace any it had.
pub fn enable(session: *WorkerSession, patterns: []fetch_domain.Pattern, handle_auth: bool) void {
    const relay = session.relay;
    const holds = &relay.holds;
    var old: ?[]fetch_domain.Pattern = null;
    defer if (old) |o| fetch_domain.freePatterns(session.allocator, o);
    holds.table.lock();
    defer holds.table.unlock();
    if (holds.find(session)) |i| {
        old = holds.sessions.items[i].patterns;
        holds.sessions.items[i].patterns = patterns;
        holds.sessions.items[i].handle_auth = handle_auth;
        return;
    }
    // A worker that ended holds nothing more; no memory: none held for it.
    if (holds.closed) {
        old = patterns;
        return;
    }
    holds.sessions.append(relay.allocator, .{ .session = session, .allocator = session.allocator, .patterns = patterns, .handle_auth = handle_auth }) catch {
        old = patterns;
    };
}

/// Devtools thread: Fetch.disable on `session`, or its detach: its patterns
/// go, and whatever it holds goes on as it was (Table.letGo) - a blocking
/// fetch's hold now, as the worker's thread waits in it.
pub fn disable(session: *WorkerSession) void {
    const relay = session.relay;
    const holds = &relay.holds;
    var gone: ?Enabled = null;
    holds.table.lock();
    if (holds.find(session)) |i| gone = holds.sessions.orderedRemove(i);
    holds.table.unlock();
    if (gone) |e| fetch_domain.freePatterns(e.allocator, e.patterns);
    holds.table.letGo(relay.allocator, loopOf(relay), session);
}

fn enabled(relay: *WorkerRelay, session: *const WorkerSession) bool {
    relay.holds.table.lock();
    defer relay.holds.table.unlock();
    return relay.holds.find(session) != null;
}

/// Devtools thread: decide `session`'s hold `id_text` (Table.decide on the
/// relay's holds; an event loop fetch's decision goes to the worker's
/// thread through its inspector channel).
pub fn decide(session: *WorkerSession, id_text: []const u8, decision: observer.Decision, intercept_response: ?bool) fetch_interception.Outcome {
    const relay = session.relay;
    if (!enabled(relay, session)) return fetch_interception.fail(.server_error, fetch_interception.not_enabled);
    return relay.holds.table.decide(relay.allocator, loopOf(relay), session, id_text, decision, intercept_response);
}

/// Devtools thread: Fetch.getResponseBody on `session`'s hold.
pub fn getResponseBody(session: *WorkerSession, id_text: []const u8, reply: dispatch.Reply(F.getResponseBody)) void {
    const relay = session.relay;
    if (!enabled(relay, session)) return reply.fail(.server_error, fetch_interception.not_enabled);
    relay.holds.table.getResponseBody(relay.allocator, loopOf(relay), session, id_text, reply);
}

/// WorkerLink's terminate listener (set as the relay opens, cleared at its
/// end): on the terminating thread, with the link's listener lock held.
/// Nothing more is held, and a blocking fetch's hold fails with
/// net::ERR_ABORTED - its import throws, the worker is ending - as Blink's
/// terminate_sync_load_event_ ends a terminated worker's synchronous load
/// (ThreadedMessagingProxyBase::TerminateGlobalScope). No post to the
/// worker: closeWorker calls this under the relay's link lock.
pub fn workerTerminated(context: *anyopaque) void {
    const relay = relayOf(context);
    noteBrowserHolds(relay);
    relay.holds.table.lock();
    relay.holds.closed = true;
    relay.holds.table.unlock();
    relay.holds.table.abortBlocking();
}

/// The jobs held for browser sessions, noted with their sessions' entries as
/// the worker ends ([ruling cdp2-9] Q2: Chrome answers a later decision on one
/// ok; fetch_interception.BrowserInterceptor.aborted). The list's lock, then
/// the table's: the lock order.
fn noteBrowserHolds(relay: *WorkerRelay) void {
    const browser_fetch = relay.door.browser_fetch;
    if (browser_fetch.count.load(.acquire) == 0) return;
    browser_fetch.lock();
    defer browser_fetch.unlock();
    relay.holds.table.lock();
    defer relay.holds.table.unlock();
    var it = relay.holds.table.paused.iterator();
    while (it.next()) |e| {
        for (browser_fetch.entries.items) |*entry| {
            if (entry.session != e.value_ptr.holder) continue;
            entry.noteAborted(e.key_ptr.*);
            break;
        }
    }
}

/// The worker's thread, at the relay's end (its observer already cleared):
/// nothing more is held; the holds go undecided - their fetches end with the
/// worker's agent - and so do the sessions' patterns.
pub fn workerEnded(relay: *WorkerRelay) void {
    const holds = &relay.holds;
    noteBrowserHolds(relay);
    holds.table.clear();
    holds.table.lock();
    holds.closed = true;
    var sessions = holds.sessions;
    holds.sessions = .empty;
    holds.table.unlock();
    for (sessions.items) |e| fetch_domain.freePatterns(e.allocator, e.patterns);
    sessions.deinit(relay.allocator);
}

/// The relay's worker thread, as decisions and body reads reach it.
pub fn loopOf(relay: *WorkerRelay) fetch_interception.Loop {
    return .{ .context = relay, .post = postToWorker, .retain = retainRelay, .release = releaseRelay };
}

fn postToWorker(context: *anyopaque, task: *fetch_interception.Task) void {
    // A closed channel (the worker ending) drops it here.
    _ = relayOf(context).postToWorker(.{ .run = runTask, .drop = dropTask, .data = task, .source = .internal });
}

fn runTask(data: ?*anyopaque) void {
    const task: *fetch_interception.Task = @ptrCast(@alignCast(data.?));
    task.run();
}

fn dropTask(data: ?*anyopaque) void {
    const task: *fetch_interception.Task = @ptrCast(@alignCast(data.?));
    task.drop();
}

fn retainRelay(context: *anyopaque) void {
    _ = relayOf(context).retain();
}

fn releaseRelay(context: *anyopaque) void {
    relayOf(context).release();
}

/// The resourceType a worker's held request pauses with: Chrome's
/// interceptor reports the request's blink::mojom::ResourceType, and a
/// fetch() is kXhr - "XHR" where its Network events say "Fetch"; an import
/// is "Script" (result-chrome-5e-held-fixed.txt). A request whose
/// destination is a worker's - a worker's script, and a module worker's
/// static imports, which HTML's "fetch a module worker script graph" fetches
/// with the worker's destination - is "Other" (probe7 step 1, probe8 1a-1b:
/// the script and the static import "Other", a dynamic import() "Script").
fn interceptionTypeOf(request: *const InternalRequest) N.ResourceType {
    switch (request.destination) {
        .worker, .sharedworker, .serviceworker => return .Other,
        else => {},
    }
    // A fetch() or an EventSource is blink's kXhr: "XHR" (fetch_interception.
    // interceptedAs; probe12).
    return fetch_interception.interceptedAs(events.resourceTypeOf(request));
}

/// The type a worker's request reports in its Network events: a page's
/// (network_events.resourceTypeOf), but a dedicated or shared worker's
/// importScripts is "Other" in Chrome 157, where its interception says
/// "Script" (probe8 2a and probe9b step 2: requestWillBeSent and
/// responseReceived "Other"; probe7 step 3).
fn networkTypeOf(relay: *const WorkerRelay, request: *const InternalRequest) N.ResourceType {
    if (relay.kind != .service and request.destination == .script) {
        if (request.initiator_type) |t| if (t == .other) return .Other;
    }
    return events.resourceTypeOf(request);
}

/// Whether the worker holds a request now (under the holds' lock): not
/// ended, not closing - a closing worker runs no more tasks, and a
/// terminate's abort (`workerTerminated`) came, or comes after the closing
/// flag it reads here was set.
fn holding(relay: *WorkerRelay) bool {
    if (relay.holds.closed) return false;
    const link = relay.link orelse return false;
    return link.runsTasks();
}

/// Who holds a worker's request, in the order Chrome asks them (devtools_
/// instrumentation.cc WillCreateURLLoaderFactoryParams::Run: the target's
/// FetchHandlers, then the browser sessions'): a service worker's own
/// sessions (F3c2a) or a dedicated worker's page sessions (F3c2b), then the
/// browser sessions (F3c2c). Each borrows what its list holds: read under
/// that list's lock.
const Holder = union(enum) {
    own: Enabled,
    page: fetch_interception.PageInterceptor,
    browser: *fetch_interception.BrowserInterceptor,

    /// What its holds name it by (compared only).
    fn ptr(self: Holder) *const anyopaque {
        return switch (self) {
            .own => |e| e.session,
            .page => |e| e.session,
            .browser => |e| e.session,
        };
    }

    fn takes(self: Holder, url: []const u8, resource_type: N.ResourceType, stage: fetch_domain.PatternStage) bool {
        return switch (self) {
            .own => |e| e.takes(url, resource_type, stage),
            .page => |e| e.takes(url, resource_type, stage),
            .browser => |e| e.takes(url, resource_type, stage),
        };
    }
};

/// Every holder of `relay`'s requests in Chrome's order, `visit`ed until it
/// answers true (each list locked by the caller).
fn eachHolder(relay: *WorkerRelay, with_pages: bool, with_browser: bool, context: anytype, comptime visit: fn (@TypeOf(context), Holder) bool) void {
    if (relay.kind == .service) {
        for (relay.holds.sessions.items) |e| if (visit(context, .{ .own = e })) return;
    }
    if (with_pages) {
        for (relay.door.page_fetch.items) |e| {
            if (e.tab != relay.tab) continue;
            if (visit(context, .{ .page = e })) return;
        }
    }
    if (with_browser) {
        for (relay.door.browser_fetch.entries.items) |*e| {
            if (!e.reaches(relay.fetch_clock)) continue;
            if (visit(context, .{ .browser = e })) return;
        }
    }
}

/// The request's job for `holder` (assigned at its first hold) and hop:
/// a browser session's own, else the one the targets' sessions share. The
/// worker's thread.
fn jobOf(relay: *WorkerRelay, request: *const InternalRequest, holder: Holder) ?fetch_interception.Id {
    const info = relay.net.requests.getPtr(request.request_id) orelse return null;
    // The server's one counter ([ruling cdp2-9] Q4).
    const counter = &relay.door.browser_fetch.next_job;
    switch (holder) {
        .browser => |b| {
            if (info.browser_job == 0 or info.browser_holder != b.session) {
                info.browser_job = counter.fetchAdd(1, .monotonic);
                info.browser_holder = b.session;
            }
            return .{ .job = info.browser_job, .hop = info.hop };
        },
        .own, .page => {
            if (info.job == 0) info.job = counter.fetchAdd(1, .monotonic);
            return .{ .job = info.job, .hop = info.hop };
        },
    }
}

/// The frameId a held request of `relay` pauses with, whoever holds it: a
/// service worker's requests name its target (result-chrome-5.txt; probe9
/// step 8 on the browser session too); a dedicated worker's, the page's frame
/// that made its chain (probe7, probe9 step 7); a shared worker's script the
/// frame that made it, its other requests its target (probe9b steps 0-1).
fn frameIdOf(relay: *const WorkerRelay, request: *const InternalRequest, buffer: *[32]u8) []const u8 {
    const of_target = switch (relay.kind) {
        .service => true,
        .dedicated => false,
        .shared => request.destination != .sharedworker,
    };
    if (of_target) {
        const id = relay.target_id orelse return "";
        buffer.* = id.text;
        return buffer;
    }
    buffer.* = ids.frameId(relay.door.browser_token, relay.frame).text;
    return buffer;
}

/// Hold `request` for `holder` and tell it (Fetch.requestPaused), with the
/// holders' lists and the table locked - the event goes before a disable's
/// answer that lets it go.
fn hold(relay: *WorkerRelay, holder: Holder, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, interception: observer.Interception, answer: ?observer.NetworkAnswer, url: []const u8, resource_type: N.ResourceType) bool {
    const id = jobOf(relay, request, holder) orelse return false;
    if (!relay.holds.table.putLocked(relay.allocator, id.job, .{
        .interception = interception,
        .holder = holder.ptr(),
        .hop = id.hop,
        .response_stage_requested = answer != null or holder.takes(url, resource_type, .response),
    })) return false;
    var arena_state = std.heap.ArenaAllocator.init(relay.allocator);
    defer arena_state.deinit();
    var id_buffer: [48]u8 = undefined;
    var network_buffer: [48]u8 = undefined;
    var frame_buffer: [32]u8 = undefined;
    const params = fetch_interception.pausedParams(arena_state.allocator(), request, network_request, answer, .{
        .request_id = fetch_interception.idText(id, &id_buffer),
        .frame_id = frameIdOf(relay, request, &frame_buffer),
        .resource_type = resource_type,
        .network_id = networkIdOf(relay, request, isMainScript(relay, request), &network_buffer),
    }) catch return true;
    switch (holder) {
        .own => |e| e.session.emit(F.requestPaused, params),
        .page => |e| e.session.emit(F.requestPaused, params),
        .browser => |e| e.emit(F.requestPaused, params),
    }
    return true;
}

/// A worker's request at its request stage (`answer` null) or its response
/// stage, held for the first holder in Chrome's order whose patterns take it
/// (a request stage's `interception.chain`-th: the ones before let it go
/// already; a response stage's, continueRequest's interceptResponse first).
/// Lock order: the door's (its page sessions), the browser sessions' list,
/// the relay's table - each taken only when its list may hold for this
/// relay, so a worker no session watches takes none.
fn holdRequest(relay: *WorkerRelay, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, interception: observer.Interception, answer: ?observer.NetworkAnswer) bool {
    const door = relay.door;
    // A page or browser session reaches a relay its door registered.
    const with_pages = relay.registered and relay.kind == .dedicated and door.page_fetch_count.load(.acquire) > 0;
    const with_browser = relay.registered and door.browser_fetch.count.load(.acquire) > 0;
    if (relay.kind != .service and !with_pages and !with_browser) return false;
    // A nested worker's own script graph is not held (probe7 step 7).
    if (relay.kind == .dedicated and relay.parent != 0) switch (request.destination) {
        .worker, .sharedworker => return false,
        else => {},
    };
    const resource_type = interceptionTypeOf(request);
    const url = fetch_interception.matchedUrl(request);
    // continueRequest's interceptResponse, for the response stage.
    const override = if (answer != null) relay.holds.table.takeResponseOverride(request.request_id) else null;
    if (with_pages) door.lock();
    defer if (with_pages) door.unlock();
    if (with_browser) door.browser_fetch.lock();
    defer if (with_browser) door.browser_fetch.unlock();
    relay.holds.table.lock();
    defer relay.holds.table.unlock();
    if (!holding(relay)) return false;
    const Pick = struct {
        url: []const u8,
        resource_type: N.ResourceType,
        request_stage: bool,
        skip: u32,
        override: ?fetch_interception.ResponseOverride,
        found: ?Holder = null,

        fn visit(self: *@This(), candidate: Holder) bool {
            if (!self.request_stage) {
                if (self.override) |o| if (o.holder == candidate.ptr()) {
                    if (!o.intercept) return false;
                    self.found = candidate;
                    return true;
                };
                if (!candidate.takes(self.url, self.resource_type, .response)) return false;
                self.found = candidate;
                return true;
            }
            if (!candidate.takes(self.url, self.resource_type, .request)) return false;
            if (self.skip > 0) {
                self.skip -= 1;
                return false;
            }
            self.found = candidate;
            return true;
        }
    };
    var pick: Pick = .{ .url = url, .resource_type = resource_type, .request_stage = answer == null, .skip = interception.chain, .override = override };
    eachHolder(relay, with_pages, with_browser, &pick, Pick.visit);
    const holder = pick.found orelse return false;
    return hold(relay, holder, request, network_request, interception, answer, url, resource_type);
}

fn interceptRequest(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, interception: observer.Interception) bool {
    return holdRequest(relayOf(context), request, network_request, interception, null);
}

fn interceptResponse(context: *anyopaque, request: *const InternalRequest, network_request: *const fetch.network.NetworkRequest, answer: observer.NetworkAnswer, interception: observer.Interception) bool {
    return holdRequest(relayOf(context), request, network_request, interception, answer);
}

fn interceptionDropped(context: *anyopaque, request_id: u64) void {
    const relay = relayOf(context);
    // A hold the network lets go of as its worker closes is noted for its
    // browser session first. WorkerLink.terminate sets the closing flag
    // BEFORE its listener (`workerTerminated`) notes the browser sessions'
    // holds, and the worker's thread can see the flag first and cancel the
    // fetch - a script fetch's hand loop does (html.worker_host
    // ThreadHost.fetchScript) - so the hold leaves the table here before the
    // listener reads it. Noted here too, a later decision on it answers ok
    // whichever thread got there first ([ruling cdp2-9] Q2; [ruling
    // cdp2-10]: the Linux gate's F3c2c 16 flake; red: worker_relay.zig "a
    // hold its fetch drops as its worker closes").
    if (workerClosing(relay)) noteBrowserHold(relay, request_id);
    relay.holds.table.dropRequest(request_id);
}

/// Whether `relay`'s worker is closing or has ended: its link's closing
/// flag, which WorkerLink.terminate and the worker's close() set first. Any
/// thread; the relay's link lock for a few instructions (Target.closeTarget
/// holds it across the terminate: this then waits for its listener).
fn workerClosing(relay: *WorkerRelay) bool {
    std.Io.Threaded.mutexLockUncancelable(&relay.link_lock);
    defer std.Io.Threaded.mutexUnlock(&relay.link_lock);
    const link = relay.link orelse return true;
    return !link.runsTasks();
}

/// Note the hold of request `request_id` for its browser session, as
/// `noteBrowserHolds` notes each hold as the worker ends: the list's lock,
/// then the table's (the lock order). A hold noted already stays noted once.
fn noteBrowserHold(relay: *WorkerRelay, request_id: u64) void {
    const browser_fetch = relay.door.browser_fetch;
    if (browser_fetch.count.load(.acquire) == 0) return;
    browser_fetch.lock();
    defer browser_fetch.unlock();
    relay.holds.table.lock();
    defer relay.holds.table.unlock();
    var it = relay.holds.table.paused.iterator();
    while (it.next()) |e| {
        if (e.value_ptr.interception.request_id != request_id) continue;
        for (browser_fetch.entries.items) |*entry| {
            if (entry.session != e.value_ptr.holder) continue;
            entry.noteAborted(e.key_ptr.*);
            break;
        }
        return;
    }
}
