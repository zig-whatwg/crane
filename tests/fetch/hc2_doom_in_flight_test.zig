//! An unsafe request's invalidation dooms the responses of its URL that are
//! still on their way (GitHub #571, lane hc2): RFC 9111 4.4 - "A cache MUST
//! invalidate the target URI ... when it receives a non-error status code
//! in response to an unsafe request method" - reaches a GET whose response
//! is mid-body, which is otherwise stored when its body ends, after the
//! invalidation. Chromium dooms the active entry from the unsafe
//! transaction's invalidation (net/http/http_cache.cc DoomActiveEntry, at
//! 159.0.8154.60): the GET's response is never stored, and a request
//! waiting on it restarts to the network. Crane marks every write of the
//! URL doomed (http_cache.zig `InFlight.doomed`): it publishes nothing, and
//! its waiters ask the network at once.
//!
//! Driven in the fetch job by hand (hc1_in_flight_test.zig's harness), so
//! the order - the GET's headers, the POST's answer, the GET's body end - is
//! chosen, not raced.
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const FetchJob = fetch.algorithms.FetchJob;
const InternalRequest = fetch.internal.InternalRequest;
const NetworkContext = fetch.network.NetworkContext;
const NetworkResponse = fetch.network.NetworkResponse;
const PipeSource = fetch.internal.body_pipe.PipeSource;
const HttpCache = fetch.cache.HttpCache;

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

/// No Cache-Control, no Expires, no validators: stored (200 is
/// heuristically cacheable) but stale on arrival - the shape of WPT's
/// /common/slow.py.
const bare = [_]Field{.{ "Content-Type", "text/plain" }};
const cacheable = [_]Field{ .{ "Cache-Control", "max-age=600" }, .{ "Content-Type", "text/plain" } };

const Fixture = struct {
    network: NetworkContext,

    fn init() !Fixture {
        var network = NetworkContext.init(allocator);
        errdefer network.deinit();
        try network.configure(.{ .http_cache = .{} });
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

    fn cache(self: *Fixture) *HttpCache {
        return self.network.http_cache.?;
    }
};

/// A job whose driver can wait for a response on its way, as AsyncFetch's
/// can.
fn waitingJob(r: *InternalRequest) !*FetchJob {
    const job = try FetchJob.create(allocator, r, false, .{});
    job.can_wait_for_http_cache = true;
    return job;
}

fn tagOf(step: FetchJob.Step) []const u8 {
    return @tagName(step);
}

fn expectBody(job: *FetchJob, want: []const u8) !void {
    var result = job.takeResult();
    defer result.deinit();
    const b = result.response.body orelse return testing.expectEqualStrings(want, "");
    try testing.expectEqualStrings(want, b.getBytes());
}

/// A writer: a job whose request went out (`observeRequestSent`), its
/// response's headers then answered with a body that arrives through
/// `source`.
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

    fn headers(self: *Writer, fields: []const Field) !void {
        const source = try PipeSource.create(allocator);
        self.source = source;
        try testing.expectEqualStrings("done", tagOf(try self.job.resumeNetworkHead(try head(200, fields), try source.branch())));
        self.result = self.job.takeResult();
    }

    fn deinit(self: *Writer) void {
        if (self.source) |s| if (s.state == .open) s.fail(.{ .kind = .aborted });
        if (self.result) |*r| r.deinit();
        self.job.destroy();
        self.request.deinit();
    }
};

fn post(fx: *Fixture, url: []const u8, status: u16) !void {
    const r = try fx.request(url);
    defer r.deinit();
    try r.setMethod("POST");
    const job = try FetchJob.create(allocator, r, false, .{});
    defer job.destroy();
    try testing.expectEqualStrings("network", tagOf(try job.start()));
    job.observeRequestSent();
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(status, &.{}, "posted"))));
    var result = job.takeResult();
    result.deinit();
}

/// A GET of `url` with nothing to wait for: its first step.
fn nextGet(fx: *Fixture, url: []const u8) ![]const u8 {
    const r = try fx.request(url);
    defer r.deinit();
    const job = try FetchJob.create(allocator, r, false, .{});
    defer job.destroy();
    const step = tagOf(try job.start());
    if (std.mem.eql(u8, step, "done")) {
        var result = job.takeResult();
        result.deinit();
    }
    return step;
}

test "hc2 doom: a POST answered while a GET of its URL is mid-body - the GET's response is not stored, the next GET asks the network" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/doc");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("hal");
    try post(&fx, "http://a.test/doc", 200);
    // The GET's client still reads its whole body.
    w.source.?.push("f");
    w.source.?.finish();
    try testing.expectEqual(@as(usize, 0), fx.cache().entryCount());
    // Before #571: "done", a hit on the response the POST invalidated.
    try testing.expectEqualStrings("network", try nextGet(&fx, "http://a.test/doc"));
}

test "hc2 doom: a request waiting on that GET goes to the network when the invalidation comes" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/waited");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("par");
    const r = try fx.request("http://a.test/waited");
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!job.httpCacheReady(1_000));
    try post(&fx, "http://a.test/waited", 204);
    // Doomed: nothing it brings will be stored - no wait for its body.
    try testing.expect(job.httpCacheReady(1_001));
    try testing.expectEqualStrings("network", tagOf(try job.resumeHttpCache()));
    w.source.?.push("t");
    w.source.?.finish();
    try testing.expectEqual(@as(usize, 0), fx.cache().entryCount());
}

test "hc2 doom: every GET of the URL in flight is doomed, not only the newest" {
    var fx = try Fixture.init();
    defer fx.deinit();
    // The first writer, and a second that did not wait for it (a driver
    // that cannot wait: the blocking fetch's).
    var first = try Writer.start(&fx, "http://a.test/two");
    defer first.deinit();
    var second = try Writer.start(&fx, "http://a.test/two");
    defer second.deinit();
    try first.headers(&cacheable);
    try second.headers(&cacheable);
    first.source.?.push("one");
    second.source.?.push("two");
    try post(&fx, "http://a.test/two", 200);
    second.source.?.finish();
    first.source.?.finish();
    try testing.expectEqual(@as(usize, 0), fx.cache().entryCount());
    try testing.expectEqualStrings("network", try nextGet(&fx, "http://a.test/two"));
}

test "hc2 doom: a POST that fails (5xx) or goes to another URL dooms nothing" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try Writer.start(&fx, "http://a.test/kept");
    defer w.deinit();
    try w.headers(&cacheable);
    w.source.?.push("ke");
    // RFC 9111 4.4: only a non-error status invalidates (Fetch 11.3: 200-399).
    try post(&fx, "http://a.test/kept", 500);
    try post(&fx, "http://a.test/elsewhere", 200);
    w.source.?.push("pt");
    w.source.?.finish();
    try testing.expectEqual(@as(usize, 1), fx.cache().entryCount());
    try testing.expectEqualStrings("done", try nextGet(&fx, "http://a.test/kept"));
}

test "hc2 doom: a revalidation in flight when the POST invalidates does not put the stored response back" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/revalidated";
    {
        // Stored already stale (max-age=0 with a validator).
        const r = try fx.request(url);
        defer r.deinit();
        const job = try FetchJob.create(allocator, r, false, .{});
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
        try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &.{ .{ "Cache-Control", "max-age=0" }, .{ "ETag", "\"v1\"" } }, "stale"))));
        var result = job.takeResult();
        result.deinit();
    }
    // A revalidation goes out...
    const wr = try fx.request(url);
    defer wr.deinit();
    const writer = try FetchJob.create(allocator, wr, false, .{});
    defer writer.destroy();
    try testing.expectEqualStrings("network", tagOf(try writer.start()));
    writer.observeRequestSent();
    // ...a POST to the URL succeeds meanwhile: the stored response goes...
    try post(&fx, url, 200);
    try testing.expectEqual(@as(usize, 0), fx.cache().entryCount());
    // ...and the 304 answering the revalidation freshens nothing back in.
    try testing.expectEqualStrings("done", tagOf(try writer.resumeNetwork(try head(304, &.{ .{ "Cache-Control", "max-age=600" }, .{ "ETag", "\"v1\"" } }))));
    var result = writer.takeResult();
    result.deinit();
    try testing.expectEqual(@as(usize, 0), fx.cache().entryCount());
    try testing.expectEqualStrings("network", try nextGet(&fx, url));
}
