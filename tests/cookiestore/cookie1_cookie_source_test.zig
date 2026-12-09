//! What the DevTools protocol's cookies need the jar to keep and do (lane
//! cookie1, GH #229; [ruling cookie1-1], [ruling cookie1-2]):
//! - each cookie's source scheme and port, recorded by "Store a Cookie" from
//!   the URL it arrives from, as Chromium 157.0.8103.78 records them - a
//!   response's Set-Cookie through CanonicalCookie::Create (a Secure cookie
//!   from http counts as from https, port 80 as 443), a script's through
//!   RestrictedCookieManager::SetCanonicalCookie (its origin's scheme and
//!   port as they are);
//! - a priority, which only a DevTools client sets: a `Priority` attribute
//!   stays ignored (Firefox, WebKit and RFC 6265bis against Chromium alone);
//! - a partition key's ancestor chain bit, part of the key;
//! - a snapshot of the whole jar, sorted, that touches no cookie; deletions
//!   told to the jar's hearers; a replacement no page observes that still
//!   takes the new cookie's priority and source;
//! - the profile record format version 2, which still reads a version 1
//!   record written by the code before it.

const std = @import("std");
const testing = std.testing;
const cookiestore = @import("cookiestore");

const CookieJar = cookiestore.CookieJar;
const Cookie = cookiestore.Cookie;

fn freeAll(jar: *CookieJar, list: *std.ArrayListUnmanaged(Cookie)) void {
    for (list.items) |*c| c.deinit();
    list.deinit(jar.allocator);
}

/// Parse and store `header` as from `url` through `api`.
fn storeFrom(jar: *CookieJar, url: []const u8, header: []const u8, api: @FieldType(cookiestore.CookieSource, "api")) !cookiestore.StoreResult {
    const request = cookiestore.RequestUrl.of(url).?;
    return cookiestore.parseAndStoreCookie(testing.allocator, jar, header, request.path, .{
        .is_secure = request.secure,
        .host = request.host,
        .http_only_allowed = api == .network,
        .source = request.source(api),
    });
}

fn only(jar: *CookieJar, name: []const u8) *const Cookie {
    for (jar.cookies.items) |*c| if (std.mem.eql(u8, c.name, name)) return c;
    @panic("no such cookie");
}

test "RequestUrl names the URL's port, or its scheme's default" {
    try testing.expectEqual(@as(u16, 80), cookiestore.RequestUrl.of("http://a.test/x").?.port);
    try testing.expectEqual(@as(u16, 443), cookiestore.RequestUrl.of("https://a.test/").?.port);
    try testing.expectEqual(@as(u16, 80), cookiestore.RequestUrl.of("ws://a.test").?.port);
    try testing.expectEqual(@as(u16, 443), cookiestore.RequestUrl.of("wss://a.test").?.port);
    try testing.expectEqual(@as(u16, 8080), cookiestore.RequestUrl.of("http://a.test:8080/x?y").?.port);
    try testing.expectEqual(@as(u16, 8443), cookiestore.RequestUrl.of("https://u@[::1]:8443/").?.port);
    try testing.expectEqualStrings("[::1]", cookiestore.RequestUrl.of("https://u@[::1]:8443/").?.host);
}

test "a Set-Cookie records its URL's scheme and port, a Secure one from http as https" {
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    _ = try storeFrom(&jar, "http://a.test:8080/", "plain=1", .network);
    _ = try storeFrom(&jar, "https://a.test/", "tls=1", .network);
    _ = try storeFrom(&jar, "https://a.test:8443/", "tlsport=1", .network);
    // A Secure one from https: Secure. (One from http - Chromium's case of a
    // trustworthy http origin - is the next test's: Crane's store refuses a
    // Secure cookie from http, GH #233.)
    _ = try storeFrom(&jar, "https://a.test/", "sec=1; Secure", .network);
    try testing.expectEqual(cookiestore.cookie.SourceScheme.non_secure, only(&jar, "plain").source_scheme);
    try testing.expectEqual(@as(i32, 8080), only(&jar, "plain").source_port);
    try testing.expectEqual(cookiestore.cookie.SourceScheme.secure, only(&jar, "tls").source_scheme);
    try testing.expectEqual(@as(i32, 443), only(&jar, "tls").source_port);
    try testing.expectEqual(@as(i32, 8443), only(&jar, "tlsport").source_port);
    try testing.expectEqual(cookiestore.cookie.SourceScheme.secure, only(&jar, "sec").source_scheme);
}

test "the source rule: a network cookie with Secure from http is from https, port 80 as 443; a script's keeps its origin's" {
    const http_80: cookiestore.CookieSource = .{ .secure_scheme = false, .port = 80, .api = .network };
    const http_81: cookiestore.CookieSource = .{ .secure_scheme = false, .port = 81, .api = .network };
    const script_80: cookiestore.CookieSource = .{ .secure_scheme = false, .port = 80, .api = .script };
    // Through the trustworthy-origin path the store would take (GH #233):
    // what Store a Cookie records for a Secure cookie of each source.
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    for ([_]struct { name: []const u8, source: cookiestore.CookieSource, scheme: cookiestore.cookie.SourceScheme, port: i32 }{
        .{ .name = "a", .source = http_80, .scheme = .secure, .port = 443 },
        .{ .name = "b", .source = http_81, .scheme = .secure, .port = 81 },
        .{ .name = "c", .source = script_80, .scheme = .non_secure, .port = 80 },
    }) |case| {
        var line_buffer: [32]u8 = undefined;
        var parsed = (try cookiestore.http_integration.parseCookie(testing.allocator, try std.fmt.bufPrint(&line_buffer, "{s}=1; Secure", .{case.name}), "/")).?;
        defer parsed.deinit();
        jar.lock();
        // is_secure as a trustworthy http origin's would be.
        _ = try cookiestore.storeCookie(testing.allocator, &jar, &parsed, .{ .is_secure = true, .host = "localhost", .http_only_allowed = true, .source = case.source });
        jar.unlock();
        try testing.expectEqual(case.scheme, only(&jar, case.name).source_scheme);
        try testing.expectEqual(case.port, only(&jar, case.name).source_port);
    }
}

test "document.cookie's source is its URL's, Secure or not; an unknown source is unset and -1" {
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    _ = try storeFrom(&jar, "https://a.test:8443/", "js=1; Secure", .script);
    try testing.expectEqual(cookiestore.cookie.SourceScheme.secure, only(&jar, "js").source_scheme);
    try testing.expectEqual(@as(i32, 8443), only(&jar, "js").source_port);
    _ = try cookiestore.parseAndStoreCookie(testing.allocator, &jar, "anon=1", "/", .{ .is_secure = false, .host = "a.test", .http_only_allowed = true });
    try testing.expectEqual(cookiestore.cookie.SourceScheme.unset, only(&jar, "anon").source_scheme);
    try testing.expectEqual(@as(i32, -1), only(&jar, "anon").source_port);
}

test "a Priority attribute is ignored: every parsed cookie is medium" {
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    _ = try storeFrom(&jar, "http://a.test/", "hi=1; Priority=High", .network);
    _ = try storeFrom(&jar, "http://a.test/", "lo=1; Priority=Low", .network);
    try testing.expectEqual(cookiestore.cookie.Priority.medium, only(&jar, "hi").priority);
    try testing.expectEqual(cookiestore.cookie.Priority.medium, only(&jar, "lo").priority);
}

test "a partition key's ancestor bit is part of the key: two cookies, each its own" {
    const allocator = testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    for ([_]bool{ false, true }) |cross| {
        var cookie = try Cookie.init(allocator, "p", if (cross) "cross" else "same");
        defer cookie.deinit();
        try cookie.setDomain("a.test");
        cookie.secure = true;
        try cookie.setPartitionKey(.{ .top_level_site = "https://a.test", .has_cross_site_ancestor = cross });
        try jar.store(cookie);
    }
    try testing.expectEqual(@as(usize, 2), jar.count());
    const same: cookiestore.PartitionKey = .{ .top_level_site = "https://a.test" };
    const cross: cookiestore.PartitionKey = .{ .top_level_site = "https://a.test", .has_cross_site_ancestor = true };
    try testing.expect(!same.eql(cross));
    try testing.expect(same.eql(.{ .top_level_site = "https://a.test" }));
    var got = try jar.retrieve(.{ .host = "a.test", .is_secure = true, .partition_key = cross });
    defer freeAll(&jar, &got);
    try testing.expectEqual(@as(usize, 1), got.items.len);
    try testing.expectEqualStrings("cross", got.items[0].value);
    try testing.expect(got.items[0].partition_key.?.has_cross_site_ancestor);
}

const Told = struct {
    changed: usize = 0,
    deleted: usize = 0,

    fn hear(context: ?*anyopaque, change_type: cookiestore.CookieChangeType, _: *const Cookie) void {
        const self: *Told = @ptrCast(@alignCast(context.?));
        switch (change_type) {
            .changed => self.changed += 1,
            .deleted => self.deleted += 1,
        }
    }
};

test "a snapshot is every cookie, sorted longer path first then creation, and touches none" {
    const allocator = testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    const Case = struct { name: []const u8, path: []const u8, created: i64 };
    for ([_]Case{
        .{ .name = "c1", .path = "/", .created = 1_000 },
        .{ .name = "c2", .path = "/a/b", .created = 2_000 },
        .{ .name = "c3", .path = "/a", .created = 3_000 },
        .{ .name = "c0", .path = "/", .created = 4_000 },
    }) |case| {
        var cookie = try Cookie.init(allocator, case.name, "1");
        defer cookie.deinit();
        try cookie.setDomain("a.test");
        try cookie.setPath(case.path);
        cookie.creation_time = case.created;
        cookie.last_access_time = case.created;
        try jar.store(cookie);
    }
    // An expired one goes first.
    jar.cookies.items[0].expiry_time = 1;
    var got = try jar.snapshot();
    defer freeAll(&jar, &got);
    var names: [4][]const u8 = undefined;
    for (got.items, 0..) |c, i| names[i] = c.name;
    try testing.expectEqual(@as(usize, 3), got.items.len);
    try testing.expectEqualStrings("c2", names[0]);
    try testing.expectEqualStrings("c3", names[1]);
    try testing.expectEqualStrings("c0", names[2]);
    // No last access moved.
    for (jar.cookies.items) |c| try testing.expectEqual(c.creation_time, c.last_access_time);
}

test "deleteAt and deleteAll tell the jar's hearers of each deletion" {
    const allocator = testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    var told: Told = .{};
    jar.on_change = .{ .callback = &Told.hear, .context = &told };
    for ([_][]const u8{ "a", "b", "c" }) |name| {
        var cookie = try Cookie.init(allocator, name, "1");
        defer cookie.deinit();
        try cookie.setDomain("a.test");
        try jar.store(cookie);
    }
    jar.deleteAt(1);
    try testing.expectEqual(@as(usize, 1), told.deleted);
    try testing.expectEqual(@as(usize, 2), jar.count());
    jar.lock();
    jar.deleteAll();
    jar.unlock();
    try testing.expectEqual(@as(usize, 3), told.deleted);
    try testing.expectEqual(@as(usize, 0), jar.count());
}

test "a replacement no page observes keeps the change untold but takes the new priority and source" {
    const allocator = testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    _ = try storeFrom(&jar, "http://a.test:81/", "x=1", .network);
    var told: Told = .{};
    jar.on_change = .{ .callback = &Told.hear, .context = &told };
    var parsed = (try cookiestore.http_integration.parseCookie(allocator, "x=1", "/")).?;
    defer parsed.deinit();
    parsed.cookie.priority = .high;
    jar.lock();
    const result = try cookiestore.storeCookie(allocator, &jar, &parsed, .{ .is_secure = false, .host = "a.test", .http_only_allowed = true, .source = .{ .secure_scheme = false, .port = 82, .api = .network } });
    jar.unlock();
    try testing.expectEqual(cookiestore.StoreResult.unchanged, result);
    try testing.expectEqual(@as(usize, 0), told.changed);
    try testing.expectEqual(cookiestore.cookie.Priority.high, only(&jar, "x").priority);
    try testing.expectEqual(@as(i32, 82), only(&jar, "x").source_port);
}

test "siteOf: the scheme and registrable domain, or the host when it has none" {
    const allocator = testing.allocator;
    const Case = struct { url: []const u8, site: ?[]const u8 };
    for ([_]Case{
        .{ .url = "https://sub.a.test/x", .site = "https://a.test" },
        .{ .url = "http://a.test:8080/", .site = "http://a.test" },
        .{ .url = "http://localhost:4000/", .site = "http://localhost" },
        .{ .url = "http://127.0.0.1:4000/", .site = "http://127.0.0.1" },
        .{ .url = "https://www.example.co.uk/", .site = "https://example.co.uk" },
        .{ .url = "about:blank", .site = null },
    }) |case| {
        const got = try cookiestore.siteOf(allocator, case.url);
        defer if (got) |g| allocator.free(g);
        if (case.site) |site| try testing.expectEqualStrings(site, got.?) else try testing.expect(got == null);
    }
}

test "record version 2 keeps the priority, the source and the ancestor bit" {
    const allocator = testing.allocator;
    var cookie = try Cookie.init(allocator, "n", "v");
    defer cookie.deinit();
    try cookie.setDomain("a.test");
    cookie.expiry_time = cookie.creation_time + 60_000;
    cookie.secure = true;
    cookie.priority = .low;
    cookie.source_scheme = .secure;
    cookie.source_port = 8443;
    try cookie.setPartitionKey(.{ .top_level_site = "https://top.test", .has_cross_site_ancestor = true });
    const record = try cookiestore.storage_integration.encode(allocator, &cookie);
    defer allocator.free(record);
    try testing.expectEqual(@as(u8, 2), record[0]);
    var back = try cookiestore.storage_integration.decode(allocator, record);
    defer back.deinit();
    try testing.expectEqual(cookiestore.cookie.Priority.low, back.priority);
    try testing.expectEqual(cookiestore.cookie.SourceScheme.secure, back.source_scheme);
    try testing.expectEqual(@as(i32, 8443), back.source_port);
    try testing.expect(back.partition_key.?.has_cross_site_ancestor);
    try testing.expect(back.hasSameIdentity(cookie));
    // The key of a key without a cross-site ancestor is version 1's: a
    // record written before the bit was kept is found under it.
    var plain = try cookie.clone(allocator);
    defer plain.deinit();
    plain.partition_key.?.has_cross_site_ancestor = false;
    const key_cross = try cookiestore.storage_integration.recordKey(allocator, &cookie);
    defer allocator.free(key_cross);
    const key_plain = try cookiestore.storage_integration.recordKey(allocator, &plain);
    defer allocator.free(key_plain);
    try testing.expectEqual(@as(u8, 2), key_cross[0]);
    try testing.expectEqual(@as(u8, 1), key_plain[0]);
}

/// A version 1 record, as main fc3ea42ef's storage_integration.encode wrote
/// it (not this branch's code): the cookie "n=v", Domain a.test, Path /app
/// (a Path attribute), expires 1893456000000, created 1700000000000,
/// accessed 1700000001000, Secure, HttpOnly, SameSite=Strict, partitioned
/// at https://top.test - dumped by a test run at main + this lane's first
/// test commit (e18436761), whose encode is main's (lane cookie1, 2:42 AM ET
/// 2026-12-09; its log: wpt-results/lanes/cookie1/evidence/
/// v1-record-fixture.log).
const v1_record = [_]u8{
    0x01, 0x01, 0x00, 0x00, 0x00, 0x6e, 0x01, 0x00, 0x00, 0x00, 0x76, 0x01, 0x06, 0x00, 0x00, 0x00,
    0x61, 0x2e, 0x74, 0x65, 0x73, 0x74, 0x04, 0x00, 0x00, 0x00, 0x2f, 0x61, 0x70, 0x70, 0x00, 0xb4,
    0xc5, 0xda, 0xb8, 0x01, 0x00, 0x00, 0x00, 0x68, 0xe5, 0xcf, 0x8b, 0x01, 0x00, 0x00, 0xe8, 0x6b,
    0xe5, 0xcf, 0x8b, 0x01, 0x00, 0x00, 0x0b, 0x00, 0x01, 0x10, 0x00, 0x00, 0x00, 0x68, 0x74, 0x74,
    0x70, 0x73, 0x3a, 0x2f, 0x2f, 0x74, 0x6f, 0x70, 0x2e, 0x74, 0x65, 0x73, 0x74,
};

test "a version 1 record still reads, with Chromium's defaults for what it did not keep" {
    const allocator = testing.allocator;
    var cookie = try cookiestore.storage_integration.decode(allocator, &v1_record);
    defer cookie.deinit();
    try testing.expectEqualStrings("n", cookie.name);
    try testing.expectEqualStrings("v", cookie.value);
    try testing.expectEqualStrings("a.test", cookie.domain.?);
    try testing.expectEqualStrings("/app", cookie.path);
    try testing.expectEqual(@as(?i64, 1893456000000), cookie.expiry_time);
    try testing.expectEqual(@as(i64, 1700000000000), cookie.creation_time);
    try testing.expect(cookie.secure and cookie.http_only and !cookie.host_only and cookie.has_path);
    try testing.expectEqual(cookiestore.SameSite.strict, cookie.same_site);
    try testing.expectEqualStrings("https://top.test", cookie.partition_key.?.top_level_site);
    // What version 1 did not keep: medium, unset, -1, no cross-site ancestor.
    try testing.expectEqual(cookiestore.cookie.Priority.medium, cookie.priority);
    try testing.expectEqual(cookiestore.cookie.SourceScheme.unset, cookie.source_scheme);
    try testing.expectEqual(@as(i32, -1), cookie.source_port);
    try testing.expect(!cookie.partition_key.?.has_cross_site_ancestor);
}
