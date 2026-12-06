//! The Browser's network thread's own contract (lane netthread1,
//! [ruling netthread1-1] conditions (b) and the seam): an idle thread does
//! not spin; a body its agent does not take stops at the bound, and goes on
//! when taken; a body crosses to its agent without a copy of its own; news
//! reaches the agent in the order it came; an agent that
//! ends with transfers in flight, and then its Browser's network, leave
//! nothing (std.testing.allocator). Every wait is for a state - a server's
//! count, a published exchange - with a 10 s net.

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

/// A loopback HTTP/1.1 server, a thread per connection (keep-alive):
/// - `/a`, `/b`: held until the test lets that one go (`go_a`, `go_b`);
/// - `/big`: `big_len` bytes, written as fast as the client reads, counted
///   in `written`;
/// - `/huge`: `huge_len` bytes, the same way;
/// - `/stepped`: `huge_len` bytes, the same way, but only as far as the test
///   allows (`allow`: `step_len` more at a time, waking the writer);
/// - anything else: "ok".
const Server = struct {
    listener: LoopbackListener,
    accept_thread: ?std.Thread = null,
    live: std.atomic.Value(u32) = .init(0),
    arrived: std.atomic.Value(u32) = .init(0),
    go_a: std.atomic.Value(bool) = .init(false),
    go_b: std.atomic.Value(bool) = .init(false),
    written: std.atomic.Value(u64) = .init(0),
    /// The steps of `/stepped` the test has allowed: a futex word, so the
    /// writer waits for the test's step, not a sleep of its own (a sleep's
    /// end is late at a low QoS, and every step waited for one).
    steps: std.atomic.Value(u32) = .init(0),
    stopping: std.atomic.Value(bool) = .init(false),

    const big_len: u64 = 8 * 1024 * 1024;
    const huge_len: u64 = 32 * 1024 * 1024;
    const step_len: u64 = 256 * 1024;

    /// Let `/stepped` write `step_len` more bytes.
    fn allow(self: *Server) void {
        _ = self.steps.fetchAdd(1, .release);
        std.testing.io.futexWake(u32, &self.steps.raw, std.math.maxInt(u32));
    }

    /// Wait until `/stepped` may write up to `end`, or the server stops.
    fn waitForStep(self: *Server, end: u64) bool {
        while (true) {
            if (self.stopping.load(.acquire)) return false;
            const steps = self.steps.load(.acquire);
            if (end <= @as(u64, steps) * step_len) return true;
            // A spurious or missed wake is caught by the bound: the stop is
            // seen within 50 ms.
            std.testing.io.futexWaitTimeout(u32, &self.steps.raw, steps, .{ .duration = .{
                .raw = .fromNanoseconds(50 * std.time.ns_per_ms),
                .clock = .awake,
            } }) catch {};
        }
    }

    fn start(self: *Server) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.accept_thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
    }

    fn stop(self: *Server) void {
        self.stopping.store(true, .release);
        self.go_a.store(true, .release);
        self.go_b.store(true, .release);
        std.testing.io.futexWake(u32, &self.steps.raw, std.math.maxInt(u32));
        self.listener.stop();
        if (self.accept_thread) |t| t.join();
        self.listener.close();
        var waited: usize = 0;
        while (self.live.load(.acquire) != 0 and waited < 20_000) : (waited += 1) clock.sleep(std.time.ns_per_ms / 2);
    }

    fn url(self: *Server, buf: []u8, path: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://127.0.0.1:{d}{s}", .{ self.listener.port(), path });
    }

    fn acceptLoop(self: *Server) void {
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

    fn serve(self: *Server, stream: std.Io.net.Stream) void {
        const io = std.testing.io;
        defer _ = self.live.fetchSub(1, .acq_rel);
        defer stream.close(io);
        var in_buf: [4096]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var out_buf: [0]u8 = .{};
        var writer = stream.writer(io, &out_buf);
        while (true) {
            const end = while (true) {
                const buffered = reader.interface.buffered();
                if (std.mem.indexOf(u8, buffered, "\r\n\r\n")) |at| break at + 4;
                reader.interface.fillMore() catch return;
            };
            const head = reader.interface.buffered()[0..end];
            const path_end = std.mem.indexOfScalarPos(u8, head, 4, ' ') orelse return;
            const path = head[4..path_end];
            const is_a = std.mem.eql(u8, path, "/a");
            const is_b = std.mem.eql(u8, path, "/b");
            const is_big = std.mem.eql(u8, path, "/big");
            const is_huge = std.mem.eql(u8, path, "/huge");
            const is_stepped = std.mem.eql(u8, path, "/stepped");
            reader.interface.toss(end);
            _ = self.arrived.fetchAdd(1, .acq_rel);
            if (is_a) while (!self.go_a.load(.acquire)) clock.sleep(std.time.ns_per_ms / 2);
            if (is_b) while (!self.go_b.load(.acquire)) clock.sleep(std.time.ns_per_ms / 2);
            if (is_big or is_huge or is_stepped) {
                const len = if (is_big) big_len else huge_len;
                var head_buf: [128]u8 = undefined;
                const h = std.fmt.bufPrint(&head_buf, "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {d}\r\n\r\n", .{len}) catch return;
                writer.interface.writeAll(h) catch return;
                var piece: [64 * 1024]u8 = undefined;
                @memset(&piece, 'b');
                var left = len;
                while (left > 0) {
                    if (self.stopping.load(.acquire)) return;
                    const n: usize = @intCast(@min(left, piece.len));
                    if (is_stepped and !self.waitForStep(self.written.load(.acquire) + n)) return;
                    writer.interface.writeAll(piece[0..n]) catch return;
                    writer.interface.flush() catch return;
                    _ = self.written.fetchAdd(n, .acq_rel);
                    left -= n;
                }
                continue;
            }
            const body = if (is_a) "a" else if (is_b) "b" else "ok";
            var buf: [128]u8 = undefined;
            const response = std.fmt.bufPrint(&buf, "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: {d}\r\n\r\n{s}", .{ body.len, body }) catch return;
            writer.interface.writeAll(response) catch return;
            writer.interface.flush() catch return;
        }
    }
};

fn get(url: []const u8) NetworkRequest {
    return .{ .url = url, .method = "GET", .headers = &.{}, .body = null };
}

/// Wait for `reached(context)`, at most 10 s: a state, the bound a net.
fn waitFor(context: anytype, comptime reached: fn (@TypeOf(context)) bool) bool {
    const deadline = clock.monotonicMillis() + 10_000;
    while (!reached(context)) {
        if (clock.monotonicMillis() >= deadline) return false;
        clock.sleep(std.time.ns_per_ms / 2);
    }
    return true;
}

const Order = struct {
    seen: [4]u8 = @splat(0),
    n: usize = 0,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Order = @ptrCast(@alignCast(context.?));
        var response = result catch return;
        defer response.deinit();
        if (self.n < self.seen.len) {
            self.seen[self.n] = if (response.body) |b| (if (b.len > 0) b[0] else '?') else '?';
            self.n += 1;
        }
    }
};

test "news reaches the agent in the order it came: the answer that came first is delivered first" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var a_buf: [64]u8 = undefined;
    var a = get(try server.url(&a_buf, "/a"));
    a.network = &context;
    var b_buf: [64]u8 = undefined;
    var b = get(try server.url(&b_buf, "/b"));
    b.network = &context;
    var order: Order = .{};
    _ = try scheduler.start(testing.allocator, &a, Order.record, &order);
    _ = try scheduler.start(testing.allocator, &b, Order.record, &order);
    try testing.expect(waitFor(&server, struct {
        fn f(s: *Server) bool {
            return s.arrived.load(.acquire) == 2;
        }
    }.f));
    // B is answered first, and its end published, before A is answered.
    server.go_b.store(true, .release);
    try testing.expect(waitFor(&scheduler, struct {
        fn f(s: *NetworkScheduler) bool {
            return s.port.?.hasNews();
        }
    }.f));
    server.go_a.store(true, .release);
    // Both published: A's end lists it behind B.
    try testing.expect(waitFor(&scheduler, struct {
        fn f(s: *NetworkScheduler) bool {
            const port = s.port.?;
            std.Io.Threaded.mutexLockUncancelable(&port.mutex);
            defer std.Io.Threaded.mutexUnlock(&port.mutex);
            return port.ready.items.len == 2;
        }
    }.f));
    _ = scheduler.pump();
    try testing.expectEqual(@as(usize, 2), order.n);
    try testing.expectEqualSlices(u8, "ba", order.seen[0..2]);
}

const Collect = struct {
    bytes: u64 = 0,
    ended: bool = false,
    err: ?NetworkError = null,

    fn head(context: ?*anyopaque, response: NetworkResponse) void {
        _ = context;
        var r = response;
        r.deinit();
    }
    fn data(context: ?*anyopaque, bytes: []const u8) void {
        const self: *Collect = @ptrCast(@alignCast(context.?));
        self.bytes += bytes.len;
    }
    fn end(context: ?*anyopaque, result: NetworkError!void) void {
        const self: *Collect = @ptrCast(@alignCast(context.?));
        self.ended = true;
        result catch |err| {
            self.err = err;
        };
    }
    fn client(self: *Collect) network.scheduler.StreamClient {
        return .{ .context = self, .head = head, .data = data, .end = end };
    }
};

test "a body its agent does not take stops at the bound, and goes on when the agent takes it" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    // A body far past what the bound and the two sockets' buffers can hold
    // together (macOS lets a loopback connection's buffers grow to several
    // MiB each): what the server has written then shows the bound holding.
    var huge_buf: [64]u8 = undefined;
    var huge = get(try server.url(&huge_buf, "/huge"));
    huge.network = &context;
    var collect: Collect = .{};
    const job = try scheduler.startStreaming(testing.allocator, &huge, collect.client());
    // The agent takes nothing: the thread stops reading at the bound.
    try testing.expect(waitFor(job.exchange, struct {
        fn f(ex: *network.scheduler.Exchange) bool {
            std.Io.Threaded.mutexLockUncancelable(&ex.mutex);
            defer std.Io.Threaded.mutexUnlock(&ex.mutex);
            return ex.buffer_full;
        }
    }.f));
    {
        std.Io.Threaded.mutexLockUncancelable(&job.exchange.mutex);
        defer std.Io.Threaded.mutexUnlock(&job.exchange.mutex);
        // One write of curl's past the bound at most.
        try testing.expect(job.exchange.body_len >= network.scheduler.max_buffered);
        try testing.expect(job.exchange.body_len < network.scheduler.max_buffered + 1024 * 1024);
    }
    // Less than the whole body has left the server: TCP holds the rest.
    try testing.expect(server.written.load(.acquire) < Server.huge_len);
    // Taking it lets the thread go on, to the end.
    const deadline = clock.monotonicMillis() + 60_000;
    while (!collect.ended and clock.monotonicMillis() < deadline) {
        _ = scheduler.pump();
        scheduler.waitForSockets(5);
    }
    try testing.expect(collect.ended);
    try testing.expectEqual(@as(?NetworkError, null), collect.err);
    try testing.expectEqual(Server.huge_len, collect.bytes);
}

/// An allocator that counts what goes through it, from any thread: the
/// blocks made, and the bytes asked for (a growth counts its new bytes).
const Counting = struct {
    parent: std.mem.Allocator,
    blocks: std.atomic.Value(u64) = .init(0),
    bytes: std.atomic.Value(u64) = .init(0),

    fn allocator(self: *Counting) std.mem.Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    const vtable: std.mem.Allocator.VTable = .{ .alloc = alloc, .resize = resize, .remap = remap, .free = free };

    fn alloc(context: *anyopaque, len: usize, alignment: std.mem.Alignment, ret: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(context));
        const made = self.parent.vtable.alloc(self.parent.ptr, len, alignment, ret) orelse return null;
        _ = self.blocks.fetchAdd(1, .monotonic);
        _ = self.bytes.fetchAdd(len, .monotonic);
        return made;
    }
    fn resize(context: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) bool {
        const self: *Counting = @ptrCast(@alignCast(context));
        if (!self.parent.vtable.resize(self.parent.ptr, memory, alignment, new_len, ret)) return false;
        if (new_len > memory.len) _ = self.bytes.fetchAdd(new_len - memory.len, .monotonic);
        return true;
    }
    fn remap(context: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret: usize) ?[*]u8 {
        const self: *Counting = @ptrCast(@alignCast(context));
        const moved = self.parent.vtable.remap(self.parent.ptr, memory, alignment, new_len, ret) orelse return null;
        if (new_len > memory.len) _ = self.bytes.fetchAdd(new_len - memory.len, .monotonic);
        return moved;
    }
    fn free(context: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret: usize) void {
        const self: *Counting = @ptrCast(@alignCast(context));
        self.parent.vtable.free(self.parent.ptr, memory, alignment, ret);
    }
};

test "a streamed body crosses from the network thread to its agent without a copy of its own: the agent allocates nothing per piece, and the thread's buffers go round" {
    // A browser's body crosses from its network stack to its page through a
    // fixed buffer both sides share (Chromium's mojo data pipe: the network
    // service writes into it, the renderer reads from it). Here the buffer
    // curl's writes fill is handed to the agent whole, the agent's client
    // copies what it is handed (as it would from curl directly), and the
    // emptied buffer goes back to the thread to be filled again: a long
    // body costs no allocation per piece on the agent's side, and the
    // thread's buffers stay a few, however long the body.
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var thread_side: Counting = .{ .parent = testing.allocator };
    var context = network.NetworkContext.init(thread_side.allocator());
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    var agent_side: Counting = .{ .parent = testing.allocator };

    var stepped_buf: [64]u8 = undefined;
    var stepped = get(try server.url(&stepped_buf, "/stepped"));
    stepped.network = &context;
    var collect: Collect = .{};
    _ = try scheduler.startStreaming(agent_side.allocator(), &stepped, collect.client());
    // The job is made; from here on the agent's allocator sees nothing more.
    const agent_blocks = agent_side.blocks.load(.acquire);
    const thread_bytes = thread_side.bytes.load(.acquire);
    // The server, the thread and the agent in step: the server writes its
    // next 256 KiB only once the agent has been handed everything before it,
    // by a pump that has returned, so the emptied buffers are back with the
    // thread (`Exchange.recycle`) and the thread is never more than one step
    // ahead of them. What it allocates is then the few buffers one step
    // needs, however the host schedules the three threads: a timeline copy
    // allocated 1.2-2.1 MiB in each of 60 runs, under the starvation load
    // below and at utility QoS beside 4 busy loops (64 KiB steps allocated
    // 233 KiB every run, but took up to 93 s there: 512 steps). Running free
    // the count was the scheduler's: 4-19 MiB for this body under 2 cold
    // builds, 2 writers and 4 busy loops, and 18 MiB on an idle host with
    // the agent held 5 ms after each pump, in buffers grown inside one
    // perform and freed past the spare cap (lane flakes10, queue 232) -
    // churn the network thread really has when its agent is held up,
    // queue 258. Starvation load: the launcher at background QoS beside 8
    // busy loops, 2 cold builds and 2 writers.
    const deadline = clock.monotonicMillis() + 60_000;
    while (!collect.ended and clock.monotonicMillis() < deadline) {
        const allowed = @as(u64, server.steps.load(.acquire)) * Server.step_len;
        if (collect.bytes == allowed and allowed < Server.huge_len) server.allow();
        _ = scheduler.pump();
        scheduler.waitForSockets(5);
    }
    try testing.expect(collect.ended);
    try testing.expectEqual(@as(?NetworkError, null), collect.err);
    try testing.expectEqual(Server.huge_len, collect.bytes);
    // No copy made for the agent: each piece is a slice of a buffer the
    // thread filled.
    try testing.expectEqual(agent_blocks, agent_side.blocks.load(.acquire));
    // The thread's buffers go round: all the bytes it allocated for this
    // transfer are a fraction of the body (a copy of the body into buffers
    // of the exchange's own would be the whole body, and more).
    const allocated = thread_side.bytes.load(.acquire) - thread_bytes;
    try testing.expect(allocated < Server.huge_len / 2);
}

const Done = struct {
    calls: usize = 0,
    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Done = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        var response = result catch return;
        response.deinit();
    }
};

test "an idle network thread does not spin: no turn while nothing is in flight" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var ok_buf: [64]u8 = undefined;
    var ok = get(try server.url(&ok_buf, "/ok"));
    ok.network = &context;
    var done: Done = .{};
    _ = try scheduler.start(testing.allocator, &ok, Done.record, &done);
    const deadline = clock.monotonicMillis() + 10_000;
    while (done.calls == 0 and clock.monotonicMillis() < deadline) {
        _ = scheduler.pump();
        scheduler.waitForSockets(5);
    }
    try testing.expectEqual(@as(usize, 1), done.calls);
    const thread = context.networkThread().?;
    // Settled: what the end set off (a turn for the last news) is over.
    var before = thread.turns.load(.acquire);
    var settled: usize = 0;
    while (settled < 100) : (settled += 1) {
        clock.sleep(std.time.ns_per_ms);
        const now = thread.turns.load(.acquire);
        if (now == before) break;
        before = now;
    }
    // Then half a second with nothing in flight: no turn at all - its wait
    // has no timeout of its own, and curl keeps no timer for an idle
    // connection.
    clock.sleep(500 * std.time.ns_per_ms);
    try testing.expectEqual(before, thread.turns.load(.acquire));
}

const Stream = struct {
    heads: std.atomic.Value(u32) = .init(0),
    fn head(context: ?*anyopaque, response: NetworkResponse) void {
        const self: *Stream = @ptrCast(@alignCast(context.?));
        var r = response;
        r.deinit();
        _ = self.heads.fetchAdd(1, .monotonic);
    }
    fn data(_: ?*anyopaque, _: []const u8) void {}
    fn end(_: ?*anyopaque, _: NetworkError!void) void {}
    fn client(self: *Stream) network.scheduler.StreamClient {
        return .{ .context = self, .head = head, .data = data, .end = end };
    }
};

test "an agent that ends with bodies arriving, then its Browser's network, leave nothing - at each named point" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();

    // Each round ends at one named point, reached for certain first:
    // 0 - bodies arriving, the agent having taken some;
    // 1 - bodies arriving, the agent having taken none (all published);
    // 2 - the thread stopped at the bound, the agent taking nothing.
    for (0..3) |point| {
        var context = network.NetworkContext.init(testing.allocator);
        var scheduler = NetworkScheduler.init(testing.allocator);
        var big_buf: [64]u8 = undefined;
        var big = get(try server.url(&big_buf, "/big"));
        big.network = &context;
        var streams: [3]Stream = @splat(.{});
        var jobs: [3]*NetworkScheduler.Job = undefined;
        for (&streams, &jobs) |*s, *j| j.* = try scheduler.startStreaming(testing.allocator, &big, s.client());
        switch (point) {
            0 => {
                const deadline = clock.monotonicMillis() + 10_000;
                while (streams[0].heads.load(.acquire) == 0 and clock.monotonicMillis() < deadline) {
                    _ = scheduler.pump();
                    scheduler.waitForSockets(5);
                }
                if (streams[0].heads.load(.acquire) == 0) {
                    std.debug.print("netthread1: point 0 (a head taken) was not reached\n", .{});
                    return error.PointNotReached;
                }
            },
            1 => if (!waitFor(&scheduler, struct {
                fn f(s: *NetworkScheduler) bool {
                    return s.port.?.hasNews();
                }
            }.f)) {
                std.debug.print("netthread1: point 1 (news published, untaken) was not reached\n", .{});
                return error.PointNotReached;
            },
            2 => if (!waitFor(jobs[0].exchange, struct {
                fn f(ex: *network.scheduler.Exchange) bool {
                    std.Io.Threaded.mutexLockUncancelable(&ex.mutex);
                    defer std.Io.Threaded.mutexUnlock(&ex.mutex);
                    return ex.buffer_full;
                }
            }.f)) {
                std.debug.print("netthread1: point 2 (the bound reached) was not reached\n", .{});
                return error.PointNotReached;
            },
            else => unreachable,
        }
        // The agent ends (its transfers cancelled, its port closed), then
        // its Browser's network (the thread stopped, what it drives dropped).
        scheduler.deinit();
        context.deinit();
    }
}
