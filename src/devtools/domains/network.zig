//! The Network domain on page sessions (tmp/plans/cdp-part1-design.md 3.9):
//! the session's switches and its kept bodies. The events come from the
//! Browser's fetch observer (src/devtools/fetch_observer.zig), which reports a
//! request to every session of its tab with Network enabled - Blink's
//! InspectorNetworkAgent, enabled per session (third_party/blink/renderer/
//! core/inspector/inspector_network_agent.cc) - and keeps each request's
//! bodies in the session's NetworkResources (network_resources.zig: Blink's
//! NetworkResourcesData) for getResponseBody and getRequestPostData.

const std = @import("std");
const Allocator = std.mem.Allocator;
const runtime = @import("runtime");
const dom = @import("dom");
const interfaces = @import("interfaces");
const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const network_resources = @import("../network_resources.zig");
const fetch_observer = @import("../fetch_observer.zig");
const frames = @import("../frames.zig");
const rules_mod = @import("network_rules.zig");

const N = protocol.Network;
const NetworkResources = network_resources.NetworkResources;

/// Per-session state of the domain.
pub const State = struct {
    enabled: bool = false,
    /// Network.setCacheDisabled: the tab's requests go past the HTTP cache.
    cache_disabled: bool = false,
    /// Network.enable's maxPostDataSize: requestWillBeSent's postData only
    /// for a body no longer than it (0: any - Blink's max_post_data_size_
    /// default).
    max_post_data_size: u64 = 0,
    /// The kept bodies, while Network is enabled; null before.
    resources: ?NetworkResources = null,
    /// Network.setExtraHTTPHeaders' set (Chrome's NetworkHandler
    /// extra_headers_), kept while Network is disabled too: the tab's
    /// requests carry it only while Network is enabled (`applyHeaders`).
    /// OWNED (session.allocator).
    extra_headers: []host_overrides.ExtraHeader = &.{},
    /// The session's emulateNetworkConditionsByRule / emulateNetworkConditions
    /// rules, kept while Network is disabled too: the tab's requests follow
    /// them only while Network is enabled (`applyRules`), and
    /// Network.disable clears them. Chrome 157: rules set before enable
    /// take effect at enable without being sent again, and disable clears
    /// them (NetworkHandler::Disable's SetNetworkConditions({}, false); the
    /// renderer tags a request with its throttling profile only through an
    /// enabled Network agent) - raw-CDP probe, lane mcp4 F1-follow-up
    /// ([ruling mcp4-F1b]), tmp/probes/mcp4-workers/result-3.txt. Only the
    /// record's network rules are used; OWNED (session.allocator).
    rules: host_overrides.HostOverrides = .{},
};

fn clear(session: *PageSession) void {
    const state = &session.states.Network;
    if (state.resources) |*r| r.deinit();
    dropHeaders(session);
    dropNetworkEmulation(session);
    freeHeaders(session);
    state.rules.freeNetworkConditions(session.allocator);
    state.* = .{};
}

/// Clear this session's network emulation overrides on its tab, firing a
/// trusted `online` event if navigator.onLine transitioned back to online.
fn dropNetworkEmulation(session: *PageSession) void {
    const bc = frames.navigable(session, session.tab) orelse return;
    const owner: host_overrides.Owner = @intFromPtr(session);
    if (bc.host_overrides.network_conditions_owner == owner) {
        bc.host_overrides.freeNetworkConditions(bc.allocator);
    }
    if (bc.host_overrides.network_state_owner == owner) {
        if (bc.host_overrides.setNetworkStateOffline(0, false)) {
            fireOnlineOfflineEvent(session, bc, "online");
        }
    }
}

/// The session's extra headers onto its tab, which every request of its
/// documents then carries: Chrome applies a session's headers only while
/// its Network domain is enabled (devtools_instrumentation.cc
/// ApplyNetworkRequestOverrides skips a NetworkHandler that is not
/// enabled; Blink's InspectorNetworkAgent::PrepareRequest is reached only
/// through an enabled agent).
fn applyHeaders(session: *PageSession) !void {
    const bc = frames.navigable(session, session.tab) orelse return;
    try bc.host_overrides.setExtraHeaders(bc.allocator, @intFromPtr(session), session.states.Network.extra_headers);
}

/// The session's kept rules onto its tab (or, with none, the session's
/// rules off it), while Network is enabled.
fn applyRules(session: *PageSession) !void {
    const bc = frames.navigable(session, session.tab) orelse return;
    try bc.host_overrides.setNetworkConditions(bc.allocator, @intFromPtr(session), session.states.Network.rules.network_rules);
}

/// The tab's extra headers, when they are this session's, off it.
fn dropHeaders(session: *PageSession) void {
    const bc = frames.navigable(session, session.tab) orelse return;
    if (bc.host_overrides.extra_headers_owner != @intFromPtr(session)) return;
    // An empty set allocates nothing: it cannot fail.
    bc.host_overrides.setExtraHeaders(bc.allocator, @intFromPtr(session), &.{}) catch {};
}

fn freeHeaders(session: *PageSession) void {
    const state = &session.states.Network;
    for (state.extra_headers) |header| {
        session.allocator.free(header.name);
        session.allocator.free(header.value);
    }
    if (state.extra_headers.len > 0) session.allocator.free(state.extra_headers);
    state.extra_headers = &.{};
}

/// Blink's InspectorNetworkAgent::enable: the buffer limits (defaults
/// kDefaultTotalBufferSize / kDefaultResourceBufferSize) and the post data
/// limit, then the agent on.
pub fn enable(session: *PageSession, params: N.enable.Params) !N.enable.Result {
    const state = &session.states.Network;
    const total: u64 = if (params.maxTotalBufferSize) |v| @intCast(@max(v, 0)) else network_resources.default_total_buffer_size;
    const one: u64 = if (params.maxResourceBufferSize) |v| @intCast(@max(v, 0)) else network_resources.default_resource_buffer_size;
    if (state.resources == null) state.resources = NetworkResources.init(session.allocator);
    state.resources.?.setLimits(total, one);
    state.max_post_data_size = if (params.maxPostDataSize) |v| @intCast(@max(v, 0)) else 0;
    state.enabled = true;
    // Headers and rules set while disabled apply from now on.
    if (state.extra_headers.len > 0) try applyHeaders(session);
    if (state.rules.network_rules.len > 0) try applyRules(session);
    return .{};
}

/// Chrome's NetworkHandler::Disable: the agent off and its extra headers
/// cleared (`extra_headers_.clear()`).
pub fn disable(session: *PageSession, _: N.disable.Params) !N.disable.Result {
    clear(session);
    return .{};
}

pub fn sessionEnded(session: *PageSession) void {
    clear(session);
}

pub fn setCacheDisabled(session: *PageSession, params: N.setCacheDisabled.Params) !N.setCacheDisabled.Result {
    session.states.Network.cache_disabled = params.cacheDisabled;
    return .{};
}

/// A main-frame commit of the session's tab: every kept record goes but
/// the committing navigation's (InspectorNetworkAgent::DidCommitLoad ->
/// NetworkResourcesData::Clear(loader id)).
pub fn onNavigation(session: *PageSession, milestone: *const frames.Milestone) void {
    if (milestone.navigable_id != session.tab) return;
    switch (milestone.event) {
        .committed => if (session.states.Network.resources) |*r| r.clearExcept(milestone.navigation_id),
        else => {},
    }
}

/// Blink's InspectorNetworkAgent::GetResponseBody, its messages.
pub fn getResponseBody(session: *PageSession, params: N.getResponseBody.Params) !N.getResponseBody.Result {
    const resources = if (session.states.Network.resources) |*r| r else return session.fail("No resource with given identifier found");
    const id = fetch_observer.parseRequestId(session, params.requestId) orelse return session.fail("No resource with given identifier found");
    switch (resources.body(id)) {
        .unknown => return session.fail("No resource with given identifier found"),
        .evicted => return session.fail("Request content was evicted from inspector cache"),
        .none => return session.fail("No data found for resource with given identifier"),
        .content => |c| {
            const reported = try network_resources.reportedBody(session.arena.?, c.bytes, c.resource.mime_type, c.resource.charset);
            return .{ .body = reported.text, .base64Encoded = reported.base64 };
        },
    }
}

/// Blink's InspectorNetworkAgent::getRequestPostData, its messages: the
/// body as sent, UTF-8 text or base64.
pub fn getRequestPostData(session: *PageSession, params: N.getRequestPostData.Params) !N.getRequestPostData.Result {
    const resources = if (session.states.Network.resources) |*r| r else return session.fail("No resource with given id was found");
    const id = fetch_observer.parseRequestId(session, params.requestId) orelse return session.fail("No resource with given id was found");
    var known = false;
    const data = resources.postData(id, &known);
    if (!known) return session.fail("No resource with given id was found");
    const bytes = data orelse return session.fail("No post data available for the request");
    if (bytes.len == 0) return session.fail("No post data available for the request");
    const reported = try network_resources.reportedPostData(session.arena.?, bytes);
    return .{ .postData = reported.text, .base64Encoded = reported.base64 };
}

/// Network.setUserAgentOverride is Emulation.setUserAgentOverride:
/// browser_protocol.pdl declares it `redirect Emulation`, so Chrome answers
/// it with EmulationHandler::SetUserAgentOverride - the same checks, the
/// same override, its userAgentMetadata included (GH #501).
pub fn setUserAgentOverride(session: *PageSession, params: N.setUserAgentOverride.Params) !N.setUserAgentOverride.Result {
    _ = try @import("emulation.zig").setUserAgentOverride(session, .{
        .userAgent = params.userAgent,
        .acceptLanguage = params.acceptLanguage,
        .platform = params.platform,
        .userAgentMetadata = params.userAgentMetadata,
    });
    return .{};
}

/// Chrome's NetworkHandler::CanEmulateNetworkConditions: Crane supports
/// network condition emulation.
pub fn canEmulateNetworkConditions(_: *PageSession, _: N.canEmulateNetworkConditions.Params) !N.canEmulateNetworkConditions.Result {
    return .{ .result = true };
}

/// Blink's InspectorNetworkAgent::overrideNetworkState: overrides
/// navigator.onLine (navigator.connection is not shipped by Crane) and fires
/// trusted `offline` / `online` events on every window of the tab when the
/// effective online state toggles (matching Blink's
/// NetworkStateNotifier::OnNetworkStateChanged).
pub fn overrideNetworkState(session: *PageSession, params: N.overrideNetworkState.Params) !N.overrideNetworkState.Result {
    const bc = frames.navigable(session, session.tab) orelse return session.fail("Target is not a page");
    const changed = bc.host_overrides.setNetworkStateOffline(@intFromPtr(session), params.offline);
    if (changed) fireOnlineOfflineEvent(session, bc, if (params.offline) "offline" else "online");
    return .{};
}

/// Chrome's NetworkHandler::EmulateNetworkConditionsByRule
/// (content/browser/devtools/protocol/network_handler.cc, Chromium
/// 157.0.8103.78; BSD, reproduced): installs the URL rules on the tab's
/// host_overrides without modifying navigator.onLine, and returns one
/// 32-uppercase-hex rule id per matchedNetworkConditions entry. Measured
/// against Chrome for Testing 157 over raw CDP (lane mcp4 probe,
/// tmp/probes/mcp4-netrules, 2:14 AM ET 2026-12-02):
/// - each non-empty urlPattern must be a URLPattern constructor string
///   url_pattern::SimpleUrlPatternMatcher takes (no base URL, no regexp
///   group), else InvalidParams `Pattern "<p>" failed to parse as a
///   URLPattern.` - before any rule is installed (probe A2-A4, A7, A9);
/// - a top-level `offline` replaces each rule's own flag
///   (`offline.has_value() ? offline.value() : GetOffline(false)`); it
///   reaches no request no rule matches (probe B2, B3, B10). Chrome also
///   hands it to SetNetworkConditions as the service worker's offline
///   state (emulateOfflineServiceWorker defaulting to it), which
///   BackgroundSyncRestorer applies only to a service-worker target's
///   background sync; this handler answers page targets alone;
/// - latency is not checked (probe A6; a negative one is no latency here);
/// - a rule with default conditions still matches, shadowing later rules
///   (each rule is its own matcher, throttling_controller.cc).
pub fn emulateNetworkConditionsByRule(session: *PageSession, params: N.emulateNetworkConditionsByRule.Params) !N.emulateNetworkConditionsByRule.Result {
    if (frames.navigable(session, session.tab) == null) return session.fail("Target is not a page");
    const arena = session.arena.?;
    // network_rules.zig compiles them, as for a worker session's.
    const compiled = try rules_mod.compileRules(session.allocator, params);
    const rules = switch (compiled) {
        .rules => |r| r,
        .bad_pattern => |p| return session.failWithCode(.invalid_params, try std.fmt.allocPrint(arena, "Pattern \"{s}\" failed to parse as a URLPattern.", .{p})),
    };
    // The compiled patterns go when the call ends: the session's record
    // keeps copies of them.
    defer rules_mod.freeRules(session.allocator, rules);
    // Kept on the session; on the tab only while Network is enabled.
    const state = &session.states.Network;
    try state.rules.setNetworkConditions(session.allocator, @intFromPtr(session), rules);
    if (state.enabled) try applyRules(session);
    return .{ .ruleIds = try rules_mod.ruleIds(arena, params.matchedNetworkConditions.len) };
}

/// Chrome's deprecated Network.emulateNetworkConditions: combines
/// overrideNetworkState (updating navigator.onLine + online/offline events)
/// with a single global request rule.
pub fn emulateNetworkConditions(session: *PageSession, params: N.emulateNetworkConditions.Params) !N.emulateNetworkConditions.Result {
    const bc = frames.navigable(session, session.tab) orelse return session.fail("Target is not a page");
    if (params.latency < 0) return session.failWithCode(.invalid_params, "Latency cannot be negative");
    const owner: host_overrides.Owner = @intFromPtr(session);
    const cond = rules_mod.conditionsOf(params);
    const changed = bc.host_overrides.setNetworkStateOffline(owner, params.offline);
    // The request rule goes the by-rule way (Chrome: the same
    // SetNetworkConditions, the same renderer tagging): kept on the
    // session, on the tab only while Network is enabled. navigator.onLine
    // above does not wait for it.
    const state = &session.states.Network;
    if (cond.isDefault()) {
        try state.rules.setNetworkConditions(session.allocator, owner, &.{});
    } else {
        const one = [_]host_overrides.NetworkRule{.{ .url_pattern = "", .conditions = cond }};
        try state.rules.setNetworkConditions(session.allocator, owner, &one);
    }
    if (state.enabled) try applyRules(session);
    if (changed) fireOnlineOfflineEvent(session, bc, if (params.offline) "offline" else "online");
    return .{};
}

/// Dispatch a trusted `offline` or `online` Event on every live Window of the
/// tab (top-level and descendant frames). Collects navigable IDs up front and
/// re-resolves each navigable before dispatch so a listener removing an iframe
/// cannot cause a use-after-free.
fn fireOnlineOfflineEvent(session: *PageSession, root_bc: *frames.BrowsingContext, event_type: []const u8) void {
    var descendants: std.ArrayListUnmanaged(*frames.BrowsingContext) = .empty;
    defer descendants.deinit(session.allocator);
    root_bc.collectDescendants(session.allocator, &descendants) catch return;

    var nav_ids: std.ArrayListUnmanaged(u64) = .empty;
    defer nav_ids.deinit(session.allocator);
    for (descendants.items) |bc| nav_ids.append(session.allocator, bc.id) catch return;

    for (nav_ids.items) |nav_id| {
        const target_bc = frames.navigable(session, nav_id) orelse continue;
        const win_ptr = target_bc.active_window orelse continue;
        const window: *runtime.Instance = @ptrCast(@alignCast(win_ptr));
        const event = interfaces.Event.call_constructor(
            window.ctx,
            runtime.DOMString.initInterned(event_type),
            .notPassed(),
        ) catch continue;
        const generation = runtime.SlabAllocator.generationOf(event);
        defer event.releaseIfUnwrapped(generation);
        _ = dom.fire_event.dispatchTrusted(window, event) catch {};
    }
}

/// Chrome's NetworkHandler::SetExtraHTTPHeaders (network_handler.cc;
/// reproduced, BSD - algorithm only): each value a string ("Invalid header
/// value, string expected"), each name a token (net::HttpUtil::
/// IsValidHeaderName: "Invalid header name"), each value free of NUL, CR
/// and LF (IsValidHeaderValue: "Invalid header value"); then they replace
/// the session's set - none clears it - which, while Network is enabled,
/// every request of its tab's documents carries (fetch_job's start, before
/// CORS; Blink's InspectorNetworkAgent::PrepareRequest).
pub fn setExtraHTTPHeaders(session: *PageSession, params: N.setExtraHTTPHeaders.Params) !N.setExtraHTTPHeaders.Result {
    if (frames.navigable(session, session.tab) == null) return session.fail("Target is not a page");
    if (params.headers != .object) return session.failWithCode(.invalid_params, "Invalid parameters");
    const arena = session.arena.?;
    var list: std.ArrayList(host_overrides.ExtraHeader) = .empty;
    var it = params.headers.object.iterator();
    while (it.next()) |entry| {
        const value = entry.value_ptr.*;
        if (value != .string) return session.failWithCode(.invalid_params, "Invalid header value, string expected");
        if (!rules_mod.validHeaderName(entry.key_ptr.*)) return session.failWithCode(.invalid_params, "Invalid header name");
        if (!rules_mod.validHeaderValue(value.string)) return session.failWithCode(.invalid_params, "Invalid header value");
        try list.append(arena, .{ .name = entry.key_ptr.*, .value = value.string });
    }
    // The session's copy, replacing the one it had.
    const allocator = session.allocator;
    const copy = try allocator.alloc(host_overrides.ExtraHeader, list.items.len);
    @memset(copy, .{ .name = "", .value = "" });
    errdefer {
        for (copy) |header| {
            allocator.free(header.name);
            allocator.free(header.value);
        }
        allocator.free(copy);
    }
    for (list.items, copy) |from, *to| {
        to.name = try allocator.dupe(u8, from.name);
        to.value = try allocator.dupe(u8, from.value);
    }
    freeHeaders(session);
    session.states.Network.extra_headers = copy;
    if (session.states.Network.enabled) try applyHeaders(session);
    return .{};
}

// ============================================================================
// Cookies (GH #229): the page session's Browser's jar - its Profile's where
// Browsers share one (Browser.cookie_jar; lane conc1 B1b) - through
// src/devtools/cookies.zig. Chrome's NetworkHandler answers these in the
// browser process for a frame's session; the Network domain need not be
// enabled (the probe: tmp/probes/cookie1/probe1.mjs).
// ============================================================================

fn jarOf(session: *PageSession) ?*cookiestore.CookieJar {
    const browser = session.browser orelse return null;
    return browser.cookie_jar;
}

/// NetworkHandler::GetCookies: the cookies for `urls`, or - with none - for
/// the URL of the page and of each of its frames, breadth first
/// (ComputeCookieURLs: each frame's last committed URL). The page's
/// partition is its top-level document's site.
pub fn getCookies(session: *PageSession, params: N.getCookies.Params) !N.getCookies.Result {
    const jar = jarOf(session) orelse return session.failWithCode(.internal_error, "Internal error");
    const arena = session.arena.?;
    const top = frames.navigable(session, session.tab);
    const top_url: ?[]const u8 = if (top) |bc| if (frames.documentOf(bc)) |document| try frames.documentUrl(arena, document) else null else null;
    const urls: []const []const u8 = params.urls orelse blk: {
        var list: std.ArrayList([]const u8) = .empty;
        var queue: std.ArrayList(*frames.BrowsingContext) = .empty;
        if (top) |bc| try queue.append(arena, bc);
        var next: usize = 0;
        while (next < queue.items.len) : (next += 1) {
            const bc = queue.items[next];
            if (frames.documentOf(bc)) |document| try list.append(arena, try frames.documentUrl(arena, document));
            for (bc.children.items) |child| {
                if (child.is_closed or child.active_window == null) continue;
                try queue.append(arena, child);
            }
        }
        break :blk list.items;
    };
    return .{ .cookies = try cookies.forUrls(arena, jar, urls, top_url) };
}

/// NetworkHandler::GetAllCookies: every cookie of the browser context.
pub fn getAllCookies(session: *PageSession, _: N.getAllCookies.Params) !N.getAllCookies.Result {
    const jar = jarOf(session) orelse return session.failWithCode(.internal_error, "Internal error");
    return .{ .cookies = try cookies.all(session.arena.?, jar) };
}

/// NetworkHandler::DeleteCookies.
pub fn deleteCookies(session: *PageSession, params: N.deleteCookies.Params) !N.deleteCookies.Result {
    const jar = jarOf(session) orelse return session.failWithCode(.internal_error, "Internal error");
    if (try cookies.delete(session.arena.?, jar, params)) |refusal| return session.failWithCode(.invalid_params, refusal.message());
    return .{};
}

/// NetworkHandler::ClearBrowserCookies: every cookie of the browser context.
pub fn clearBrowserCookies(session: *PageSession, _: N.clearBrowserCookies.Params) !N.clearBrowserCookies.Result {
    const jar = jarOf(session) orelse return session.failWithCode(.internal_error, "Internal error");
    cookies.clear(jar);
    return .{};
}

/// Network.setCookie and Network.setCookies, whose params are read here
/// rather than as the generated types: Chrome takes a sameSite or priority
/// string it does not know as the default (cookies.Param).
pub fn dispatchRaw(session: *PageSession, method: []const u8, raw: []const u8) bool {
    const which: SetWhich = if (std.mem.eql(u8, method, N.setCookie.method))
        .set_cookie
    else if (std.mem.eql(u8, method, N.setCookies.method))
        .set_cookies
    else
        return false;
    var arena_state = std.heap.ArenaAllocator.init(session.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const parsed = json_rpc.parse(arena, raw) catch {
        dispatch_mod.sendError(session.link, null, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
        return true;
    };
    const command = switch (parsed) {
        .failure => |f| {
            dispatch_mod.sendError(session.link, f.id, @backingInt(f.code), f.message, null);
            return true;
        },
        .command => |c| c,
    };
    const jar = jarOf(session) orelse {
        dispatch_mod.sendError(session.link, command.id, @backingInt(json_rpc.Code.internal_error), "Internal error", null);
        return true;
    };
    setCookies(session.link, jar, which, &command, arena);
    return true;
}

const SetWhich = enum { set_cookie, set_cookies };

/// Network.setCookie / setCookies on `jar`, answered on `link`.
fn setCookies(link: *SessionLink, jar: *cookiestore.CookieJar, which: SetWhich, command: *const json_rpc.Command, arena: Allocator) void {
    const now_ms = @divFloor(platform.wallNow().ns_since_epoch, std.time.ns_per_ms);
    switch (which) {
        .set_cookie => {
            const param = std.json.parseFromValueLeaky(cookies.Param, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return;
            };
            if (!param.decoded()) {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", null);
                return;
            }
            const outcome = cookies.make(arena, param, @intCast(now_ms)) catch |err| return internalError(link, command.id, err);
            var made = switch (outcome) {
                .made => |m| m,
                .refused => |refusal| {
                    dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), refusal.message(), null);
                    return;
                },
            };
            // NetworkHandler::SetCookie's success: whether the store took it.
            const stored = cookies.store(arena, jar, &made) catch |err| return internalError(link, command.id, err);
            const reply: dispatch_mod.Reply(N.setCookie) = .{ .link = link.retain(), .id = command.id };
            reply.ok(.{ .success = stored });
        },
        .set_cookies => {
            const Params = struct { cookies: []const cookies.Param };
            const params = std.json.parseFromValueLeaky(Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return;
            };
            for (params.cookies) |param| if (!param.decoded()) {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", null);
                return;
            };
            const accepted = cookies.setAll(arena, jar, params.cookies, @intCast(now_ms)) catch |err| return internalError(link, command.id, err);
            if (!accepted) {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid cookie fields", null);
                return;
            }
            const reply: dispatch_mod.Reply(N.setCookies) = .{ .link = link.retain(), .id = command.id };
            reply.ok(.{});
        },
    }
}

fn internalError(link: *SessionLink, id: i64, err: anyerror) void {
    const message: []const u8 = if (err == error.OutOfMemory) "Out of memory" else @errorName(err);
    dispatch_mod.sendError(link, id, @backingInt(json_rpc.Code.internal_error), message, null);
}

/// A crashed tab's cookie commands (GH #420), answered on the devtools
/// thread from the cookies its crash kept (browser_side.CrashKeep.jar), as
/// Chrome's NetworkHandler answers them from the browser context while the
/// renderer is gone (wpt-results/lanes/crash420/evidence/probe/
/// result2-chrome-state.txt): getCookies with no URLs has no frame to read
/// them from - none. False for any other method.
pub fn answerWithJar(link: *SessionLink, jar: *cookiestore.CookieJar, method: []const u8, raw: []const u8, allocator: Allocator) bool {
    const Which = enum { get_all, get, delete, clear, set_cookie, set_cookies };
    const which: Which = if (std.mem.eql(u8, method, N.getAllCookies.method)) .get_all else if (std.mem.eql(u8, method, N.getCookies.method)) .get else if (std.mem.eql(u8, method, N.deleteCookies.method)) .delete else if (std.mem.eql(u8, method, N.clearBrowserCookies.method)) .clear else if (std.mem.eql(u8, method, N.setCookie.method)) .set_cookie else if (std.mem.eql(u8, method, N.setCookies.method)) .set_cookies else return false;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const parsed = json_rpc.parse(arena, raw) catch {
        dispatch_mod.sendError(link, null, @backingInt(json_rpc.Code.internal_error), "Out of memory", null);
        return true;
    };
    const command = switch (parsed) {
        .failure => |f| {
            dispatch_mod.sendError(link, f.id, @backingInt(f.code), f.message, null);
            return true;
        },
        .command => |c| c,
    };
    switch (which) {
        .set_cookie => setCookies(link, jar, .set_cookie, &command, arena),
        .set_cookies => setCookies(link, jar, .set_cookies, &command, arena),
        .get_all => {
            const listed = cookies.all(arena, jar) catch |err| return blk: {
                internalError(link, command.id, err);
                break :blk true;
            };
            const reply: dispatch_mod.Reply(N.getAllCookies) = .{ .link = link.retain(), .id = command.id };
            reply.ok(.{ .cookies = listed });
        },
        .get => {
            const params = std.json.parseFromValueLeaky(N.getCookies.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return true;
            };
            const listed = cookies.forUrls(arena, jar, params.urls orelse &.{}, null) catch |err| return blk: {
                internalError(link, command.id, err);
                break :blk true;
            };
            const reply: dispatch_mod.Reply(N.getCookies) = .{ .link = link.retain(), .id = command.id };
            reply.ok(.{ .cookies = listed });
        },
        .delete => {
            const params = std.json.parseFromValueLeaky(N.deleteCookies.Params, arena, command.params, .{ .ignore_unknown_fields = true }) catch |err| {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), "Invalid parameters", @errorName(err));
                return true;
            };
            const refused = cookies.delete(arena, jar, params) catch |err| return blk: {
                internalError(link, command.id, err);
                break :blk true;
            };
            if (refused) |refusal| {
                dispatch_mod.sendError(link, command.id, @backingInt(json_rpc.Code.invalid_params), refusal.message(), null);
                return true;
            }
            const reply: dispatch_mod.Reply(N.deleteCookies) = .{ .link = link.retain(), .id = command.id };
            reply.ok(.{});
        },
        .clear => {
            cookies.clear(jar);
            const reply: dispatch_mod.Reply(N.clearBrowserCookies) = .{ .link = link.retain(), .id = command.id };
            reply.ok(.{});
        },
    }
    return true;
}

const host_overrides = @import("html").window.host_overrides;
const cookiestore = @import("cookiestore");
const platform = @import("platform");
const cookies = @import("../cookies.zig");
const json_rpc = @import("../json_rpc.zig");
const dispatch_mod = @import("../dispatch.zig");
const SessionLink = @import("../outbound.zig").SessionLink;

// ============================================================================
// Across a renderer's crash (GH #420; page_domains.Carried)
// ============================================================================

/// NetworkHandler's and InspectorNetworkAgent's state a crashed tab's reload
/// restores: enabled with its limits, the cache bypass, the extra headers
/// and conditions rules (the browser's), and the tab's offline state when
/// this session set it. Kept bodies are the crashed renderer's: gone.
pub const Carry = struct {
    enabled: bool = false,
    cache_disabled: bool = false,
    max_post_data_size: u64 = 0,
    max_total: u64 = network_resources.default_total_buffer_size,
    max_resource: u64 = network_resources.default_resource_buffer_size,
    /// OWNED: moved from the state.
    extra_headers: []host_overrides.ExtraHeader = &.{},
    rules: host_overrides.HostOverrides = .{},
    offline: bool = false,
};

pub fn carryOut(session: *PageSession, carry: *Carry) void {
    const s = &session.states.Network;
    carry.* = .{
        .enabled = s.enabled,
        .cache_disabled = s.cache_disabled,
        .max_post_data_size = s.max_post_data_size,
        .extra_headers = s.extra_headers,
        .rules = s.rules,
    };
    if (s.resources) |r| {
        carry.max_total = r.max_total;
        carry.max_resource = r.max_resource;
    }
    s.extra_headers = &.{};
    s.rules = .{};
    if (frames.navigable(session, session.tab)) |bc| {
        carry.offline = bc.host_overrides.network_state_owner == @intFromPtr(session) and bc.host_overrides.network_state_offline;
    }
}

pub fn carryIn(session: *PageSession, carry: *Carry) void {
    const s = &session.states.Network;
    s.cache_disabled = carry.cache_disabled;
    s.max_post_data_size = carry.max_post_data_size;
    freeHeaders(session);
    s.extra_headers = carry.extra_headers;
    carry.extra_headers = &.{};
    s.rules.freeNetworkConditions(session.allocator);
    s.rules = carry.rules;
    carry.rules = .{};
    if (carry.enabled) {
        if (s.resources == null) s.resources = NetworkResources.init(session.allocator);
        s.resources.?.setLimits(carry.max_total, carry.max_resource);
        s.enabled = true;
        if (s.extra_headers.len > 0) applyHeaders(session) catch {};
        if (s.rules.network_rules.len > 0) applyRules(session) catch {};
    }
    if (carry.offline) if (frames.navigable(session, session.tab)) |bc| {
        _ = bc.host_overrides.setNetworkStateOffline(@intFromPtr(session), true);
    };
}

pub fn freeCarry(allocator: Allocator, carry: *Carry) void {
    for (carry.extra_headers) |h| {
        allocator.free(h.name);
        allocator.free(h.value);
    }
    if (carry.extra_headers.len > 0) allocator.free(carry.extra_headers);
    carry.rules.freeNetworkConditions(allocator);
    carry.* = .{};
}
