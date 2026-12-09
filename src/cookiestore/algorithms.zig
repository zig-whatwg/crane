//! Cookie Store Algorithms
//!
//! WHATWG Cookie Store Standard: https://cookiestore.spec.whatwg.org/
//! RFC 6265bis: https://datatracker.ietf.org/doc/html/draft-ietf-httpbis-rfc6265bis
//!
//! This module implements the spec algorithms for cookie operations:
//! - query cookies
//! - set a cookie
//! - delete a cookie
//! - create a CookieListItem

const std = @import("std");
const clock = @import("clock");
const Cookie = @import("cookie.zig").Cookie;
const SameSite = @import("cookie.zig").SameSite;
const PartitionKey = @import("cookie.zig").PartitionKey;
const CookieListItem = @import("cookie.zig").CookieListItem;
const CookieChangeObserver = @import("change_observer.zig").CookieChangeObserver;
const CookieJar = @import("jar.zig").CookieJar;
const RetrieveOptions = @import("jar.zig").RetrieveOptions;
const validation = @import("validation.zig");
const domain_matching = @import("domain_matching.zig");
const http_integration = @import("http_integration.zig");

/// Error types for cookie operations
pub const CookieError = error{
    /// Validation failed (invalid characters, prefix rules, etc.)
    ValidationError,
    /// Domain is not valid for the request
    DomainError,
    /// Path is not valid
    PathError,
    /// Security constraint violated
    SecurityError,
    /// Memory allocation failed
    OutOfMemory,
};

/// Longest lifetime a cookie may be given.
///
/// RFC 6265bis §5.5: an expiry-time more than 400 days in the future is capped
/// at 400 days from now. Applies to both `expires` and `maxAge`.
pub const MAX_EXPIRY_MS: i64 = 400 * 24 * 60 * 60 * 1000;

/// Options for setting a cookie
/// https://cookiestore.spec.whatwg.org/#set-a-cookie
pub const SetCookieOptions = struct {
    /// Cookie name (required)
    name: []const u8,
    /// Cookie value (required)
    value: []const u8,
    /// Expiration time as milliseconds timestamp (null = session cookie).
    /// Mutually exclusive with `max_age`.
    expires: ?i64 = null,
    /// Lifetime in seconds from now (null = not supplied).
    /// Mutually exclusive with `expires`; a non-positive value expires the
    /// cookie immediately, which deletes any cookie of the same identity.
    max_age: ?i64 = null,
    /// Domain attribute (null = host-only cookie)
    domain: ?[]const u8 = null,
    /// Path attribute (default = "/")
    path: []const u8 = "/",
    /// Path component of the creation URL.
    ///
    /// Only consulted when `path` is empty, to compute the default-path
    /// (RFC 6265bis §5.1.4). CookieStore.set() passes "/" explicitly, so this
    /// is for callers that follow the HTTP rule instead.
    url_path: []const u8 = "/",
    /// SameSite attribute (default = strict)
    same_site: SameSite = .strict,
    /// Whether this is a partitioned cookie
    partitioned: bool = false,
    /// Partition key for partitioned cookies
    partition_key: ?PartitionKey = null,
    /// The creation URL as the cookie's source (http_integration
    /// StoreOptions.source): the CookieStore's client's URL, `script`.
    source: ?http_integration.CookieSource = null,
};

/// Options for deleting a cookie
/// https://cookiestore.spec.whatwg.org/#delete-a-cookie
pub const DeleteCookieOptions = struct {
    /// Cookie name (required)
    name: []const u8,
    /// Domain attribute (null = match any)
    domain: ?[]const u8 = null,
    /// Path attribute (default = "/")
    path: []const u8 = "/",
    /// Whether this is a partitioned cookie
    partitioned: bool = false,
};

/// Query cookies algorithm
/// https://cookiestore.spec.whatwg.org/#query-cookies
///
/// Returns a list of CookieListItems matching the criteria.
/// HttpOnly cookies are automatically filtered out (non-HTTP API).
pub fn queryCookies(
    allocator: std.mem.Allocator,
    jar: *CookieJar,
    url_host: []const u8,
    url_path: []const u8,
    name: ?[]const u8,
) !std.ArrayListUnmanaged(CookieListItem) {
    var result: std.ArrayListUnmanaged(CookieListItem) = .empty;
    errdefer {
        for (result.items) |*item| item.deinit();
        result.deinit(allocator);
    }

    // Query cookies step 3.2.1: normalize a provided name, including an
    // empty one. A null name alone means no filter.
    const normalized_name = if (name) |n| normalizeCookieNameOrValue(n) else null;

    // Retrieve cookies from jar (non-HTTP API, so HttpOnly filtered out) -
    // copies, owned once the jar is released (a worker's fetch can store on
    // another thread meanwhile).
    var cookies = blk: {
        jar.lock();
        defer jar.unlock();
        break :blk try jar.retrieve(.{
            .host = url_host,
            .path = url_path,
            .is_http = false, // CookieStore API is non-HTTP
            .is_secure = true, // Assume secure context (required by spec)
            .same_site = .strict_or_less,
            .name = normalized_name,
        });
    };
    defer {
        for (cookies.items) |*c| c.deinit();
        // retrieve allocates the list with the jar's allocator; only the
        // returned serialized/query result uses this caller's allocator.
        cookies.deinit(jar.allocator);
    }

    // Convert to CookieListItems
    for (cookies.items) |cookie| {
        // Filter by name if specified
        if (normalized_name) |n| {
            const cookie_name = normalizeCookieNameOrValue(cookie.name);
            if (!std.mem.eql(u8, cookie_name, n)) {
                continue;
            }
        }

        const item = try createCookieListItem(allocator, cookie);
        try result.append(allocator, item);
    }

    return result;
}

/// Set a cookie algorithm
/// https://cookiestore.spec.whatwg.org/#set-a-cookie
///
/// Creates and stores a cookie with all validation steps. Records nothing for
/// `change` event dispatch; use `setCookieObserved` when an observer exists.
pub fn setCookie(
    allocator: std.mem.Allocator,
    jar: *CookieJar,
    url_host: []const u8,
    options: SetCookieOptions,
) !void {
    return setCookieObserved(allocator, jar, null, url_host, options);
}

/// Set a cookie, recording the resulting change for `change` event dispatch.
///
/// https://cookiestore.spec.whatwg.org/#set-a-cookie, then
/// https://cookiestore.spec.whatwg.org/#process-cookie-changes
///
/// `observer` may be null, in which case this is exactly `setCookie`.
///
/// What gets recorded follows what script can observe:
/// - a set that leaves a live cookie behind is a `changed` entry, including an
///   overwrite, which is one `changed` and never a delete plus an add;
/// - a set whose expiry is already past is a deletion, and a deletion is only
///   observable when there was something to delete. WPT's
///   `cookieStore_event_delete.https.window.js` asserts exactly that: deleting
///   a cookie that does not exist fires no event.
pub fn setCookieObserved(
    allocator: std.mem.Allocator,
    jar: *CookieJar,
    observer: ?*CookieChangeObserver,
    url_host: []const u8,
    options: SetCookieOptions,
) !void {
    // Step 1-2: Normalize name and value
    const name = normalizeCookieNameOrValue(options.name);
    const value = normalizeCookieNameOrValue(options.value);

    // Step 3: Validate name and value characters
    validation.validateNameValue(name, value) catch {
        return CookieError.ValidationError;
    };

    // Step 6: Check reserved prefixes in name
    validation.validateReservedPrefix(name) catch {
        return CookieError.ValidationError;
    };

    // Steps 7-9: Size validation is in validateNameValue

    // Step 10: Get host
    const host = url_host;

    // Step 11: Domain validation
    var cookie_domain: ?[]const u8 = null;
    var host_only = true;

    if (options.domain) |domain| {
        // Domain must not start with dot
        validation.validateDomain(domain) catch {
            return CookieError.DomainError;
        };

        // Check __Host- prefix - cannot have domain
        if (validation.hasHostPrefix(name)) {
            return CookieError.ValidationError;
        }

        // Validate domain is a registrable domain suffix
        if (!try domain_matching.isRegistrableDomainSuffixOrEqual(allocator, host, domain)) {
            return CookieError.DomainError;
        }

        cookie_domain = domain;
        host_only = false;
    }

    // Step 12: Expires / Max-Age handling.
    const expiry_time = try resolveExpiry(options.expires, options.max_age);

    // Step 13-16: Path validation. The default-path comes from the creation
    // URL's *path* (RFC 6265bis §5.1.4); passing the host here made
    // getDefaultPath return "/" unconditionally, since a host never starts
    // with "/".
    var path = options.path;
    if (path.len == 0) {
        path = domain_matching.getDefaultPath(options.url_path);
    }

    validation.validatePath(path) catch {
        return CookieError.PathError;
    };

    // Check __Host- prefix - path must be "/"
    if (validation.hasHostPrefix(name) and !std.mem.eql(u8, path, "/")) {
        return CookieError.ValidationError;
    }

    // Step 17: Always Secure (CookieStore requires SecureContext)
    const secure = true;

    // Step 18: SameSite handling
    const same_site = options.same_site;

    // SameSite=None requires Secure
    if (same_site == .none and !secure) {
        return CookieError.SecurityError;
    }

    // Step 19: Partitioned handling
    const partitioned = options.partitioned;

    // The cookie the attributes describe (steps 11-23): Domain if given,
    // Expires or Max-Age, Path (always - it has a Path attribute), Secure,
    // SameSite and Partitioned.
    var parsed: http_integration.ParsedCookie = .{ .cookie = try Cookie.init(allocator, name, value) };
    defer parsed.deinit();
    const cookie = &parsed.cookie;
    cookie.secure = secure;
    cookie.same_site = same_site;
    cookie.expiry_time = expiry_time;
    if (cookie_domain) |d| try cookie.setDomain(d);
    cookie.host_only = host_only;
    try cookie.setPath(path);
    cookie.has_path = true;
    if (partitioned) {
        if (options.partition_key) |pk| {
            try cookie.setPartitionKey(pk);
        }
    }

    // The check below and the store after it, under one hold of the jar: a
    // worker's fetch can store on another thread between them otherwise.
    // Released before the change is recorded for the observer.
    var jar_held = true;
    jar.lock();
    defer if (jar_held) jar.unlock();

    // Whether this displaces an existing cookie has to be read before the
    // store, because storing an expired cookie removes the old one. A
    // host-only cookie's host is the URL's, which the store gives it.
    const displaced = blk: {
        if (!host_only) break :blk jarHolds(jar, cookie.*);
        var probe = try cookie.clone(allocator);
        defer probe.deinit();
        try probe.setDomain(host);
        probe.host_only = true;
        break :blk jarHolds(jar, probe);
    };

    // Step 24: the storage model, as for a cookie received from a
    // "non-HTTP" API - which may neither set nor replace an HttpOnly one.
    // The Cookie Store API is SecureContext-only, so the URL is secure.
    const result = try http_integration.storeCookie(allocator, jar, &parsed, .{
        .is_secure = true,
        .host = host,
        .http_only_allowed = false,
        .source = options.source,
    });
    jar_held = false;
    jar.unlock();
    // Step 25: success, whatever the storage model made of it - an ignored
    // or unchanged cookie is no change to observe.
    if (result != .stored) return;

    if (observer) |obs| {
        if (cookie.isExpired()) {
            // Nothing was there to delete, so nothing is observable.
            if (displaced) try obs.recordChange(.deleted, cookie.*);
        } else {
            try obs.recordChange(.changed, cookie.*);
        }
    }
}

/// Whether the jar already holds a cookie of the same identity
/// (name, domain, path, partition key). Call with the jar locked.
fn jarHolds(jar: *const CookieJar, cookie: Cookie) bool {
    for (jar.cookies.items) |existing| {
        if (existing.hasSameIdentity(cookie)) return true;
    }
    return false;
}

/// Resolve the expiry-time for a cookie being set.
/// RFC 6265bis §5.5 steps 3-5, as reached from
/// https://cookiestore.spec.whatwg.org/#set-a-cookie
///
/// Returns null for a session cookie, or a wall-clock millisecond timestamp.
/// A timestamp already in the past is how a deletion is expressed: `jar.store`
/// drops the matching cookie and declines to store the expired one.
fn resolveExpiry(expires: ?i64, max_age: ?i64) CookieError!?i64 {
    // `expires` and `maxAge` are mutually exclusive; supplying both fails,
    // which the Cookie Store API surfaces to script as a TypeError.
    if (expires != null and max_age != null) {
        return CookieError.ValidationError;
    }

    const now = clock.wallMillis();
    // Saturating so an absurd max-age cannot wrap past the ceiling.
    const ceiling = now +| MAX_EXPIRY_MS;

    if (max_age) |seconds| {
        // Non-positive max-age means the earliest representable date.
        if (seconds <= 0) return 0;
        return @min(now +| (seconds *| 1000), ceiling);
    }

    if (expires) |at| {
        return @min(at, ceiling);
    }

    // Neither given: a session cookie, which never expires by time.
    return null;
}

/// Delete a cookie algorithm
/// https://cookiestore.spec.whatwg.org/#delete-a-cookie
///
/// Deletes a cookie by setting it with an expired date.
pub fn deleteCookie(
    allocator: std.mem.Allocator,
    jar: *CookieJar,
    url_host: []const u8,
    options: DeleteCookieOptions,
) !void {
    return deleteCookieObserved(allocator, jar, null, url_host, options);
}

/// Delete a cookie, recording the deletion for `change` event dispatch.
/// https://cookiestore.spec.whatwg.org/#delete-a-cookie
///
/// `observer` may be null, in which case this is exactly `deleteCookie`.
pub fn deleteCookieObserved(
    allocator: std.mem.Allocator,
    jar: *CookieJar,
    observer: ?*CookieChangeObserver,
    url_host: []const u8,
    options: DeleteCookieOptions,
) !void {
    // Step 1: Get earliest representable date (epoch - 1 year for safety)
    const expires: i64 = 0; // Unix epoch = Jan 1, 1970 = definitely expired

    // Step 2: Normalize name
    const name = normalizeCookieNameOrValue(options.name);

    // Step 3: Value is empty for deletion
    var value: []const u8 = "";

    // Step 4: If name is empty, value must be non-empty
    if (name.len == 0) {
        value = "deleted";
    }

    // Step 5: Set cookie with expired date (this will cause deletion)
    try setCookieObserved(allocator, jar, observer, url_host, .{
        .name = name,
        .value = value,
        .expires = expires,
        .domain = options.domain,
        .path = options.path,
        .same_site = .strict,
        .partitioned = options.partitioned,
    });
}

/// Create a CookieListItem from a Cookie
/// https://cookiestore.spec.whatwg.org/#create-a-cookielistitem
pub fn createCookieListItem(allocator: std.mem.Allocator, cookie: Cookie) !CookieListItem {
    // Step 1: UTF-8 decode name (already UTF-8 in Zig)
    // Step 2: UTF-8 decode value (already UTF-8 in Zig)
    // Step 3: Return the item
    return CookieListItem.init(allocator, cookie.name, cookie.value);
}

/// Normalize a cookie name or value
/// https://cookiestore.spec.whatwg.org/#normalize-a-cookie-name-or-value
///
/// Remove only U+0009 TAB and U+0020 SPACE at either edge. The returned
/// slice borrows input; interior whitespace and other characters stay intact.
pub fn normalizeCookieNameOrValue(input: []const u8) []const u8 {
    // Concepts, "normalize a cookie name or value": the single step runs
    // before set steps 3-9 validate characters, prefixes and encoded size.
    return std.mem.trim(u8, input, " \t");
}

// ============================================================================
// Tests
// ============================================================================

test "queryCookies - basic" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Add a cookie directly
    var cookie = try Cookie.init(allocator, "session", "abc123");
    defer cookie.deinit();
    try cookie.setDomain("example.com");
    try jar.store(cookie);

    // Query
    var items = try queryCookies(allocator, &jar, "example.com", "/", null);
    defer {
        for (items.items) |*item| item.deinit();
        items.deinit(allocator);
    }

    try std.testing.expectEqual(@as(usize, 1), items.items.len);
    try std.testing.expectEqualStrings("session", items.items[0].name);
    try std.testing.expectEqualStrings("abc123", items.items[0].value);
}

test "queryCookies - with name filter" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Add cookies
    var cookie1 = try Cookie.init(allocator, "a", "1");
    defer cookie1.deinit();
    try cookie1.setDomain("example.com");
    try jar.store(cookie1);

    var cookie2 = try Cookie.init(allocator, "b", "2");
    defer cookie2.deinit();
    try cookie2.setDomain("example.com");
    try jar.store(cookie2);

    // Query with name filter
    var items = try queryCookies(allocator, &jar, "example.com", "/", "a");
    defer {
        for (items.items) |*item| item.deinit();
        items.deinit(allocator);
    }

    try std.testing.expectEqual(@as(usize, 1), items.items.len);
    try std.testing.expectEqualStrings("a", items.items[0].name);
}

test "setCookie - basic" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    try setCookie(allocator, &jar, "example.com", .{
        .name = "test",
        .value = "value",
    });

    try std.testing.expectEqual(@as(usize, 1), jar.count());
}

test "setCookie - with domain" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    try setCookie(allocator, &jar, "www.example.com", .{
        .name = "test",
        .value = "value",
        .domain = "example.com",
    });

    // Should match subdomain
    var items = try queryCookies(allocator, &jar, "sub.example.com", "/", null);
    defer {
        for (items.items) |*item| item.deinit();
        items.deinit(allocator);
    }

    try std.testing.expectEqual(@as(usize, 1), items.items.len);
}

test "setCookie - __Host- prefix validation" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // __Host- with domain should fail
    const result1 = setCookie(allocator, &jar, "example.com", .{
        .name = "__Host-token",
        .value = "abc",
        .domain = "example.com",
    });
    try std.testing.expectError(CookieError.ValidationError, result1);

    // __Host- with non-root path should fail
    const result2 = setCookie(allocator, &jar, "example.com", .{
        .name = "__Host-token",
        .value = "abc",
        .path = "/app",
    });
    try std.testing.expectError(CookieError.ValidationError, result2);

    // __Host- with correct settings should work
    try setCookie(allocator, &jar, "example.com", .{
        .name = "__Host-token",
        .value = "abc",
        .path = "/",
    });

    try std.testing.expectEqual(@as(usize, 1), jar.count());
}

test "setCookie - invalid characters" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Semicolon in name
    const result1 = setCookie(allocator, &jar, "example.com", .{
        .name = "bad;name",
        .value = "value",
    });
    try std.testing.expectError(CookieError.ValidationError, result1);

    // Semicolon in value
    const result2 = setCookie(allocator, &jar, "example.com", .{
        .name = "name",
        .value = "bad;value",
    });
    try std.testing.expectError(CookieError.ValidationError, result2);
}

test "deleteCookie - basic" {
    const allocator = std.testing.allocator;

    var jar = CookieJar.init(allocator);
    defer jar.deinit();

    // Add a cookie
    try setCookie(allocator, &jar, "example.com", .{
        .name = "session",
        .value = "abc",
    });
    try std.testing.expectEqual(@as(usize, 1), jar.count());

    // Delete it
    try deleteCookie(allocator, &jar, "example.com", .{
        .name = "session",
    });

    // Should be gone (expired cookies are not stored)
    try std.testing.expectEqual(@as(usize, 0), jar.count());
}

test "createCookieListItem" {
    const allocator = std.testing.allocator;

    var cookie = try Cookie.init(allocator, "name", "value");
    defer cookie.deinit();

    var item = try createCookieListItem(allocator, cookie);
    defer item.deinit();

    try std.testing.expectEqualStrings("name", item.name);
    try std.testing.expectEqualStrings("value", item.value);
}

test "normalizeCookieNameOrValue" {
    try std.testing.expectEqualStrings("test", normalizeCookieNameOrValue("test"));
    try std.testing.expectEqualStrings("", normalizeCookieNameOrValue(""));
}
