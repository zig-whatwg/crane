//! The Network domain on page sessions (tmp/plans/cdp-part1-design.md 3.9):
//! the session's switches and its kept bodies. The events come from the
//! Browser's fetch observer (src/devtools/fetch_observer.zig), which reports a
//! request to every session of its tab with Network enabled - Blink's
//! InspectorNetworkAgent, enabled per session (third_party/blink/renderer/
//! core/inspector/inspector_network_agent.cc) - and keeps each request's
//! bodies in the session's NetworkResources (network_resources.zig: Blink's
//! NetworkResourcesData) for getResponseBody and getRequestPostData.

const std = @import("std");
const runtime = @import("runtime");
const dom = @import("dom");
const interfaces = @import("interfaces");
const PageSession = @import("../page_session.zig").PageSession;
const protocol = @import("../protocol/root.zig");
const network_resources = @import("../network_resources.zig");
const fetch_observer = @import("../fetch_observer.zig");
const frames = @import("../frames.zig");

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

/// Chrome's NetworkHandler::SetUserAgentOverride: the tab's user agent, as
/// Emulation.setUserAgentOverride sets it (the same host override: Chrome
/// applies both to the tab's requests and navigator).
pub fn setUserAgentOverride(session: *PageSession, params: N.setUserAgentOverride.Params) !N.setUserAgentOverride.Result {
    const bc = frames.navigable(session, session.tab) orelse return session.fail("Target is not a page");
    try bc.host_overrides.setUserAgent(bc.allocator, @intFromPtr(session), params.userAgent, params.platform, params.acceptLanguage);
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
    const bc = frames.navigable(session, session.tab) orelse return session.fail("Target is not a page");
    const arena = session.arena.?;
    const rules = try arena.alloc(host_overrides.NetworkRule, params.matchedNetworkConditions.len);
    @memset(rules, .{});
    // The compiled patterns go when the call ends: host_overrides keeps
    // copies of them.
    defer for (rules) |r| if (r.matcher) |m| m.destroy(bc.allocator);
    for (params.matchedNetworkConditions, rules) |c, *out| {
        if (c.urlPattern.len > 0) {
            out.matcher = PatternMatcher.create(bc.allocator, c.urlPattern) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.ParseFailed => return session.failWithCode(.invalid_params, try std.fmt.allocPrint(arena, "Pattern \"{s}\" failed to parse as a URLPattern.", .{c.urlPattern})),
            };
        }
        out.url_pattern = c.urlPattern;
        out.conditions = .{
            .offline = params.offline orelse c.offline orelse false,
            .latency_ms = latencyMs(c.latency),
            .download_bps = throughputBps(c.downloadThroughput),
            .upload_bps = throughputBps(c.uploadThroughput),
        };
    }
    // Kept on the session; on the tab only while Network is enabled.
    const state = &session.states.Network;
    try state.rules.setNetworkConditions(session.allocator, @intFromPtr(session), rules);
    if (state.enabled) try applyRules(session);
    const ids = try arena.alloc([]const u8, params.matchedNetworkConditions.len);
    for (ids) |*id| {
        var bytes: [16]u8 = undefined;
        @import("platform").fillRandom(&bytes);
        const hex = std.fmt.bytesToHex(bytes, .upper);
        id.* = try arena.dupe(u8, &hex);
    }
    return .{ .ruleIds = ids };
}

/// Chrome's deprecated Network.emulateNetworkConditions: combines
/// overrideNetworkState (updating navigator.onLine + online/offline events)
/// with a single global request rule.
pub fn emulateNetworkConditions(session: *PageSession, params: N.emulateNetworkConditions.Params) !N.emulateNetworkConditions.Result {
    const bc = frames.navigable(session, session.tab) orelse return session.fail("Target is not a page");
    if (params.latency < 0) return session.failWithCode(.invalid_params, "Latency cannot be negative");
    const owner: host_overrides.Owner = @intFromPtr(session);
    const cond: host_overrides.NetworkConditions = .{
        .offline = params.offline,
        .latency_ms = latencyMs(params.latency),
        .download_bps = throughputBps(params.downloadThroughput),
        .upload_bps = throughputBps(params.uploadThroughput),
    };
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

/// A rule's urlPattern compiled as Chrome's network service compiles it -
/// url_pattern::SimpleUrlPatternMatcher::Create(pattern, base_url=nullptr)
/// (components/url_pattern/simple_url_pattern_matcher.h): a URLPattern
/// constructor string with no base URL, matched with no engine
/// (urlpattern's null realm: no regexp group, no ignoreCase, `test`
/// only) - so on any thread. Behind fetch's UrlMatcher (fetch does not
/// import URLPattern).
const PatternMatcher = struct {
    pattern: urlpattern.URLPattern,

    const vtable: fetch_request.UrlMatcher.VTable = .{ .matches = matches, .clone = clone, .destroy = destroy };

    fn create(allocator: std.mem.Allocator, text: []const u8) error{ ParseFailed, OutOfMemory }!fetch_request.UrlMatcher {
        var pattern = urlpattern.URLPattern.create(allocator, null, .{ .string = text }, .{}) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            else => error.ParseFailed,
        };
        errdefer pattern.deinit(allocator);
        const self = try allocator.create(PatternMatcher);
        self.* = .{ .pattern = pattern };
        return .{ .ptr = self, .vtable = &vtable };
    }

    fn matches(ptr: *anyopaque, allocator: std.mem.Allocator, url: []const u8) std.mem.Allocator.Error!bool {
        const self: *PatternMatcher = @ptrCast(@alignCast(ptr));
        return urlpattern.testMatch(allocator, null, &self.pattern, url, null) catch |err| switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            // Not a URL (SimpleUrlPatternMatcher::Match takes a GURL), or a
            // component the engine-free matcher cannot run: no match.
            else => false,
        };
    }

    fn clone(ptr: *anyopaque, allocator: std.mem.Allocator) std.mem.Allocator.Error!fetch_request.UrlMatcher {
        const self: *PatternMatcher = @ptrCast(@alignCast(ptr));
        var pattern = try self.pattern.clone(allocator);
        errdefer pattern.deinit(allocator);
        const copy = try allocator.create(PatternMatcher);
        copy.* = .{ .pattern = pattern };
        return .{ .ptr = copy, .vtable = &vtable };
    }

    fn destroy(ptr: *anyopaque, allocator: std.mem.Allocator) void {
        const self: *PatternMatcher = @ptrCast(@alignCast(ptr));
        self.pattern.deinit(allocator);
        allocator.destroy(self);
    }
};

fn latencyMs(latency: f64) u32 {
    if (!std.math.isFinite(latency) or latency <= 0) return 0;
    const rounded = @round(latency);
    if (rounded >= @as(f64, @floatFromInt(std.math.maxInt(u32)))) return std.math.maxInt(u32);
    return @intFromFloat(rounded);
}

fn throughputBps(throughput: f64) u64 {
    if (!std.math.isFinite(throughput) or throughput <= 0) return 0;
    const rounded = @round(throughput);
    if (rounded >= 1e15) return 1_000_000_000_000_000;
    return @intFromFloat(rounded);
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
        if (!validHeaderName(entry.key_ptr.*)) return session.failWithCode(.invalid_params, "Invalid header name");
        if (!validHeaderValue(value.string)) return session.failWithCode(.invalid_params, "Invalid header value");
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

const host_overrides = @import("html").window.host_overrides;
const urlpattern = @import("urlpattern");
const fetch_request = @import("fetch").internal.request;

/// net::HttpUtil::IsValidHeaderName: a non-empty RFC 7230 token.
fn validHeaderName(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name) |c| switch (c) {
        '!', '#', '$', '%', '&', '\'', '*', '+', '-', '.', '^', '_', '`', '|', '~' => {},
        else => if (!std.ascii.isAlphanumeric(c)) return false,
    };
    return true;
}

/// net::HttpUtil::IsValidHeaderValue: no NUL, CR or LF.
fn validHeaderValue(value: []const u8) bool {
    for (value) |c| if (c == 0 or c == '\r' or c == '\n') return false;
    return true;
}
