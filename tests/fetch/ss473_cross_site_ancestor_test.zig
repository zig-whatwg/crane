//! GH #473: a request whose client has a cross-site ancestor is cross-site.
//!
//! Fetch "determine the same-site mode" step 4: "If request's client's has
//! cross-site ancestor is true, then return "unset-or-less"" - RFC 6265bis
//! 5.2: such a client's "site for cookies" (5.2.1) is an opaque origin, so
//! none of its requests is same-site, not even one to its own site. A
//! top-level navigation keeps its own rules: its site for cookies is the
//! URL's own (Chromium net/cookies/cookie_util.cc ComputeSameSiteContext,
//! is_main_frame_navigation), so a frame's popup to its own site is
//! strictly same-site whatever the frame's ancestors.
const std = @import("std");
const fetch = @import("fetch");
const cookies = fetch.algorithms.cookies;
const Request = fetch.internal.InternalRequest;
const CookieJar = fetch.internal.CookieJar;

const site = "https://b.test";

/// The four SameSite kinds, set first-party on `site`.
fn seed(jar: *CookieJar) !void {
    const allocator = std.testing.allocator;
    const request = try Request.init(allocator, site ++ "/");
    defer request.deinit();
    request.cookie_jar = jar;
    var headers = fetch.HeaderList.init(allocator);
    defer headers.deinit();
    try appendFour(&headers);
    try cookies.storeResponseCookies(allocator, request, &headers);
    try std.testing.expectEqual(@as(usize, 4), jar.count());
}

fn appendFour(headers: *fetch.HeaderList) !void {
    try headers.append("Set-Cookie", "strict=1; Secure; Path=/; SameSite=Strict");
    try headers.append("Set-Cookie", "lax=1; Secure; Path=/; SameSite=Lax");
    try headers.append("Set-Cookie", "default=1; Secure; Path=/");
    try headers.append("Set-Cookie", "none=1; Secure; Path=/; SameSite=None");
}

fn expectHeader(request: *const Request, expected: []const u8) !void {
    const allocator = std.testing.allocator;
    const value = (try cookies.requestCookieHeader(allocator, request)) orelse return error.MissingCookieHeader;
    defer allocator.free(value);
    try std.testing.expectEqualStrings(expected, value);
}

const all = "strict=1; lax=1; default=1; none=1";

/// The kinds of request a frame's document makes to its own site.
const Kind = enum { subresource, nested_navigation, reload, top_level_navigation };

fn requestOf(jar: *CookieJar, kind: Kind, cross_site_ancestor: bool) !*Request {
    const allocator = std.testing.allocator;
    const request = try Request.init(allocator, site ++ "/page");
    errdefer request.deinit();
    request.cookie_jar = jar;
    request.client_has_cross_site_ancestor = cross_site_ancestor;
    switch (kind) {
        // fetch() from the frame's document: its origin is the client's.
        .subresource => try request.setOrigin(site),
        // The frame navigates itself (iframe.https.html "Cross-site
        // navigating to cross-site"): the initiator's origin.
        .nested_navigation => {
            try request.setOrigin(site);
            request.mode = .navigate;
            request.destination = .iframe;
        },
        // location.reload() in the frame: no source document, so no
        // initiator origin - "client" - and the reload flag.
        .reload => {
            request.mode = .navigate;
            request.destination = .iframe;
            request.reload_navigation = true;
        },
        // window.open() from the frame to its own site.
        .top_level_navigation => {
            try request.setOrigin(site);
            request.mode = .navigate;
            request.destination = .document;
        },
    }
    return request;
}

test "a client with a cross-site ancestor sends only SameSite=None cookies, even to its own site" {
    const allocator = std.testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    try seed(&jar);
    for ([_]Kind{ .subresource, .nested_navigation, .reload }) |kind| {
        // Control: the same request from a same-site chain is strict.
        {
            const request = try requestOf(&jar, kind, false);
            defer request.deinit();
            try expectHeader(request, all);
        }
        const request = try requestOf(&jar, kind, true);
        defer request.deinit();
        expectHeader(request, "none=1") catch |err| {
            std.debug.print("kind {s}\n", .{@tagName(kind)});
            return err;
        };
    }
}

test "a top-level navigation keeps its own rules whatever its initiator's ancestors" {
    // Chromium ComputeSameSiteContext: a main-frame navigation's site for
    // cookies is its URL's, and a same-site initiator makes it
    // SAME_SITE_STRICT.
    const allocator = std.testing.allocator;
    var jar = CookieJar.init(allocator);
    defer jar.deinit();
    try seed(&jar);
    const request = try requestOf(&jar, .top_level_navigation, true);
    defer request.deinit();
    try expectHeader(request, all);
}

test "a response to a client with a cross-site ancestor stores only SameSite=None cookies" {
    // Fetch "parse and store response Set-Cookie headers" step 5 and RFC
    // 6265bis 5.7 step 18: sameSiteStrictOrLaxAllowed is false for a request
    // that is not "strict-or-less" - Strict, Lax and Default are ignored
    // (setcookie-navigation.https.html "Cross-site to cross-site iframe
    // navigation should only be able to set SameSite=None cookie"). A
    // top-level navigation's response stores every kind (step 18.3).
    const allocator = std.testing.allocator;
    for ([_]Kind{ .subresource, .nested_navigation, .reload, .top_level_navigation }) |kind| {
        var jar = CookieJar.init(allocator);
        defer jar.deinit();
        const request = try requestOf(&jar, kind, true);
        defer request.deinit();
        var headers = fetch.HeaderList.init(allocator);
        defer headers.deinit();
        try appendFour(&headers);
        try cookies.storeResponseCookies(allocator, request, &headers);
        const expected: usize = if (kind == .top_level_navigation) 4 else 1;
        std.testing.expectEqual(expected, jar.count()) catch |err| {
            std.debug.print("kind {s}\n", .{@tagName(kind)});
            return err;
        };
    }
}

test "populate request from client captures the client's has cross-site ancestor" {
    const allocator = std.testing.allocator;
    for ([_]bool{ false, true }) |bit| {
        const request = try Request.init(allocator, site ++ "/");
        defer request.deinit();
        try fetch.internal.populateRequestFromClient(request, .{ .origin = site, .has_cross_site_ancestor = bit });
        try std.testing.expectEqual(bit, request.client_has_cross_site_ancestor);
    }
}

test "a clone of a request keeps its client's has cross-site ancestor" {
    // fetch() fetches a clone of the request (WindowOrWorkerGlobalScope),
    // and a redirect keeps the request: the fact must survive both.
    const allocator = std.testing.allocator;
    const request = try Request.init(allocator, site ++ "/");
    defer request.deinit();
    request.client_has_cross_site_ancestor = true;
    const copy = try request.clone();
    defer copy.deinit();
    try std.testing.expect(copy.client_has_cross_site_ancestor);
}
