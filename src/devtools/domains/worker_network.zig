//! The Network domain on worker sessions (CDP worker targets, GH #87, batch
//! F3b), on the worker's thread - and the two neighbours Puppeteer's and the
//! probes' clients send a worker session: Emulation (its user agent) and
//! Fetch (shared and service workers). What a worker target's session sets
//! reaches that worker's own requests. Chrome: each worker target is its
//! own override and throttling client - rules sent to a dedicated worker's
//! session block its fetch, the page session's do not (lane mcp4's probe,
//! tmp/probes/mcp4-workers/result-3.txt) - and one NetworkHandler serves
//! every target type (content/browser/devtools/protocol/network_handler.cc),
//! so the checks and answers are the page's (network_rules.zig). Lane
//! cdpworker1's probes (Chrome for Testing 157.0.8103.78,
//! tmp/probes/cdpworker1/result-chrome-1.txt, result-chrome-3.txt):
//! - rules and extra headers apply only while Network is enabled, and
//!   Network.disable clears them (as on a page: lane mcp4's F1 follow-up);
//! - Network.setUserAgentOverride and Emulation.setUserAgentOverride change
//!   the worker's requests' User-Agent, not its navigator.userAgent;
//! - Fetch.enable answers on shared and service worker sessions and is
//!   "'Fetch.enable' wasn't found" on a dedicated worker's (ruling
//!   cdpworker1-9, amended); Emulation.setDeviceMetricsOverride is
//!   "Operation is only supported for pages, not workers".
//!
//! The overrides are the worker's own record (its WorkerHost's
//! devtools_overrides, html.worker_inspection.Overrides): each group names
//! the session that set it, the last setter wins, and a session's detach
//! clears only what it set.

const std = @import("std");
const Allocator = std.mem.Allocator;
const protocol = @import("../protocol/root.zig");
const rules_mod = @import("network_rules.zig");
const network_resources = @import("../network_resources.zig");
const worker_fetch_observer = @import("../worker_fetch_observer.zig");
const WorkerSession = @import("../worker_session.zig").WorkerSession;
const host_overrides = @import("html").window.host_overrides;

const N = protocol.Network;

/// Per-session state of the domain, on the worker's thread.
pub const State = struct {
    enabled: bool = false,
    /// Network.setCacheDisabled (the worker's requests read it with F3c's
    /// observer).
    cache_disabled: bool = false,
    /// setExtraHTTPHeaders' set, kept while Network is disabled too. OWNED
    /// (session.allocator).
    extra_headers: []host_overrides.ExtraHeader = &.{},
    /// The rules of emulateNetworkConditionsByRule / emulateNetworkConditions,
    /// kept while Network is disabled too; only the record's network rules
    /// are used. OWNED (session.allocator).
    rules: host_overrides.HostOverrides = .{},
    /// Fetch.enable on a shared or service worker session: its patterns'
    /// URL patterns (interception is batch F3c's). OWNED.
    fetch_enabled: bool = false,
    fetch_patterns: [][]u8 = &.{},
    /// The bodies and post data of the worker's requests, kept for
    /// getResponseBody / getRequestPostData (network_resources.zig, as a page
    /// session's), from Network.enable on. OWNED.
    resources: ?network_resources.NetworkResources = null,
    /// Network.enable's maxPostDataSize: requestWillBeSent carries a body no
    /// longer than it (0: any).
    max_post_data_size: u64 = 0,
};

fn owner(session: *WorkerSession) host_overrides.Owner {
    return @intFromPtr(session);
}

/// What the session set onto the worker's record (rules, headers) while
/// enabled, from its kept state.
fn apply(session: *WorkerSession) Allocator.Error!void {
    const overrides = session.relay.overrides orelse return;
    const state = &session.network;
    try overrides.record.setExtraHeaders(overrides.allocator, owner(session), state.extra_headers);
    try overrides.record.setNetworkConditions(overrides.allocator, owner(session), state.rules.network_rules);
}

/// The rules and headers the session put on the worker's record, off it.
fn unapply(session: *WorkerSession) void {
    const overrides = session.relay.overrides orelse return;
    const record = overrides.record;
    // An empty set allocates nothing: these cannot fail.
    if (record.extra_headers_owner == owner(session)) record.setExtraHeaders(overrides.allocator, owner(session), &.{}) catch {};
    if (record.network_conditions_owner == owner(session)) record.freeNetworkConditions(overrides.allocator);
}

/// Network.disable's (and the detach's): rules and headers go.
fn clear(session: *WorkerSession) void {
    unapply(session);
    const state = &session.network;
    rules_mod.freeHeaders(session.allocator, state.extra_headers);
    state.extra_headers = &.{};
    state.rules.freeNetworkConditions(session.allocator);
    state.enabled = false;
    state.cache_disabled = false;
}

fn freeFetchPatterns(session: *WorkerSession) void {
    const state = &session.network;
    for (state.fetch_patterns) |p| session.allocator.free(p);
    if (state.fetch_patterns.len > 0) session.allocator.free(state.fetch_patterns);
    state.fetch_patterns = &.{};
    state.fetch_enabled = false;
}

/// The session's detach (WorkerSession.detachOnWorker): what it set goes,
/// its user agent override too.
pub fn sessionEnded(session: *WorkerSession) void {
    clear(session);
    freeFetchPatterns(session);
    if (session.network.resources) |*r| r.deinit();
    session.network.resources = null;
    const overrides = session.relay.overrides orelse return;
    overrides.record.clearOwnedBy(overrides.allocator, owner(session));
}

/// As a page session's (domains/network.zig, Blink's
/// InspectorNetworkAgent::enable): the buffer limits and the post data
/// limit, then the domain on.
pub fn enable(session: *WorkerSession, params: N.enable.Params) !N.enable.Result {
    const state = &session.network;
    const total: u64 = if (params.maxTotalBufferSize) |v| @intCast(@max(v, 0)) else network_resources.default_total_buffer_size;
    const one: u64 = if (params.maxResourceBufferSize) |v| @intCast(@max(v, 0)) else network_resources.default_resource_buffer_size;
    if (state.resources == null) state.resources = network_resources.NetworkResources.init(session.allocator);
    state.resources.?.setLimits(total, one);
    state.max_post_data_size = if (params.maxPostDataSize) |v| @intCast(@max(v, 0)) else 0;
    session.network.enabled = true;
    // Headers and rules set while disabled apply from now on.
    try apply(session);
    return .{};
}

/// Chrome's NetworkHandler::Disable: its extra headers and conditions
/// cleared.
pub fn disable(session: *WorkerSession, _: N.disable.Params) !N.disable.Result {
    clear(session);
    return .{};
}

/// A worker request's body, as a page session answers its own
/// (domains/network.zig getResponseBody; result-chrome-4.txt: the worker's
/// session answers it).
pub fn getResponseBody(session: *WorkerSession, params: N.getResponseBody.Params) !N.getResponseBody.Result {
    const resources = if (session.network.resources) |*r| r else return session.fail("No resource with given identifier found");
    const id = worker_fetch_observer.parseRequestId(session.relay, params.requestId) orelse return session.fail("No resource with given identifier found");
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

/// A worker request's post data (domains/network.zig getRequestPostData).
pub fn getRequestPostData(session: *WorkerSession, params: N.getRequestPostData.Params) !N.getRequestPostData.Result {
    const resources = if (session.network.resources) |*r| r else return session.fail("No resource with given id was found");
    const id = worker_fetch_observer.parseRequestId(session.relay, params.requestId) orelse return session.fail("No resource with given id was found");
    var known = false;
    const data = resources.postData(id, &known);
    if (!known) return session.fail("No resource with given id was found");
    const bytes = data orelse return session.fail("No post data available for the request");
    if (bytes.len == 0) return session.fail("No post data available for the request");
    const reported = try network_resources.reportedPostData(session.arena.?, bytes);
    return .{ .postData = reported.text, .base64Encoded = reported.base64 };
}

pub fn setCacheDisabled(session: *WorkerSession, params: N.setCacheDisabled.Params) !N.setCacheDisabled.Result {
    session.network.cache_disabled = params.cacheDisabled;
    return .{};
}

pub fn canEmulateNetworkConditions(_: *WorkerSession, _: N.canEmulateNetworkConditions.Params) !N.canEmulateNetworkConditions.Result {
    return .{ .result = true };
}

/// The worker's requests send `userAgent`; its navigator keeps the copy it
/// was made with (result-chrome-1.txt).
pub fn setUserAgentOverride(session: *WorkerSession, params: N.setUserAgentOverride.Params) !N.setUserAgentOverride.Result {
    try setUserAgent(session, params.userAgent, params.platform);
    return .{};
}

fn setUserAgent(session: *WorkerSession, user_agent: []const u8, platform: ?[]const u8) !void {
    const overrides = session.relay.overrides orelse return session.fail("Not supported");
    // As a page session's (emulation.zig): each field applies only when
    // non-empty; all empty clears this session's override.
    const no_platform = if (platform) |given| given.len == 0 else true;
    if (user_agent.len == 0 and no_platform) {
        if (overrides.record.user_agent_owner == owner(session)) try overrides.record.setUserAgent(overrides.allocator, 0, null, null, null);
        return;
    }
    // The navigator's languages are not a worker request's: no
    // Accept-Language here (lesson
    // spec-compliance-a-devtools-override-reaches-only-the-contexts-of-its-own-session).
    try overrides.record.setUserAgent(overrides.allocator, owner(session), user_agent, platform, null);
}

/// As on a page session (network.zig): the rules the worker's own requests
/// follow while Network is enabled.
pub fn emulateNetworkConditionsByRule(session: *WorkerSession, params: N.emulateNetworkConditionsByRule.Params) !N.emulateNetworkConditionsByRule.Result {
    if (session.relay.overrides == null) return session.fail("Not supported");
    const arena = session.arena.?;
    const compiled = try rules_mod.compileRules(session.allocator, params);
    const rules = switch (compiled) {
        .rules => |r| r,
        .bad_pattern => |p| return session.failWithCode(.invalid_params, try std.fmt.allocPrint(arena, "Pattern \"{s}\" failed to parse as a URLPattern.", .{p})),
    };
    // The kept record copies them.
    defer rules_mod.freeRules(session.allocator, rules);
    const state = &session.network;
    try state.rules.setNetworkConditions(session.allocator, owner(session), rules);
    if (state.enabled) try apply(session);
    return .{ .ruleIds = try rules_mod.ruleIds(arena, params.matchedNetworkConditions.len) };
}

/// Chrome's deprecated Network.emulateNetworkConditions: its one rule for
/// every request of the worker, the by-rule way.
pub fn emulateNetworkConditions(session: *WorkerSession, params: N.emulateNetworkConditions.Params) !N.emulateNetworkConditions.Result {
    if (session.relay.overrides == null) return session.fail("Not supported");
    if (params.latency < 0) return session.failWithCode(.invalid_params, "Latency cannot be negative");
    const conditions = rules_mod.conditionsOf(params);
    const state = &session.network;
    if (conditions.isDefault()) {
        try state.rules.setNetworkConditions(session.allocator, owner(session), &.{});
    } else {
        const one = [_]host_overrides.NetworkRule{.{ .url_pattern = "", .conditions = conditions }};
        try state.rules.setNetworkConditions(session.allocator, owner(session), &one);
    }
    if (state.enabled) try apply(session);
    return .{};
}

/// Chrome's NetworkHandler::SetExtraHTTPHeaders: the worker's requests carry
/// them while Network is enabled.
pub fn setExtraHTTPHeaders(session: *WorkerSession, params: N.setExtraHTTPHeaders.Params) !N.setExtraHTTPHeaders.Result {
    if (session.relay.overrides == null) return session.fail("Not supported");
    const parsed = try rules_mod.parseHeaders(session.allocator, params.headers);
    const headers = switch (parsed) {
        .headers => |h| h,
        .refused => |message| return session.failWithCode(.invalid_params, message),
    };
    const state = &session.network;
    rules_mod.freeHeaders(session.allocator, state.extra_headers);
    state.extra_headers = headers;
    if (state.enabled) try apply(session);
    return .{};
}

/// Emulation on a worker session: its user agent reaches its requests
/// (result-chrome-3.txt); the page-only commands refuse.
pub const Emulation = struct {
    const E = protocol.Emulation;

    pub fn setUserAgentOverride(session: *WorkerSession, params: E.setUserAgentOverride.Params) !E.setUserAgentOverride.Result {
        try setUserAgent(session, params.userAgent, params.platform);
        return .{};
    }

    /// result-chrome-1.txt: -32000 on a dedicated worker's session.
    pub fn setDeviceMetricsOverride(session: *WorkerSession, _: E.setDeviceMetricsOverride.Params) !E.setDeviceMetricsOverride.Result {
        return session.fail("Operation is only supported for pages, not workers");
    }
};

/// Fetch on a worker session: Chrome answers it on shared and service
/// worker sessions, and a dedicated worker's has no Fetch domain
/// (result-chrome-3.txt; ruling cdpworker1-9, amended). Its patterns are
/// kept; interception is batch F3c's.
pub const Fetch = struct {
    const F = protocol.Fetch;

    pub fn enable(session: *WorkerSession, params: F.enable.Params) !F.enable.Result {
        if (session.relay.kind == .dedicated) return session.failWithCode(.method_not_found, "'Fetch.enable' wasn't found");
        const given = params.patterns orelse &.{};
        const copy = try session.allocator.alloc([]u8, given.len);
        var made: usize = 0;
        errdefer {
            for (copy[0..made]) |p| session.allocator.free(p);
            session.allocator.free(copy);
        }
        for (given, copy) |pattern, *out| {
            out.* = try session.allocator.dupe(u8, pattern.urlPattern orelse "*");
            made += 1;
        }
        freeFetchPatterns(session);
        session.network.fetch_patterns = copy;
        session.network.fetch_enabled = true;
        return .{};
    }

    pub fn disable(session: *WorkerSession, _: F.disable.Params) !F.disable.Result {
        if (session.relay.kind == .dedicated) return session.failWithCode(.method_not_found, "'Fetch.disable' wasn't found");
        freeFetchPatterns(session);
        return .{};
    }
};
