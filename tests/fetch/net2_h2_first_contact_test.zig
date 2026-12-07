//! A Browser's connections to an HTTP/2 server it meets for the first time,
//! and to one it already knows (queue 221, lane net2).
//!
//! Neither Chrome nor Firefox throttles a server whose HTTP/2 support is
//! unknown: both start their connections at once (Chrome
//! net/http/http_stream_factory_job.cc Job::ShouldThrottleConnectForSpdy
//! asks HttpServerProperties::GetSupportsSpdy; Firefox
//! netwerk/protocol/http/ConnectionEntry.cpp RestrictConnections needs
//! mUsingSpdy). When the first one's handshake chooses h2, Chrome hands the
//! session to every request still waiting and closes their half-made
//! connections (SpdySessionPool::UpdatePendingRequests ->
//! Job::OnSpdySessionAvailable: "No need for the connection any more ...
//! connection_->ResetAndCloseSocket()"). Measured with Chrome 157 against a
//! local server (50 images from an HTTP/2 origin, each answered after 1 s):
//! six TCP connections, one TLS handshake, every request on one connection.
//! Crane finished all six handshakes and spread the requests over six.
//!
//! A server Chrome knows speaks HTTP/2 gets one connection; the other
//! requests wait for its session - but at most kHTTP2ThrottleMs (300 ms,
//! http_stream_factory_job.h): then they connect too (ResumeInitConnection),
//! so one slow handshake does not hold every request.
//!
//! The server is tests/fetch/net2_h2_server.zig (an HTTPS server speaking
//! HTTP/2 over the kit's mbedTLS and nghttp2), which counts the connections
//! that carried requests; the client is a Browser's NetworkContext and an
//! agent's NetworkScheduler.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkScheduler = network.NetworkScheduler;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const kit = @import("kit_curl_share");
const http2 = @import("platform_options").http2;
const h2 = @import("net2_h2_server.zig");

const Outcome = struct {
    calls: usize = 0,
    status: u16 = 0,
    err: ?NetworkError = null,
    finished_at_ms: i64 = 0,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        self.finished_at_ms = clock.monotonicMillis();
        var response = result catch |err| {
            self.err = err;
            return;
        };
        defer response.deinit();
        self.status = response.status;
    }
};

/// A GET as fetch makes one: HTTP/2 where the handshake's ALPN chooses it
/// (CURL_HTTP_VERSION_2TLS; NetworkRequest's own default is HTTP/1.1).
fn get(url: []const u8) NetworkRequest {
    return .{ .url = url, .method = "GET", .headers = &.{}, .body = null, .http_version = .http_2 };
}

const Wait = struct {
    server: *h2.Server,
    requests: u32 = 0,
    outcomes: []Outcome = &.{},

    fn requestsArrived(ctx: *anyopaque) bool {
        const self: *Wait = @ptrCast(@alignCast(ctx));
        return self.server.counts().requests >= self.requests;
    }

    fn allDone(ctx: *anyopaque) bool {
        const self: *Wait = @ptrCast(@alignCast(ctx));
        for (self.outcomes) |o| if (o.calls == 0) return false;
        return true;
    }

    fn anyDone(ctx: *anyopaque) bool {
        const self: *Wait = @ptrCast(@alignCast(ctx));
        for (self.outcomes) |o| if (o.calls != 0) return true;
        return false;
    }
};

fn pumpUntil(scheduler: *NetworkScheduler, limit_ms: i64, done: *const fn (*anyopaque) bool, ctx: *anyopaque) bool {
    const deadline = clock.monotonicMillis() + limit_ms;
    while (!done(ctx)) {
        if (clock.monotonicMillis() >= deadline) return false;
        _ = scheduler.pump();
        clock.sleep(std.time.ns_per_ms);
    }
    return true;
}

fn expectAllOk(outcomes: []const Outcome) !void {
    for (outcomes) |o| {
        if (o.err) |err| std.debug.print("transfer failed: {s}\n", .{@errorName(err)});
        try testing.expectEqual(@as(usize, 1), o.calls);
        try testing.expectEqual(@as(u16, 200), o.status);
    }
}

/// A Browser that trusts the test server's root (its requests carry
/// `certOptions()`, as fetch's buildNetworkRequest gives them).
fn browserContext() !network.NetworkContext {
    var context = network.NetworkContext.init(testing.allocator);
    errdefer context.deinit();
    try context.configure(.{ .ca_bundle_path = h2.root_pem });
    return context;
}

test "a burst to an HTTP/2 server met for the first time rides one connection, as in Chrome" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    try network.globalInit();
    defer network.globalCleanup();
    const server = try h2.Server.start(testing.allocator, .{});
    defer server.deinit();
    var context = try browserContext();
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [128]u8 = undefined;
    var request = get(try server.url(&url_buf, "/image"));
    request.network = &context;
    request.cert_options = context.certOptions();
    server.hold();
    var outcomes: [50]Outcome = @splat(.{});
    for (&outcomes) |*outcome| _ = try scheduler.start(testing.allocator, &request, Outcome.record, outcome);
    var wait: Wait = .{ .server = server, .requests = outcomes.len, .outcomes = &outcomes };
    const arrived = pumpUntil(&scheduler, 10_000, Wait.requestsArrived, &wait);
    const counts = server.counts();
    std.debug.print("first contact: {d} TCP, {d} TLS, {d} requests on {d} connection(s); last handshake error -0x{x}\n", .{ counts.accepted, counts.handshakes, counts.requests, counts.used, -counts.last_error });
    try testing.expect(arrived);
    // Chrome 157: every request on the one connection whose handshake chose
    // h2 first; the others' connections closed.
    try testing.expectEqual(@as(u32, 1), counts.used);
    server.release();
    try testing.expect(pumpUntil(&scheduler, 10_000, Wait.allDone, &wait));
    try expectAllOk(&outcomes);
}

test "once a server is known to speak HTTP/2, a burst after its connections closed opens one" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    try network.globalInit();
    defer network.globalCleanup();
    const server = try h2.Server.start(testing.allocator, .{});
    defer server.deinit();
    var context = try browserContext();
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [128]u8 = undefined;
    var request = get(try server.url(&url_buf, "/image"));
    request.network = &context;
    request.cert_options = context.certOptions();
    // Learn it: one request.
    var first: [1]Outcome = @splat(.{});
    _ = try scheduler.start(testing.allocator, &request, Outcome.record, &first[0]);
    var learn: Wait = .{ .server = server, .outcomes = &first };
    try testing.expect(pumpUntil(&scheduler, 10_000, Wait.allDone, &learn));
    try expectAllOk(&first);
    // The server goes away; the Browser remembers.
    server.dropConnections();
    const before = server.counts();
    server.hold();
    var outcomes: [50]Outcome = @splat(.{});
    for (&outcomes) |*outcome| _ = try scheduler.start(testing.allocator, &request, Outcome.record, outcome);
    var wait: Wait = .{ .server = server, .requests = before.requests + @as(u32, @intCast(outcomes.len)), .outcomes = &outcomes };
    const arrived = pumpUntil(&scheduler, 10_000, Wait.requestsArrived, &wait);
    const after = server.counts();
    std.debug.print("known: {d} TCP, {d} TLS, {d} requests on {d} connection(s)\n", .{ after.accepted - before.accepted, after.handshakes - before.handshakes, after.requests - before.requests, after.used - before.used });
    try testing.expect(arrived);
    try testing.expectEqual(@as(u32, 1), after.accepted - before.accepted);
    try testing.expectEqual(@as(u32, 1), after.used - before.used);
    server.release();
    try testing.expect(pumpUntil(&scheduler, 10_000, Wait.allDone, &wait));
    try expectAllOk(&outcomes);
}

test "an HTTP/1.1 server met for the first time still gets six connections at once: no throttle on an unknown server" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try network.globalInit();
    defer network.globalCleanup();
    const server = try h2.Server.start(testing.allocator, .{ .protocols = .http1_only });
    defer server.deinit();
    var context = try browserContext();
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [128]u8 = undefined;
    var request = get(try server.url(&url_buf, "/image"));
    request.network = &context;
    request.cert_options = context.certOptions();
    server.hold();
    var outcomes: [8]Outcome = @splat(.{});
    for (&outcomes) |*outcome| _ = try scheduler.start(testing.allocator, &request, Outcome.record, outcome);
    var wait: Wait = .{ .server = server, .requests = 6, .outcomes = &outcomes };
    const arrived = pumpUntil(&scheduler, 10_000, Wait.requestsArrived, &wait);
    const counts = server.counts();
    std.debug.print("HTTP/1.1 first contact: {d} TCP, {d} TLS, {d} requests on {d} connection(s)\n", .{ counts.accepted, counts.handshakes, counts.requests, counts.used });
    try testing.expect(arrived);
    try testing.expectEqual(@as(u32, 6), counts.used);
    server.release();
    try testing.expect(pumpUntil(&scheduler, 10_000, Wait.allDone, &wait));
    try expectAllOk(&outcomes);
}

test "a slow first handshake to a server known to speak HTTP/2 holds the other requests at most 300 ms, as in Chrome" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    try network.globalInit();
    defer network.globalCleanup();
    const server = try h2.Server.start(testing.allocator, .{ .first_handshake_delay_ms = 2000 });
    defer server.deinit();
    var context = try browserContext();
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [128]u8 = undefined;
    var request = get(try server.url(&url_buf, "/image"));
    request.network = &context;
    request.cert_options = context.certOptions();
    // Known from before (a handshake or a response of an earlier visit).
    var destination_buf: [network.network_context.max_host_key]u8 = undefined;
    try context.noteMultiplexed(network.network_context.destinationOf(&destination_buf, request.url).?);
    var outcomes: [10]Outcome = @splat(.{});
    const started = clock.monotonicMillis();
    for (&outcomes) |*outcome| _ = try scheduler.start(testing.allocator, &request, Outcome.record, outcome);
    var wait: Wait = .{ .server = server, .outcomes = &outcomes };
    try testing.expect(pumpUntil(&scheduler, 10_000, Wait.anyDone, &wait));
    var first_ms: i64 = std.math.maxInt(i64);
    for (outcomes) |o| if (o.calls != 0) {
        first_ms = @min(first_ms, o.finished_at_ms - started);
    };
    const counts = server.counts();
    std.debug.print("slow first handshake: first answer after {d} ms; {d} TCP, {d} TLS so far\n", .{ first_ms, counts.accepted, counts.handshakes });
    // Chrome resumes its throttled jobs after kHTTP2ThrottleMs: a request
    // is answered long before the first connection's 2 s handshake ends.
    try testing.expect(first_ms < 1500);
    // And it connects within the six a destination has.
    try testing.expect(counts.accepted <= 6);
    try testing.expect(pumpUntil(&scheduler, 10_000, Wait.allDone, &wait));
    try expectAllOk(&outcomes);
    // Every request - the one whose connection was slow too - rode the
    // connection that answered first: none waited for the slow handshake
    // (Chromium hands the session to its blocking request as well).
    var last_ms: i64 = 0;
    for (outcomes) |o| last_ms = @max(last_ms, o.finished_at_ms - started);
    std.debug.print("slow first handshake: last answer after {d} ms\n", .{last_ms});
    try testing.expect(last_ms < 1500);
}
