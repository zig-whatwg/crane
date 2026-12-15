//! GH #473: a worker's or service worker's script request is made from its
//! client - the outside settings, or the service worker job's client -
//! without "populate request from client", so it carries that client's "has
//! cross-site ancestor" itself. Fetch "determine the same-site mode" step 4:
//! when it is true the request is cross-site, even to the client's own site,
//! and sends only SameSite=None cookies (RFC 6265bis 5.2, 5.2.1; 5.2.2.1: a
//! dedicated or shared worker's site for cookies is its documents').
const std = @import("std");
const fetch = @import("fetch");
const cookies = fetch.algorithms.cookies;
const cookiestore = @import("cookiestore");
const script_fetch = @import("html_core").workers.script_fetch;

const site = "https://b.test";
const all = "strict=1; lax=1; default=1; none=1";

/// The four SameSite kinds, set first-party on `site`.
fn seed(jar: *cookiestore.CookieJar) !void {
    const allocator = std.testing.allocator;
    const request = try fetch.internal.InternalRequest.init(allocator, site ++ "/");
    defer request.deinit();
    request.cookie_jar = jar;
    var headers = fetch.internal.HeaderList.init(allocator);
    defer headers.deinit();
    try headers.append("Set-Cookie", "strict=1; Secure; Path=/; SameSite=Strict");
    try headers.append("Set-Cookie", "lax=1; Secure; Path=/; SameSite=Lax");
    try headers.append("Set-Cookie", "default=1; Secure; Path=/");
    try headers.append("Set-Cookie", "none=1; Secure; Path=/; SameSite=None");
    try cookies.storeResponseCookies(allocator, request, &headers);
    try std.testing.expectEqual(@as(usize, 4), jar.count());
}

fn expectHeader(request: *const fetch.internal.InternalRequest, expected: []const u8) !void {
    const allocator = std.testing.allocator;
    const value = (try cookies.requestCookieHeader(allocator, request)) orelse return error.MissingCookieHeader;
    defer allocator.free(value);
    try std.testing.expectEqualStrings(expected, value);
}

test "a dedicated or shared worker's script request from a client with a cross-site ancestor sends only SameSite=None cookies" {
    const allocator = std.testing.allocator;
    var jar = cookiestore.CookieJar.init(allocator);
    defer jar.deinit();
    try seed(&jar);
    for ([_]bool{ false, true }) |shared| {
        for ([_]bool{ false, true }) |cross_site_ancestor| {
            var options: script_fetch.WorkerScriptFetchOptions = .{
                .requesting_origin = site,
                .shared = shared,
                .cookie_jar = &jar,
            };
            // Compiles on the tree before the option existed: there the
            // request cannot carry the fact, and the case fails below.
            if (@hasField(script_fetch.WorkerScriptFetchOptions, "client_has_cross_site_ancestor"))
                options.client_has_cross_site_ancestor = cross_site_ancestor;
            const request = try script_fetch.workerScriptRequest(allocator, site ++ "/worker.js", options);
            defer request.deinit();
            expectHeader(request, if (cross_site_ancestor) "none=1" else all) catch |err| {
                std.debug.print("shared {}, cross-site ancestor {}\n", .{ shared, cross_site_ancestor });
                return err;
            };
        }
    }
}

test "a service worker's script and imported script requests from a client with a cross-site ancestor send only SameSite=None cookies" {
    // Update step 7 fetches with the job's client; a partitioned service
    // worker's importScripts() with the worker's own settings, whose storage
    // key has its registration's cross-site ancestor bit.
    const allocator = std.testing.allocator;
    var jar = cookiestore.CookieJar.init(allocator);
    defer jar.deinit();
    try seed(&jar);
    for ([_]script_fetch.ServiceWorkerResourceKind{ .main_script, .imported_script }) |kind| {
        for ([_]bool{ false, true }) |cross_site_ancestor| {
            var options: script_fetch.ServiceWorkerFetchOptions = .{
                .kind = kind,
                .origin = site,
                .cookie_jar = &jar,
            };
            if (@hasField(script_fetch.ServiceWorkerFetchOptions, "client_has_cross_site_ancestor"))
                options.client_has_cross_site_ancestor = cross_site_ancestor;
            const request = try script_fetch.serviceWorkerScriptRequest(allocator, site ++ "/sw.js", options);
            defer request.deinit();
            expectHeader(request, if (cross_site_ancestor) "none=1" else all) catch |err| {
                std.debug.print("kind {s}, cross-site ancestor {}\n", .{ @tagName(kind), cross_site_ancestor });
                return err;
            };
        }
    }
}
