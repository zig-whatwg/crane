//! A request for an HTTP cache key whose response another fetch is still
//! bringing waits for it, and is answered from it (GitHub #570, lane hc1,
//! [ruling hc1-1]): RFC 9111 4 lets a cache "collapse requests". Driven in
//! the fetch job by hand - each `.network` step answered by the test, each
//! body fed through a pipe - so every interleaving is chosen, not raced:
//! - the second request waits whether the first's response has not come
//!   yet, or is halfway through its body, and is served from it once it is
//!   stored: the network is asked once;
//! - the writer failing, or its response being one a waiter could not use
//!   without validation, sends the waiter to the network - never a hang;
//! - the waiter going leaves the writer as it was;
//! - the bounds (20 s in all, 5 s without a byte once the headers are in)
//!   run on the clock the driver passes in - here the test's own numbers;
//! - requests that revalidate whatever arrives, and drivers that cannot
//!   wait (the blocking fetch), never wait.
//!
//! Written to run red before the wait existed: a new member is reached
//! through `@hasDecl`/`@hasField`, so the red run fails on what happened
//! (the second request went to the network), not on a compile error.
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const FetchJob = fetch.algorithms.FetchJob;
const InternalRequest = fetch.internal.InternalRequest;
const NetworkContext = fetch.network.NetworkContext;
const NetworkResponse = fetch.network.NetworkResponse;
const PipeSource = fetch.internal.body_pipe.PipeSource;

const allocator = testing.allocator;

const Field = struct { []const u8, []const u8 };

fn head(status: u16, fields: []const Field) !NetworkResponse {
    const headers = try allocator.alloc(NetworkResponse.Header, fields.len);
    for (fields, 0..) |f, i| headers[i] = .{ .name = try allocator.dupe(u8, f[0]), .value = try allocator.dupe(u8, f[1]) };
    return .{
        .allocator = allocator,
        .status = status,
        .http_version = .http_1_1,
        .headers = headers,
        .body = null,
        .final_url = null,
        .total_time_ms = 0,
        .time_to_first_byte_ms = 0,
        .redirect_count = 0,
        .remote_ip = null,
        .remote_port = null,
    };
}

fn whole(status: u16, fields: []const Field, body: []const u8) !NetworkResponse {
    var r = try head(status, fields);
    r.body = try allocator.dupe(u8, body);
    return r;
}

/// A cache config with the wait's bounds (`in_flight_wait_ms`,
/// `in_flight_stall_ms`), which did not exist before the wait did.
fn bounds(wait_ms: u32, stall_ms: u32) NetworkContext.HttpCacheConfig {
    var config: NetworkContext.HttpCacheConfig = .{};
    if (comptime @hasField(NetworkContext.HttpCacheConfig, "in_flight_wait_ms")) {
        config.in_flight_wait_ms = wait_ms;
        config.in_flight_stall_ms = stall_ms;
    }
    return config;
}

const cacheable = [_]Field{ .{ "Cache-Control", "max-age=600" }, .{ "Content-Type", "text/plain" } };

const Fixture = struct {
    network: NetworkContext,

    fn init(config: NetworkContext.HttpCacheConfig) !Fixture {
        var network = NetworkContext.init(allocator);
        errdefer network.deinit();
        try network.configure(.{ .http_cache = config });
        return .{ .network = network };
    }

    fn deinit(self: *Fixture) void {
        self.network.deinit();
    }

    fn request(self: *Fixture, url: []const u8) !*InternalRequest {
        const r = try InternalRequest.init(allocator, url);
        errdefer r.deinit();
        try r.setOrigin("http://a.test");
        r.network = &self.network;
        r.network_partition_key = try allocator.dupe(u8, "http://a.test");
        return r;
    }

    fn entries(self: *Fixture) usize {
        return self.network.http_cache.?.entryCount();
    }
};

/// A job whose driver can wait for a response on its way, as AsyncFetch's
/// can.
fn waitingJob(r: *InternalRequest) !*FetchJob {
    const job = try FetchJob.create(allocator, r, false, .{});
    if (comptime @hasField(FetchJob, "can_wait_for_http_cache")) job.can_wait_for_http_cache = true;
    return job;
}

/// The step's name: `.http_cache` did not exist before the wait did.
fn tagOf(step: FetchJob.Step) []const u8 {
    return @tagName(step);
}

fn ready(job: *FetchJob, now_ms: i64) !bool {
    return if (comptime @hasDecl(FetchJob, "httpCacheReady")) job.httpCacheReady(now_ms) else error.TestExpectedTheWaitStep;
}

fn resumeCache(job: *FetchJob) !FetchJob.Step {
    return if (comptime @hasDecl(FetchJob, "resumeHttpCache")) job.resumeHttpCache() else error.TestExpectedTheWaitStep;
}

fn bodyOf(job: *FetchJob) ![]u8 {
    var result = job.takeResult();
    defer result.deinit();
    const b = result.response.body orelse return allocator.dupe(u8, "");
    return allocator.dupe(u8, b.getBytes());
}

fn expectBody(job: *FetchJob, want: []const u8) !void {
    const got = try bodyOf(job);
    defer allocator.free(got);
    try testing.expectEqualStrings(want, got);
}

/// A writer: a job whose request went out (its driver handed it to the
/// network, `observeRequestSent`), its response's headers then answered
/// with a body that arrives through `source`. The response handed over is
/// the writer's client's (`result`), reading its body as a page would.
const Writer = struct {
    request: *InternalRequest,
    job: *FetchJob,
    source: ?*PipeSource = null,
    result: ?fetch.algorithms.FetchResult = null,

    fn start(fx: *Fixture, url: []const u8) !Writer {
        const r = try fx.request(url);
        errdefer r.deinit();
        const job = try FetchJob.create(allocator, r, false, .{});
        errdefer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
        job.observeRequestSent();
        return .{ .request = r, .job = job };
    }

    /// The response's headers come; its body follows through `source`.
    fn headers(self: *Writer, fields: []const Field) !void {
        const source = try PipeSource.create(allocator);
        self.source = source;
        try testing.expectEqualStrings("done", tagOf(try self.job.resumeNetworkHead(try head(200, fields), try source.branch())));
        self.result = self.job.takeResult();
    }

    fn deinit(self: *Writer) void {
        // A body never ended fails, as a transfer cancelled at teardown.
        if (self.source) |s| if (s.state == .open) s.fail(.{ .kind = .aborted });
        if (self.result) |*r| r.deinit();
        self.job.destroy();
        self.request.deinit();
    }
};

test "hc1 in-flight: a request while the key's response is mid-body waits and is served from it - one network request" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/doc");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("hel");

    const r = try fx.request("http://a.test/doc");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    // HTTP-network-or-cache fetch step 26: the response is on its way - no
    // request of its own (before #570: `.network`).
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!try ready(job, 1_000));
    w.source.?.push("lo");
    try testing.expect(!try ready(job, 1_001));
    w.source.?.finish();
    try testing.expect(try ready(job, 1_002));
    try testing.expectEqualStrings("done", tagOf(try resumeCache(job)));
    try expectBody(job, "hello");
}

test "hc1 in-flight: a request while the key's request is out, before its headers, waits for them and the body" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/early");
    defer w.deinit();

    const r = try fx.request("http://a.test/early");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!try ready(job, 1_000));
    try w.headers(&cacheable);
    try testing.expect(!try ready(job, 1_001));
    w.source.?.push("early");
    w.source.?.finish();
    try testing.expect(try ready(job, 1_002));
    try testing.expectEqualStrings("done", tagOf(try resumeCache(job)));
    try expectBody(job, "early");
    try testing.expectEqual(@as(usize, 1), fx.entries());
}

test "hc1 in-flight: the writer failing mid-body sends the waiter to the network, which answers it" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/fails");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("par");

    const r = try fx.request("http://a.test/fails");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!try ready(job, 1_000));
    // The writer's client aborted: the transfer is cancelled, its body fails.
    w.source.?.fail(.{ .kind = .aborted });
    try testing.expect(try ready(job, 1_001));
    // Nothing was stored: the waiter asks the network itself.
    try testing.expectEqualStrings("network", tagOf(try resumeCache(job)));
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &cacheable, "own"))));
    try expectBody(job, "own");
}

test "hc1 in-flight: the writer's request ending before any response sends the waiter to the network" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    const wr = try fx.request("http://a.test/cut");
    defer wr.deinit();
    const writer = try FetchJob.create(allocator, wr, false, .{});
    try testing.expectEqualStrings("network", tagOf(try writer.start()));
    writer.observeRequestSent();

    const r = try fx.request("http://a.test/cut");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    // Terminated with its request out (its client went).
    writer.destroy();
    try testing.expect(try ready(job, 1_000));
    try testing.expectEqualStrings("network", tagOf(try resumeCache(job)));
}

test "hc1 in-flight: the waiter going leaves the writer untouched - it still stores, and the next request is a hit" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/kept");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("ke");
    {
        const r = try fx.request("http://a.test/kept");
        defer r.deinit();
        const job = try waitingJob(r);
        defer job.destroy();
        try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
        // Aborted while it waits: the job goes, its hold with it.
    }
    w.source.?.push("pt");
    w.source.?.finish();
    try testing.expectEqual(@as(usize, 1), fx.entries());
    const r = try fx.request("http://a.test/kept");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("done", tagOf(try job.start()));
    try expectBody(job, "kept");
}

test "hc1 in-flight: the wait ends after in_flight_wait_ms in all - the waiter asks the network and does not wait again" {
    var fx = try Fixture.init(bounds(100, 50));
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/slow");
    defer w.deinit();

    const r = try fx.request("http://a.test/slow");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    // Its headers never come: the stall bound is the body's, not theirs.
    try testing.expect(!try ready(job, 5_000));
    try testing.expect(!try ready(job, 5_099));
    try testing.expect(try ready(job, 5_100));
    try testing.expectEqualStrings("network", tagOf(try resumeCache(job)));
}

test "hc1 in-flight: once the headers are in, in_flight_stall_ms without a byte ends the wait; a byte restarts it" {
    var fx = try Fixture.init(bounds(10_000, 50));
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/stalls");
    defer w.deinit();
    try w.headers(&cacheable);

    const r = try fx.request("http://a.test/stalls");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!try ready(job, 1_000));
    try testing.expect(!try ready(job, 1_049));
    w.source.?.push("x");
    try testing.expect(!try ready(job, 1_060));
    try testing.expect(!try ready(job, 1_109));
    // A writer whose reader stopped reading pauses its transfer: no byte.
    try testing.expect(try ready(job, 1_110));
    try testing.expectEqualStrings("network", tagOf(try resumeCache(job)));
}

test "hc1 in-flight: a response a waiter could not use without validation, or not at all, ends the wait at its headers" {
    for ([_][]const u8{ "no-cache", "no-store", "max-age=0" }) |directive| {
        var fx = try Fixture.init(.{});
        defer fx.deinit();
        var w = try Writer.start(&fx, "http://a.test/validated");
        defer w.deinit();

        const r = try fx.request("http://a.test/validated");
        defer r.deinit();
        const job = try waitingJob(r);
        defer job.destroy();
        try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
        try testing.expect(!try ready(job, 1_000));
        try w.headers(&.{.{ "Cache-Control", directive }});
        // Its body is still arriving, but waiting for it saves nothing.
        try testing.expect(try ready(job, 1_001));
        try testing.expectEqualStrings("network", tagOf(try resumeCache(job)));
    }
}

test "hc1 in-flight: requests that revalidate whatever arrives, and drivers that cannot wait, ask the network at once" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/eager");
    defer w.deinit();
    try w.headers(&cacheable);
    {
        // Cache mode "no-cache".
        const r = try fx.request("http://a.test/eager");
        defer r.deinit();
        r.cache_mode = .no_cache;
        const job = try waitingJob(r);
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
    }
    {
        // A request max-age=0.
        const r = try fx.request("http://a.test/eager");
        defer r.deinit();
        try r.header_list.append("Cache-Control", "max-age=0");
        const job = try waitingJob(r);
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
    }
    {
        // The blocking driver (a synchronous XHR): its thread may be the
        // writer's own, so it never waits.
        const r = try fx.request("http://a.test/eager");
        defer r.deinit();
        const job = try FetchJob.create(allocator, r, false, .{});
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
    }
    {
        // Waits turned off (in_flight_wait_ms 0): WebKit's cache.
        var off = try Fixture.init(bounds(0, 0));
        defer off.deinit();
        var ow = try Writer.start(&off, "http://a.test/off");
        defer ow.deinit();
        const r = try off.request("http://a.test/off");
        defer r.deinit();
        const job = try waitingJob(r);
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
    }
}

test "hc1 in-flight: a stale stored response being revalidated is waited for, and the freshened one answers" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    {
        // Stored already stale (max-age=0 with a validator).
        const r = try fx.request("http://a.test/stale");
        defer r.deinit();
        const job = try FetchJob.create(allocator, r, false, .{});
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
        try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &.{ .{ "Cache-Control", "max-age=0" }, .{ "ETag", "\"v1\"" } }, "stale"))));
        try expectBody(job, "stale");
    }
    // A revalidation goes out...
    const wr = try fx.request("http://a.test/stale");
    defer wr.deinit();
    const writer = try FetchJob.create(allocator, wr, false, .{});
    defer writer.destroy();
    try testing.expectEqualStrings("network", tagOf(try writer.start()));
    writer.observeRequestSent();
    // ...and a request meanwhile waits for it rather than sending its own.
    const r = try fx.request("http://a.test/stale");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!try ready(job, 1_000));
    // A 304 freshens it for ten minutes.
    try testing.expectEqualStrings("done", tagOf(try writer.resumeNetwork(try head(304, &.{ .{ "Cache-Control", "max-age=600" }, .{ "ETag", "\"v1\"" } }))));
    try expectBody(writer, "stale");
    try testing.expect(try ready(job, 1_001));
    try testing.expectEqualStrings("done", tagOf(try resumeCache(job)));
    try expectBody(job, "stale");
}

/// The writer on one thread, the waiter on another, the cache between them
/// (TSan, verify -Dsanitize-thread): the waiter reads the record's settled
/// flag and then the stored response the writer published before it.
const Threads = struct {
    fx: *Fixture,
    /// Set by the waiter once it waits (the writer finishes the body then).
    waiting: std.atomic.Value(bool) = .init(false),
    failure: ?anyerror = null,
    body: [16]u8 = undefined,
    body_len: usize = 0,

    fn waiter(self: *Threads) void {
        self.wait() catch |err| {
            self.failure = err;
        };
        self.waiting.store(true, .release);
    }

    fn wait(self: *Threads) !void {
        const r = try self.fx.request("http://a.test/threads");
        defer r.deinit();
        const job = try waitingJob(r);
        defer job.destroy();
        try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
        self.waiting.store(true, .release);
        // The driver's clock is the test's: the bounds never run out here.
        var give_up = @import("give_up").Deadline.default();
        while (!try ready(job, 1_000)) {
            if (give_up.expired()) return error.TestGaveUp;
            std.Thread.yield() catch {};
        }
        try testing.expectEqualStrings("done", tagOf(try resumeCache(job)));
        const got = try bodyOf(job);
        defer allocator.free(got);
        @memcpy(self.body[0..got.len], got);
        self.body_len = got.len;
    }
};

test "hc1 in-flight: a waiter on another thread is served from the writer's body (one network request)" {
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/threads");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("thr");
    var side: Threads = .{ .fx = &fx };
    const thread = try std.Thread.spawn(.{}, Threads.waiter, .{&side});
    var give_up = @import("give_up").Deadline.default();
    while (!side.waiting.load(.acquire) and !give_up.expired()) std.Thread.yield() catch {};
    w.source.?.push("eads");
    w.source.?.finish();
    thread.join();
    if (side.failure) |err| return err;
    try testing.expectEqualStrings("threads", side.body[0..side.body_len]);
}

test "hc1 in-flight: a waiting fetch is asked once a turn while it waits, and not once it settled" {
    return if (comptime @hasDecl(fetch.cache.HttpCache, "beginWrite")) pollsStopOnceSettled() else error.TestExpectedInFlightRecords;
}

fn pollsStopOnceSettled() !void {
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    var fx = try Fixture.init(.{});
    defer fx.deinit();
    const store = fx.network.http_cache.?;
    // Another fetch's request for the key is out (its writer: the test).
    const record = store.beginWrite("http://a.test", "http://a.test/turns", true, 0xfeed).?;
    var fetches = fetch.algorithms.AgentFetches.init(allocator);
    defer fetches.deinit();
    var outcome: Outcome = .{};
    defer outcome.deinit();
    const r = try fx.request("http://a.test/turns");
    _ = try fetch.algorithms.AsyncFetch.start(allocator, r, .{}, &fetches, outcome.client());
    // Started: it asked once, as it began to wait.
    try testing.expectEqual(@as(u64, 1), fetches.http_cache_polls);
    for (0..5) |_| _ = fetches.pump();
    try testing.expectEqual(@as(u64, 6), fetches.http_cache_polls);
    try testing.expectEqual(@as(usize, 1), fetches.inFlight());
    try testing.expectEqual(@as(usize, 0), outcome.done_calls);
    // The response is stored, then the record settles.
    store.publish(try fetch.cache.StoredResponse.create(store.allocator, .{
        .partition = "http://a.test",
        .url = "http://a.test/turns",
        .credentialed = true,
        .status = 200,
        .headers = &.{.{ .name = "Cache-Control", .value = "max-age=600" }},
        .body = "turned",
        .request_time = fetch.cache.transaction.clockNow(),
        .response_time = fetch.cache.transaction.clockNow(),
    }));
    store.endWrite(record);
    _ = fetches.pump();
    try testing.expectEqual(@as(u64, 7), fetches.http_cache_polls);
    try testing.expectEqual(@as(usize, 1), outcome.done_calls);
    try testing.expectEqualStrings("turned", outcome.body[0..outcome.body_len]);
    // Over: no fetch is in flight (the loop no longer slices its waits for
    // one), and further turns ask nothing.
    for (0..5) |_| _ = fetches.pump();
    try testing.expectEqual(@as(usize, 0), fetches.inFlight());
    try testing.expectEqual(@as(u64, 7), fetches.http_cache_polls);
}

/// An AsyncFetch client that keeps the body it was handed.
const Outcome = struct {
    done_calls: usize = 0,
    body: [16]u8 = undefined,
    body_len: usize = 0,

    fn client(self: *Outcome) fetch.algorithms.AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = alive, .gone = gone };
    }

    fn done(context: *anyopaque, result: fetch.algorithms.FetchError!fetch.algorithms.FetchResult) void {
        const self: *Outcome = @ptrCast(@alignCast(context));
        self.done_calls += 1;
        var r = result catch return;
        defer r.deinit();
        const b = r.response.body orelse return;
        const bytes = b.getBytes();
        @memcpy(self.body[0..bytes.len], bytes);
        self.body_len = bytes.len;
    }

    fn alive(_: *anyopaque) bool {
        return true;
    }

    fn gone(_: *anyopaque) void {}

    fn deinit(_: *Outcome) void {}
};
