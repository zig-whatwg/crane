//! A request whose connection closed with no response (`EmptyResponse`): sent
//! once more on a new connection for GET, HEAD and OPTIONS (user ruling
//! 2026-11-28, the browsers' majority per mechanism; FetchJob
//! retryEmptyResponse has the evidence), and resent by libcurl whatever its
//! method when the connection was a reused one - which is the one resend:
//! libcurl's resend that closes empty again is not sent a third time (lane
//! smalls5, ruling smalls5-2; RFC 9110 9.2.2).

const std = @import("std");
const testing = std.testing;
const Allocator = std.mem.Allocator;
const fetch = @import("fetch");
const InternalRequest = fetch.internal.InternalRequest;
const NetworkContext = fetch.network.NetworkContext;
const LoopbackListener = @import("loopback_listener").LoopbackListener;
const clock = @import("clock");

/// Loopback TCP server that:
/// - On `/close-once`: closes the first connection with 0 bytes (causing
///   libcurl CURLE_GOT_NOTHING -> NetworkError.EmptyResponse), and answers
///   200 OK with `"recovered"` on the second connection.
/// - On `/always-empty`: always closes immediately with 0 bytes.
const EmptyCloseServer = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    close_once_hits: std.atomic.Value(u32) = .init(0),
    always_empty_hits: std.atomic.Value(u32) = .init(0),

    fn start(allocator: Allocator) !*EmptyCloseServer {
        const self = try allocator.create(EmptyCloseServer);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
        return self;
    }

    fn stop(self: *EmptyCloseServer) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.allocator.destroy(self);
    }

    fn url(self: *const EmptyCloseServer, buf: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn acceptLoop(self: *EmptyCloseServer) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{}, handleConn, .{ self, stream }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    fn handleConn(self: *EmptyCloseServer, stream: std.Io.net.Stream) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);

        var in_buf: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &in_buf);
        while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
            reader.interface.fillMore() catch return;
        }
        const buf = reader.interface.buffered();
        const head_end = std.mem.indexOf(u8, buf, "\r\n\r\n").?;
        const head = buf[0..head_end];
        const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
        var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
        _ = parts.next() orelse return;
        const path = parts.next() orelse return;

        var content_len: usize = 0;
        var lines = std.mem.splitSequence(u8, head, "\r\n");
        _ = lines.next();
        while (lines.next()) |line| {
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), "content-length")) {
                content_len = std.fmt.parseInt(usize, std.mem.trim(u8, line[colon + 1 ..], " "), 10) catch 0;
            }
        }
        const total = head_end + 4 + content_len;
        while (reader.interface.buffered().len < total) {
            reader.interface.fillMore() catch return;
        }

        if (std.mem.eql(u8, path, "/always-empty")) {
            _ = self.always_empty_hits.fetchAdd(1, .acq_rel);
            return; // Close with 0 bytes -> CURLE_GOT_NOTHING / EmptyResponse
        }

        if (std.mem.eql(u8, path, "/close-once")) {
            const hit = self.close_once_hits.fetchAdd(1, .acq_rel);
            if (hit == 0) return; // First attempt closes with 0 bytes -> EmptyResponse
            var out_buf: [512]u8 = undefined;
            var writer = stream.writer(std.testing.io, &out_buf);
            writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Length: 9\r\nConnection: close\r\n\r\nrecovered") catch return;
            writer.interface.flush() catch return;
        }
    }
};

fn doRequest(allocator: Allocator, ctx: *NetworkContext, method: []const u8, url: []const u8, body: ?[]const u8) !struct { status: u16, is_error: bool, net_error: fetch.internal.response.NetError, body: []u8 } {
    const req = try InternalRequest.init(allocator, url);
    defer req.deinit();
    try req.setMethod(method);
    req.network = ctx;
    req.cache_mode = .no_store;
    if (body) |b| req.body = .{ .bytes = b };
    var result = try fetch.algorithms.fetch(allocator, req, .{});
    defer result.deinit();
    const bytes = if (result.response.body) |b| try allocator.dupe(u8, b.getBytes()) else try allocator.dupe(u8, "");
    return .{
        .status = result.response.status,
        .is_error = result.response.response_type == .@"error",
        .net_error = result.response.net_error,
        .body = bytes,
    };
}

test "GET, HEAD and OPTIONS are sent once more, on a new connection, after an empty close" {
    const allocator = testing.allocator;
    const server = try EmptyCloseServer.start(allocator);
    defer server.stop();

    var url_buf: [96]u8 = undefined;
    const close_once_url = try server.url(&url_buf, "/close-once");

    const cases = [_]struct { method: []const u8, body: ?[]const u8, expect_body: []const u8 }{
        .{ .method = "GET", .body = null, .expect_body = "recovered" },
        .{ .method = "HEAD", .body = null, .expect_body = "" },
        .{ .method = "OPTIONS", .body = null, .expect_body = "recovered" },
    };

    for (cases) |c| {
        var ctx = NetworkContext.init(allocator);
        defer ctx.deinit();

        server.close_once_hits.store(0, .release);
        const r = try doRequest(allocator, &ctx, c.method, close_once_url, c.body);
        defer allocator.free(r.body);
        try testing.expect(!r.is_error);
        try testing.expectEqual(@as(u16, 200), r.status);
        try testing.expectEqualStrings(c.expect_body, r.body);
        try testing.expectEqual(@as(u32, 2), server.close_once_hits.load(.acquire));
    }
}

test "POST is not sent again after an empty close on a fresh connection" {
    const allocator = testing.allocator;
    const server = try EmptyCloseServer.start(allocator);
    defer server.stop();

    var ctx = NetworkContext.init(allocator);
    defer ctx.deinit();

    var url_buf: [96]u8 = undefined;
    const close_once_url = try server.url(&url_buf, "/close-once");

    server.close_once_hits.store(0, .release);
    const r = try doRequest(allocator, &ctx, "POST", close_once_url, "payload");
    defer allocator.free(r.body);
    try testing.expect(r.is_error);
    try testing.expectEqual(fetch.internal.response.NetError.empty_response, r.net_error);
    try testing.expectEqual(@as(u32, 1), server.close_once_hits.load(.acquire));
}

test "a connection that always closes empty fails after one resend (RFC 9110 9.2.2: never a retry of a retry)" {
    const allocator = testing.allocator;
    const server = try EmptyCloseServer.start(allocator);
    defer server.stop();

    var ctx = NetworkContext.init(allocator);
    defer ctx.deinit();

    var url_buf: [96]u8 = undefined;
    const empty_url = try server.url(&url_buf, "/always-empty");

    const r = try doRequest(allocator, &ctx, "GET", empty_url, null);
    defer allocator.free(r.body);
    try testing.expect(r.is_error);
    try testing.expectEqual(fetch.internal.response.NetError.empty_response, r.net_error);
    try testing.expectEqual(@as(u32, 2), server.always_empty_hits.load(.acquire));
}

// ---------------------------------------------------------------------------
// Lane netnav2: the retry checked against the three browsers (golden rule 2).
//
// Probe, 2026-11-28 (lane netnav2 tmp/netnav2/probe: a raw socket server on
// 127.0.0.1 that logs every connection and request; Chrome 157.0.8103.51
// headless, Firefox 161.0 headless, Safari 27.0), attempts the server saw for
// a request whose connection closed with no response byte:
//
//   case                         Chrome  Firefox  Safari
//   GET, fresh connection           1       10       4
//   HEAD, fresh                     1       10       4
//   OPTIONS, fresh                  1       10       4
//   PUT, fresh                      1        1       1
//   DELETE, fresh                   1       10       1
//   PATCH, fresh                    1       10       1
//   POST, fresh                     1        1       1
//   GET, reused keep-alive conn     resent on a new connection, in all three
//   POST, reused keep-alive conn    Chrome resent; Safari not; Firefox opened
//                                   a new connection for it (not exercised)
//
// Engine code: Chromium net/http/http_network_transaction.cc HandleIOError ->
// ShouldResendRequest (`stream_->IsConnectionReused() &&
// !HasReceivedResponse()`, any method; http_basic_state.cc IsConnectionReused
// = kReusedIdle or kUnusedIdle) at cba22be200dd; Gecko netwerk/protocol/http/
// nsHttpTransaction.cpp Close() (`!mReceivedData && (IsSafeMethod() ||
// !reallySentData || connReused)`, network.http.request.max-attempts 10) at
// f6fd4acd62d4.

/// A keep-alive loopback server. Every connection is numbered; each request
/// on it is logged with its connection and its index on that connection.
/// - `/prime`: 200 `primed`, keep-alive.
/// - `/reused-close`: closed with no response byte when it is NOT its
///   connection's first request (a server that timed out an idle keep-alive
///   connection as the request arrived); answered 200 `recovered`, keep-alive,
///   when it is.
/// - `/always-empty`: closed with no response byte.
const KeepAliveServer = struct {
    allocator: Allocator,
    listener: LoopbackListener,
    thread: ?std.Thread = null,
    active: std.atomic.Value(u32) = .init(0),
    connections: std.atomic.Value(u32) = .init(0),
    mutex: std.Io.Mutex = .init,
    log: std.ArrayListUnmanaged(Hit) = .empty,

    const Hit = struct { connection: u32, index: u32, method: [8]u8, method_len: u8, path: [32]u8, path_len: u8 };

    fn start(allocator: Allocator) !*KeepAliveServer {
        const self = try allocator.create(KeepAliveServer);
        errdefer allocator.destroy(self);
        self.* = .{ .allocator = allocator, .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
        return self;
    }

    fn stop(self: *KeepAliveServer) void {
        self.listener.stop();
        self.thread.?.join();
        self.listener.close();
        while (self.active.load(.acquire) != 0) std.Thread.yield() catch {};
        self.log.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    fn url(self: *const KeepAliveServer, buf: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    /// The hits on `path`, in arrival order, copied into `out`.
    fn hitsOn(self: *KeepAliveServer, path: []const u8, out: []Hit) []Hit {
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        var n: usize = 0;
        for (self.log.items) |hit| {
            if (!std.mem.eql(u8, hit.path[0..hit.path_len], path)) continue;
            if (n == out.len) break;
            out[n] = hit;
            n += 1;
        }
        return out[0..n];
    }

    fn acceptLoop(self: *KeepAliveServer) void {
        while (self.listener.accept()) |stream| {
            _ = self.active.fetchAdd(1, .acq_rel);
            const number = self.connections.fetchAdd(1, .acq_rel) + 1;
            const t = std.Thread.spawn(.{}, serve, .{ self, stream, number }) catch {
                _ = self.active.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    fn record(self: *KeepAliveServer, connection: u32, index: u32, method: []const u8, path: []const u8) void {
        var hit: Hit = .{ .connection = connection, .index = index, .method = undefined, .method_len = @intCast(@min(method.len, 8)), .path = undefined, .path_len = @intCast(@min(path.len, 32)) };
        @memcpy(hit.method[0..hit.method_len], method[0..hit.method_len]);
        @memcpy(hit.path[0..hit.path_len], path[0..hit.path_len]);
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.log.append(self.allocator, hit) catch {};
    }

    fn serve(self: *KeepAliveServer, stream: std.Io.net.Stream, connection: u32) void {
        defer _ = self.active.fetchSub(1, .acq_rel);
        defer stream.close(std.testing.io);
        var in_buf: [8192]u8 = undefined;
        var reader = stream.reader(std.testing.io, &in_buf);
        var out_buf: [512]u8 = undefined;
        var writer = stream.writer(std.testing.io, &out_buf);
        var index: u32 = 0;
        while (true) {
            while (std.mem.indexOf(u8, reader.interface.buffered(), "\r\n\r\n") == null) {
                reader.interface.fillMore() catch return;
            }
            const buf = reader.interface.buffered();
            const head_end = std.mem.indexOf(u8, buf, "\r\n\r\n").?;
            const head = buf[0..head_end];
            const line_end = std.mem.indexOf(u8, head, "\r\n") orelse return;
            var parts = std.mem.tokenizeScalar(u8, head[0..line_end], ' ');
            var method_buf: [8]u8 = undefined;
            const method_src = parts.next() orelse return;
            const method = method_buf[0..@min(method_src.len, 8)];
            @memcpy(method, method_src[0..method.len]);
            var path_buf: [32]u8 = undefined;
            const path_src = parts.next() orelse return;
            const path = path_buf[0..@min(path_src.len, 32)];
            @memcpy(path, path_src[0..path.len]);
            var content_len: usize = 0;
            var lines = std.mem.splitSequence(u8, head, "\r\n");
            _ = lines.next();
            while (lines.next()) |line| {
                const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
                if (std.ascii.eqlIgnoreCase(std.mem.trim(u8, line[0..colon], " "), "content-length")) {
                    content_len = std.fmt.parseInt(usize, std.mem.trim(u8, line[colon + 1 ..], " "), 10) catch 0;
                }
            }
            const total = head_end + 4 + content_len;
            while (reader.interface.buffered().len < total) {
                reader.interface.fillMore() catch return;
            }
            reader.interface.toss(total);
            index += 1;
            self.record(connection, index, method, path);

            if (std.mem.eql(u8, path, "/always-empty")) return;
            if (std.mem.eql(u8, path, "/reused-close") and index >= 2) return;
            const body: []const u8 = if (std.mem.eql(u8, path, "/prime")) "primed" else "recovered";
            writer.interface.print("HTTP/1.1 200 OK\r\nContent-Length: {d}\r\nConnection: keep-alive\r\nKeep-Alive: timeout=30\r\n\r\n{s}", .{ body.len, body }) catch return;
            writer.interface.flush() catch return;
        }
    }
};

test "netnav2: a request on a reused keep-alive connection that closes with no response is resent on a new connection, POST included" {
    // Mechanism (1): a reused connection's request that received nothing is
    // sent again on a new connection, whatever its method - Chromium
    // ShouldResendRequest and Gecko's `connReused` clause; libcurl, Crane's
    // HTTP/1.1 client, does it itself (Curl_retry_request, a reused
    // connection with no byte received). Safari resends a GET but not a POST
    // (the 2-of-3 majority: any method).
    const allocator = testing.allocator;
    const server = try KeepAliveServer.start(allocator);
    defer server.stop();

    var prime_buf: [96]u8 = undefined;
    var target_buf: [96]u8 = undefined;
    const prime_url = try server.url(&prime_buf, "/prime");
    const target_url = try server.url(&target_buf, "/reused-close");

    for ([_][]const u8{ "GET", "POST" }) |method| {
        var ctx = NetworkContext.init(allocator);
        defer ctx.deinit();
        const primed = try doRequest(allocator, &ctx, "GET", prime_url, null);
        defer allocator.free(primed.body);
        try testing.expectEqualStrings("primed", primed.body);

        const r = try doRequest(allocator, &ctx, method, target_url, if (std.mem.eql(u8, method, "POST")) "payload" else null);
        defer allocator.free(r.body);
        try testing.expect(!r.is_error);
        try testing.expectEqualStrings("recovered", r.body);
    }
    // Each target went first on its primed connection (index 2, closed),
    // then on a new one (index 1, answered).
    var hits_buf: [8]KeepAliveServer.Hit = undefined;
    const hits = server.hitsOn("/reused-close", &hits_buf);
    try testing.expectEqual(@as(usize, 4), hits.len);
    for (0..2) |i| {
        try testing.expectEqual(@as(u32, 2), hits[2 * i].index);
        try testing.expectEqual(@as(u32, 1), hits[2 * i + 1].index);
        try testing.expect(hits[2 * i].connection != hits[2 * i + 1].connection);
    }
}

/// How many times Crane sends a request on a FRESH connection that closes
/// with no response byte (1 = no resend), per method - user ruling
/// 2026-11-28: Firefox and Safari resend GET, HEAD and OPTIONS (the
/// majority), Chrome does not; the majority resends none of PUT, DELETE,
/// PATCH and POST; how often (9 / 3 / 0 resends) has no majority, so RFC 9110
/// 9.2.2's "A client SHOULD NOT automatically retry a failed automatic
/// retry": once.
const fresh_connection_attempts = struct {
    const GET: u32 = 2;
    const HEAD: u32 = 2;
    const OPTIONS: u32 = 2;
    const PUT: u32 = 1;
    const DELETE: u32 = 1;
    const PATCH: u32 = 1;
    const POST: u32 = 1;
};

test "netnav2: a fresh connection that closes with no response is resent only for the methods the browser majority resends, and at most once" {
    const allocator = testing.allocator;
    const server = try KeepAliveServer.start(allocator);
    defer server.stop();

    var url_buf: [96]u8 = undefined;
    const empty_url = try server.url(&url_buf, "/always-empty");

    const cases = [_]struct { method: []const u8, body: ?[]const u8, attempts: u32 }{
        .{ .method = "GET", .body = null, .attempts = fresh_connection_attempts.GET },
        .{ .method = "HEAD", .body = null, .attempts = fresh_connection_attempts.HEAD },
        .{ .method = "OPTIONS", .body = null, .attempts = fresh_connection_attempts.OPTIONS },
        .{ .method = "PUT", .body = "data", .attempts = fresh_connection_attempts.PUT },
        .{ .method = "DELETE", .body = null, .attempts = fresh_connection_attempts.DELETE },
        .{ .method = "PATCH", .body = "data", .attempts = fresh_connection_attempts.PATCH },
        .{ .method = "POST", .body = "data", .attempts = fresh_connection_attempts.POST },
    };
    var seen: usize = 0;
    for (cases) |c| {
        var ctx = NetworkContext.init(allocator);
        defer ctx.deinit();
        const r = try doRequest(allocator, &ctx, c.method, empty_url, c.body);
        defer allocator.free(r.body);
        try testing.expect(r.is_error);
        try testing.expectEqual(fetch.internal.response.NetError.empty_response, r.net_error);
        var hits_buf: [32]KeepAliveServer.Hit = undefined;
        const hits = server.hitsOn("/always-empty", &hits_buf);
        const sent = hits.len - seen;
        seen = hits.len;
        if (sent != c.attempts) {
            std.debug.print("{s}: {d} attempts, expected {d}\n", .{ c.method, sent, c.attempts });
            return error.TestUnexpectedResult;
        }
        // Every attempt went on a connection of its own.
        for (hits[hits.len - sent ..]) |hit| try testing.expectEqual(@as(u32, 1), hit.index);
    }
}

// ---------------------------------------------------------------------------
// Lane smalls5 (GH #23 b, ruling smalls5-2): libcurl's own resend counts
// toward the one retry.
//
// libcurl resends a request whose REUSED connection closed with no response
// byte (curl 8.18.0 lib/transfer.c Curl_retry_request: `conn->bits.reuse`
// and nothing received), on a new connection. When that resend also closes
// empty, the failure reaching FetchJob is one on a fresh connection - and
// FetchJob's fresh-connection resend (GET, HEAD, OPTIONS) sent it a third
// time. Chromium resends only on a proven (reused) connection
// (net/http/http_network_transaction.cc HandleIOError -> ShouldResendRequest,
// `stream_->IsConnectionReused() && !HasReceivedResponse()`, at
// 263d3deaf7ce), so its resend on a new connection is not resent: 2 attempts.
// RFC 9110 9.2.2: "A client SHOULD NOT automatically retry a failed automatic
// retry."

/// The hits of one request on `/always-empty` after a primed connection:
/// the first on that connection (its second request), the second - curl's
/// resend - on a new one, and no third.
fn expectReusedThenFresh(method: []const u8, hits: []const KeepAliveServer.Hit) !void {
    if (hits.len != 2) {
        std.debug.print("{s}: {d} attempts, expected 2 (the reused connection's, then libcurl's resend)\n", .{ method, hits.len });
        return error.TestUnexpectedResult;
    }
    try testing.expectEqual(@as(u32, 2), hits[0].index);
    try testing.expectEqual(@as(u32, 1), hits[1].index);
    try testing.expect(hits[0].connection != hits[1].connection);
}

test "smalls5: a reused connection's request that libcurl resent and that closed empty again is not sent a third time (blocking fetch)" {
    const allocator = testing.allocator;
    const server = try KeepAliveServer.start(allocator);
    defer server.stop();

    var prime_buf: [96]u8 = undefined;
    var target_buf: [96]u8 = undefined;
    const prime_url = try server.url(&prime_buf, "/prime");
    const empty_url = try server.url(&target_buf, "/always-empty");

    var seen: usize = 0;
    for ([_][]const u8{ "GET", "HEAD", "OPTIONS" }) |method| {
        var ctx = NetworkContext.init(allocator);
        defer ctx.deinit();
        const primed = try doRequest(allocator, &ctx, "GET", prime_url, null);
        defer allocator.free(primed.body);
        try testing.expectEqualStrings("primed", primed.body);

        const r = try doRequest(allocator, &ctx, method, empty_url, null);
        defer allocator.free(r.body);
        try testing.expect(r.is_error);
        try testing.expectEqual(fetch.internal.response.NetError.empty_response, r.net_error);
        var hits_buf: [32]KeepAliveServer.Hit = undefined;
        const hits = server.hitsOn("/always-empty", &hits_buf);
        try expectReusedThenFresh(method, hits[seen..]);
        seen = hits.len;
    }
}

/// What an AsyncFetch's client heard.
const AsyncRecorder = struct {
    done_calls: usize = 0,
    failed: bool = false,
    is_error: bool = false,
    net_error: fetch.internal.response.NetError = .failed,
    body: [16]u8 = undefined,
    body_len: usize = 0,

    fn client(self: *AsyncRecorder) fetch.algorithms.AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = alive, .gone = gone };
    }

    fn done(context: *anyopaque, result: fetch.algorithms.FetchError!fetch.algorithms.FetchResult) void {
        const self: *AsyncRecorder = @ptrCast(@alignCast(context));
        self.done_calls += 1;
        var r = result catch {
            self.failed = true;
            return;
        };
        defer r.deinit();
        self.is_error = r.response.response_type == .@"error";
        self.net_error = r.response.net_error;
        if (r.response.body) |b| {
            const bytes = b.getBytes();
            self.body_len = @min(bytes.len, self.body.len);
            @memcpy(self.body[0..self.body_len], bytes[0..self.body_len]);
        }
    }

    fn alive(_: *anyopaque) bool {
        return true;
    }

    fn gone(context: *anyopaque) void {
        const self: *AsyncRecorder = @ptrCast(@alignCast(context));
        self.failed = true;
    }
};

/// Fetch `url` with `method` on the event loop's network step (AsyncFetch,
/// the scheduler and `ctx`'s network thread), pumping until it is done.
fn doAsyncRequest(allocator: Allocator, fetches: *fetch.algorithms.AgentFetches, ctx: *NetworkContext, method: []const u8, url: []const u8) !AsyncRecorder {
    const req = try InternalRequest.init(allocator, url);
    req.setMethod(method) catch |err| {
        req.deinit();
        return err;
    };
    req.network = ctx;
    req.cache_mode = .no_store;
    var recorder: AsyncRecorder = .{};
    _ = try fetch.algorithms.AsyncFetch.start(allocator, req, .{}, fetches, recorder.client());
    const deadline = clock.monotonicMillis() + 10_000;
    while (recorder.done_calls == 0 and clock.monotonicMillis() < deadline) {
        _ = fetches.pump();
        clock.sleep(std.time.ns_per_ms);
    }
    try testing.expectEqual(@as(usize, 1), recorder.done_calls);
    try testing.expect(!recorder.failed);
    return recorder;
}

test "smalls5: a reused connection's request that libcurl resent and that closed empty again is not sent a third time (event-loop fetch)" {
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const allocator = testing.allocator;
    const server = try KeepAliveServer.start(allocator);
    defer server.stop();

    var prime_buf: [96]u8 = undefined;
    var target_buf: [96]u8 = undefined;
    const prime_url = try server.url(&prime_buf, "/prime");
    const empty_url = try server.url(&target_buf, "/always-empty");

    var seen: usize = 0;
    for ([_][]const u8{ "GET", "HEAD", "OPTIONS" }) |method| {
        // The context outlives the fetches: its network thread runs their
        // transfers.
        var ctx = NetworkContext.init(allocator);
        defer ctx.deinit();
        var fetches = fetch.algorithms.AgentFetches.init(allocator);
        defer fetches.deinit();

        const primed = try doAsyncRequest(allocator, &fetches, &ctx, "GET", prime_url);
        try testing.expect(!primed.is_error);
        try testing.expectEqualStrings("primed", primed.body[0..primed.body_len]);

        const r = try doAsyncRequest(allocator, &fetches, &ctx, method, empty_url);
        try testing.expect(r.is_error);
        try testing.expectEqual(fetch.internal.response.NetError.empty_response, r.net_error);
        var hits_buf: [32]KeepAliveServer.Hit = undefined;
        const hits = server.hitsOn("/always-empty", &hits_buf);
        try expectReusedThenFresh(method, hits[seen..]);
        seen = hits.len;
    }
}
