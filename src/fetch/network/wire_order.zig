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
//! it into :authority on HTTP/2, where it also drops Connection. On HTTP/1.1
//! curl writes Connection last whatever its place in the list, until queue
//! 248's HTTP/2 batch patches Crane's curl fork ([ruling net2-10];
//! curl_backend says so at the call). A CORS preflight is built whole by the network
//! service (services/network/cors/preflight_controller.cc), in one order of
//! its own.

const std = @import("std");
const invariant = @import("invariant");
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
    if (headers.len < 2) return;
    // Every request goes through here: its scratch (the keys, the map, the
    // map's table, the copy) stays on the stack for a request's usual dozen
    // or two fields (fetch.loopback-small's cost row).
    var buffer: [4096]u8 = undefined;
    var scratch: std.heap.BufferFirstAllocator = .init(&buffer, allocator);
    const a = scratch.allocator();
    const keys = try a.alloc(Key, headers.len);
    defer a.free(keys);
    const fields = try a.alloc(Field, headers.len);
    defer a.free(fields);
    for (headers, fields) |h, *f| f.* = fieldOf(h.name);
    if (facts.initiator == .preflight) {
        for (fields, 0..) |f, i| keys[i] = .{ .layer = 0, .rank = preflightRank(f), .index = i };
    } else {
        for (fields, 0..) |f, i| keys[i] = classify(f, i, facts);
        // The renderer's map: the request's own fields in their order, then
        // the hints, then User-Agent (header_map_order.zig says why this
        // order). A navigation has no map: the browser builds its fields.
        if (facts.initiator != .navigation) {
            const names = try a.alloc([]const u8, headers.len);
            defer a.free(names);
            const members = try a.alloc(usize, headers.len);
            defer a.free(members);
            var n: usize = 0;
            for (fields, 0..) |f, i| if (inMap(f, i, facts)) {
                names[n] = headers[i].name;
                members[n] = i;
                n += 1;
            };
            for ([_]Field{ .sec_ch_ua, .sec_ch_ua_mobile, .sec_ch_ua_platform }) |hint| for (fields, 0..) |f, i| {
                if (i >= facts.list_len and f == hint) {
                    names[n] = headers[i].name;
                    members[n] = i;
                    n += 1;
                }
            };
            if (facts.initiator != .worker_script) for (fields, 0..) |f, i| {
                if (i >= facts.list_len and f == .user_agent) {
                    names[n] = headers[i].name;
                    members[n] = i;
                    n += 1;
                }
            };
            if (n > 0) {
                const positions = try header_map_order.iterationOrder(a, names[0..n]);
                defer a.free(positions);
                for (positions, 0..) |member, position| keys[members[member]] = .{ .layer = 1, .rank = @intCast(position), .index = members[member] };
            }
        }
    }
    // A stable insertion sort: a request has a few dozen fields at most.
    std.sort.insertion(Key, keys, {}, Key.lessThan);
    const copy = try a.dupe(Header, headers);
    defer a.free(copy);
    for (keys, 0..) |key, i| headers[i] = copy[key.index];
}

const Key = struct {
    layer: u8,
    rank: u32,
    /// Its place in Fetch's list: the tie-break that keeps the sort stable.
    index: usize,

    fn lessThan(_: void, a: Key, b: Key) bool {
        if (a.layer != b.layer) return a.layer < b.layer;
        if (a.rank != b.rank) return a.rank < b.rank;
        return a.index < b.index;
    }
};

/// The fields whose place a layer decides, by name (ASCII case-insensitive).
const Field = enum {
    connection,
    content_length,
    transfer_encoding,
    pragma,
    cache_control,
    authorization,
    proxy_authorization,
    sec_ch_ua,
    sec_ch_ua_mobile,
    sec_ch_ua_platform,
    upgrade_insecure_requests,
    user_agent,
    origin,
    accept,
    accept_language,
    sec_fetch_site,
    sec_fetch_mode,
    sec_fetch_user,
    sec_fetch_dest,
    sec_purpose,
    referer,
    accept_encoding,
    cookie,
    access_control_request_method,
    access_control_request_headers,
    other,
};

const field_names = std.StaticStringMapWithEql(Field, std.static_string_map.eqlAsciiIgnoreCase).initComptime(.{
    .{ "connection", .connection },
    .{ "content-length", .content_length },
    .{ "transfer-encoding", .transfer_encoding },
    .{ "pragma", .pragma },
    .{ "cache-control", .cache_control },
    .{ "authorization", .authorization },
    .{ "proxy-authorization", .proxy_authorization },
    .{ "sec-ch-ua", .sec_ch_ua },
    .{ "sec-ch-ua-mobile", .sec_ch_ua_mobile },
    .{ "sec-ch-ua-platform", .sec_ch_ua_platform },
    .{ "upgrade-insecure-requests", .upgrade_insecure_requests },
    .{ "user-agent", .user_agent },
    .{ "origin", .origin },
    .{ "accept", .accept },
    .{ "accept-language", .accept_language },
    .{ "sec-fetch-site", .sec_fetch_site },
    .{ "sec-fetch-mode", .sec_fetch_mode },
    .{ "sec-fetch-user", .sec_fetch_user },
    .{ "sec-fetch-dest", .sec_fetch_dest },
    .{ "sec-purpose", .sec_purpose },
    .{ "referer", .referer },
    .{ "accept-encoding", .accept_encoding },
    .{ "cookie", .cookie },
    .{ "access-control-request-method", .access_control_request_method },
    .{ "access-control-request-headers", .access_control_request_headers },
});

fn fieldOf(name: []const u8) Field {
    return field_names.get(name) orelse .other;
}

/// Whether header `i` is one of the request's own fields that a renderer
/// keeps in its map: every field of the header list except Fetch's default
/// Accept and Accept-Language, which Chrome appends outside it.
fn inMap(field: Field, i: usize, facts: Facts) bool {
    if (i >= facts.list_len) return false;
    if (facts.accept_by_fetch and field == .accept) return false;
    if (facts.accept_language_by_fetch and field == .accept_language) return false;
    return true;
}

fn at(layer: u8, rank: u32, index: usize) Key {
    return .{ .layer = layer, .rank = rank, .index = index };
}

/// Every header's layer and rank but the map's members, which `order` ranks
/// by the map's iteration order.
fn classify(field: Field, i: usize, facts: Facts) Key {
    const listed = i < facts.list_len;
    // L0: the transaction's own (BuildRequestHeaders).
    if (field == .connection) return at(0, 0, i);
    if (!listed) switch (field) {
        .content_length, .transfer_encoding => return at(0, 1, i),
        .pragma => return at(0, 2, i),
        .cache_control => return at(0, 3, i),
        .authorization => return at(0, 4, i),
        .proxy_authorization => return at(0, 5, i),
        else => {},
    };
    switch (facts.initiator) {
        .navigation => {
            // L1: NavigationRequest::Create.
            if (!listed) switch (field) {
                .sec_ch_ua => return at(1, 0, i),
                .sec_ch_ua_mobile => return at(1, 1, i),
                .sec_ch_ua_platform => return at(1, 2, i),
                .origin => return at(1, 1001, i),
                else => {},
            };
            switch (field) {
                .upgrade_insecure_requests => return at(1, 3, i),
                .user_agent => return at(1, 1000, i),
                .accept => return at(1, 1002, i),
                else => {},
            }
            if (listed and !(facts.accept_language_by_fetch and field == .accept_language)) return at(1, 10, i);
        },
        .document, .worker, .worker_script => {
            // L1's tail: the renderer's default Accept (members of the map are
            // re-ranked by `order`).
            if (field == .accept) return at(1, 1_000_000, i);
            if (listed and !(facts.accept_language_by_fetch and field == .accept_language)) return at(1, 0, i);
            if (!listed and field == .origin) return at(2, 0, i);
            if (facts.initiator == .worker_script and field == .user_agent) return at(3, 1, i);
        },
        .preflight => invariant.fail(@src(), "a preflight is ordered by preflightRank, never classified"),
    }
    return switch (field) {
        // L2: the network service's Fetch Metadata.
        .sec_fetch_site => at(2, 1, i),
        .sec_fetch_mode => at(2, 2, i),
        .sec_fetch_user => at(2, 3, i),
        .sec_fetch_dest => at(2, 4, i),
        .sec_purpose => at(2, 5, i),
        // L3: URLRequestHttpJob.
        .referer => at(3, 0, i),
        .accept_encoding => at(3, 2, i),
        .accept_language => at(3, 3, i),
        .cookie => at(3, 4, i),
        // Anything else step 8 added (the cache's validators, ...) after them.
        else => at(4, 0, i),
    };
}

/// services/network/cors/preflight_controller.cc's order, as Chrome 157 sent
/// it: Connection, Accept, Access-Control-Request-Method and -Headers,
/// Origin, User-Agent, Sec-Fetch-Mode, -Site, -Dest, Referer,
/// Accept-Encoding, Accept-Language.
fn preflightRank(field: Field) u32 {
    return switch (field) {
        .connection => 0,
        .accept => 1,
        .access_control_request_method => 2,
        .access_control_request_headers => 3,
        .origin => 4,
        .user_agent => 5,
        .sec_fetch_mode => 6,
        .sec_fetch_site => 7,
        .sec_fetch_dest => 8,
        .referer => 9,
        .accept_encoding => 10,
        .accept_language => 11,
        else => 12,
    };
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
