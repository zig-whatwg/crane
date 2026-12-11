//! The DevTools protocol's cookies (GH #229): the cookie a client's
//! Network.CookieParam describes, and the reads and writes the Network and
//! Storage cookie commands make on a browser context's jar - each through the
//! jar's own algorithms, as Chrome's commands go through its CookieMonster:
//! layered cookies "Store a Cookie" (cookiestore.storeCookie) and "Retrieve
//! Cookies" (CookieJar.retrieve), under the jar's lock, so a cookie a client
//! sets is the cookie a page's document.cookie and requests then see, and
//! every change is told to the jar's hearers (cookieStore change events).
//!
//! Chrome's answers: Chrome for Testing 157.0.8103.78 over raw CDP (lane
//! cookie1, tmp/probes/cookie1/probe1.mjs and result-probe1-chrome-1.txt),
//! and Chromium's code at 157.0.8103.78 (BSD-3; the algorithms reproduced,
//! not copied):
//! - content/browser/devtools/protocol/network_handler.cc: BuildCookie,
//!   MakeCookieFromProtocolValues, ComputeCookieURLs,
//!   CookieRetrieverNetworkService, FilterCookies, NetworkHandler::SetCookie
//!   / SetCookies / DeleteCookies / ClearBrowserCookies / GetCookies /
//!   GetAllCookies;
//! - net/cookies/canonical_cookie.cc CreateSanitizedCookie, net/cookies/
//!   parsed_cookie.cc ParseTokenString / ParseValueString /
//!   IsValidCookieNameValuePair, net/cookies/cookie_util.cc
//!   IsCookiePrefixValid / HasHiddenPrefixName / IsCookiePartitionedValid /
//!   GetCookieDomainWithString, net/cookies/cookie_partition_key.cc
//!   FromUntrustedInput / FromNetworkIsolationKey, net/cookies/
//!   cookie_monster.cc GetAllCookies.

const std = @import("std");
const Allocator = std.mem.Allocator;
const cookiestore = @import("cookiestore");
const url = @import("url");
const protocol = @import("protocol/root.zig");

const N = protocol.Network;
const Cookie = cookiestore.Cookie;
const CookieJar = cookiestore.CookieJar;
const ParsedCookie = cookiestore.http_integration.ParsedCookie;

/// A Network.CookieParam as Chrome reads one: its string enums stay strings,
/// for Chrome takes a sameSite or priority it does not know as the default
/// (the probe: "Bogus" and "lax" set a cookie with no SameSite, "Bogus" one
/// of priority Medium) and refuses only an unknown sourceScheme, with its
/// own message. Unknown fields are ignored (Puppeteer sends whole Cookie
/// objects back).
pub const Param = struct {
    name: []const u8,
    value: []const u8,
    url: ?[]const u8 = null,
    domain: ?[]const u8 = null,
    path: ?[]const u8 = null,
    secure: ?bool = null,
    httpOnly: ?bool = null,
    sameSite: ?[]const u8 = null,
    /// A number (`decoded` checks: std.json would read a string as one).
    expires: ?std.json.Value = null,
    priority: ?[]const u8 = null,
    sourceScheme: ?[]const u8 = null,
    /// An integer (`decoded` checks).
    sourcePort: ?std.json.Value = null,
    partitionKey: ?N.CookiePartitionKey = null,

    /// Whether the numbers are numbers, as crdtp's decoding of the params
    /// requires (the probe: "expires":"123" is -32602 "Invalid
    /// parameters"); a JSON null reads as absent.
    pub fn decoded(self: Param) bool {
        if (self.expires) |v| switch (v) {
            .integer, .float, .null => {},
            else => return false,
        };
        if (self.sourcePort) |v| switch (v) {
            .integer, .null => {},
            .float => |f| if (@round(f) != f) return false,
            else => return false,
        };
        return true;
    }

    fn expiresSeconds(self: Param) ?f64 {
        const v = self.expires orelse return null;
        return switch (v) {
            .integer => |i| @floatFromInt(i),
            .float => |f| f,
            else => null,
        };
    }

    fn port(self: Param) ?i64 {
        const v = self.sourcePort orelse return null;
        return switch (v) {
            .integer => |i| i,
            .float => |f| if (@abs(f) < 1e15) @intFromFloat(f) else std.math.maxInt(i64),
            else => null,
        };
    }
};

/// Why MakeCookieFromProtocolValues refuses a cookie: each -32602 with
/// Chrome's message.
pub const Refusal = enum {
    no_url_or_domain,
    url_not_http,
    partition_key,
    sanitize,
    source_scheme,
    insecure_source_scheme,
    source_port,
    source_port_mismatch,

    pub fn message(self: Refusal) []const u8 {
        return switch (self) {
            .no_url_or_domain => "At least one of the url or domain needs to be specified",
            .url_not_http => "URL must have scheme http or https",
            .partition_key => "Deserializing cookie partition key failed",
            .sanitize => "Sanitizing cookie failed",
            .source_scheme => "Invalid cookie source scheme",
            .insecure_source_scheme => "Secure attribute cannot be set for a cookie with an insecure source scheme",
            .source_port => "Invalid source port",
            .source_port_mismatch => "Source port does not match the url's specified port",
        };
    }
};

/// The cookie a Param describes, and the host "Store a Cookie" takes it
/// from.
pub const Made = struct {
    parsed: ParsedCookie,
    host: []const u8,
};

pub const Outcome = union(enum) {
    made: Made,
    refused: Refusal,
};

/// RFC 6265bis's limits, which Chrome's checks use
/// (kMaxCookieNamePlusValueSize, kMaxCookieAttributeValueSize).
const max_name_value_size = cookiestore.http_integration.max_name_value_size;
const max_attribute_value_size = cookiestore.http_integration.max_attribute_value_size;
/// The cookie age limit (CanonicalCookie::ValidateAndAdjustExpiryDate).
const age_limit_ms = cookiestore.http_integration.cookie_age_limit_ms;

/// Chrome's MakeCookieFromProtocolValues and the CreateSanitizedCookie it
/// calls: the cookie `param` describes, or why it is refused. Everything in
/// `arena`.
pub fn make(arena: Allocator, param: Param, now_ms: i64) !Outcome {
    const url_spec = param.url orelse "";
    var normalized_domain: []const u8 = param.domain orelse "";
    // 1. A url or a domain.
    if (url_spec.len == 0 and normalized_domain.len == 0) return .{ .refused = .no_url_or_domain };
    // 2. The url: http or https; a secure scheme makes the cookie Secure;
    //    its host is the domain when none was given. Its path and port go
    //    no further (the probe: a cookie set with url http://a.test:P/x/y
    //    has path "/" and source port 80) - but an explicit port must equal
    //    a sourcePort given (step 12).
    var secure = param.secure orelse false;
    var url_port: ?u16 = null;
    if (url_spec.len != 0) {
        const source = (try parseUrl(arena, url_spec)) orelse return .{ .refused = .url_not_http };
        if (!std.mem.eql(u8, source.scheme, "http") and !std.mem.eql(u8, source.scheme, "https")) return .{ .refused = .url_not_http };
        secure = secure or std.mem.eql(u8, source.scheme, "https");
        url_port = source.port;
        if (normalized_domain.len == 0) normalized_domain = source.host;
    }
    // 3. A domain with a leading dot is the cookie's Domain attribute; one
    //    without is only the host of a host-only cookie.
    var url_host = normalized_domain;
    if (normalized_domain.len != 0) {
        if (normalized_domain[0] == '.') url_host = normalized_domain[1..] else normalized_domain = "";
    }
    // 4. The URL the cookie is made for: "http(s)://" and that host.
    // 5. The expiry: none below 0, the epoch at 0, else those seconds.
    var expiry_ms: ?i64 = null;
    if (param.expiresSeconds()) |expires| if (expires >= 0) {
        expiry_ms = if (expires == 0) 0 else secondsToMillis(expires);
    };
    // 6-7. SameSite and priority: exactly Chrome's names, else the default.
    const same_site: cookiestore.SameSite = blk: {
        const text = param.sameSite orelse break :blk .unset;
        if (std.mem.eql(u8, text, "Lax")) break :blk .lax;
        if (std.mem.eql(u8, text, "Strict")) break :blk .strict;
        if (std.mem.eql(u8, text, "None")) break :blk .none;
        break :blk .unset;
    };
    const priority: cookiestore.cookie.Priority = blk: {
        const text = param.priority orelse break :blk .medium;
        if (std.mem.eql(u8, text, "High")) break :blk .high;
        if (std.mem.eql(u8, text, "Low")) break :blk .low;
        break :blk .medium;
    };
    // 8. The partition key, from a non-empty topLevelSite: the site it names
    //    (CookiePartitionKey::FromUntrustedInput, loose: "https://a.test/x"
    //    and "https://sub.a.test" are https://a.test), or a refusal for one
    //    that is no site.
    var partition_key: ?cookiestore.PartitionKey = null;
    if (param.partitionKey) |key| if (key.topLevelSite.len != 0) {
        const site = (try topLevelSiteOf(arena, key.topLevelSite)) orelse return .{ .refused = .partition_key };
        partition_key = .{ .top_level_site = site, .has_cross_site_ancestor = key.hasCrossSiteAncestor, .allocator = null };
    };
    const http_only = param.httpOnly orelse false;

    // 9. CreateSanitizedCookie.
    const name = param.name;
    const value = param.value;
    // The name, value and path as Set-Cookie parsing would read them back
    // (ParseTokenString, ParseValueString), and the pair's grammar and size
    // (IsValidCookieNameValuePair).
    if (!isTokenString(name) or !isValueString(value)) return .{ .refused = .sanitize };
    const path_param = param.path orelse "";
    if (!isValueString(path_param)) return .{ .refused = .sanitize };
    if (name.len == 0 and value.len == 0) return .{ .refused = .sanitize };
    if (name.len + value.len > max_name_value_size) return .{ .refused = .sanitize };
    for (name) |c| if (isControl(c) or c == ';' or c == '=') return .{ .refused = .sanitize };
    for (value) |c| if (isControl(c) or c == ';') return .{ .refused = .sanitize };
    // The Domain attribute's characters and size.
    if (normalized_domain.len != 0) {
        if (!isValueString(normalized_domain) or normalized_domain.len > max_attribute_value_size) return .{ .refused = .sanitize };
        for (normalized_domain) |c| if (isControl(c) or c == ';') return .{ .refused = .sanitize };
        // GetCookieDomainWithString: no %-escaped domain.
        if (std.mem.indexOfScalar(u8, normalized_domain, '%') != null) return .{ .refused = .sanitize };
    }
    // The URL of step 4, which must parse to a host with no leading dot and
    // not ending in ".." (DomainIsHostOnly; GetCookieDomainWithString).
    const made_url = (try parseUrl(arena, try std.fmt.allocPrint(arena, "{s}://{s}", .{ if (secure) "https" else "http", url_host }))) orelse return .{ .refused = .sanitize };
    const host = made_url.host;
    if (host.len == 0 or host[0] == '.' or std.mem.endsWith(u8, host, "..")) return .{ .refused = .sanitize };
    // The path (CanonPathWithString on a URL whose path is "/"): one given
    // must start with "/", and is kept as a URL's path serializes - the URL
    // Standard's path state, where Chrome runs url::CanonicalizePath - at
    // most 1024 bytes so.
    var cookie_path: []const u8 = "/";
    if (path_param.len != 0) {
        if (path_param[0] != '/') return .{ .refused = .sanitize };
        cookie_path = try canonicalPath(arena, path_param);
        if (cookie_path.len > max_attribute_value_size) return .{ .refused = .sanitize };
    }
    // The name prefixes (IsCookiePrefixValid, on a URL that is https exactly
    // when the cookie is Secure).
    const domain_attribute = normalized_domain.len != 0;
    if (!prefixValid(name, secure, http_only, domain_attribute, cookie_path)) return .{ .refused = .sanitize };
    // A nameless cookie's value may not pose as a prefixed name
    // (HasHiddenPrefixName: after leading SP and HTAB), nor hold a "=",
    // which would serialize as another name's pair (Chromium's
    // kCookieParseRejectEmptyNameAmbiguous, on in 157: the probe's
    // {"name":"","value":"a=b"} is refused). Only a DevTools client's cookie
    // is held to it here; a set-cookie-string's nameless cookie follows
    // RFC 6265bis (http_integration.parseCookie).
    if (name.len == 0 and prefixOf(std.mem.trimStart(u8, value, " \t")) != .none) return .{ .refused = .sanitize };
    if (name.len == 0 and std.mem.indexOfScalar(u8, value, '=') != null) return .{ .refused = .sanitize };
    // A partitioned cookie is Secure (IsCookiePartitionedValid).
    if (partition_key != null and !secure) return .{ .refused = .sanitize };
    // ValidateAndAdjustExpiryDate: at most 400 days from its creation.
    if (expiry_ms) |ms| expiry_ms = @min(ms, now_ms +| age_limit_ms);

    // The source scheme and port the made URL gives (CreateSanitizedCookie:
    // a Secure cookie's URL is https, so it is Secure and 443; otherwise
    // NonSecure and 80) ...
    var source_scheme: cookiestore.cookie.SourceScheme = if (secure) .secure else .non_secure;
    var source_port: i32 = if (secure) 443 else 80;
    // 10-11. ... unless the client names its own.
    if (param.sourceScheme) |text| {
        source_scheme = if (std.mem.eql(u8, text, "Unset"))
            .unset
        else if (std.mem.eql(u8, text, "NonSecure"))
            .non_secure
        else if (std.mem.eql(u8, text, "Secure"))
            .secure
        else
            return .{ .refused = .source_scheme };
        if (secure and source_scheme == .non_secure) return .{ .refused = .insecure_source_scheme };
    }
    // 12. A port: -1 (unspecified) or 1-65535, and the url's own when it
    //     names one other than its scheme's default.
    if (param.port()) |port| {
        if (port != -1 and (port < 1 or port > 65535)) return .{ .refused = .source_port };
        if (url_port) |named| if (named != port) return .{ .refused = .source_port_mismatch };
        source_port = @intCast(port);
    }

    var parsed: ParsedCookie = .{ .cookie = try Cookie.init(arena, name, value) };
    const cookie = &parsed.cookie;
    cookie.secure = secure;
    cookie.http_only = http_only;
    cookie.same_site = same_site;
    cookie.priority = priority;
    cookie.expiry_time = expiry_ms;
    cookie.source_scheme = source_scheme;
    cookie.source_port = source_port;
    cookie.partition_key = partition_key;
    try cookie.setPath(cookie_path);
    cookie.has_path = true;
    if (domain_attribute) {
        // The Domain attribute, canonical (GetCookieDomainWithString's
        // CanonicalizeHost: lowercase, IDNA); "Store a Cookie" decides
        // whether it stays a Domain cookie (a public suffix that is the
        // host, steps 5-7). Chrome also makes a Domain attribute naming an
        // IP address host-only; Crane's store keeps it a Domain cookie
        // (GH #234).
        try cookie.setDomain(host);
    } else {
        cookie.host_only = true;
    }
    return .{ .made = .{ .parsed = parsed, .host = host } };
}

/// NetworkHandler::SetCookie's store: the cookie into `jar` through "Store
/// a Cookie", as CookieManager::SetCanonicalCookie takes it from a DevTools
/// client - from a simulated https source (cookie_util::
/// SimulatedCookieSource(cookie, "https")), HttpOnly included, every
/// SameSite context allowed (SameSiteCookieContext::MakeInclusive). Whether
/// it was stored (or left as it was): a refusal - SameSite=None without
/// Secure - is false.
pub fn store(arena: Allocator, jar: *CookieJar, made: *Made) !bool {
    jar.lock();
    defer jar.unlock();
    const result = try cookiestore.storeCookie(arena, jar, &made.parsed, .{
        .is_secure = true,
        .host = made.host,
        .http_only_allowed = true,
        .same_site_strict_or_lax_allowed = true,
    });
    return result != .ignored;
}

/// NetworkHandler::SetCookies (Network.setCookies, Storage.setCookies):
/// every cookie made first - one refused stores none, and the command
/// fails "Invalid cookie fields" - then each stored, one the store refuses
/// dropped without a word. False for a refusal. The caller has checked each
/// param is `decoded` (a failure there is the params', -32602 "Invalid
/// parameters", before anything else).
pub fn setAll(arena: Allocator, jar: *CookieJar, params: []const Param, now_ms: i64) !bool {
    const made = try arena.alloc(Made, params.len);
    for (params, made) |param, *slot| switch (try make(arena, param, now_ms)) {
        .made => |m| slot.* = m,
        .refused => return false,
    };
    for (made) |*m| _ = try store(arena, jar, m);
    return true;
}

/// Network.getCookies: the cookies for each of `urls` (Chrome's
/// CookieRetrieverNetworkService: CookieMonster::GetCookieList with
/// CookieOptions::MakeAllInclusive - HttpOnly and every SameSite cookie,
/// Secure ones only for a secure URL), without duplicates. A URL that does
/// not parse, or whose scheme keeps no cookies, has none. A partitioned
/// cookie is the page's only: its partition key is the top-level site of
/// `top_level_url` - the session's page - with a cross-site ancestor when
/// the URL is cross-site to it (CookiePartitionKey::FromNetworkIsolationKey);
/// a page with no site (about:blank) has no partition. Chrome's answer's
/// order is a hash map's, which no client reads; this one's is the URLs'
/// and, within each, retrieval's sort.
pub fn forUrls(arena: Allocator, jar: *CookieJar, urls: []const []const u8, top_level_url: ?[]const u8) ![]const N.Cookie {
    var out: std.ArrayList(N.Cookie) = .empty;
    var seen: std.StringHashMapUnmanaged(void) = .empty;
    const top_site: ?[]const u8 = if (top_level_url) |top| blk: {
        const parsed = (try parseUrl(arena, top)) orelse break :blk null;
        break :blk try cookiestore.siteOf(arena, try parsed.serialized(arena));
    } else null;
    for (urls) |text| {
        const parsed = (try parseUrl(arena, text)) orelse continue;
        const serialized = try parsed.serialized(arena);
        // Retrieval's own reading of the URL: http(s) and ws(s) only.
        const request = cookiestore.RequestUrl.of(serialized) orelse continue;
        const partition: ?cookiestore.PartitionKey = if (top_site) |site| .{
            .top_level_site = site,
            .has_cross_site_ancestor = !try cookiestore.sameSite(arena, top_level_url.?, serialized),
        } else null;
        var cookies = blk: {
            jar.lock();
            defer jar.unlock();
            // A Secure cookie only for a URL deemed secure: https, wss, or
            // a potentially trustworthy http URL such as http://localhost,
            // as Chrome's IncludeForRequestURL (RequestUrl.secure).
            break :blk try jar.retrieve(.{
                .host = request.host,
                .path = request.path,
                .is_http = true,
                .is_secure = request.secure,
                .same_site = .strict_or_less,
                .partition_key = partition,
            });
        };
        defer {
            for (cookies.items) |*c| c.deinit();
            cookies.deinit(jar.allocator);
        }
        for (cookies.items) |*cookie| {
            // Chrome's key: name, domain, path, Secure, and partition.
            const key = try std.fmt.allocPrint(arena, "{s}\x00{s}\x00{}\x00{s}\x00{}\x00{s}\x00{}", .{
                cookie.name,
                cookie.domain orelse "",
                cookie.host_only,
                cookie.path,
                cookie.secure,
                if (cookie.partition_key) |k| k.top_level_site else "",
                if (cookie.partition_key) |k| k.has_cross_site_ancestor else false,
            });
            const entry = try seen.getOrPut(arena, key);
            if (entry.found_existing) continue;
            try out.append(arena, try toProtocol(arena, cookie));
        }
    }
    return out.items;
}

/// Network.getAllCookies and Storage.getCookies: every cookie of the jar,
/// sorted as CookieMonster::GetAllCookies sorts (longer paths first, then
/// earlier creation), expired ones collected first, none touched.
pub fn all(arena: Allocator, jar: *CookieJar) ![]const N.Cookie {
    var cookies = blk: {
        jar.lock();
        defer jar.unlock();
        break :blk try jar.snapshot();
    };
    defer {
        for (cookies.items) |*c| c.deinit();
        cookies.deinit(jar.allocator);
    }
    const out = try arena.alloc(N.Cookie, cookies.items.len);
    for (cookies.items, out) |*cookie, *slot| slot.* = try toProtocol(arena, cookie);
    return out;
}

/// Network.deleteCookies' refusals (-32602).
pub const DeleteRefusal = enum {
    no_url_or_domain,
    url_not_http,

    pub fn message(self: DeleteRefusal) []const u8 {
        return switch (self) {
            .no_url_or_domain => "At least one of the url and domain needs to be specified",
            .url_not_http => "An http or https url URL must be specified",
        };
    }
};

/// NetworkHandler::DeleteCookies: every cookie whose name is `name`, whose
/// domain - as Chrome writes it, with a leading dot for a Domain cookie - is
/// exactly the domain given or else the url's host, whose path is exactly
/// the one given (any when none), and whose partition key is exactly the
/// one given, none matching none (FilterCookies). So a url, or a domain
/// without a dot, deletes host-only cookies alone (the probe). Each
/// deletion is told to the jar's hearers.
pub fn delete(arena: Allocator, jar: *CookieJar, params: N.deleteCookies.Params) !?DeleteRefusal {
    // Chrome answers the first refusal and then also finds no http(s) url
    // (its handler does not return there): the command deletes nothing.
    if (params.url == null and params.domain == null) return .no_url_or_domain;
    var normalized_domain = params.domain orelse "";
    if (normalized_domain.len == 0) {
        const source = (try parseUrl(arena, params.url orelse "")) orelse return .url_not_http;
        if (!std.mem.eql(u8, source.scheme, "http") and !std.mem.eql(u8, source.scheme, "https")) return .url_not_http;
        normalized_domain = source.host;
    }
    const path = params.path orelse "";
    jar.lock();
    defer jar.unlock();
    var index: usize = 0;
    while (index < jar.cookies.items.len) {
        const cookie = &jar.cookies.items[index];
        const matches = std.mem.eql(u8, cookie.name, params.name) and
            domainIs(cookie, normalized_domain) and
            (path.len == 0 or std.mem.eql(u8, cookie.path, path)) and
            partitionIs(cookie, params.partitionKey);
        if (matches) jar.deleteAt(index) else index += 1;
    }
    return null;
}

/// Network.clearBrowserCookies and Storage.clearCookies: every cookie,
/// each deletion told (CookieManager::DeleteCookies, an empty filter).
pub fn clear(jar: *CookieJar) void {
    jar.lock();
    defer jar.unlock();
    jar.deleteAll();
}

/// BuildCookie: the Network.Cookie of `cookie`, its strings in `arena`.
pub fn toProtocol(arena: Allocator, cookie: *const Cookie) !N.Cookie {
    const domain = cookie.domain orelse "";
    return .{
        .name = try arena.dupe(u8, cookie.name),
        .value = try arena.dupe(u8, cookie.value),
        // CanonicalCookie::Domain(): a Domain cookie's with its dot.
        .domain = if (cookie.host_only) try arena.dupe(u8, domain) else try std.fmt.allocPrint(arena, ".{s}", .{domain}),
        .path = try arena.dupe(u8, cookie.path),
        .expires = if (cookie.expiry_time) |ms| @as(f64, @floatFromInt(ms)) / 1000.0 else -1,
        // net::cookie_util::NameValueSizeBytes.
        .size = @intCast(cookie.name.len + cookie.value.len),
        .httpOnly = cookie.http_only,
        .secure = cookie.secure,
        .session = cookie.expiry_time == null,
        // BuildCookieSameSite: none for an unspecified SameSite.
        .sameSite = switch (cookie.same_site) {
            .strict => .Strict,
            .lax => .Lax,
            .none => .None,
            .unset => null,
        },
        .priority = switch (cookie.priority) {
            .low => .Low,
            .medium => .Medium,
            .high => .High,
        },
        .sourceScheme = switch (cookie.source_scheme) {
            .unset => .Unset,
            .non_secure => .NonSecure,
            .secure => .Secure,
        },
        .sourcePort = cookie.source_port,
        .partitionKey = if (cookie.partition_key) |key| .{
            .topLevelSite = try arena.dupe(u8, key.top_level_site),
            .hasCrossSiteAncestor = key.has_cross_site_ancestor,
        } else null,
    };
}

// ============================================================================
// Steps
// ============================================================================

/// A URL as the cookie steps read it: its scheme, its serialized host
/// ("" for none), the port it names (null for its scheme's default or
/// none), and its path.
const ParsedUrl = struct {
    scheme: []const u8,
    host: []const u8,
    port: ?u16,
    path: []const u8,

    /// "scheme://host[:port]path": what cookiestore.RequestUrl.of reads.
    fn serialized(self: ParsedUrl, arena: Allocator) ![]const u8 {
        if (self.port) |port| return std.fmt.allocPrint(arena, "{s}://{s}:{d}{s}", .{ self.scheme, self.host, port, self.path });
        return std.fmt.allocPrint(arena, "{s}://{s}{s}", .{ self.scheme, self.host, self.path });
    }
};

/// `input` by the URL Standard's basic URL parser (GURL's place in Chrome),
/// or null when it does not parse.
fn parseUrl(arena: Allocator, input: []const u8) !?ParsedUrl {
    const record = url.parser.basic_url_parser.parse(arena, input, null) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    };
    const host: []const u8 = if (record.host) |h| url.host_serializer.serializeHost(arena, h) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        else => return null,
    } else "";
    var path: std.ArrayList(u8) = .empty;
    switch (record.path) {
        .opaque_path => |p| try path.appendSlice(arena, p),
        .segments => |*segments| for (segments.toSlice()) |segment| {
            try path.append(arena, '/');
            try path.appendSlice(arena, segment);
        },
    }
    if (path.items.len == 0) try path.append(arena, '/');
    return .{ .scheme = record.scheme(), .host = host, .port = record.port, .path = path.items };
}

/// A cookie path as the URL Standard serializes it: `path` as the path of
/// an http URL (dot segments resolved, the path percent-encode set
/// escaped), a "?" or "#" in it escaped first so it stays in the path.
fn canonicalPath(arena: Allocator, path: []const u8) ![]const u8 {
    var escaped: std.ArrayList(u8) = .empty;
    for (path) |c| switch (c) {
        '?' => try escaped.appendSlice(arena, "%3F"),
        '#' => try escaped.appendSlice(arena, "%23"),
        else => try escaped.append(arena, c),
    };
    const parsed = (try parseUrl(arena, try std.fmt.allocPrint(arena, "http://h{s}", .{escaped.items}))) orelse return path;
    return parsed.path;
}

/// CookiePartitionKey::FromUntrustedInput (loose): the site an http(s)
/// URL `text` is on, or null for text that names no site.
fn topLevelSiteOf(arena: Allocator, text: []const u8) !?[]const u8 {
    const parsed = (try parseUrl(arena, text)) orelse return null;
    if (!std.mem.eql(u8, parsed.scheme, "http") and !std.mem.eql(u8, parsed.scheme, "https")) return null;
    return cookiestore.siteOf(arena, try parsed.serialized(arena));
}

fn secondsToMillis(seconds: f64) i64 {
    const ms = seconds * 1000.0;
    if (ms >= @as(f64, @floatFromInt(std.math.maxInt(i64)))) return std.math.maxInt(i64);
    return @intFromFloat(@trunc(ms));
}

/// HttpUtil::IsControlChar.
fn isControl(c: u8) bool {
    return c <= 0x1F or c == 0x7F;
}

/// Whether ParsedCookie::ParseTokenString(s) is `s`: no terminator (CR,
/// LF, NUL), no ";" or "=", no SP or HTAB at either end.
fn isTokenString(s: []const u8) bool {
    if (std.mem.indexOfAny(u8, s, ";=") != null) return false;
    return isValueString(s);
}

/// Whether ParsedCookie::ParseValueString(s) is `s`: no terminator, no
/// ";", no SP or HTAB at either end.
fn isValueString(s: []const u8) bool {
    if (std.mem.indexOfAny(u8, s, "\r\n\x00;") != null) return false;
    if (s.len == 0) return true;
    return !isWhitespace(s[0]) and !isWhitespace(s[s.len - 1]);
}

fn isWhitespace(c: u8) bool {
    return c == ' ' or c == '\t';
}

const Prefix = enum { none, secure, host_http, http, host };

/// cookie_util::GetCookiePrefix: the first of Chrome's prefixes `name`
/// starts with, ASCII case-insensitively.
fn prefixOf(name: []const u8) Prefix {
    const prefixes = [_]struct { text: []const u8, prefix: Prefix }{
        .{ .text = "__Secure-", .prefix = .secure },
        .{ .text = "__Host-Http-", .prefix = .host_http },
        .{ .text = "__Http-", .prefix = .http },
        .{ .text = "__Host-", .prefix = .host },
    };
    for (prefixes) |p| {
        if (name.len >= p.text.len and std.ascii.eqlIgnoreCase(name[0..p.text.len], p.text)) return p.prefix;
    }
    return .none;
}

/// cookie_util::IsCookiePrefixValid for a cookie made on a URL that is
/// https exactly when the cookie is Secure.
fn prefixValid(name: []const u8, secure: bool, http_only: bool, domain_attribute: bool, path: []const u8) bool {
    const host_valid = secure and std.mem.eql(u8, path, "/") and !domain_attribute;
    return switch (prefixOf(name)) {
        .none => true,
        .secure => secure,
        .host => host_valid,
        .http => secure and http_only,
        .host_http => secure and http_only and host_valid,
    };
}

/// Whether `cookie`'s domain, as CanonicalCookie::Domain() writes it, is
/// `domain` byte for byte.
fn domainIs(cookie: *const Cookie, domain: []const u8) bool {
    const own = cookie.domain orelse "";
    if (cookie.host_only) return std.mem.eql(u8, own, domain);
    return domain.len == own.len + 1 and domain[0] == '.' and std.mem.eql(u8, domain[1..], own);
}

/// FilterCookies' partition test: a key given matches a cookie of that
/// exact key (its topLevelSite as written, and its ancestor bit); none
/// given, a cookie with none.
fn partitionIs(cookie: *const Cookie, key: ?N.CookiePartitionKey) bool {
    const own = cookie.partition_key orelse return key == null;
    const wanted = key orelse return false;
    return std.mem.eql(u8, own.top_level_site, wanted.topLevelSite) and own.has_cross_site_ancestor == wanted.hasCrossSiteAncestor;
}
