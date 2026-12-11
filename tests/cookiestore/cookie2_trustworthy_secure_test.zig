//! A Secure cookie from a potentially trustworthy http origin (lane cookie2,
//! GH #233, [ruling cookie2-1]): http://localhost, a *.localhost host,
//! 127.0.0.0/8 and [::1] are "deemed secure" for cookies, as Chrome 157,
//! Firefox 161 and Safari 27 treat them - a Secure cookie set there by a
//! response's Set-Cookie or by document.cookie is stored, read back and sent
//! back - while any other http origin still refuses one. The decision is
//! RequestUrl.of's (src/cookiestore/http_integration.zig), which every
//! caller reads its isSecure from: fetch's Cookie and Set-Cookie, document
//! .cookie, a WebSocket handshake, the Cookie Store, change subscriptions,
//! WebDriver and the DevTools cookie commands. The helpers below build their
//! options as those callers do; webdriverAssociatedCookies and observableFor
//! are the store's own callers.
//!
//! The browsers, probed on 2026-12-10 (lane cookie2 tmp/cookie2/probe): each
//! stored and sent back `Secure` from localhost, 127.0.0.1, [::1] and
//! sub.localhost by both paths, refused it from a LAN address, and let a
//! loopback page write a non-Secure cookie over a Secure one. The
//! `__Secure-` and `__Host-` prefixes from loopback http: Chrome and Firefox
//! store them, Safari refuses them - Crane follows the majority.

const std = @import("std");
const testing = std.testing;
const cookiestore = @import("cookiestore");

const CookieJar = cookiestore.CookieJar;
const Cookie = cookiestore.Cookie;
const SourceScheme = cookiestore.cookie.SourceScheme;

/// Potentially trustworthy http(s) and ws URLs that are not https or wss
/// (Secure Contexts 3.1 steps 4-5).
const trustworthy = [_][]const u8{
    "http://localhost/",
    "http://localhost./",
    "http://localhost:8080/a/b",
    "http://sub.localhost/",
    "http://127.0.0.1/",
    "http://127.255.0.1:81/",
    "http://[::1]/",
    "http://[::1]:8000/x",
    "ws://localhost/socket",
    "ws://127.0.0.1:9000/",
};

/// http and ws URLs that are not potentially trustworthy.
const untrustworthy = [_][]const u8{
    "http://example.test/",
    "http://192.168.1.176:8731/",
    "http://10.0.0.1/",
    "http://127.0.0.1.example.test/",
    "http://localhost.example/",
    "http://notlocalhost/",
    "http://[::2]/",
    "ws://example.test/",
};

const Api = @FieldType(cookiestore.CookieSource, "api");

/// "Parse and Store a Cookie" for `line` arriving from `url` through `api`,
/// with isSecure, the host, the path and the source taken from `url` as the
/// callers take them (fetch's Set-Cookie for `network`, document.cookie for
/// `script`).
fn storeFrom(jar: *CookieJar, url: []const u8, line: []const u8, api: Api) !cookiestore.StoreResult {
    const request = cookiestore.RequestUrl.of(url).?;
    return cookiestore.parseAndStoreCookie(testing.allocator, jar, line, request.path, .{
        .is_secure = request.secure,
        .host = request.host,
        .http_only_allowed = api == .network,
        .source = request.source(api),
    });
}

/// The cookie-string `url` gets: a `Cookie` header's (`http`) or
/// document.cookie's. OWNED by testing.allocator.
fn cookieString(jar: *CookieJar, url: []const u8, http: bool) ![]u8 {
    const request = cookiestore.RequestUrl.of(url).?;
    return cookiestore.generateCookieHeader(testing.allocator, jar, .{
        .host = request.host,
        .path = request.path,
        .is_http = http,
        .is_secure = request.secure,
        .same_site = .strict_or_less,
    });
}

fn expectCookieString(jar: *CookieJar, url: []const u8, http: bool, expected: []const u8) !void {
    const got = try cookieString(jar, url, http);
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, expected, got)) {
        std.debug.print("{s} ({s}): expected \"{s}\", got \"{s}\"\n", .{ url, if (http) "Cookie header" else "document.cookie", expected, got });
        return error.TestExpectedEqual;
    }
}

fn only(jar: *CookieJar, name: []const u8) *const Cookie {
    for (jar.cookies.items) |*c| if (std.mem.eql(u8, c.name, name)) return c;
    @panic("no such cookie");
}

test "a potentially trustworthy http or ws URL is deemed secure; any other http or ws URL is not" {
    for (trustworthy) |url| {
        const request = cookiestore.RequestUrl.of(url).?;
        if (!request.secure) {
            std.debug.print("{s}: not deemed secure\n", .{url});
            return error.TestExpectedSecure;
        }
    }
    for (untrustworthy) |url| {
        const request = cookiestore.RequestUrl.of(url).?;
        if (request.secure) {
            std.debug.print("{s}: deemed secure\n", .{url});
            return error.TestExpectedNotSecure;
        }
    }
    try testing.expect(cookiestore.RequestUrl.of("https://example.test/").?.secure);
    try testing.expect(cookiestore.RequestUrl.of("wss://example.test/").?.secure);
    // Its port is still its own scheme's default: http's, not https's.
    try testing.expectEqual(@as(u16, 80), cookiestore.RequestUrl.of("http://localhost/").?.port);
    try testing.expectEqual(@as(u16, 80), cookiestore.RequestUrl.of("ws://[::1]/").?.port);
}

test "Set-Cookie and document.cookie store a Secure cookie from loopback http, and it reads and sends back" {
    for (trustworthy) |url| {
        var jar = CookieJar.init(testing.allocator);
        defer jar.deinit();
        if (try storeFrom(&jar, url, "hs=1; Secure; Path=/", .network) != .stored or
            try storeFrom(&jar, url, "ds=1; Secure; Path=/", .script) != .stored)
        {
            std.debug.print("{s}: a Secure cookie was refused\n", .{url});
            return error.TestExpectedStored;
        }
        try expectCookieString(&jar, url, true, "hs=1; ds=1");
        try expectCookieString(&jar, url, false, "hs=1; ds=1");
        // WebDriver's associated cookies, which read the URL themselves.
        var associated = try cookiestore.webdriverAssociatedCookies(&jar, url, null);
        defer {
            for (associated.items) |*c| c.deinit();
            associated.deinit(jar.allocator);
        }
        try testing.expectEqual(@as(usize, 2), associated.items.len);
    }
}

test "the control: any other http origin still refuses a Secure cookie by both paths, and keeps a plain one" {
    for (untrustworthy) |url| {
        var jar = CookieJar.init(testing.allocator);
        defer jar.deinit();
        try testing.expectEqual(cookiestore.StoreResult.ignored, try storeFrom(&jar, url, "hs=1; Secure; Path=/", .network));
        try testing.expectEqual(cookiestore.StoreResult.ignored, try storeFrom(&jar, url, "ds=1; Secure; Path=/", .script));
        try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, url, "plain=1; Path=/", .network));
        try expectCookieString(&jar, url, true, "plain=1");
    }
    // https still takes one, and http on its host is still not sent it.
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "https://example.test/", "tls=1; Secure; Path=/", .network));
    try expectCookieString(&jar, "https://example.test/", true, "tls=1");
    try expectCookieString(&jar, "http://example.test/", true, "");
    // A loopback page's Secure cookie is its host's only: a LAN page reads
    // none of it.
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost/", "loop=1; Secure; Path=/", .script));
    try expectCookieString(&jar, "http://192.168.1.176:8731/", false, "");
}

test "the __Secure- and __Host- prefixes from loopback http: stored (Chrome and Firefox; Safari refuses)" {
    for (trustworthy) |url| {
        var jar = CookieJar.init(testing.allocator);
        defer jar.deinit();
        try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, url, "__Secure-hp=1; Secure; Path=/", .network));
        try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, url, "__Host-hh=1; Secure; Path=/", .network));
        try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, url, "__Secure-dp=1; Secure; Path=/", .script));
        try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, url, "__Host-dh=1; Secure; Path=/", .script));
        try expectCookieString(&jar, url, false, "__Secure-hp=1; __Host-hh=1; __Secure-dp=1; __Host-dh=1");
    }
    for (untrustworthy) |url| {
        var jar = CookieJar.init(testing.allocator);
        defer jar.deinit();
        try testing.expectEqual(cookiestore.StoreResult.ignored, try storeFrom(&jar, url, "__Secure-hp=1; Secure; Path=/", .network));
        try testing.expectEqual(cookiestore.StoreResult.ignored, try storeFrom(&jar, url, "__Host-dh=1; Secure; Path=/", .script));
    }
}

test "a loopback page may write a non-Secure cookie over a Secure one; another http page may not" {
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost/", "ov=1; Secure; Path=/", .network));
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost/", "ov=2; Path=/", .script));
    try expectCookieString(&jar, "http://localhost/", false, "ov=2");
    try testing.expect(!only(&jar, "ov").secure);
    // Store a Cookie step 10.2 still holds where the URL is not secure.
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "https://example.test/", "ov=1; Secure; Path=/", .network));
    try testing.expectEqual(cookiestore.StoreResult.ignored, try storeFrom(&jar, "http://example.test/", "ov=2; Path=/", .script));
}

test "a Secure cookie from loopback http records Chromium's source: a Set-Cookie's as https (port 80 as 443), a script's as http" {
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost/", "a=1; Secure", .network));
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost:8080/", "b=1; Secure", .network));
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost/", "c=1; Secure", .script));
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "http://localhost/", "d=1", .network));
    try testing.expectEqual(SourceScheme.secure, only(&jar, "a").source_scheme);
    try testing.expectEqual(@as(i32, 443), only(&jar, "a").source_port);
    try testing.expectEqual(SourceScheme.secure, only(&jar, "b").source_scheme);
    try testing.expectEqual(@as(i32, 8080), only(&jar, "b").source_port);
    try testing.expectEqual(SourceScheme.non_secure, only(&jar, "c").source_scheme);
    try testing.expectEqual(@as(i32, 80), only(&jar, "c").source_port);
    try testing.expectEqual(SourceScheme.non_secure, only(&jar, "d").source_scheme);
    try testing.expectEqual(@as(i32, 80), only(&jar, "d").source_port);
}

test "a change to a Secure cookie is observable at a loopback URL, not at another http URL" {
    var jar = CookieJar.init(testing.allocator);
    defer jar.deinit();
    try testing.expectEqual(cookiestore.StoreResult.stored, try storeFrom(&jar, "https://localhost/", "s=1; Secure; Path=/", .network));
    const cookie = only(&jar, "s");
    try testing.expect(cookiestore.observableFor("http://localhost/page", cookie));
    try testing.expect(cookiestore.observableFor("https://localhost/page", cookie));
    try testing.expect(!cookiestore.observableFor("http://example.test/page", cookie));
}
