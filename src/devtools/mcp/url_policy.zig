//! chrome-devtools-mcp v1.13.0's --blockedUrlPattern / --allowedUrlPattern
//! (lane mcp4 F2, [ruling mcp4-20]):
//! - the flags' checks, validateUrlPatterns (src/utils/url.ts);
//! - the rules Puppeteer's TargetManager sends every attached session
//!   (#maybeSetupNetworkConditions) and its isUrlAllowed (puppeteer-core
//!   lib/puppeteer/cdp/TargetManager.js, bundled in chrome-devtools-mcp's
//!   out/Default/gen/src/third_party/index.js);
//! - McpContext.loadResource's validateUrlNotBlocked (src/utils/network.ts)
//!   and redactUrlForLogging (src/utils/logger.ts).
//! A pattern is a URLPattern built with no engine (urlpattern's null realm:
//! no regexp group, as validateUrlPatterns allows none anyway), so the
//! command line, the session and any thread can use one.
//!
//! Requests from workers are not covered yet: Puppeteer also sends the rules
//! to dedicated, shared and service worker targets, and Crane's CDP has none
//! ([ruling mcp4-21]; worker targets are lane mcp4's next batch, F3).

const std = @import("std");
const Allocator = std.mem.Allocator;
const urlpattern = @import("urlpattern");
const url = @import("url");

// ---------------------------------------------------------------------------
// validateUrlPatterns and its two helpers: reproduced from
// ChromeDevTools/chrome-devtools-mcp, src/utils/url.ts at tag
// chrome-devtools-mcp-v1.13.0 (built as out/Default/gen/src/utils/url.js),
// Copyright 2026 Google LLC, Apache-2.0 (THIRD_PARTY_NOTICES.md). The
// messages are the reference's own, probed on chat.local 12:52 PM ET
// 2026-12-02 (wpt-results/lanes/mcp4/evidence/f2-probe-cli-ref.jsonl).
// ---------------------------------------------------------------------------

pub const partial_ipv4_reason = "a partial IPv4 wildcard is not enforced on redirects or subresources. Use an exact IPv4 address or a \"*\" wildcard instead.";
pub const regexp_group_reason = "a regexp group is not enforced on redirects or subresources. Use an exact value or a \"*\" wildcard instead.";
pub const named_group_reason = "a \":name\" named group is not enforced on redirects or subresources. Use an exact value or a \"*\" wildcard instead.";
/// What `new URLPattern(raw)` throws on the reference's Node 25 (its global
/// URLPattern's TypeError message, the same for every refusal).
pub const construct_reason = "Failed to construct URLPattern";

/// validateUrlPatterns for one pattern: the reason after `Invalid <flag>
/// "<raw>": `, or null when the pattern is accepted.
pub fn invalidReason(allocator: Allocator, raw: []const u8) Allocator.Error!?[]const u8 {
    if (hasPartialIpv4Hostname(raw)) return partial_ipv4_reason;
    var pattern = urlpattern.URLPattern.create(allocator, null, .{ .string = raw }, .{}) catch |err| return switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        // With no engine a pattern is refused as NotSupported only for a
        // regexp group (urlpattern constructor.zig): the reference builds
        // it, then refuses it for `hasRegExpGroups`. (A regexp group that
        // is no valid regular expression at all fails Node's constructor
        // first there; it is refused here, with the group's reason.)
        error.NotSupported => regexp_group_reason,
        else => construct_reason,
    };
    defer pattern.deinit(allocator);
    if (pattern.hasRegexpGroups()) return regexp_group_reason;
    inline for (.{ "protocol", "username", "password", "hostname", "port", "pathname", "search", "hash" }) |name| {
        if (hasNamedGroup(@field(pattern, name).pattern_string)) return named_group_reason;
    }
    return null;
}

/// hasNamedGroup: an unescaped `:` in a compiled component, which is always
/// a `:name` group (`component.replaceAll('\\\\', '').replaceAll('\\:',
/// '').includes(':')`).
fn hasNamedGroup(component: []const u8) bool {
    var i: usize = 0;
    while (i < component.len) {
        if (component[i] == '\\' and i + 1 < component.len and (component[i + 1] == '\\' or component[i + 1] == ':')) {
            i += 2;
            continue;
        }
        if (component[i] == ':') return true;
        i += 1;
    }
    return false;
}

/// hasPartialIpv4Hostname: whether the pattern's hostname has a wildcard
/// and its last label, wildcards, braces and backslashes stripped (and
/// trailing dots), is all digits or a 0x number.
fn hasPartialIpv4Hostname(pattern: []const u8) bool {
    // /:\/\/([^/?#]+)/.exec(pattern)?.[1] ?? ''
    var authority: []const u8 = "";
    var search_from: usize = 0;
    while (std.mem.indexOfPos(u8, pattern, search_from, "://")) |at| {
        const start = at + 3;
        var end = start;
        while (end < pattern.len and pattern[end] != '/' and pattern[end] != '?' and pattern[end] != '#') end += 1;
        if (end > start) {
            authority = pattern[start..end];
            break;
        }
        search_from = at + 1;
    }
    // authority.slice(authority.lastIndexOf('@') + 1)
    const host_port = if (std.mem.lastIndexOfScalar(u8, authority, '@')) |at| authority[at + 1 ..] else authority;
    if (std.mem.startsWith(u8, host_port, "[")) return false;
    // hostPort.replace(/:.*$/, ''): from the first ':' on.
    const hostname = if (std.mem.indexOfScalar(u8, host_port, ':')) |at| host_port[0..at] else host_port;
    if (std.mem.indexOfScalar(u8, hostname, '*') == null) return false;
    // hostname.replaceAll(/[{}*\\]/g, '').replace(/\.+$/, '')
    var stripped_buf: [256]u8 = undefined;
    var n: usize = 0;
    for (hostname) |c| {
        if (c == '{' or c == '}' or c == '*' or c == '\\') continue;
        if (n == stripped_buf.len) return false;
        stripped_buf[n] = c;
        n += 1;
    }
    var stripped = stripped_buf[0..n];
    while (stripped.len > 0 and stripped[stripped.len - 1] == '.') stripped = stripped[0 .. stripped.len - 1];
    // stripped.split('.').at(-1) ?? ''
    const last_label = if (std.mem.lastIndexOfScalar(u8, stripped, '.')) |at| stripped[at + 1 ..] else stripped;
    // /^(?:\d+|0[xX][0-9a-fA-F]*)$/
    if (last_label.len > 0) {
        var all_digits = true;
        for (last_label) |c| if (!std.ascii.isDigit(c)) {
            all_digits = false;
            break;
        };
        if (all_digits) return true;
    }
    if (last_label.len >= 2 and last_label[0] == '0' and (last_label[1] == 'x' or last_label[1] == 'X')) {
        for (last_label[2..]) |c| if (!std.ascii.isHex(c)) return false;
        return true;
    }
    return false;
}

// ---------------------------------------------------------------------------
// The session's policy (Puppeteer's TargetManager)
// ---------------------------------------------------------------------------

/// A blocklist or an allowlist (the reference refuses both together), each
/// pattern kept as given and compiled.
pub const Policy = struct {
    allocator: Allocator = undefined,
    blocked: []const []const u8 = &.{},
    allowed: []const []const u8 = &.{},
    blocked_patterns: []urlpattern.URLPattern = &.{},
    allowed_patterns: []urlpattern.URLPattern = &.{},

    /// The patterns are BORROWED for the policy's life; each must be one
    /// validateUrlPatterns accepted (one it did not is left out).
    pub fn init(allocator: Allocator, blocked: ?[]const []const u8, allowed: ?[]const []const u8) Allocator.Error!Policy {
        var self: Policy = .{ .allocator = allocator, .blocked = blocked orelse &.{}, .allowed = allowed orelse &.{} };
        errdefer self.deinit();
        self.blocked_patterns = try compileAll(allocator, self.blocked);
        self.allowed_patterns = try compileAll(allocator, self.allowed);
        return self;
    }

    fn compileAll(allocator: Allocator, texts: []const []const u8) Allocator.Error![]urlpattern.URLPattern {
        var list: std.ArrayList(urlpattern.URLPattern) = .empty;
        errdefer {
            for (list.items) |*p| p.deinit(allocator);
            list.deinit(allocator);
        }
        for (texts) |text| {
            const pattern = urlpattern.URLPattern.create(allocator, null, .{ .string = text }, .{}) catch |err| switch (err) {
                error.OutOfMemory => return error.OutOfMemory,
                else => continue,
            };
            try list.append(allocator, pattern);
        }
        return list.toOwnedSlice(allocator);
    }

    pub fn deinit(self: *Policy) void {
        for (self.blocked_patterns) |*p| p.deinit(self.allocator);
        if (self.blocked_patterns.len > 0) self.allocator.free(self.blocked_patterns);
        for (self.allowed_patterns) |*p| p.deinit(self.allocator);
        if (self.allowed_patterns.len > 0) self.allocator.free(self.allowed_patterns);
        self.* = .{};
    }

    /// #hasNetworkRules.
    pub fn active(self: *const Policy) bool {
        return self.blocked.len > 0 or self.allowed.len > 0;
    }

    /// #maybeSetupNetworkConditions' Network.emulateNetworkConditionsByRule
    /// parameters, as JSON.stringify writes them; null with no rules (the
    /// session is left alone). Each blocked pattern is a rule offline, with
    /// the top-level offline true; with an allowlist, each allowed pattern
    /// is a rule online and a "" rule (every URL) offline follows them, the
    /// top-level offline undefined. OWNED by the caller (`arena`).
    pub fn ruleParams(self: *const Policy, arena: Allocator) Allocator.Error!?[]const u8 {
        if (!self.active()) return null;
        var out: std.Io.Writer.Allocating = .init(arena);
        errdefer out.deinit();
        const w = &out.writer;
        const blocking = self.blocked.len > 0;
        w.writeAll(if (blocking) "{\"offline\":true,\"matchedNetworkConditions\":[" else "{\"matchedNetworkConditions\":[") catch return error.OutOfMemory;
        var first = true;
        for (self.blocked) |p| try writeRule(w, &first, p, true);
        if (self.allowed.len > 0) {
            for (self.allowed) |p| try writeRule(w, &first, p, false);
            try writeRule(w, &first, "", true);
        }
        w.writeAll("]}") catch return error.OutOfMemory;
        return try out.toOwnedSlice();
    }

    fn writeRule(w: *std.Io.Writer, first: *bool, pattern: []const u8, offline: bool) Allocator.Error!void {
        w.print("{s}{{\"urlPattern\":{f},\"offline\":{},\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}}", .{ if (first.*) "" else ",", std.json.fmt(pattern, .{}), offline }) catch return error.OutOfMemory;
        first.* = false;
    }

    /// TargetManager.isUrlAllowed: no rules, an empty URL and about:blank
    /// pass; a blocked pattern refuses; with an allowlist, only a listed
    /// URL passes.
    pub fn isUrlAllowed(self: *const Policy, arena: Allocator, target_url: []const u8) Allocator.Error!bool {
        if (!self.active()) return true;
        if (target_url.len == 0 or std.mem.eql(u8, target_url, "about:blank")) return true;
        for (self.blocked_patterns) |*p| if (try matches(arena, p, target_url)) return false;
        if (self.allowed.len > 0) {
            for (self.allowed_patterns) |*p| if (try matches(arena, p, target_url)) return true;
            return false;
        }
        return true;
    }

    /// validateNetworkUrl (src/utils/network.ts): an http(s) URL no blocked
    /// pattern matches and, with an allowlist, one an allowed pattern does.
    pub fn allowsNetworkUrl(self: *const Policy, arena: Allocator, target_url: []const u8) Allocator.Error!bool {
        if (!(std.mem.startsWith(u8, target_url, "http:") or std.mem.startsWith(u8, target_url, "https:"))) return false;
        if (try self.isBlocked(arena, target_url)) return false;
        if (self.allowed.len > 0) {
            for (self.allowed_patterns) |*p| if (try matches(arena, p, target_url)) return true;
            return false;
        }
        return true;
    }

    /// validateUrlNotBlocked's test: whether a blocked pattern matches.
    pub fn isBlocked(self: *const Policy, arena: Allocator, target_url: []const u8) Allocator.Error!bool {
        for (self.blocked_patterns) |*p| if (try matches(arena, p, target_url)) return true;
        return false;
    }
};

/// URLPattern.test(url): a URL that does not parse matches nothing.
fn matches(arena: Allocator, pattern: *const urlpattern.URLPattern, target_url: []const u8) Allocator.Error!bool {
    return urlpattern.testMatch(arena, null, pattern, target_url, null) catch |err| switch (err) {
        error.OutOfMemory => error.OutOfMemory,
        else => false,
    };
}

/// redactUrlForLogging (src/utils/logger.ts, chrome-devtools-mcp-v1.13.0,
/// Apache-2.0): the URL's href with no username or password and its
/// search, when it has one, "?REDACTED"; "[REDACTED]" for one that does not
/// parse ("Unparseable URLs might still contain credentials. Fail
/// closed."). The href is URL Standard's URL serializer, credentials left
/// out.
pub fn redactUrlForLogging(arena: Allocator, value: []const u8) Allocator.Error![]const u8 {
    var record = url.parser.basic_url_parser.parse(arena, value, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return "[REDACTED]",
    };
    defer record.deinit();
    var out: std.ArrayList(u8) = .empty;
    // URL serializer 1: the scheme and ":".
    try out.appendSlice(arena, record.scheme());
    try out.append(arena, ':');
    const opaque_path = record.path == .opaque_path;
    if (record.host) |host| {
        // 2: "//", (no credentials: url.username = url.password = ''), the
        // host serialized, and ":" and the port when there is one.
        try out.appendSlice(arena, "//");
        const serialized = url.host_serializer.serializeHost(arena, host) catch |err| switch (err) {
            error.OutOfMemory => return error.OutOfMemory,
            // A host the serializer cannot write: fail closed, as for a URL
            // that does not parse.
            else => return "[REDACTED]",
        };
        try out.appendSlice(arena, serialized);
        if (record.port) |port| try out.print(arena, ":{d}", .{port});
    }
    switch (record.path) {
        .opaque_path => |p| try out.appendSlice(arena, p),
        .segments => |*segments| {
            const list = segments.toSlice();
            // 3: no host, a path of more than one segment whose first is
            // empty: "/." first.
            if (record.host == null and !opaque_path and list.len > 1 and list[0].len == 0) try out.appendSlice(arena, "/.");
            for (list) |segment| {
                try out.append(arena, '/');
                try out.appendSlice(arena, segment);
            }
        },
    }
    // 5: the query; `if (url.search) url.search = '?REDACTED'` - an empty
    // query's search is "", which is left as it is.
    if (record.query()) |q| {
        try out.append(arena, '?');
        if (q.len > 0) try out.appendSlice(arena, "REDACTED");
    }
    // 6: the fragment.
    if (record.fragment()) |f| {
        try out.append(arena, '#');
        try out.appendSlice(arena, f);
    }
    return out.items;
}
