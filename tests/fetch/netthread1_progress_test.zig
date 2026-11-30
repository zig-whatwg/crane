//! The network progresses while its agent runs no network step (lane
//! netthread1; queue items 64 and 86).
//!
//! Fetch runs "in parallel": a browser's network stack - Chromium's network
//! service thread (content/browser/network_service_instance_impl.cc,
//! GetNetworkServiceDedicatedThread), Gecko's socket thread
//! (nsSocketTransportService::Run), WebKit curl's curlThread
//! (CurlRequestScheduler::workerThread) - reads a response, gives its
//! connection back and sends the request waiting for it, whatever the
//! page's script is doing; and a response that arrives while the page's
//! event loop waits ends that wait.
//!
//! Neither test races a clock. The first asks the SERVER whether the request
//! waiting for a connection reached it; the second asks whether the network
//! woke the waiting loop. Each waits for its signal with a bound (10 s) no
//! loaded host comes near: the server answers in microseconds.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkScheduler = network.NetworkScheduler;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const LoopbackListener = @import("loopback_listener").LoopbackListener;

/// A loopback HTTP/1.1 server with a thread per connection (keep-alive):
/// `GET /hold` arrives (counted in `holds`) and is answered only once the
/// test calls `release`; `GET /mark` is counted in `marks` as it arrives and
/// answered at once. Its counts are what the tests read: the server's own
/// account of what reached it.
const HoldServer = struct {
    listener: LoopbackListener,
    accept_thread: ?std.Thread = null,
    holds: std.atomic.Value(u32) = .init(0),
    marks: std.atomic.Value(u32) = .init(0),
    released: std.atomic.Value(bool) = .init(false),
    /// Connection threads still running.
    live: std.atomic.Value(u32) = .init(0),

    fn start(self: *HoldServer) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.accept_thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
    }

    /// Answer every held request, now and from now on.
    fn release(self: *HoldServer) void {
        self.released.store(true, .release);
    }

    /// After the client closed its connections (its network context's end).
    fn stop(self: *HoldServer) void {
        self.release();
        self.listener.stop();
        if (self.accept_thread) |t| t.join();
        self.listener.close();
        // A connection the client still holds ends when it closes; bounded,
        // as a client's own wait would be.
        var waited: usize = 0;
        while (self.live.load(.acquire) != 0 and waited < 10_000) : (waited += 1) clock.sleep(std.time.ns_per_ms);
    }

    fn url(self: *HoldServer, buf: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn acceptLoop(self: *HoldServer) void {
        while (self.listener.accept()) |stream| {
            _ = self.live.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{}, serve, .{ self, stream }) catch {
                _ = self.live.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    fn serve(self: *HoldServer, stream: std.Io.net.Stream) void {
        const io = std.testing.io;
        defer _ = self.live.fetchSub(1, .acq_rel);
        defer stream.close(io);
        var in_buf: [4096]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var out_buf: [0]u8 = .{};
        var writer = stream.writer(io, &out_buf);
        while (true) {
            // One request head.
            const end = while (true) {
                const buffered = reader.interface.buffered();
                if (std.mem.indexOf(u8, buffered, "\r\n\r\n")) |at| break at + 4;
                reader.interface.fillMore() catch return;
            };
            const head = reader.interface.buffered()[0..end];
            const is_hold = std.mem.startsWith(u8, head, "GET /hold");
            const is_mark = std.mem.startsWith(u8, head, "GET /mark");
            reader.interface.toss(end);
            if (is_hold) {
                _ = self.holds.fetchAdd(1, .acq_rel);
                while (!self.released.load(.acquire)) clock.sleep(std.time.ns_per_ms / 2);
            } else if (is_mark) {
                _ = self.marks.fetchAdd(1, .acq_rel);
            }
            writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\n\r\nok") catch return;
            writer.interface.flush() catch return;
        }
    }
};

/// Wait until `counter` reaches `want`, at most `limit_ms`: the signal is the
/// server's count, the bound only a net.
fn waitFor(counter: *const std.atomic.Value(u32), want: u32, limit_ms: i64) bool {
    const deadline = clock.monotonicMillis() + limit_ms;
    while (counter.load(.acquire) < want) {
        if (clock.monotonicMillis() >= deadline) return false;
        clock.sleep(std.time.ns_per_ms / 2);
    }
    return true;
}

const Outcome = struct {
    calls: usize = 0,
    status: u16 = 0,
    err: ?NetworkError = null,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        var response = result catch |err| {
            self.err = err;
            return;
        };
        defer response.deinit();
        self.status = response.status;
    }
};

fn get(url: []const u8) NetworkRequest {
    return .{ .url = url, .method = "GET", .headers = &.{}, .body = null };
}

/// Deliver until every outcome has its answer (the event loop's network
/// step, turn after turn), at most `limit_ms`.
fn pumpUntilAll(scheduler: *NetworkScheduler, outcomes: []const Outcome, limit_ms: i64) void {
    const deadline = clock.monotonicMillis() + limit_ms;
    while (clock.monotonicMillis() < deadline) {
        var all = true;
        for (outcomes) |o| {
            if (o.calls == 0) all = false;
        }
        if (all) return;
        _ = scheduler.pump();
        clock.sleep(std.time.ns_per_ms);
    }
}

test "queue 64: a request waiting for one of its host's six connections is sent while its agent runs no network step" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var hold_buf: [64]u8 = undefined;
    var hold = get(try server.url(&hold_buf, "/hold"));
    hold.network = &context;
    var mark_buf: [64]u8 = undefined;
    var mark = get(try server.url(&mark_buf, "/mark"));
    mark.network = &context;

    // Six held by the server take the destination's six connections
    // (network_context.max_connections_per_host); the seventh waits for one.
    var outcomes: [7]Outcome = @splat(.{});
    for (outcomes[0..6]) |*o| _ = try scheduler.start(testing.allocator, &hold, Outcome.record, o);
    _ = try scheduler.start(testing.allocator, &mark, Outcome.record, &outcomes[6]);
    try testing.expect(waitFor(&server.holds, 6, 10_000));
    try testing.expectEqual(@as(u32, 0), server.marks.load(.acquire));

    // The server answers the six. From here this thread runs no network step
    // - as an agent busy with a long task - until the server says whether the
    // seventh request reached it: a network that advances only when its
    // agent pumps never reads the six answers, so no connection comes free.
    server.release();
    const sent_while_busy = waitFor(&server.marks, 1, 10_000);

    // Deliver everything the event loop's way, then judge.
    pumpUntilAll(&scheduler, &outcomes, 10_000);
    try testing.expect(sent_while_busy);
    for (outcomes) |o| {
        try testing.expectEqual(@as(usize, 1), o.calls);
        try testing.expectEqual(@as(?NetworkError, null), o.err);
        try testing.expectEqual(@as(u16, 200), o.status);
    }
}

/// A wake target that counts: what the agent's TaskSink is to the network
/// (TaskSink.wake from the network thread ends the loop's wait).
const WakeCount = struct {
    count: std.atomic.Value(u32) = .init(0),

    fn wake(context: *anyopaque) void {
        const self: *WakeCount = @ptrCast(@alignCast(context));
        _ = self.count.fetchAdd(1, .acq_rel);
    }

    fn wakeTarget(self: *WakeCount) NetworkScheduler.Wake {
        return .{ .context = self, .wake = wake };
    }
};

test "queue 86: a response that arrives while the agent waits wakes it, with no network step of the agent's" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var waker: WakeCount = .{};
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    scheduler.setWake(waker.wakeTarget());

    var hold_buf: [64]u8 = undefined;
    var hold = get(try server.url(&hold_buf, "/hold"));
    hold.network = &context;
    var outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &hold, Outcome.record, &outcome);
    try testing.expect(waitFor(&server.holds, 1, 10_000));
    const before = waker.count.load(.acquire);

    // The answer goes out; the agent waits, running no network step - as the
    // event loop waits in its TaskSink. Without a wake from the network it
    // learns of the answer only at its next turn: load.app's data waited out
    // the loop's 1 ms slice (queue 86).
    server.release();
    const woken = waitFor(&waker.count, before + 1, 10_000);

    pumpUntilAll(&scheduler, (&outcome)[0..1], 10_000);
    try testing.expect(woken);
    try testing.expectEqual(@as(usize, 1), outcome.calls);
    try testing.expectEqual(@as(u16, 200), outcome.status);
}
