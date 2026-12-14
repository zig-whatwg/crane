//! The Fetch domain (tmp/plans/cdp-part1-design.md 3.10): request
//! interception at the request stage, the response stage and the auth
//! challenge (fetch_interception.zig holds the requests).
//!
//! Chrome's FetchHandler is the model (content/browser/devtools/protocol/
//! fetch_handler.cc, BSD-3; its messages): it lives in the browser process,
//! below the page. Here Fetch.enable and Fetch.disable run on the page
//! session (the Browser thread: they set the patterns its fetches - and its
//! dedicated workers' (lane cdp2 F3c2b) - are matched against, kept on its
//! context's WorkerDoor: fetch_interception.PageInterceptor), and the
//! commands that answer a held request -
//! continueRequest, fulfillRequest, failRequest, continueResponse,
//! continueWithAuth, getResponseBody - run on the DEVTOOLS thread
//! (`DevtoolsThread`, dispatched by server.zig), so a page blocked in a
//! synchronous fetch is still answered, as Chrome answers one while its
//! renderer waits.
//!
//! On a shared or service worker's session every Fetch command runs on the
//! devtools thread (`WorkerHandlers`, lane cdpworker1 F3c2a): the session's
//! patterns are kept in its worker's holds (worker_fetch_observer.zig),
//! which the worker's thread reads as it holds a request - so a detach or
//! Fetch.disable takes effect while that thread is blocked in a held
//! importScripts, as Chrome's FetchHandler, browser-side for every target,
//! does. A dedicated worker's session has no Fetch domain (its worker
//! answers "'Fetch.x' wasn't found": ruling cdpworker1-9, amended).
//!
//! On the browser session every Fetch command runs on the devtools thread too
//! (`BrowserHandlers`, lane cdp2 F3c2c): its patterns go in the server's one
//! list (fetch_interception.BrowserFetch), which takes the requests of the
//! workers made while it is enabled, after their own targets' sessions.

const std = @import("std");
const fetch = @import("fetch");
const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const fetch_interception = @import("../fetch_interception.zig");
const targets = @import("../targets.zig");
const dispatch = @import("../dispatch.zig");
const worker_fetch_observer = @import("../worker_fetch_observer.zig");
const WorkerSession = @import("../worker_session.zig").WorkerSession;
const BrowserSide = @import("../browser_side.zig").BrowserSide;
const Server = @import("../server.zig").Server;
const Reply = dispatch.Reply;

const F = protocol.Fetch;
const N = protocol.Network;
const observer = fetch.network.observer;

pub const PatternStage = enum { request, response };

/// A RequestPattern, OWNED.
pub const Pattern = struct {
    url_pattern: []u8,
    resource_type: ?N.ResourceType,
    stage: PatternStage,
};

/// Per-session state of the domain: none on the session. Its patterns and
/// handleAuthRequests are its context's WorkerDoor's (ruling cdp2-2 (A):
/// the one copy, which the Browser's thread and its dedicated workers'
/// threads read); the devtools thread reads `PageSession.fetch_enabled`.
pub const State = struct {};

/// FetchHandler::Enable's patterns (ToInterceptionPatterns): none given is
/// "*" at the request stage. OWNED by `allocator` (`freePatterns`).
pub fn parsePatterns(allocator: std.mem.Allocator, given: ?[]const F.RequestPattern) std.mem.Allocator.Error![]Pattern {
    const list = given orelse &[_]F.RequestPattern{.{}};
    const out = try allocator.alloc(Pattern, list.len);
    var made: usize = 0;
    errdefer freePatterns(allocator, out[0..made]);
    for (list, out) |p, *pattern| {
        const stage: PatternStage = if (p.requestStage) |s| switch (s) {
            .Request => .request,
            .Response => .response,
        } else .request;
        pattern.* = .{ .url_pattern = try allocator.dupe(u8, p.urlPattern orelse "*"), .resource_type = p.resourceType, .stage = stage };
        made += 1;
    }
    return out;
}

pub fn freePatterns(allocator: std.mem.Allocator, patterns: []Pattern) void {
    for (patterns) |p| allocator.free(p.url_pattern);
    allocator.free(patterns);
}

/// FetchHandler::Enable's refusal: an empty list with handleAuthRequests.
fn emptyWithAuth(params: F.enable.Params) bool {
    const given = params.patterns orelse return false;
    return given.len == 0 and (params.handleAuthRequests orelse false);
}

const empty_with_auth = "Can't specify empty patterns with handleAuth set";

/// FetchHandler::Enable's refusal of `params`, if it refuses them.
pub fn refusesEnable(params: F.enable.Params) ?[]const u8 {
    return if (emptyWithAuth(params)) empty_with_auth else null;
}

/// FetchHandler::Enable (ToInterceptionPatterns): no patterns is "*" at
/// the request stage; an empty list with handleAuthRequests is refused.
pub fn enable(session: *PageSession, params: F.enable.Params) !F.enable.Result {
    if (emptyWithAuth(params)) return session.failWithCode(.invalid_params, empty_with_auth);
    const patterns = try parsePatterns(session.allocator, params.patterns);
    // Taken whatever happens.
    const side = session.side orelse {
        freePatterns(session.allocator, patterns);
        return session.fail("Target is closing");
    };
    fetch_interception.enablePage(side, session, patterns, params.handleAuthRequests orelse false);
    session.fetch_enabled.store(true, .release);
    // FetchHandler::Enable updates the page's loader factories: the browser
    // sessions enabled by now reach its requests (F3c2d; probe10 F4).
    fetch_interception.remakeFactories(side, session.tab);
    return .{};
}

/// Fetch.disable: what the session holds goes on as it was (the
/// interceptor's Detach: continued unchanged, an auth challenge defaulted) -
/// its pages' requests and its dedicated workers'.
pub fn disable(session: *PageSession, _: F.disable.Params) !F.disable.Result {
    endFetch(session);
    return .{};
}

pub fn sessionEnded(session: *PageSession) void {
    endFetch(session);
}

/// The session's patterns go - no request is held for it from here on - and
/// then what it holds is let go: its dedicated workers' holds
/// (fetch_interception.disablePage) and its pages' (`release`). Had it
/// Fetch enabled, its page's factories are made again, as FetchHandler::
/// Disable updates them (a disable, or the session's end: probe10 F4,
/// probe11 D5; one that never enabled Fetch remakes nothing, D4).
fn endFetch(session: *PageSession) void {
    const was_enabled = session.fetch_enabled.load(.acquire);
    if (session.side) |side| {
        fetch_interception.disablePage(side, session);
        fetch_interception.release(side, session, .any);
        if (was_enabled) fetch_interception.remakeFactories(side, session.tab);
    }
    session.fetch_enabled.store(false, .release);
}

/// Who holds a session's requests: a page (its Browser's table, and its
/// dedicated workers' relays), a shared or service worker (its relay's
/// holds), or the browser target (the relays of every context: F3c2c).
const Holder = union(enum) {
    page: struct { side: *BrowserSide, page: *PageSession },
    worker: *WorkerSession,
    browser: *targets.Session,

    fn of(session: *targets.Session) ?Holder {
        if (session.worker) |half| return .{ .worker = half };
        if (session.kind == .browser) return .{ .browser = session };
        const page = session.page orelse return null;
        const target = session.target orelse return null;
        return .{ .page = .{ .side = target.context.side, .page = page } };
    }

    fn decide(self: Holder, id: []const u8, decision: observer.Decision, intercept_response: ?bool) fetch_interception.Outcome {
        return switch (self) {
            .page => |p| fetch_interception.decide(p.side, p.page, id, decision, intercept_response),
            .worker => |w| worker_fetch_observer.decide(w, id, decision, intercept_response),
            .browser => |b| {
                const server = serverOf(b);
                const doors = server.contextDoors(b.arena.?) catch return fetch_interception.fail(.internal_error, "Out of memory");
                const sides = server.contextSides(b.arena.?) catch return fetch_interception.fail(.internal_error, "Out of memory");
                return fetch_interception.decideBrowser(server.browser_fetch, doors, sides, b, id, decision, intercept_response);
            },
        };
    }

    fn getResponseBody(self: Holder, id: []const u8, reply: Reply(F.getResponseBody)) void {
        switch (self) {
            .page => |p| fetch_interception.getResponseBody(p.side, p.page, id, reply),
            .worker => |w| worker_fetch_observer.getResponseBody(w, id, reply),
            .browser => |b| {
                const server = serverOf(b);
                const doors = server.contextDoors(b.arena.?) catch return reply.fail(.internal_error, "Out of memory");
                const sides = server.contextSides(b.arena.?) catch return reply.fail(.internal_error, "Out of memory");
                fetch_interception.browserResponseBody(server.browser_fetch, doors, sides, b, id, reply);
            },
        }
    }
};

fn serverOf(session: *targets.Session) *Server {
    return @ptrCast(@alignCast(session.server));
}

/// The commands the devtools thread answers, on the target's session: a
/// page's (its `page` is the holder its Browser's table names) or a shared
/// or service worker's (its worker half is the holder its relay's holds
/// name).
pub const DevtoolsThread = struct {
    fn answer(session: *targets.Session, outcome: fetch_interception.Outcome) !void {
        switch (outcome) {
            .ok => {},
            .failed => |f| return session.failWithCode(f.code, f.message),
        }
    }

    /// A base64 field's bytes, in the command's arena (Fetch's postData and
    /// body are protocol `binary`).
    fn decodeBase64(session: *targets.Session, text: []const u8) ![]const u8 {
        const arena = session.arena.?;
        const decoder = std.base64.standard.Decoder;
        const size = decoder.calcSizeForSlice(text) catch return session.failWithCode(.invalid_params, "Invalid base64 data");
        const out = try arena.alloc(u8, size);
        decoder.decode(out, text) catch return session.failWithCode(.invalid_params, "Invalid base64 data");
        return out;
    }

    /// FetchHandler's ValidateHeaders: a header's name is an HTTP token, its
    /// value has no CR, LF or NUL ("Invalid header: <name>").
    fn validHeader(name: []const u8, value: []const u8) bool {
        if (name.len == 0) return false;
        for (name) |c| switch (c) {
            '!', '#', '$', '%', '&', '\'', '*', '+', '-', '.', '^', '_', '`', '|', '~', '0'...'9', 'a'...'z', 'A'...'Z' => {},
            else => return false,
        };
        for (value) |c| if (c == '\r' or c == '\n' or c == 0) return false;
        return true;
    }

    fn invalidHeader(session: *targets.Session, name: []const u8) error{Protocol} {
        var buffer: [256]u8 = undefined;
        const message = std.fmt.bufPrint(&buffer, "Invalid header: {s}", .{name}) catch "Invalid header";
        return session.failWithCode(.invalid_params, message);
    }

    pub fn continueRequest(session: *targets.Session, params: F.continueRequest.Params) !F.continueRequest.Result {
        const held = Holder.of(session) orelse return session.fail(fetch_interception.not_enabled);
        const arena = session.arena.?;
        var overrides: observer.Overrides = .{ .url = params.url, .method = params.method };
        if (params.postData) |data| overrides.body = try decodeBase64(session, data);
        if (params.headers) |headers| {
            const list = try arena.alloc(fetch.network.NetworkRequest.Header, headers.len);
            for (headers, 0..) |h, i| {
                if (!validHeader(h.name, h.value)) return invalidHeader(session, h.name);
                list[i] = .{ .name = h.name, .value = h.value };
            }
            overrides.headers = list;
        }
        try answer(session, held.decide(params.requestId, .{ .@"continue" = overrides }, params.interceptResponse));
        return .{};
    }

    /// FetchHandler::FulfillRequest: the phrase given or the code's
    /// standard one; one of responseHeaders and binaryResponseHeaders.
    pub fn fulfillRequest(session: *targets.Session, params: F.fulfillRequest.Params) !F.fulfillRequest.Result {
        const held = Holder.of(session) orelse return session.fail(fetch_interception.not_enabled);
        const fulfillment = try fulfillmentOf(session, params.responseCode, params.responsePhrase, params.responseHeaders, params.binaryResponseHeaders);
        var with_body = fulfillment;
        with_body.body = if (params.body) |b| try decodeBase64(session, b) else null;
        try answer(session, held.decide(params.requestId, .{ .fulfill = with_body }, null));
        return .{};
    }

    fn fulfillmentOf(session: *targets.Session, code: i64, phrase: ?[]const u8, response_headers: ?[]const F.HeaderEntry, binary: ?[]const u8) !observer.Fulfillment {
        const arena = session.arena.?;
        const status_phrase = phrase orelse (if (code >= 0 and code <= 999) fetch_interception.reasonPhrase(@intCast(code)) else "");
        if (status_phrase.len == 0 or code < 0 or code > 999) return session.failWithCode(.invalid_params, "Invalid http status code or phrase");
        var headers: std.ArrayList(fetch.network.NetworkResponse.Header) = .empty;
        if (response_headers) |given| {
            if (binary != null) return session.failWithCode(.invalid_params, "Only one of responseHeaders or binaryHeaders may be present");
            for (given) |h| {
                if (!validHeader(h.name, h.value)) return invalidHeader(session, h.name);
                try headers.append(arena, .{ .name = h.name, .value = h.value });
            }
        } else if (binary) |encoded| {
            // NUL-separated "name: value" lines.
            const raw = try decodeBase64(session, encoded);
            var it = std.mem.splitScalar(u8, raw, 0);
            while (it.next()) |line| {
                const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
                try headers.append(arena, .{ .name = std.mem.trim(u8, line[0..colon], " "), .value = std.mem.trim(u8, line[colon + 1 ..], " ") });
            }
        }
        return .{ .status = @intCast(code), .status_message = status_phrase, .headers = headers.items, .body = null };
    }

    pub fn failRequest(session: *targets.Session, params: F.failRequest.Params) !F.failRequest.Result {
        const held = Holder.of(session) orelse return session.fail(fetch_interception.not_enabled);
        const reason: observer.FailReason = switch (params.errorReason) {
            .Failed => .failed,
            .Aborted => .aborted,
            .TimedOut => .timed_out,
            .AccessDenied => .access_denied,
            .ConnectionClosed => .connection_closed,
            .ConnectionReset => .connection_reset,
            .ConnectionRefused => .connection_refused,
            .ConnectionAborted => .connection_aborted,
            .ConnectionFailed => .connection_failed,
            .NameNotResolved => .name_not_resolved,
            .InternetDisconnected => .internet_disconnected,
            .AddressUnreachable => .address_unreachable,
            .BlockedByClient => .blocked_by_client,
            .BlockedByResponse => .blocked_by_response,
        };
        try answer(session, held.decide(params.requestId, .{ .fail = reason }, null));
        return .{};
    }

    /// FetchHandler::ContinueResponse: a code with headers is a fulfill
    /// keeping the original body; nothing changed is a plain continue;
    /// anything else is refused.
    pub fn continueResponse(session: *targets.Session, params: F.continueResponse.Params) !F.continueResponse.Result {
        const held = Holder.of(session) orelse return session.fail(fetch_interception.not_enabled);
        const has_headers = params.responseHeaders != null or params.binaryResponseHeaders != null;
        if (params.responseCode != null and has_headers) {
            const fulfillment = try fulfillmentOf(session, params.responseCode.?, params.responsePhrase, params.responseHeaders, params.binaryResponseHeaders);
            try answer(session, held.decide(params.requestId, .{ .fulfill = fulfillment }, null));
            return .{};
        }
        if (params.responseCode == null and params.responsePhrase == null and !has_headers) {
            try answer(session, held.decide(params.requestId, .{ .@"continue" = .{} }, null));
            return .{};
        }
        return session.fail("Cannot override only status or headers, both should be provided");
    }

    /// The answer to a Fetch.authRequired.
    pub fn continueWithAuth(session: *targets.Session, params: F.continueWithAuth.Params) !F.continueWithAuth.Result {
        const held = Holder.of(session) orelse return session.fail(fetch_interception.not_enabled);
        const response = params.authChallengeResponse;
        const auth: observer.AuthAnswer = switch (response.response) {
            .Default => .default,
            .CancelAuth => .cancel,
            .ProvideCredentials => .{ .provide = .{ .username = response.username orelse "", .password = response.password orelse "" } },
        };
        try answer(session, held.decide(params.requestId, .{ .auth = auth }, null));
        return .{};
    }

    pub fn getResponseBody(session: *targets.Session, params: F.getResponseBody.Params, reply: Reply(F.getResponseBody)) !void {
        const held = Holder.of(session) orelse return session.fail(fetch_interception.not_enabled);
        held.getResponseBody(params.requestId, reply);
    }
};

/// Fetch on a shared or service worker's session: every command on the
/// devtools thread (server.zig). Fetch.enable and Fetch.disable set the
/// session's patterns in its worker's holds (worker_fetch_observer.zig),
/// which only a service worker's requests are held against - a shared
/// worker's pause on the browser session in Chrome (result-chrome-6.txt;
/// queue 202); the decisions are the page's commands, on the worker's
/// holds.
pub const WorkerHandlers = struct {
    pub const Fetch = struct {
        pub fn enable(session: *targets.Session, params: F.enable.Params) !F.enable.Result {
            const half = session.worker orelse return session.fail("Target is closing");
            if (emptyWithAuth(params)) return session.failWithCode(.invalid_params, empty_with_auth);
            const patterns = try parsePatterns(half.allocator, params.patterns);
            // Taken whatever happens (freed when the worker has ended).
            worker_fetch_observer.enable(half, patterns, params.handleAuthRequests orelse false);
            return .{};
        }

        /// Fetch.disable: what the session holds goes on as it was (the
        /// interceptor's Detach), its patterns go.
        pub fn disable(session: *targets.Session, _: F.disable.Params) !F.disable.Result {
            const half = session.worker orelse return session.fail("Target is closing");
            worker_fetch_observer.disable(half);
            return .{};
        }

        pub const continueRequest = DevtoolsThread.continueRequest;
        pub const fulfillRequest = DevtoolsThread.fulfillRequest;
        pub const failRequest = DevtoolsThread.failRequest;
        pub const continueResponse = DevtoolsThread.continueResponse;
        pub const continueWithAuth = DevtoolsThread.continueWithAuth;
        pub const getResponseBody = DevtoolsThread.getResponseBody;
    };
};

/// Fetch on the browser target (lane cdp2 F3c2c, queue 202; [ruling
/// cdp2-9]): every command on the devtools thread. Its patterns go in the
/// server's one list (fetch_interception.BrowserFetch), which a worker's
/// thread reads as it holds a request; Chrome's browser session takes the
/// requests of the workers made while it is enabled, after their own
/// targets' sessions (devtools_instrumentation.cc
/// WillCreateURLLoaderFactoryParams::Run; probes tmp/probes/cdp2/probe9*.mjs),
/// and the requests of the pages whose factories are made while it is
/// enabled - a navigation as it starts, a document at its commit, a page's
/// frames and dedicated workers again when a session on the page enables or
/// disables Fetch (lane cdp3 F3c2d; tmp/probes/cdp3/probe10.mjs, probe11.mjs;
/// fetch_interception.zig holdPage, remakeFactories).
pub const BrowserHandlers = struct {
    pub const Fetch = struct {
        /// A tab session shares the browser target's handler set
        /// (server.zig `devtools_side`) but has no Fetch domain: dispatch's
        /// own answer for a command it does not know.
        fn browserOnly(session: *targets.Session, comptime method: []const u8) !void {
            if (session.kind != .browser) return session.failWithCode(.method_not_found, "'" ++ method ++ "' wasn't found");
        }

        pub fn enable(session: *targets.Session, params: F.enable.Params) !F.enable.Result {
            try browserOnly(session, F.enable.method);
            if (emptyWithAuth(params)) return session.failWithCode(.invalid_params, empty_with_auth);
            const server = serverOf(session);
            const patterns = try parsePatterns(server.allocator, params.patterns);
            // Taken whatever happens.
            fetch_interception.enableBrowser(server.browser_fetch, session, session.link, server.allocator, patterns, params.handleAuthRequests orelse false);
            return .{};
        }

        /// Fetch.disable: what the session holds goes on as it was (the
        /// interceptor's Detach), and an enable after it reaches only the
        /// workers made after that (Chrome's factory rule: probe9c step 10).
        pub fn disable(session: *targets.Session, _: F.disable.Params) !F.disable.Result {
            try browserOnly(session, F.disable.method);
            const server = serverOf(session);
            const doors = try server.contextDoors(session.arena.?);
            const sides = try server.contextSides(session.arena.?);
            fetch_interception.disableBrowser(server.browser_fetch, doors, sides, session);
            return .{};
        }

        pub fn continueRequest(session: *targets.Session, params: F.continueRequest.Params) !F.continueRequest.Result {
            try browserOnly(session, F.continueRequest.method);
            return DevtoolsThread.continueRequest(session, params);
        }

        pub fn fulfillRequest(session: *targets.Session, params: F.fulfillRequest.Params) !F.fulfillRequest.Result {
            try browserOnly(session, F.fulfillRequest.method);
            return DevtoolsThread.fulfillRequest(session, params);
        }

        pub fn failRequest(session: *targets.Session, params: F.failRequest.Params) !F.failRequest.Result {
            try browserOnly(session, F.failRequest.method);
            return DevtoolsThread.failRequest(session, params);
        }

        pub fn continueResponse(session: *targets.Session, params: F.continueResponse.Params) !F.continueResponse.Result {
            try browserOnly(session, F.continueResponse.method);
            return DevtoolsThread.continueResponse(session, params);
        }

        pub fn continueWithAuth(session: *targets.Session, params: F.continueWithAuth.Params) !F.continueWithAuth.Result {
            try browserOnly(session, F.continueWithAuth.method);
            return DevtoolsThread.continueWithAuth(session, params);
        }

        pub fn getResponseBody(session: *targets.Session, params: F.getResponseBody.Params, reply: Reply(F.getResponseBody)) !void {
            try browserOnly(session, F.getResponseBody.method);
            return DevtoolsThread.getResponseBody(session, params, reply);
        }
    };
};

test "a header's name is a token and its value has no CR, LF or NUL" {
    try std.testing.expect(DevtoolsThread.validHeader("x-crane", "yes"));
    try std.testing.expect(!DevtoolsThread.validHeader("bad name", "v"));
    try std.testing.expect(!DevtoolsThread.validHeader("x", "a\r\nb"));
    try std.testing.expect(!DevtoolsThread.validHeader("", "v"));
}

// ============================================================================
// Across a renderer's crash (GH #420; page_domains.Carried)
// ============================================================================

/// FetchHandler's state, the browser's: Fetch enabled with its patterns and
/// handleAuthRequests (a copy of the door's: fetch_interception.
/// pageFetchCopy), enabled again on the tab's new Browser.
pub const Carry = struct {
    /// OWNED (the session's allocator); null: Fetch was not enabled.
    patterns: ?[]Pattern = null,
    handle_auth: bool = false,
};

pub fn carryOut(session: *PageSession, carry: *Carry) void {
    if (!session.fetch_enabled.load(.acquire)) return;
    const side = session.side orelse return;
    const copy = fetch_interception.pageFetchCopy(side, session, session.allocator) orelse return;
    carry.* = .{ .patterns = copy.patterns, .handle_auth = copy.handle_auth };
}

pub fn carryIn(session: *PageSession, carry: *Carry) void {
    const patterns = carry.patterns orelse return;
    carry.patterns = null;
    const side = session.side orelse return freePatterns(session.allocator, patterns);
    fetch_interception.enablePage(side, session, patterns, carry.handle_auth);
    session.fetch_enabled.store(true, .release);
    fetch_interception.remakeFactories(side, session.tab);
}

pub fn freeCarry(allocator: std.mem.Allocator, carry: *Carry) void {
    if (carry.patterns) |patterns| freePatterns(allocator, patterns);
    carry.* = .{};
}
