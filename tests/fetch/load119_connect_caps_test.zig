//! How long a connection may take to be made, and its TLS handshake, before
//! the request fails - the browsers' limits (GitHub #119 finish-line item 3,
//! [rulings load119-1, -2, -3]).
//!
//! On one Mac, a frame's tracking pixel to an address that drops SYNs held
//! the page's load 75.4-75.6 s in Chrome 158, Firefox 161 and Safari 27 - the
//! kernel's own TCP connect timeout - and 30.3 s in Crane, whose request
//! capped DNS, TCP and TLS together at 30 s. Chrome gives DNS and TCP 4
//! minutes (TransportConnectJob::ConnectionTimeout), so the kernel decides,
//! and caps the TLS handshake alone at 30 s (SSLConnectJob's
//! kSSLHandshakeTimeout). fetch.network.backend.connect_cap_ms and
//! tls_handshake_cap_ms are those two; the unit test in http_fetch.zig pins
//! that a fetch's request carries them.
//!
//! These tests inject short caps - the kernel's timeout is not something a
//! test can shorten - and show that each cap ends the phase it caps, through
//! the Browser's network thread (NetworkScheduler):
//! - a listener whose accept queue is full drops every new SYN on Linux
//!   (tcp_conn_request: sk_acceptq_is_full -> drop), so a connect to it never
//!   completes: the connect cap ends it (Linux only: macOS resets such a
//!   connect at once);
//! - a listener that never accepts still completes the TCP handshake for a
//!   queued connection (the kernel does it), and nobody ever reads the
//!   ClientHello: the TLS cap ends it, long before the connect cap.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkScheduler = network.NetworkScheduler;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const loopback_listener = @import("loopback_listener");
const kit_curl = @import("kit_curl_share");
const curl = network.curl_ffi;

/// What the completion callback saw, and when.
const Outcome = struct {
    calls: usize = 0,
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
        response.deinit();
    }

    fn done(context: *anyopaque) bool {
        const self: *Outcome = @ptrCast(@alignCast(context));
        return self.calls > 0;
    }
};

/// Pump until `outcome` has its end or `limit_ms` passes, as an event loop
/// would.
fn pumpUntilDone(scheduler: *NetworkScheduler, outcome: *Outcome, limit_ms: i64) void {
    const deadline = clock.monotonicMillis() + limit_ms;
    while (!Outcome.done(outcome) and clock.monotonicMillis() < deadline) {
        _ = scheduler.pump();
        clock.sleep(5 * std.time.ns_per_ms);
    }
}

/// One connection to `port` made in a thread of its own: a connect to a
/// listener whose queue is full blocks until the kernel gives up or the
/// listener closes.
const Filler = struct {
    port: u16,
    /// 0 connecting, 1 connected, 2 failed.
    state: std.atomic.Value(u8) = .init(0),
    stream: ?std.Io.net.Stream = null,
    thread: ?std.Thread = null,

    fn run(self: *Filler) void {
        const address: std.Io.net.IpAddress = .{ .ip4 = std.Io.net.Ip4Address.loopback(self.port) };
        if (address.connect(std.testing.io, .{ .mode = .stream })) |stream| {
            self.stream = stream;
            self.state.store(1, .release);
        } else |_| self.state.store(2, .release);
    }

    /// Whether the connect completed within `ms`.
    fn connectedWithin(self: *Filler, ms: i64) bool {
        const deadline = clock.monotonicMillis() + ms;
        while (clock.monotonicMillis() < deadline) {
            if (self.state.load(.acquire) != 0) return self.state.load(.acquire) == 1;
            clock.sleep(5 * std.time.ns_per_ms);
        }
        return false;
    }
};

/// A listener nobody accepts on, with its accept queue full: connects to it
/// are made until one does not complete within half a second - its SYNs are
/// being dropped, and so will the next one's be.
const FullQueue = struct {
    server: std.Io.net.Server,
    fillers: [16]Filler = undefined,
    used: usize = 0,

    fn open(self: *FullQueue) !void {
        const address: std.Io.net.IpAddress = .{ .ip4 = std.Io.net.Ip4Address.loopback(0) };
        self.* = .{ .server = try address.listen(std.testing.io, .{ .kernel_backlog = 0, .reuse_address = true }) };
        const listening = self.server.socket.address.getPort();
        while (self.used < self.fillers.len) {
            const filler = &self.fillers[self.used];
            filler.* = .{ .port = listening };
            filler.thread = try std.Thread.spawn(.{}, Filler.run, .{filler});
            self.used += 1;
            if (!filler.connectedWithin(500)) return;
        }
        return error.QueueNeverFilled;
    }

    fn port(self: *const FullQueue) u16 {
        return self.server.socket.address.getPort();
    }

    /// Close the listener - a connect still waiting is refused at its next
    /// SYN - then join every filler and close what it holds.
    fn close(self: *FullQueue) void {
        self.server.deinit(std.testing.io);
        for (self.fillers[0..self.used]) |*filler| {
            if (filler.thread) |t| t.join();
            if (filler.stream) |stream| loopback_listener.resetClose(stream);
        }
    }
};

test "a connect the kernel never completes ends at the request's connect cap, as a timeout" {
    // Only Linux drops the SYNs of a listener whose accept queue is full. On
    // macOS a listen backlog of 0 is no limit and past a backlog of 1 the
    // next connect is reset at once (measured on macOS 27: 300 connects
    // with backlog 0; with 1, the second reset), so no loopback listener
    // there leaves a connect hanging; the cap is curl's
    // CURLOPT_CONNECTTIMEOUT_MS on both, and http_fetch.zig pins its value.
    if (builtin.os.tag != .linux) return error.SkipZigTest;
    try network.globalInit();
    defer network.globalCleanup();
    var queue: FullQueue = undefined;
    try queue.open();
    defer queue.close();

    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [64]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buf, "http://127.0.0.1:{d}/pixel.gif", .{queue.port()});
    const request: NetworkRequest = .{ .url = url, .method = "GET", .headers = &.{}, .body = null, .connect_timeout_ms = 1_000 };
    var outcome: Outcome = .{};
    const started_at = clock.monotonicMillis();
    _ = try scheduler.start(testing.allocator, &request, Outcome.record, &outcome);
    pumpUntilDone(&scheduler, &outcome, 10_000);

    try testing.expectEqual(@as(usize, 1), outcome.calls);
    try testing.expectEqual(@as(?NetworkError, NetworkError.RequestTimeout), outcome.err);
    const took = outcome.finished_at_ms - started_at;
    try testing.expect(took >= 900);
    try testing.expect(took < 5_000);
}

test "a TLS handshake nobody answers ends at the request's TLS cap, long before its connect cap" {
    // Only a kit that sees a handshake begin caps it (the next test).
    if (!kit_curl.options.handshakes_observed) return error.SkipZigTest;
    try network.globalInit();
    defer network.globalCleanup();
    // The kernel completes the TCP handshake of a connection it queues; the
    // listener never accepts it, so the ClientHello is never read.
    const address: std.Io.net.IpAddress = .{ .ip4 = std.Io.net.Ip4Address.loopback(0) };
    var server = try address.listen(std.testing.io, .{ .reuse_address = true });
    defer server.deinit(std.testing.io);

    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [64]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buf, "https://127.0.0.1:{d}/pixel.gif", .{server.socket.address.getPort()});
    const request: NetworkRequest = .{
        .url = url,
        .method = "GET",
        .headers = &.{},
        .body = null,
        .connect_timeout_ms = 60_000,
        .tls_handshake_timeout_ms = 1_000,
    };
    var outcome: Outcome = .{};
    const started_at = clock.monotonicMillis();
    _ = try scheduler.start(testing.allocator, &request, Outcome.record, &outcome);
    pumpUntilDone(&scheduler, &outcome, 10_000);

    try testing.expectEqual(@as(usize, 1), outcome.calls);
    try testing.expectEqual(@as(?NetworkError, NetworkError.RequestTimeout), outcome.err);
    const took = outcome.finished_at_ms - started_at;
    try testing.expect(took >= 900);
    try testing.expect(took < 5_000);
}

test "a kit that cannot see a TLS handshake begin gives it no cap of its own: only the bundled libcurl's SSL callback counts them" {
    // kit/curl's per-connection SSL callback (Crane's curl fork's
    // CURLOPT_SSL_FUNCTION) is the only place a handshake is seen to begin,
    // and only the bundled libcurl is the fork: a build on a system libcurl
    // (no trust store of the kit's) caps a handshake only with the connect
    // cap (fetch.network.backend.tls_handshake_cap_ms).
    try testing.expectEqual(kit_curl.trust.enabled, kit_curl.options.handshakes_observed);
}

test "the private pointer kit/curl counts handshakes through is curl.h's" {
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_PRIVATE), kit_curl.options.CURLOPT_PRIVATE);
    try testing.expectEqual(@as(c_uint, curl.c.CURLINFO_PRIVATE), kit_curl.options.CURLINFO_PRIVATE);
}
