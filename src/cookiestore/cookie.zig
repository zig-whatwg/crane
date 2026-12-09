//! Cookie Store API - Core Cookie Types
//!
//! WHATWG Cookie Store Standard: https://cookiestore.spec.whatwg.org/
//! RFC 6265bis: https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis
//!
//! This module implements the core Cookie data structure and associated types
//! used throughout the CookieStore API implementation.

const std = @import("std");
const clock = @import("clock");

/// SameSite attribute values per CookieSameSite enum
/// https://cookiestore.spec.whatwg.org/#enumdef-cookiesamesite
pub const SameSite = enum {
    /// Cookie is only sent in first-party context
    strict,
    /// Cookie is sent same-site, or on a safe cross-site top-level navigation.
    lax,
    /// Cookie is sent in all contexts (requires Secure attribute)
    none,
    /// No SameSite attribute (RFC 6265bis "Default", layered cookies
    /// "unset"). The jar also permits a bounded unsafe-navigation grace.
    unset,

    /// Convert to string representation
    pub fn toString(self: SameSite) []const u8 {
        return switch (self) {
            .strict => "strict",
            .lax => "lax",
            .none => "none",
            .unset => "unset",
        };
    }

    /// Parse from string (case-insensitive)
    pub fn fromString(s: []const u8) ?SameSite {
        if (std.ascii.eqlIgnoreCase(s, "strict")) return .strict;
        if (std.ascii.eqlIgnoreCase(s, "lax")) return .lax;
        if (std.ascii.eqlIgnoreCase(s, "none")) return .none;
        if (std.ascii.eqlIgnoreCase(s, "unset")) return .unset;
        return null;
    }
};

/// The scheme of the URL that created a cookie, as Chromium records it
/// (net::CookieSourceScheme; the DevTools protocol's Network.CookieSourceScheme
/// reports it): `unset` for a cookie whose creator is not known - one read
/// from a profile record written before the store kept it, as Chromium's own
/// legacy rows read (lane cookie1, [ruling cookie1-1]).
pub const SourceScheme = enum { unset, non_secure, secure };

/// A cookie's priority (Chromium's net::CookiePriority; the DevTools
/// protocol's Network.CookiePriority). Only a DevTools client sets one other
/// than `medium`: a `Priority` attribute in a set-cookie-string is ignored,
/// as Firefox (mozilla-firefox/firefox 79ef9b8f93
/// netwerk/cookie/CookieParser.cpp: no Priority attribute), WebKit
/// (WebKit/WebKit 14ce3547c5 Source/WebCore/platform/Cookie.h: no priority
/// field) and RFC 6265bis do - Chromium alone parses it (157.0.8103.78
/// net/cookies/parsed_cookie.cc kPriorityTokenName) - and it changes no
/// eviction (Chromium's priority-aware CookieMonster::GarbageCollect is its
/// own policy) ([ruling cookie1-2]).
pub const Priority = enum { low, medium, high };

/// Partition key for CHIPS (Cookies Having Independent Partitioned State)
/// https://developer.mozilla.org/en-US/docs/Web/Privacy/Privacy_sandbox/Partitioned_cookies
pub const PartitionKey = struct {
    /// Top-level site origin (scheme + eTLD+1)
    top_level_site: []const u8,

    /// Whether the cookie's frame had an ancestor cross-site to
    /// `top_level_site` (Chromium's CookiePartitionKey ancestor chain bit,
    /// part of the key: two cookies whose keys differ only here are two
    /// cookies - net/cookies/cookie_partition_key.h operator==).
    has_cross_site_ancestor: bool = false,

    /// Allocator used (null if borrowed)
    allocator: ?std.mem.Allocator = null,

    const Self = @This();

    /// Create a partition key with owned memory
    pub fn init(allocator: std.mem.Allocator, top_level_site: []const u8) !Self {
        return Self{
            .top_level_site = try allocator.dupe(u8, top_level_site),
            .allocator = allocator,
        };
    }

    /// Create a partition key without copying (for temporary use)
    pub fn initBorrowed(top_level_site: []const u8) Self {
        return Self{
            .top_level_site = top_level_site,
            .allocator = null,
        };
    }

    /// Free the partition key's resources
    pub fn deinit(self: *Self) void {
        if (self.allocator) |alloc| {
            alloc.free(self.top_level_site);
        }
        self.* = undefined;
    }

    /// Clone the partition key
    pub fn clone(self: Self, allocator: std.mem.Allocator) !Self {
        return Self{
            .top_level_site = try allocator.dupe(u8, self.top_level_site),
            .has_cross_site_ancestor = self.has_cross_site_ancestor,
            .allocator = allocator,
        };
    }

    /// Check equality: the site and the ancestor chain bit.
    pub fn eql(self: Self, other: Self) bool {
        return std.mem.eql(u8, self.top_level_site, other.top_level_site) and self.has_cross_site_ancestor == other.has_cross_site_ancestor;
    }
};

/// Core Cookie structure per RFC 6265bis
/// https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis
pub const Cookie = struct {
    /// Cookie name (UTF-8 encoded bytes)
    name: []const u8,

    /// Cookie value (UTF-8 encoded bytes)
    value: []const u8,

    /// Domain attribute (lowercase, without leading dot)
    /// null means host-only cookie
    domain: ?[]const u8 = null,

    /// Path attribute (must start with "/")
    path: []const u8 = "/",

    /// Expiration time as Unix timestamp in milliseconds
    /// null means session cookie (expires when session ends)
    expiry_time: ?i64 = null,

    /// Creation time as Unix timestamp in milliseconds
    creation_time: i64,

    /// Last access time as Unix timestamp in milliseconds
    last_access_time: i64,

    /// Secure attribute - cookie only sent over HTTPS
    secure: bool = false,

    /// HttpOnly attribute - cookie not accessible via JavaScript
    http_only: bool = false,

    /// SameSite attribute
    same_site: SameSite = .lax,

    /// Whether this is a host-only cookie (no Domain attribute was specified)
    host_only: bool = true,

    /// Whether a Path attribute set the path (layered cookies "has-path
    /// attribute"): a __Host- cookie needs one.
    has_path: bool = false,

    /// Partition key for CHIPS (null if not partitioned)
    partition_key: ?PartitionKey = null,

    /// See `Priority`: `medium` unless a DevTools client set another.
    priority: Priority = .medium,

    /// The scheme and port of the URL that created the cookie (Chromium's
    /// CanonicalCookie source_scheme_ and source_port_), recorded by "Store
    /// a Cookie" from its caller's `StoreOptions.source`
    /// (http_integration.zig): `unset` and -1 when not known. Only reported
    /// (DevTools' Network.Cookie sourceScheme and sourcePort); no retrieval
    /// reads them - Chromium binds cookies to them only behind its
    /// scheme- and port-bound cookie features.
    source_scheme: SourceScheme = .unset,
    source_port: i32 = -1,

    /// The last access time last written to the Browser's profile directory
    /// (cookiestore/storage_integration.zig): an access is written only
    /// once it is Chromium's 60 s threshold past this one. Unused without a
    /// profile.
    persisted_access_time: i64 = 0,

    /// Allocator used for owned memory
    allocator: ?std.mem.Allocator = null,

    const Self = @This();

    /// Create a new cookie with owned memory
    pub fn init(
        allocator: std.mem.Allocator,
        name: []const u8,
        value: []const u8,
    ) !Self {
        const now = clock.wallMillis();
        const owned_name = try allocator.dupe(u8, name);
        errdefer allocator.free(owned_name);
        return Self{
            .name = owned_name,
            .value = try allocator.dupe(u8, value),
            .creation_time = now,
            .last_access_time = now,
            .allocator = allocator,
        };
    }

    /// Free the cookie's resources
    pub fn deinit(self: *Self) void {
        if (self.allocator) |alloc| {
            alloc.free(self.name);
            alloc.free(self.value);
            if (self.domain) |d| alloc.free(d);
            if (!std.mem.eql(u8, self.path, "/")) {
                // Only free if not the default static string
                alloc.free(self.path);
            }
            if (self.partition_key) |*pk| {
                if (pk.allocator != null) {
                    pk.deinit();
                }
            }
        }
        self.* = undefined;
    }

    /// Clone the cookie
    pub fn clone(self: Self, allocator: std.mem.Allocator) !Self {
        var cookie = self;
        cookie.allocator = allocator;
        cookie.name = try allocator.dupe(u8, self.name);
        errdefer allocator.free(cookie.name);
        cookie.value = try allocator.dupe(u8, self.value);
        errdefer allocator.free(cookie.value);
        cookie.domain = if (self.domain) |domain| try allocator.dupe(u8, domain) else null;
        errdefer if (cookie.domain) |domain| allocator.free(domain);
        cookie.path = if (std.mem.eql(u8, self.path, "/")) "/" else try allocator.dupe(u8, self.path);
        errdefer if (!std.mem.eql(u8, cookie.path, "/")) allocator.free(cookie.path);
        cookie.partition_key = if (self.partition_key) |pk| try pk.clone(allocator) else null;
        return cookie;
    }

    /// Set the domain attribute
    pub fn setDomain(self: *Self, domain: []const u8) !void {
        if (self.allocator) |alloc| {
            const owned = try alloc.dupe(u8, domain);
            if (self.domain) |d| alloc.free(d);
            self.domain = owned;
            self.host_only = false;
        }
    }

    /// Set the path attribute
    pub fn setPath(self: *Self, path: []const u8) !void {
        if (self.allocator) |alloc| {
            // If setting to "/" (default), just use the static string
            if (std.mem.eql(u8, path, "/")) {
                if (!std.mem.eql(u8, self.path, "/")) {
                    alloc.free(self.path);
                }
                self.path = "/";
                return;
            }
            // Allocate first: on failure the old path must remain valid.
            const owned = try alloc.dupe(u8, path);
            if (!std.mem.eql(u8, self.path, "/")) {
                alloc.free(self.path);
            }
            self.path = owned;
        }
    }

    /// Set the partition key
    pub fn setPartitionKey(self: *Self, partition_key: PartitionKey) !void {
        if (self.allocator) |alloc| {
            const owned = try partition_key.clone(alloc);
            if (self.partition_key) |*pk| {
                if (pk.allocator != null) {
                    pk.deinit();
                }
            }
            self.partition_key = owned;
        }
    }

    /// Check if the cookie has expired
    pub fn isExpired(self: Self) bool {
        if (self.expiry_time) |expiry| {
            return clock.wallMillis() > expiry;
        }
        return false; // Session cookies never expire based on time
    }

    /// Check if the cookie is a session cookie
    pub fn isSession(self: Self) bool {
        return self.expiry_time == null;
    }

    /// Check if the cookie is partitioned
    pub fn isPartitioned(self: Self) bool {
        return self.partition_key != null;
    }

    /// Update the last access time to now
    pub fn touch(self: *Self) void {
        self.last_access_time = clock.wallMillis();
    }

    /// Check if two cookies have the same identity (name, domain, path, partition key)
    /// Used for determining if a new cookie should replace an existing one
    pub fn hasSameIdentity(self: Self, other: Self) bool {
        // Name must match
        if (!std.mem.eql(u8, self.name, other.name)) return false;

        // Domain must match - host-equal (considering null)
        const domain_match = if (self.domain) |d1|
            if (other.domain) |d2| std.ascii.eqlIgnoreCase(d1, d2) else false
        else
            other.domain == null;
        if (!domain_match) return false;

        // So must the host-only flag: a host-only cookie and a Domain cookie
        // for the same name, domain and path are two cookies (RFC 6265bis
        // §5.7, storage model step 23).
        if (self.host_only != other.host_only) return false;

        // Path must match
        if (!std.mem.eql(u8, self.path, other.path)) return false;

        // Partition key must match
        const pk_match = if (self.partition_key) |pk1|
            if (other.partition_key) |pk2| pk1.eql(pk2) else false
        else
            other.partition_key == null;

        return pk_match;
    }

    /// Get effective domain (domain if set, otherwise the host)
    pub fn getEffectiveDomain(self: Self, request_host: []const u8) []const u8 {
        return self.domain orelse request_host;
    }
};

/// CookieListItem dictionary for WebIDL interface
/// https://cookiestore.spec.whatwg.org/#dictdef-cookielistitem
pub const CookieListItem = struct {
    /// Cookie name (USVString)
    name: []const u8,

    /// Cookie value (USVString)
    value: []const u8,

    /// Whether the dictionary has a `value` member. A deleted cookie's item
    /// has none (Cookie Store "prepare lists from changes": its value is
    /// undefined); `value` is then empty and not converted.
    has_value: bool = true,

    /// Allocator used for owned memory
    allocator: ?std.mem.Allocator = null,

    const Self = @This();

    /// Create from a Cookie
    pub fn fromCookie(allocator: std.mem.Allocator, cookie: Cookie) !Self {
        return Self{
            .name = try allocator.dupe(u8, cookie.name),
            .value = try allocator.dupe(u8, cookie.value),
            .allocator = allocator,
        };
    }

    /// Create with owned memory
    pub fn init(allocator: std.mem.Allocator, name: []const u8, value: []const u8) !Self {
        return Self{
            .name = try allocator.dupe(u8, name),
            .value = try allocator.dupe(u8, value),
            .allocator = allocator,
        };
    }

    /// Create without copying (for temporary use)
    pub fn initBorrowed(name: []const u8, value: []const u8) Self {
        return Self{
            .name = name,
            .value = value,
            .allocator = null,
        };
    }

    /// Free resources
    pub fn deinit(self: *Self) void {
        if (self.allocator) |alloc| {
            alloc.free(self.name);
            alloc.free(self.value);
        }
        self.* = undefined;
    }

    /// Clone the item
    pub fn clone(self: Self, allocator: std.mem.Allocator) !Self {
        return Self{
            .name = try allocator.dupe(u8, self.name),
            .value = try allocator.dupe(u8, self.value),
            .has_value = self.has_value,
            .allocator = allocator,
        };
    }
};

// ============================================================================
// Tests
// ============================================================================

test "SameSite - toString and fromString" {
    try std.testing.expectEqualStrings("strict", SameSite.strict.toString());
    try std.testing.expectEqualStrings("lax", SameSite.lax.toString());
    try std.testing.expectEqualStrings("none", SameSite.none.toString());

    try std.testing.expectEqual(SameSite.strict, SameSite.fromString("strict").?);
    try std.testing.expectEqual(SameSite.lax, SameSite.fromString("Lax").?);
    try std.testing.expectEqual(SameSite.none, SameSite.fromString("NONE").?);
    try std.testing.expect(SameSite.fromString("invalid") == null);
}

test "PartitionKey - init and clone" {
    const allocator = std.testing.allocator;

    var pk1 = try PartitionKey.init(allocator, "https://example.com");
    defer pk1.deinit();

    var pk2 = try pk1.clone(allocator);
    defer pk2.deinit();

    try std.testing.expect(pk1.eql(pk2));
    try std.testing.expectEqualStrings("https://example.com", pk1.top_level_site);
}

test "Cookie - init and basic properties" {
    const allocator = std.testing.allocator;

    var cookie = try Cookie.init(allocator, "session_id", "abc123");
    defer cookie.deinit();

    try std.testing.expectEqualStrings("session_id", cookie.name);
    try std.testing.expectEqualStrings("abc123", cookie.value);
    try std.testing.expectEqualStrings("/", cookie.path);
    try std.testing.expect(cookie.domain == null);
    try std.testing.expect(cookie.host_only);
    try std.testing.expect(!cookie.secure);
    try std.testing.expect(!cookie.http_only);
    try std.testing.expect(cookie.isSession());
    try std.testing.expect(!cookie.isExpired());
    try std.testing.expect(!cookie.isPartitioned());
}

test "Cookie - clone" {
    const allocator = std.testing.allocator;

    var cookie1 = try Cookie.init(allocator, "test", "value");
    cookie1.secure = true;
    cookie1.same_site = .strict;
    try cookie1.setDomain("example.com");
    defer cookie1.deinit();

    var cookie2 = try cookie1.clone(allocator);
    defer cookie2.deinit();

    try std.testing.expectEqualStrings(cookie1.name, cookie2.name);
    try std.testing.expectEqualStrings(cookie1.value, cookie2.value);
    try std.testing.expectEqualStrings(cookie1.domain.?, cookie2.domain.?);
    try std.testing.expect(cookie2.secure);
    try std.testing.expectEqual(SameSite.strict, cookie2.same_site);
}

test "Cookie - expiration" {
    const allocator = std.testing.allocator;

    var cookie = try Cookie.init(allocator, "test", "value");
    defer cookie.deinit();

    // Session cookie
    try std.testing.expect(cookie.isSession());
    try std.testing.expect(!cookie.isExpired());

    // Set expiry in the past
    cookie.expiry_time = clock.wallMillis() - 1000;
    try std.testing.expect(!cookie.isSession());
    try std.testing.expect(cookie.isExpired());

    // Set expiry in the future
    cookie.expiry_time = clock.wallMillis() + 60000;
    try std.testing.expect(!cookie.isExpired());
}

test "Cookie - hasSameIdentity" {
    const allocator = std.testing.allocator;

    var cookie1 = try Cookie.init(allocator, "session", "val1");
    try cookie1.setDomain("example.com");
    try cookie1.setPath("/app");
    defer cookie1.deinit();

    var cookie2 = try Cookie.init(allocator, "session", "val2");
    try cookie2.setDomain("example.com");
    try cookie2.setPath("/app");
    defer cookie2.deinit();

    // Same identity despite different values
    try std.testing.expect(cookie1.hasSameIdentity(cookie2));

    // Different name
    var cookie3 = try Cookie.init(allocator, "other", "val3");
    try cookie3.setDomain("example.com");
    try cookie3.setPath("/app");
    defer cookie3.deinit();

    try std.testing.expect(!cookie1.hasSameIdentity(cookie3));
}

test "CookieListItem - fromCookie" {
    const allocator = std.testing.allocator;

    var cookie = try Cookie.init(allocator, "name", "value");
    defer cookie.deinit();

    var item = try CookieListItem.fromCookie(allocator, cookie);
    defer item.deinit();

    try std.testing.expectEqualStrings("name", item.name);
    try std.testing.expectEqualStrings("value", item.value);
}
