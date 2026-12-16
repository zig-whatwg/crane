//! Fetch on the event loop: `AsyncFetch` runs the fetch algorithm with its
//! network requests on the scheduler, and delivers its outcome from `pump`.
//!
//! `fetch()`, the method, used to run the whole algorithm - redirects
//! included - inside the call, blocked in `curl_easy_perform`. These pin the
//! event-loop version against the local test server: the outcome arrives from
//! `pump` and no pump waits for the network, redirects are followed across
//! turns, a fetch that needs no network is still delivered by `pump` rather
//! than from inside `start`, and a fetch whose client has gone away is ended
//! with nothing leaked (`std.testing.allocator`).

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const algorithms = fetch.algorithms;
const AsyncFetch = algorithms.AsyncFetch;
const async_fetch = algorithms.async_fetch;
const AgentFetches = algorithms.AgentFetches;
const InternalRequest = fetch.internal.InternalRequest;
const TestServer = @import("test_server.zig").TestServer;

/// A client that records what it heard.
const Recorder = struct {
    alive: bool = true,
    done_calls: usize = 0,
    gone_calls: usize = 0,
    failed: bool = false,
    network_error: bool = false,
    status: u16 = 0,
    url_count: usize = 0,
    final_url: [256]u8 = undefined,
    final_url_len: usize = 0,

    fn client(self: *Recorder) AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = isAlive, .gone = gone };
    }

    fn done(context: *anyopaque, result: algorithms.FetchError!algorithms.FetchResult) void {
        const self: *Recorder = @ptrCast(@alignCast(context));
        self.done_calls += 1;
        var r = result catch {
            self.failed = true;
            return;
        };
        defer r.deinit();
        self.network_error = r.response.response_type == .@"error";
        self.status = r.response.status;
        self.url_count = r.response.url_list.items.len;
        if (self.url_count > 0) {
            const last = r.response.url_list.items[self.url_count - 1];
            const n = @min(last.len, self.final_url.len);
            @memcpy(self.final_url[0..n], last[0..n]);
            self.final_url_len = n;
        }
    }

    fn isAlive(context: *anyopaque) bool {
        const self: *Recorder = @ptrCast(@alignCast(context));
        return self.alive;
    }

    fn gone(context: *anyopaque) void {
        const self: *Recorder = @ptrCast(@alignCast(context));
        self.gone_calls += 1;
    }

    fn finalUrl(self: *const Recorder) []const u8 {
        return self.final_url[0..self.final_url_len];
    }
};

/// Turn the event loop's network step until `recorder` hears, or `limit_ms`
/// passes. Returns the longest single turn.
fn turnUntilDone(fetches: *AgentFetches, recorder: *const Recorder, limit_ms: i64) i64 {
    const deadline = clock.monotonicMillis() + limit_ms;
    var longest: i64 = 0;
    while (recorder.done_calls == 0 and recorder.gone_calls == 0 and clock.monotonicMillis() < deadline) {
        const before = clock.monotonicMillis();
        _ = fetches.pump();
        longest = @max(longest, clock.monotonicMillis() - before);
        clock.sleep(std.time.ns_per_ms);
    }
    return longest;
}

fn requestFor(server: *TestServer, path: []const u8) !*InternalRequest {
    var base_buf: [128]u8 = undefined;
    var url_buf: [256]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buf, "{s}{s}", .{ server.getBaseUrl(&base_buf), path });
    return InternalRequest.init(testing.allocator, url);
}

test "a fetch completes from the event loop's network step, which never waits for it" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var recorder: Recorder = .{};
    const started_at = clock.monotonicMillis();
    _ = try AsyncFetch.start(testing.allocator, try requestFor(server, "/delay/1"), .{}, &fetches, recorder.client());
    try testing.expectEqual(@as(usize, 1), fetches.inFlight());

    const longest = turnUntilDone(&fetches, &recorder, 5_000);

    try testing.expectEqual(@as(usize, 1), recorder.done_calls);
    try testing.expect(!recorder.failed);
    try testing.expectEqual(@as(u16, 200), recorder.status);
    try testing.expect(clock.monotonicMillis() - started_at >= 900);
    try testing.expect(longest < 250);
    try testing.expectEqual(@as(usize, 0), fetches.inFlight());
}

test "a redirect is followed on a later turn, and the response reports both hops" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var recorder: Recorder = .{};
    _ = try AsyncFetch.start(testing.allocator, try requestFor(server, "/redirect-abs"), .{}, &fetches, recorder.client());
    _ = turnUntilDone(&fetches, &recorder, 5_000);

    try testing.expectEqual(@as(usize, 1), recorder.done_calls);
    try testing.expectEqual(@as(u16, 200), recorder.status);
    try testing.expectEqual(@as(usize, 2), recorder.url_count);
    try testing.expect(std.mem.endsWith(u8, recorder.finalUrl(), "/get"));
}

test "a fetch that needs no network is still delivered by the network step, not by start" {
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var recorder: Recorder = .{};
    const request = try InternalRequest.init(testing.allocator, "data:text/plain,hello");
    _ = try AsyncFetch.start(testing.allocator, request, .{}, &fetches, recorder.client());
    // The client's code runs at the top of an event loop step, never inside
    // the call that started the fetch.
    try testing.expectEqual(@as(usize, 0), recorder.done_calls);

    _ = fetches.pump();
    try testing.expectEqual(@as(usize, 1), recorder.done_calls);
    try testing.expectEqual(@as(u16, 200), recorder.status);
}

test "a refused connection ends the fetch with a network error" {
    var refused = try RefusedPort.open();
    defer refused.close();
    try refusedConnectionEndsWithNetworkError(refused.port);
}

test "a refused connection is refused even when another server listens on the port the test once fixed (GH #509)" {
    // Another process's server on 59999: inside the ephemeral range on both
    // OSes (Linux 32768-60999, macOS 49152-65535), so any test's listener
    // or client of a parallel process may hold it.
    var squatter: Squatter = undefined;
    squatter.start(59999) catch return error.SkipZigTest;
    defer squatter.stop();
    var refused = try RefusedPort.open();
    defer refused.close();
    try refusedConnectionEndsWithNetworkError(refused.port);
}

fn refusedConnectionEndsWithNetworkError(port: u16) !void {
    try network.globalInit();
    defer network.globalCleanup();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    // Nothing listens there, and it is not one of Fetch's bad ports, so the
    // request does reach the network.
    var recorder: Recorder = .{};
    var url_buf: [64]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buf, "http://127.0.0.1:{d}/refused", .{port});
    const request = try InternalRequest.init(testing.allocator, url);
    _ = try AsyncFetch.start(testing.allocator, request, .{}, &fetches, recorder.client());
    _ = turnUntilDone(&fetches, &recorder, 5_000);

    try testing.expectEqual(@as(usize, 1), recorder.done_calls);
    try testing.expect(!recorder.failed);
    try testing.expect(recorder.network_error);
}

/// A loopback port nothing listens on when the request is made (GH #509):
/// the first one from 20000 up that this test can bind - so no socket was
/// bound to it a moment before - closed again before the request. It lies
/// below every ephemeral range (Linux hands out 32768-60999, macOS
/// 49152-65535), so no other process's port-0 listener and no connection's
/// own source port can land on it; the fixed 59999 the test used lies inside
/// both, where any parallel process's listener or client may hold it. Not
/// held while the request is made: on macOS a SYN to a port whose socket is
/// bound but not listening is dropped, not refused. tests/fetch/
/// network_integration_test.zig refusingPort, and its lesson,
/// testing-a-refused-port-is-one-you-just-closed-below-the-ephemeral-range.md.
const RefusedPort = struct {
    port: u16,

    fn open() !RefusedPort {
        var port: u16 = 20000;
        while (port < 30000) : (port += 1) {
            const address: std.Io.net.IpAddress = .{ .ip4 = std.Io.net.Ip4Address.loopback(port) };
            const socket = address.bind(testing.io, .{ .mode = .stream, .protocol = .tcp }) catch |err| switch (err) {
                error.AddressInUse => continue,
                else => return err,
            };
            socket.close(testing.io);
            return .{ .port = port };
        }
        return error.NoFreeLoopbackPort;
    }

    fn close(self: *RefusedPort) void {
        _ = self;
    }
};

/// A server of another process's on a fixed port, answering every request
/// 200 "ok". Bound with SO_REUSEADDR alone, so a re-run binds the port
/// through the last run's TIME_WAITs; never SO_REUSEPORT (what
/// std.Io.net's `reuse_address` also sets): with it a parallel process's
/// squatter shares the port, and the kernel may hand this one's wake-up
/// connection to the other's accept - its stop then waits forever (a stress
/// of six launchers at once timed out 5 runs in 600 on Linux, 37 on macOS).
const Squatter = struct {
    fd: std.c.fd_t,
    port: u16,
    thread: std.Thread,
    stopping: std.atomic.Value(bool) = .init(false),

    fn start(self: *Squatter, port: u16) !void {
        const fd = std.c.socket(std.c.AF.INET, std.c.SOCK.STREAM, 0);
        if (fd < 0) return error.SocketFailed;
        errdefer _ = std.c.close(fd);
        const one: c_int = 1;
        if (std.c.setsockopt(fd, std.c.SOL.SOCKET, std.c.SO.REUSEADDR, &one, @sizeOf(c_int)) != 0) return error.SetsockoptFailed;
        var address = loopback(port);
        if (std.c.bind(fd, @ptrCast(&address), @sizeOf(std.c.sockaddr.in)) != 0) return error.AddressInUse;
        if (std.c.listen(fd, 16) != 0) return error.ListenFailed;
        self.* = .{ .fd = fd, .port = port, .thread = undefined };
        self.thread = try std.Thread.spawn(.{}, serve, .{self});
    }

    fn loopback(port: u16) std.c.sockaddr.in {
        return .{ .port = std.mem.nativeToBig(u16, port), .addr = std.mem.nativeToBig(u32, 0x7f000001) };
    }

    fn serve(self: *Squatter) void {
        while (true) {
            const connection = std.c.accept(self.fd, null, null);
            if (connection < 0) {
                if (self.stopping.load(.acquire)) return;
                continue;
            }
            defer _ = std.c.close(connection);
            if (self.stopping.load(.acquire)) return;
            var buf: [4096]u8 = undefined;
            var len: usize = 0;
            while (len < buf.len and std.mem.indexOf(u8, buf[0..len], "\r\n\r\n") == null) {
                const n = std.c.read(connection, buf[len..].ptr, buf.len - len);
                if (n <= 0) break;
                len += @intCast(n);
            }
            const answer = "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok";
            _ = std.c.write(connection, answer.ptr, answer.len);
        }
    }

    /// Wake the accept with a connection of its own - the port is this
    /// squatter's alone, so it lands there - join, close.
    fn stop(self: *Squatter) void {
        self.stopping.store(true, .release);
        // As LoopbackListener.stop: a host short of ephemeral ports frees
        // them as their TIME_WAITs end, so that is retried.
        var address = loopback(self.port);
        var attempt: u32 = 0;
        const wake: std.c.fd_t = while (true) : (attempt += 1) {
            const fd = std.c.socket(std.c.AF.INET, std.c.SOCK.STREAM, 0);
            if (fd >= 0 and std.c.connect(fd, @ptrCast(&address), @sizeOf(std.c.sockaddr.in)) == 0) break fd;
            if (fd >= 0) _ = std.c.close(fd);
            if (attempt >= 6000) std.debug.panic("Squatter.stop: cannot wake the accept thread", .{});
            std.Io.sleep(std.testing.io, .fromMilliseconds(10), .awake) catch {};
        };
        self.thread.join();
        _ = std.c.close(wake);
        _ = std.c.close(self.fd);
    }
};

test "a fetch whose client is gone is ended, its transfer with it, and the client told" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var recorder: Recorder = .{};
    _ = try AsyncFetch.start(testing.allocator, try requestFor(server, "/delay/1"), .{}, &fetches, recorder.client());
    _ = fetches.pump();
    try testing.expectEqual(@as(usize, 1), fetches.scheduler.inFlight());

    // The page went away.
    recorder.alive = false;
    _ = fetches.pump();

    try testing.expectEqual(@as(usize, 1), recorder.gone_calls);
    try testing.expectEqual(@as(usize, 0), recorder.done_calls);
    try testing.expectEqual(@as(usize, 0), fetches.scheduler.inFlight());
    try testing.expectEqual(@as(usize, 0), fetches.inFlight());
}

test "terminate ends a fetch with no word to its client" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var recorder: Recorder = .{};
    const f = try AsyncFetch.start(testing.allocator, try requestFor(server, "/delay/1"), .{}, &fetches, recorder.client());
    _ = fetches.pump();
    f.terminate();

    const deadline = clock.monotonicMillis() + 1_500;
    while (clock.monotonicMillis() < deadline) {
        _ = fetches.pump();
        clock.sleep(5 * std.time.ns_per_ms);
    }
    try testing.expectEqual(@as(usize, 0), recorder.done_calls);
    try testing.expectEqual(@as(usize, 0), recorder.gone_calls);
    try testing.expectEqual(@as(usize, 0), fetches.scheduler.inFlight());
}

/// A client that keeps the response and reads its body through the pipe, as
/// a Response's stream does.
const StreamingReader = struct {
    response: ?*fetch.internal.InternalResponse = null,
    done_at_ms: i64 = 0,
    notified: usize = 0,
    bytes: std.ArrayListUnmanaged(u8) = .empty,
    body_state_at_done: fetch.internal.body_pipe.State = .open,
    finished: bool = false,
    gone_calls: usize = 0,

    fn client(self: *StreamingReader) AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = alive, .gone = gone, .finished = onFinished };
    }

    fn done(context: *anyopaque, result: algorithms.FetchError!algorithms.FetchResult) void {
        const self: *StreamingReader = @ptrCast(@alignCast(context));
        var r = result catch return;
        r.timing_info.deinit();
        self.done_at_ms = clock.monotonicMillis();
        self.response = r.response;
        if (r.response.body) |body| {
            if (body.pipe) |pipe| {
                self.body_state_at_done = pipe.state;
                pipe.consumer = .{ .context = self, .notify = notify };
            }
        }
    }

    fn notify(context: *anyopaque) void {
        const self: *StreamingReader = @ptrCast(@alignCast(context));
        self.notified += 1;
        const pipe = self.response.?.body.?.pipe.?;
        const taken = pipe.take() catch return;
        defer testing.allocator.free(taken);
        self.bytes.appendSlice(testing.allocator, taken) catch {};
    }

    fn alive(_: *anyopaque) bool {
        return true;
    }
    fn gone(context: *anyopaque) void {
        const self: *StreamingReader = @ptrCast(@alignCast(context));
        self.gone_calls += 1;
    }
    fn onFinished(context: *anyopaque) void {
        const self: *StreamingReader = @ptrCast(@alignCast(context));
        self.finished = true;
    }

    fn deinit(self: *StreamingReader) void {
        if (self.response) |r| r.deinit();
        self.bytes.deinit(testing.allocator);
    }
};

fn turnUntil(fetches: *AgentFetches, limit_ms: i64, done: *const fn (*anyopaque) bool, ctx: *anyopaque) void {
    const deadline = clock.monotonicMillis() + limit_ms;
    while (!done(ctx) and clock.monotonicMillis() < deadline) {
        _ = fetches.pump();
        clock.sleep(std.time.ns_per_ms);
    }
}

test "a response is handed on at its headers, and its body arrives through its pipe" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var reader: StreamingReader = .{};
    defer reader.deinit();
    const started = clock.monotonicMillis();
    _ = try AsyncFetch.startStreaming(testing.allocator, try requestFor(server, "/trickle/10"), .{}, &fetches, reader.client());

    const Until = struct {
        fn finished(ctx: *anyopaque) bool {
            const r: *StreamingReader = @ptrCast(@alignCast(ctx));
            return r.finished;
        }
    };
    turnUntil(&fetches, 5_000, Until.finished, &reader);

    const response = reader.response orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(u16, 200), response.status);
    // Ten 100ms chunks: the response came with the first of them, not after
    // the last.
    try testing.expect(reader.done_at_ms - started < 500);
    try testing.expectEqual(fetch.internal.body_pipe.State.open, reader.body_state_at_done);
    try testing.expectEqual(@as(usize, 60), reader.bytes.items.len);
    try testing.expect(reader.notified >= 3);
    try testing.expectEqual(fetch.internal.body_pipe.State.closed, response.body.?.pipe.?.state);
    try testing.expectEqual(@as(usize, 0), fetches.inFlight());
}

test "a body that fails after its headers fails its pipe" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var reader: StreamingReader = .{};
    defer reader.deinit();
    _ = try AsyncFetch.startStreaming(testing.allocator, try requestFor(server, "/bad-chunk"), .{}, &fetches, reader.client());
    const Until = struct {
        fn finished(ctx: *anyopaque) bool {
            const r: *StreamingReader = @ptrCast(@alignCast(ctx));
            return r.finished;
        }
    };
    turnUntil(&fetches, 5_000, Until.finished, &reader);

    const pipe = reader.response.?.body.?.pipe.?;
    try testing.expectEqual(fetch.internal.body_pipe.State.errored, pipe.state);
    try testing.expectEqualStrings("chunk\n", reader.bytes.items);
}

test "a response dropped while its body arrives stops the transfer" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var reader: StreamingReader = .{};
    defer reader.deinit();
    _ = try AsyncFetch.startStreaming(testing.allocator, try requestFor(server, "/trickle/20"), .{}, &fetches, reader.client());
    const Until = struct {
        fn responded(ctx: *anyopaque) bool {
            const r: *StreamingReader = @ptrCast(@alignCast(ctx));
            return r.response != null;
        }
    };
    turnUntil(&fetches, 5_000, Until.responded, &reader);
    try testing.expectEqual(@as(usize, 1), fetches.scheduler.inFlight());

    // The Response goes - its body with it.
    reader.response.?.deinit();
    reader.response = null;
    _ = fetches.pump();

    try testing.expectEqual(@as(usize, 0), fetches.scheduler.inFlight());
    try testing.expect(reader.finished);
    try testing.expectEqual(@as(usize, 0), fetches.inFlight());
}

test "start() collects: the response comes only with the whole body, as bytes" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var reader: StreamingReader = .{};
    defer reader.deinit();
    const started = clock.monotonicMillis();
    _ = try AsyncFetch.start(testing.allocator, try requestFor(server, "/trickle/5"), .{}, &fetches, reader.client());
    const Until = struct {
        fn finished(ctx: *anyopaque) bool {
            const r: *StreamingReader = @ptrCast(@alignCast(ctx));
            return r.finished;
        }
    };
    turnUntil(&fetches, 5_000, Until.finished, &reader);

    const body = reader.response.?.body.?;
    try testing.expect(body.pipe == null);
    try testing.expectEqualStrings("chunk\nchunk\nchunk\nchunk\nchunk\n", body.getBytes());
    try testing.expect(reader.done_at_ms - started >= 400);
}

test "terminating a fetch whose body is arriving fails the body" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var reader: StreamingReader = .{};
    defer reader.deinit();
    const f = try AsyncFetch.startStreaming(testing.allocator, try requestFor(server, "/trickle/20"), .{}, &fetches, reader.client());
    const Until = struct {
        fn responded(ctx: *anyopaque) bool {
            const r: *StreamingReader = @ptrCast(@alignCast(ctx));
            return r.response != null;
        }
    };
    turnUntil(&fetches, 5_000, Until.responded, &reader);

    f.terminateWith(.{ .kind = .aborted });

    const pipe = reader.response.?.body.?.pipe.?;
    try testing.expectEqual(fetch.internal.body_pipe.State.errored, pipe.state);
    try testing.expectEqual(fetch.internal.body_pipe.Failure.Kind.aborted, pipe.failure().kind);
    try testing.expectEqual(@as(usize, 0), fetches.scheduler.inFlight());
    try testing.expect(!reader.finished);
}

test "a response with a null body status has a null body, and its transfer stops" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var reader: StreamingReader = .{};
    defer reader.deinit();
    _ = try AsyncFetch.startStreaming(testing.allocator, try requestFor(server, "/status/204"), .{}, &fetches, reader.client());
    const Until = struct {
        fn finished(ctx: *anyopaque) bool {
            const r: *StreamingReader = @ptrCast(@alignCast(ctx));
            return r.finished;
        }
    };
    turnUntil(&fetches, 5_000, Until.finished, &reader);

    const response = reader.response orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(u16, 204), response.status);
    try testing.expect(response.body == null);
}

/// Takes the body's bytes only once `taking` is set - a reader that falls
/// behind.
const LazyReader = struct {
    response: ?*fetch.internal.InternalResponse = null,
    taking: bool = false,
    received: usize = 0,
    finished: bool = false,

    fn client(self: *LazyReader) AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = alive, .gone = gone, .finished = onFinished };
    }
    fn done(context: *anyopaque, result: algorithms.FetchError!algorithms.FetchResult) void {
        const self: *LazyReader = @ptrCast(@alignCast(context));
        var r = result catch return;
        r.timing_info.deinit();
        self.response = r.response;
        if (r.response.body) |body| if (body.pipe) |pipe| {
            pipe.consumer = .{ .context = self, .notify = notify };
        };
    }
    fn notify(context: *anyopaque) void {
        const self: *LazyReader = @ptrCast(@alignCast(context));
        if (self.taking) self.take();
    }
    fn take(self: *LazyReader) void {
        const pipe = self.response.?.body.?.pipe.?;
        const taken = pipe.take() catch return;
        defer testing.allocator.free(taken);
        self.received += taken.len;
    }
    fn bodyPipe(self: *LazyReader) ?*fetch.internal.BodyPipe {
        const r = self.response orelse return null;
        const body = r.body orelse return null;
        return body.pipe;
    }
    fn alive(_: *anyopaque) bool {
        return true;
    }
    fn gone(_: *anyopaque) void {}
    fn onFinished(context: *anyopaque) void {
        const self: *LazyReader = @ptrCast(@alignCast(context));
        self.finished = true;
    }
    fn deinit(self: *LazyReader) void {
        if (self.response) |r| r.deinit();
    }
};

test "a body nobody reads pauses its transfer at the high-water mark, and reading resumes it" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    // 8 MiB, sent as fast as the connection takes it.
    const size: usize = 8 * 1024 * 1024;
    var reader: LazyReader = .{};
    defer reader.deinit();
    _ = try AsyncFetch.startStreaming(testing.allocator, try requestFor(server, "/big/8192"), .{}, &fetches, reader.client());

    // Nobody takes anything: the transfer stops near the high-water mark.
    const deadline = clock.monotonicMillis() + 1_500;
    while (clock.monotonicMillis() < deadline) {
        _ = fetches.pump();
        clock.sleep(std.time.ns_per_ms);
    }
    const pipe = reader.bodyPipe() orelse return error.NoBody;
    try testing.expect(!reader.finished);
    try testing.expect(pipe.received >= fetch.internal.body_pipe.high_water_mark);
    // What curl had read before the pause took hold, and no more.
    try testing.expect(pipe.received <= fetch.internal.body_pipe.high_water_mark + 1024 * 1024);

    // Reading resumes it, to the end.
    reader.taking = true;
    reader.take();
    const Until = struct {
        fn finished(ctx: *anyopaque) bool {
            const r: *LazyReader = @ptrCast(@alignCast(ctx));
            return r.finished;
        }
    };
    turnUntil(&fetches, 20_000, Until.finished, &reader);
    try testing.expect(reader.finished);
    try testing.expectEqual(size, reader.received);
}
