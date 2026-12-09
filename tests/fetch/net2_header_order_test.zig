//! A request's header fields leave in Chrome 157's order (queue 247, the
//! user's decision 12-05, [ruling net2-7], [ruling net2-8]).
//!
//! Chrome 157's lines were measured with a raw header echo
//! (wpt-results/lanes/net2/probes/headers-247: Node rawHeaders over HTTP/1.1
//! and HTTP/2 over TLS). The first tests run fetch itself - FetchJob's
//! "fetch", main fetch and HTTP-network-or-cache fetch - and read the
//! network request it hands over; the last ones send such a request through
//! a Browser's network stack to a TLS server that records the field names in
//! the order they arrive, so curl's own placement is pinned too: Host first
//! on HTTP/1.1 (curl's), then the list in its order, Connection second
//! ([ruling net2-10], queue 248-H2).
//!
//! Accept is Chrome's string listing only what this build decodes ([ruling
//! net2-7] Q3): the testing platform's kit decoders take PNG/APNG and SVG but
//! no JPEG XL, AVIF or WebP, and Crane takes no signed exchanges. The full
//! Chrome strings, for a build with every decoder, are pinned by
//! fetch_job.zig's acceptFor tests.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const InternalRequest = fetch.internal.InternalRequest;
const FetchJob = fetch.algorithms.FetchJob;
const user_agent = fetch.internal.user_agent;
const kit = @import("kit_curl_share");
const http2 = @import("platform_options").http2;
const h2 = @import("net2_h2_server.zig");

const page_url = "https://localhost/nav";

/// The names (and the request) fetch hands to the network for `request`.
const Started = struct {
    job: *FetchJob,
    request: *const NetworkRequest,

    fn names(self: Started, buffer: []u8) ![]const u8 {
        var n: usize = 0;
        for (self.request.headers) |header| {
            if (n + header.name.len + 1 > buffer.len) return error.NoSpaceLeft;
            @memcpy(buffer[n..][0..header.name.len], header.name);
            buffer[n + header.name.len] = '\n';
            n += header.name.len + 1;
        }
        return buffer[0..n];
    }

    fn value(self: Started, name: []const u8) ?[]const u8 {
        for (self.request.headers) |header| if (std.ascii.eqlIgnoreCase(header.name, name)) return header.value;
        return null;
    }
};

fn start(request: *InternalRequest) !Started {
    const job = try FetchJob.create(testing.allocator, request, false, .{});
    errdefer job.destroy();
    return switch (try job.start()) {
        .network => |step| .{ .job = job, .request = step.request },
        else => error.TestExpectedNetworkStep,
    };
}

fn expectNames(started: Started, expected: []const []const u8) !void {
    var buffer: [2048]u8 = undefined;
    const got = try started.names(&buffer);
    var want_buffer: [2048]u8 = undefined;
    var n: usize = 0;
    for (expected) |name| {
        @memcpy(want_buffer[n..][0..name.len], name);
        want_buffer[n + name.len] = '\n';
        n += name.len + 1;
    }
    try testing.expectEqualStrings(want_buffer[0..n], got);
}

/// A document's request for `url`: same-origin as the page, its referrer.
fn documentRequest(url: []const u8) !*InternalRequest {
    const request = try InternalRequest.init(testing.allocator, url);
    errdefer request.deinit();
    try request.setOrigin("https://localhost");
    try request.setReferrerUrl(page_url);
    return request;
}

test "a navigation leaves in Chrome 157's order: the hints and Upgrade-Insecure-Requests, User-Agent, Accept, then Fetch Metadata" {
    const request = try InternalRequest.init(testing.allocator, page_url);
    defer request.deinit();
    try request.setOrigin("https://localhost");
    request.mode = .navigate;
    request.destination = .document;
    request.referrer = .no_referrer;
    // The navigation's own field (HTML navigate's request).
    try request.header_list.append("Upgrade-Insecure-Requests", "1");
    const started = try start(request);
    defer started.job.destroy();
    try expectNames(started, &.{ "Connection", "sec-ch-ua", "sec-ch-ua-mobile", "sec-ch-ua-platform", "Upgrade-Insecure-Requests", "User-Agent", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Accept-Encoding", "Accept-Language" });
    try testing.expectEqualStrings(user_agent.default_user_agent, started.value("User-Agent").?);
    try testing.expectEqualStrings("\"Not-A.Brand\";v=\"99\", \"Crane\";v=\"0\", \"Chromium\";v=\"157\"", started.value("sec-ch-ua").?);
    try testing.expectEqualStrings("text/html,application/xhtml+xml,application/xml;q=0.9,image/apng,*/*;q=0.8", started.value("Accept").?);
    try testing.expectEqualStrings("gzip, deflate, br, zstd", started.value("Accept-Encoding").?);
}

test "a document's stylesheet and image: the renderer's map in Blink's bucket order, then the default Accept" {
    inline for (.{ .{ "https://localhost/r/style.css", fetch.internal.Destination.style, "text/css,*/*;q=0.1" }, .{ "https://localhost/r/img.gif", fetch.internal.Destination.image, "image/apng,image/svg+xml,image/*,*/*;q=0.8" } }) |case| {
        const request = try documentRequest(case[0]);
        defer request.deinit();
        request.destination = case[1];
        request.mode = .no_cors;
        const started = try start(request);
        defer started.job.destroy();
        try expectNames(started, &.{ "Connection", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "sec-ch-ua-mobile", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" });
        try testing.expectEqualStrings(case[2], started.value("Accept").?);
    }
}

test "a document's fetch() POST: Content-Length first, Content-Type in the map, Origin from the network service" {
    const request = try documentRequest("https://localhost/r/fetch-post");
    defer request.deinit();
    try request.setMethod("POST");
    request.mode = .cors;
    request.body = .{ .bytes = "x" };
    try request.header_list.append("Content-Type", "text/plain;charset=UTF-8");
    const started = try start(request);
    defer started.job.destroy();
    try expectNames(started, &.{ "Connection", "Content-Length", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "sec-ch-ua-mobile", "Accept", "Origin", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" });
}

test "a document's fetch() with the page's own headers: they take their buckets among the hints" {
    const request = try documentRequest("https://localhost/r/fetch-headers");
    defer request.deinit();
    request.mode = .cors;
    try request.header_list.append("X-Zeta", "1");
    try request.header_list.append("X-Alpha", "2");
    try request.header_list.append("Content-Type", "text/plain");
    const started = try start(request);
    defer started.job.destroy();
    try expectNames(started, &.{ "Connection", "X-Zeta", "X-Alpha", "sec-ch-ua-platform", "User-Agent", "sec-ch-ua", "Content-Type", "sec-ch-ua-mobile", "Accept", "Sec-Fetch-Site", "Sec-Fetch-Mode", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" });
}

test "a cross-site CORS preflight: the network service's own order, with Accept-Encoding and Accept-Language" {
    const request = try documentRequest("https://127.0.0.1/r/cors-put");
    defer request.deinit();
    try request.setMethod("PUT");
    request.mode = .cors;
    // fetch()'s request: its unsafe-request flag makes main fetch take the
    // CORS-with-preflight branch for a method or header CORS does not
    // safelist (main fetch step 12).
    request.unsafe_request = true;
    request.body = .{ .bytes = "{}" };
    try request.header_list.append("X-Custom", "1");
    try request.header_list.append("Content-Type", "application/json");
    const started = try start(request);
    defer started.job.destroy();
    try testing.expectEqualStrings("OPTIONS", started.request.method);
    try expectNames(started, &.{ "Connection", "Accept", "Access-Control-Request-Method", "Access-Control-Request-Headers", "Origin", "User-Agent", "Sec-Fetch-Mode", "Sec-Fetch-Site", "Sec-Fetch-Dest", "Referer", "Accept-Encoding", "Accept-Language" });
}

test "client hints go only to a potentially trustworthy URL" {
    const request = try InternalRequest.init(testing.allocator, "http://a.test/r/img.gif");
    defer request.deinit();
    try request.setOrigin("http://a.test");
    request.destination = .image;
    const started = try start(request);
    defer started.job.destroy();
    try testing.expect(started.value("sec-ch-ua") == null);
    try testing.expect(started.value("sec-ch-ua-mobile") == null);
}

// ---- on the wire: curl sends the list as it is, Host (its own) first.

const Outcome = struct {
    calls: usize = 0,
    status: u16 = 0,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        var response = result catch return;
        defer response.deinit();
        self.status = response.status;
    }
};

fn pumpUntilDone(scheduler: *network.NetworkScheduler, outcome: *const Outcome) bool {
    const deadline = clock.monotonicMillis() + 10_000;
    while (outcome.calls == 0) {
        if (clock.monotonicMillis() >= deadline) return false;
        _ = scheduler.pump();
        clock.sleep(std.time.ns_per_ms);
    }
    return true;
}

/// The stylesheet's network request, sent to `server`; what arrived.
fn sendStylesheet(protocols: h2.Protocols, buffer: []u8) ![]const u8 {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try h2.Server.start(testing.allocator, .{ .protocols = protocols });
    defer server.deinit();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    try context.configure(.{ .ca_bundle_path = h2.root_pem });
    var scheduler = network.NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    const request = try documentRequest("https://localhost/r/style.css");
    defer request.deinit();
    request.destination = .style;
    request.mode = .no_cors;
    const started = try start(request);
    defer started.job.destroy();
    var url_buf: [128]u8 = undefined;
    var wire = started.request.*;
    wire.url = try server.url(&url_buf, "/r/style.css");
    wire.network = &context;
    wire.cert_options = context.certOptions();
    var outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &wire, Outcome.record, &outcome);
    try testing.expect(pumpUntilDone(&scheduler, &outcome));
    try testing.expectEqual(@as(u16, 200), outcome.status);
    const arrived = server.firstRequestNames();
    if (arrived.len > buffer.len) return error.NoSpaceLeft;
    @memcpy(buffer[0..arrived.len], arrived);
    return buffer[0..arrived.len];
}

test "on HTTP/1.1 the server reads Host, then the list in Chrome's order, Connection second" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var buffer: [1024]u8 = undefined;
    const arrived = try sendStylesheet(.http1_only, &buffer);
    // Host is curl's, written first; Connection is the list's, where
    // Chrome's BuildRequestHeaders puts it - after Host. curl writes a
    // custom Connection field in its own last slot (lib/http.c
    // http_add_connection_hd) unless CURLOPT_HTTP1_CONNECTION_IN_PLACE,
    // Crane's curl fork's, says to leave it where the list has it
    // ([ruling net2-10], queue 248-H2).
    try testing.expectEqualStrings("Host\nConnection\nsec-ch-ua-platform\nUser-Agent\nsec-ch-ua\nsec-ch-ua-mobile\nAccept\nSec-Fetch-Site\nSec-Fetch-Mode\nSec-Fetch-Dest\nReferer\nAccept-Encoding\nAccept-Language\n", arrived);
}

test "on HTTP/2 the fields follow Chrome's pseudo-header fields in the same order, lowercased, without Connection, the priority field last" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    var buffer: [1024]u8 = undefined;
    const arrived = try sendStylesheet(.h2, &buffer);
    // Chrome's pseudo-header order, :method :authority :scheme :path
    // (net/spdy/spdy_http_utils.cc CreateSpdyHeadersFromHttpRequest), by
    // the curl fork's CURLOPT_HTTP2_PSEUDO_HEADER_ORDER; RFC 9218's
    // priority field after the request's own (queue 248-H2).
    try testing.expectEqualStrings(":method\n:authority\n:scheme\n:path\nsec-ch-ua-platform\nuser-agent\nsec-ch-ua\nsec-ch-ua-mobile\naccept\nsec-fetch-site\nsec-fetch-mode\nsec-fetch-dest\nreferer\naccept-encoding\naccept-language\npriority\n", arrived);
}
