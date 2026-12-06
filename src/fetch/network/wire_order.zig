//! The order a request's header fields go on the wire in: Chrome 157's
//! (queue 247, the user's decision 12-05, [ruling net2-7]).
//!
//! Fetch's header list - all that script, a service worker or DevTools'
//! requestWillBeSent can see - keeps Fetch's order; only the request handed
//! to the network is put in Chrome's. Chrome's order comes from WHO in Chrome
//! adds each field, layer after layer (read at 157.0.8103.51, measured with a
//! raw header echo: wpt-results/lanes/net2/probes/headers-247):
//!
//!   L0 net/http/http_network_transaction.cc BuildRequestHeaders: Host,
//!      Connection, Content-Length, the cache-mode Pragma / Cache-Control
//!      (load flags), Authorization - then MergeFrom(the rest), in which a
//!      name already present keeps its place.
//!   L1 the initiator. A navigation is built in the browser process
//!      (content/browser/renderer_host/navigation_request.cc
//!      NavigationRequest::Create: the client hints, the renderer's fields,
//!      then AddAdditionalRequestHeaders: Upgrade-Insecure-Requests,
//!      User-Agent, Origin; then Accept). A document's or worker's request is
//!      the renderer's: its HTTPHeaderMap copied in hash-table order
//!      (header_map_order.zig), then the default Accept
//!      (blink/common/loader/network_utils.cc SetAcceptHeader, appended).
//!   L2 the network service: Origin when CORS needs it
//!      (services/network/cors/cors_url_loader.cc MaybeSetOriginHeader),
//!      then the Fetch Metadata headers Site, Mode, User, Dest
//!      (services/network/sec_header_helpers.cc).
//!   L3 net/url_request/url_request_http_job.cc Start + AddExtraHeaders:
//!      Referer, User-Agent if still missing, Accept-Encoding, the default
//!      Accept-Language, then Cookie.
//!
//! Host is curl's, never Fetch's: curl writes it first on HTTP/1.1 and turns
//! it into :authority on HTTP/2, where it also drops Connection (curl_backend
//! says so at the call). A CORS preflight is built whole by the network
//! service (services/network/cors/preflight_controller.cc), in one order of
//! its own.

const std = @import("std");
const header_map_order = @import("header_map_order.zig");

/// Who builds the request, in Chrome's terms.
pub const Initiator = enum {
    /// A navigation request (top-level or nested, GET or a form's POST).
    navigation,
    /// A request a document makes: subresources, fetch(), XMLHttpRequest,
    /// sendBeacon, preloads.
    document,
    /// A request a worker's global makes.
    worker,
    /// A worker's own script (a non-subresource request for a "worker",
    /// "sharedworker" or "serviceworker" destination): no renderer map, and
    /// User-Agent comes from the network stack (L3).
    worker_script,
    /// A CORS-preflight request.
    preflight,
};

pub const Facts = struct {
    initiator: Initiator,
    /// How many of the headers came from the request's header list; the rest
    /// are the ones HTTP-network-or-cache fetch step 8 added for the hop.
    list_len: usize,
    /// The request's Accept is the one Fetch's "fetch" step 12 appended (the
    /// renderer's default, appended after its map), not one the page set.
    accept_by_fetch: bool = false,
    /// Likewise for "fetch" step 13's Accept-Language (the network stack's
    /// default, L3).
    accept_language_by_fetch: bool = false,
};

/// Put `headers` (the header list's entries, then step 8's) in Chrome's order,
/// in place. `Header` has a `name` field.
pub fn order(allocator: std.mem.Allocator, comptime Header: type, headers: []Header, facts: Facts) !void {
    // TODO(net2 247): the layers - the red run's stub leaves Fetch's order.
    _ = allocator;
    _ = headers;
    _ = facts;
}

// ---- tests: each kind's input is the list Crane's fetch assembles for it
// (header list, then step 8's additions, with the client hints among them);
// the expected order is what Chrome 157 sent for that kind (Host left out).

const TestHeader = struct { name: []const u8, value: []const u8 = "" };

fn expectWire(facts: Facts, list: []const []const u8, added: []const []const u8, expected: []const []const u8) !void {
    const a = std.testing.allocator;
    var headers = try a.alloc(TestHeader, list.len + added.len);
    defer a.free(headers);
    for (list, 0..) |n, i| headers[i] = .{ .name = n };
    for (added, 0..) |n, i| headers[list.len + i] = .{ .name = n };
    var f = facts;
    f.list_len = list.len;
    try order(a, TestHeader, headers, f);
    var ok = headers.len == expected.len;
    if (ok) for (expected, headers) |e, h| {
        if (!std.ascii.eqlIgnoreCase(e, h.name)) ok = false;
    };
    if (!ok) {
        std.debug.print("expected:", .{});
        for (expected) |e| std.debug.print(" {s}", .{e});
        std.debug.print("\n     got:", .{});
        for (headers) |h| std.debug.print(" {s}", .{h.name});
        std.debug.print("\n", .{});
        return error.TestExpectedEqual;
    }
}

const step8_hints = [_][]const u8{ "sec-ch-ua", "sec-ch-ua-mobile", "sec-ch-ua-platform" };

test "a navigation: Chrome 157's order" {
    try expectWire(
        .{ .initiator = .navigation, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Accept", "Accept-Language", "Upgrade-Insecure-Requests" },
        &(.{ "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "Sec-Fetch-User", "User-Agent", "Connection", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "sec-ch-ua", "sec-ch-ua-mobile", "sec-ch-ua-platform", "Upgrade-Insecure-Requests", "User-Agent", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-User", "Sec-Fetch-Dest", "Accept-Encoding", "Accept-Language" },
    );
}

test "a form's POST navigation: Content-Length first, Content-Type before User-Agent, Origin before Accept" {
    try expectWire(
        .{ .initiator = .navigation, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Content-Type", "Accept", "Accept-Language", "Upgrade-Insecure-Requests" },
        &(.{ "Content-Length", "Referer", "Origin", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "Content-Length", "sec-ch-ua", "sec-ch-ua-mobile", "sec-ch-ua-platform", "Upgrade-Insecure-Requests", "Content-Type", "User-Agent", "Origin", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}

test "a document's stylesheet: the renderer's map, then the default Accept" {
    try expectWire(
        .{ .initiator = .document, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Accept", "Accept-Language" },
        &(.{ "Referer", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "sec-ch-ua-mobile", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}

test "a document's fetch() POST: Content-Type in the map, Origin from the network service" {
    try expectWire(
        .{ .initiator = .document, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Content-Type", "Accept", "Accept-Language" },
        &(.{ "Content-Length", "Referer", "Origin", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "Content-Length", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "sec-ch-ua-mobile", "Accept", "Origin", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}

test "a document's fetch() with the page's own headers, and a cross-site PUT with one" {
    try expectWire(
        .{ .initiator = .document, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "X-Zeta", "X-Alpha", "Content-Type", "Accept", "Accept-Language" },
        &(.{ "Referer", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "X-Zeta", "X-Alpha", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "sec-ch-ua-mobile", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
    try expectWire(
        .{ .initiator = .document, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "X-Custom", "Content-Type", "Accept", "Accept-Language" },
        &(.{ "Content-Length", "Referer", "Origin", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "Content-Length", "X-Custom", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "sec-ch-ua-mobile", "Accept", "Origin", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}

test "a page-set Accept joins the map; the cookie goes last" {
    try expectWire(
        .{ .initiator = .document, .list_len = 0, .accept_by_fetch = false, .accept_language_by_fetch = true },
        &.{ "Accept", "Accept-Language" },
        &(.{ "Referer", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding", "Cookie" } ++ step8_hints),
        &.{ "Connection", "sec-ch-ua-platform", "User-Agent", "Accept", "sec-ch-ua", "sec-ch-ua-mobile", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language", "Cookie" },
    );
}

test "the cache mode's Pragma and Cache-Control are the transaction's (L0); a page's Cache-Control is in the map" {
    try expectWire(
        .{ .initiator = .document, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Accept", "Accept-Language" },
        &(.{ "Referer", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Pragma", "Cache-Control", "Accept-Encoding" } ++ step8_hints),
        &.{ "Connection", "Pragma", "Cache-Control", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "sec-ch-ua-mobile", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}

test "a worker's fetch: User-Agent alone in the map, no hints" {
    try expectWire(
        .{ .initiator = .worker, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Accept", "Accept-Language" },
        &.{ "Referer", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" },
        &.{ "Connection", "User-Agent", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}

test "a worker's script: no map, User-Agent from the network stack after Referer" {
    try expectWire(
        .{ .initiator = .worker_script, .list_len = 0, .accept_by_fetch = true, .accept_language_by_fetch = true },
        &.{ "Accept", "Accept-Language" },
        &.{ "Referer", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding" },
        &.{ "Connection", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "User-Agent", "Accept-Encoding", "Accept-Language" },
    );
}

test "a CORS preflight: the network service's own order" {
    try expectWire(
        .{ .initiator = .preflight, .list_len = 0 },
        &.{},
        &.{ "Accept", "Access-Control-Request-Method", "Access-Control-Request-Headers", "Referer", "Origin", "Sec-Fetch-Dest", "Sec-Fetch-Mode", "Sec-Fetch-Site", "User-Agent", "Connection", "Accept-Encoding", "Accept-Language" },
        &.{ "Connection", "Accept", "Access-Control-Request-Method", "Access-Control-Request-Headers", "Origin", "User-Agent", "Sec-Fetch-Mode", "Sec-Fetch-Site", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" },
    );
}
