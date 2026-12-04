//! What the Network domain's request overrides share between page sessions
//! (network.zig) and worker sessions (worker_network.zig; CDP worker
//! targets, GH #87): the rules of emulateNetworkConditionsByRule and
//! emulateNetworkConditions compiled as Chrome's network service compiles
//! them, and setExtraHTTPHeaders' headers validated as Chrome's
//! NetworkHandler validates them. Chrome has one NetworkHandler for every
//! target type (content/browser/devtools/protocol/network_handler.cc): a
//! worker session's commands take the same checks and answers as a page's.

const std = @import("std");
const Allocator = std.mem.Allocator;
const protocol = @import("../protocol/root.zig");
const host_overrides = @import("html").window.host_overrides;
const urlpattern = @import("urlpattern");
const fetch_request = @import("fetch").internal.request;

const N = protocol.Network;

pub const NetworkRule = host_overrides.NetworkRule;
pub const NetworkConditions = host_overrides.NetworkConditions;
pub const ExtraHeader = host_overrides.ExtraHeader;

/// Chrome's NetworkHandler::EmulateNetworkConditionsByRule, its rules
/// (Chromium 157.0.8103.78, BSD: the algorithm reproduced; lane mcp4's
/// probe, tmp/probes/mcp4-netrules): each non-empty urlPattern a URLPattern
/// constructor string (`PatternMatcher`); a top-level `offline` replacing
/// each rule's own flag; latency not checked; a rule with default
/// conditions still matching. The rules, their matchers OWNED by
/// `allocator` (`freeRules`), or the first pattern that does not parse -
/// Chrome's InvalidParams `Pattern "<p>" failed to parse as a URLPattern.`,
/// before any rule is installed.
pub const Compiled = union(enum) {
    rules: []NetworkRule,
    bad_pattern: []const u8,
};

pub fn compileRules(allocator: Allocator, params: N.emulateNetworkConditionsByRule.Params) Allocator.Error!Compiled {
    const rules = try allocator.alloc(NetworkRule, params.matchedNetworkConditions.len);
    @memset(rules, .{});
    errdefer freeRules(allocator, rules);
    for (params.matchedNetworkConditions, rules) |c, *out| {
        if (c.urlPattern.len > 0) {
            out.matcher = PatternMatcher.create(allocator, c.urlPattern) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                error.ParseFailed => {
                    freeRules(allocator, rules);
                    return .{ .bad_pattern = c.urlPattern };
                },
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
    return .{ .rules = rules };
}

/// Free what `compileRules` made: the matchers and the list (the patterns'
/// text is the params', borrowed).
pub fn freeRules(allocator: Allocator, rules: []NetworkRule) void {
    for (rules) |r| if (r.matcher) |m| m.destroy(allocator);
    allocator.free(rules);
}

/// One 32-uppercase-hex rule id per rule, as Chrome returns them.
pub fn ruleIds(arena: Allocator, count: usize) Allocator.Error![]const []const u8 {
    const ids = try arena.alloc([]const u8, count);
    for (ids) |*id| {
        var bytes: [16]u8 = undefined;
        @import("platform").fillRandom(&bytes);
        const hex = std.fmt.bytesToHex(bytes, .upper);
        id.* = try arena.dupe(u8, &hex);
    }
    return ids;
}

/// Network.emulateNetworkConditions' one rule for every request, or none
/// when its conditions are the default.
pub fn conditionsOf(params: N.emulateNetworkConditions.Params) NetworkConditions {
    return .{
        .offline = params.offline,
        .latency_ms = latencyMs(params.latency),
        .download_bps = throughputBps(params.downloadThroughput),
        .upload_bps = throughputBps(params.uploadThroughput),
    };
}

pub fn latencyMs(latency: f64) u32 {
    if (!std.math.isFinite(latency) or latency <= 0) return 0;
    const rounded = @round(latency);
    if (rounded >= @as(f64, @floatFromInt(std.math.maxInt(u32)))) return std.math.maxInt(u32);
    return @intFromFloat(rounded);
}

pub fn throughputBps(throughput: f64) u64 {
    if (!std.math.isFinite(throughput) or throughput <= 0) return 0;
    const rounded = @round(throughput);
    if (rounded >= 1e15) return 1_000_000_000_000_000;
    return @intFromFloat(rounded);
}

/// Network.setExtraHTTPHeaders' headers, as Chrome's NetworkHandler takes
/// them: an object of string values, each name a token
/// (net::HttpUtil::IsValidHeaderName: "Invalid header name"), each value
/// free of NUL, CR and LF (IsValidHeaderValue: "Invalid header value").
/// The headers, names and values OWNED by `allocator` (`freeHeaders`), or
/// the refusal's message.
pub const Headers = union(enum) {
    headers: []ExtraHeader,
    refused: []const u8,
};

pub fn parseHeaders(allocator: Allocator, headers: std.json.Value) Allocator.Error!Headers {
    if (headers != .object) return .{ .refused = "Invalid parameters" };
    var it = headers.object.iterator();
    while (it.next()) |entry| {
        const value = entry.value_ptr.*;
        if (value != .string) return .{ .refused = "Invalid header value, string expected" };
        if (!validHeaderName(entry.key_ptr.*)) return .{ .refused = "Invalid header name" };
        if (!validHeaderValue(value.string)) return .{ .refused = "Invalid header value" };
    }
    const copy = try allocator.alloc(ExtraHeader, headers.object.count());
    @memset(copy, .{ .name = "", .value = "" });
    errdefer freeHeaders(allocator, copy);
    it = headers.object.iterator();
    var i: usize = 0;
    while (it.next()) |entry| : (i += 1) {
        copy[i].name = try allocator.dupe(u8, entry.key_ptr.*);
        copy[i].value = try allocator.dupe(u8, entry.value_ptr.string);
    }
    return .{ .headers = copy };
}

pub fn freeHeaders(allocator: Allocator, headers: []ExtraHeader) void {
    for (headers) |header| {
        allocator.free(header.name);
        allocator.free(header.value);
    }
    if (headers.len > 0) allocator.free(headers);
}

/// net::HttpUtil::IsValidHeaderName: a non-empty RFC 7230 token.
pub fn validHeaderName(name: []const u8) bool {
    if (name.len == 0) return false;
    for (name) |c| switch (c) {
        '!', '#', '$', '%', '&', '\'', '*', '+', '-', '.', '^', '_', '`', '|', '~' => {},
        else => if (!std.ascii.isAlphanumeric(c)) return false,
    };
    return true;
}

/// net::HttpUtil::IsValidHeaderValue: no NUL, CR or LF.
pub fn validHeaderValue(value: []const u8) bool {
    for (value) |c| if (c == 0 or c == '\r' or c == '\n') return false;
    return true;
}

/// A rule's urlPattern compiled as Chrome's network service compiles it -
/// url_pattern::SimpleUrlPatternMatcher::Create(pattern, base_url=nullptr)
/// (components/url_pattern/simple_url_pattern_matcher.h): a URLPattern
/// constructor string with no base URL, matched with no engine
/// (urlpattern's null realm: no regexp group, no ignoreCase, `test`
/// only) - so on any thread. Behind fetch's UrlMatcher (fetch does not
/// import URLPattern).
pub const PatternMatcher = struct {
    pattern: urlpattern.URLPattern,

    const vtable: fetch_request.UrlMatcher.VTable = .{ .matches = matches, .clone = clone, .destroy = destroy };

    pub fn create(allocator: Allocator, text: []const u8) error{ ParseFailed, OutOfMemory }!fetch_request.UrlMatcher {
        var pattern = urlpattern.URLPattern.create(allocator, null, .{ .string = text }, .{}) catch |err| return switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            else => error.ParseFailed,
        };
        errdefer pattern.deinit(allocator);
        const self = try allocator.create(PatternMatcher);
        self.* = .{ .pattern = pattern };
        return .{ .ptr = self, .vtable = &vtable };
    }

    fn matches(ptr: *anyopaque, allocator: Allocator, url: []const u8) Allocator.Error!bool {
        const self: *PatternMatcher = @ptrCast(@alignCast(ptr));
        return urlpattern.testMatch(allocator, null, &self.pattern, url, null) catch |err| switch (err) {
            error.OutOfMemory => error.OutOfMemory,
            // Not a URL (SimpleUrlPatternMatcher::Match takes a GURL), or a
            // component the engine-free matcher cannot run: no match.
            else => false,
        };
    }

    fn clone(ptr: *anyopaque, allocator: Allocator) Allocator.Error!fetch_request.UrlMatcher {
        const self: *PatternMatcher = @ptrCast(@alignCast(ptr));
        var pattern = try self.pattern.clone(allocator);
        errdefer pattern.deinit(allocator);
        const copy = try allocator.create(PatternMatcher);
        copy.* = .{ .pattern = pattern };
        return .{ .ptr = copy, .vtable = &vtable };
    }

    fn destroy(ptr: *anyopaque, allocator: Allocator) void {
        const self: *PatternMatcher = @ptrCast(@alignCast(ptr));
        self.pattern.deinit(allocator);
        allocator.destroy(self);
    }
};
