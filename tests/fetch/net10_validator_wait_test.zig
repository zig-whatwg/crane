//! A request waiting on another request's write for its HTTP cache key, when
//! that response carries a validator but no freshness (GitHub #588, lane
//! net10). Since #570 such a request waits for the write; since #583 it
//! stops waiting at the writer's headers when they say the response cannot
//! answer it without validation - and so went to the network
//! UNCONDITIONALLY, though the response it waited for was about to be
//! stored with an ETag or a Last-Modified it could have revalidated.
//!
//! The browsers (Chrome 159.0.8154.60, Firefox 161.0.1, Safari 27.3,
//! 2026-12-18; lane net10's probe: two fetch()es of one URL at once, the
//! response an ETag and nothing else, its body 1 MB over 2 s):
//! - Chrome sends the second request with If-None-Match at the first one's
//!   headers, and once it is answered 304 reads the body as the first one's
//!   transfer brings it (it joins the writer).
//! - Firefox waits for the first one's write to END, then sends the second
//!   request with If-None-Match, answered 304 and served from the cache.
//! - Safari sends both at once, unconditionally (its cache never waits).
//! Crane waits for the write to end as Firefox does (http_cache.zig says
//! why it never joins a writer), then revalidates; a response with no
//! validator still ends the wait at its headers (#583, unchanged).
//!
//! Driven in the fetch job by hand, as hc2_reuse_memo_test.zig is: each
//! `.network` step answered by the test, each body fed through a pipe.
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

/// An ETag and nothing else: stored (200 is heuristically cacheable), stale
/// on arrival, revalidated with If-None-Match (fetch/http-cache's
/// conditional-get.any.js server).
const etag_only = [_]Field{ .{ "ETag", "\"v1\"" }, .{ "Content-Type", "text/plain" } };
/// A weak one: If-None-Match compares weakly (RFC 9110 13.1.2).
const weak_etag = [_]Field{ .{ "ETag", "W/\"v1\"" }, .{ "Content-Type", "text/plain" } };
/// Revalidate on every use, with an ETag: how many servers send HTML.
const no_cache_etag = [_]Field{ .{ "Cache-Control", "no-cache" }, .{ "ETag", "\"v1\"" } };
/// A Last-Modified equal to the Date: heuristic freshness of 10% of 0 s
/// (RFC 9111 4.2.2), revalidated with If-Modified-Since.
const modified_now = [_]Field{
    .{ "Date", "Fri, 18 Dec 2026 10:00:00 GMT" },
    .{ "Last-Modified", "Fri, 18 Dec 2026 10:00:00 GMT" },
};
/// No validator at all: the wait ends at the headers, as #583 made it.
const bare = [_]Field{.{ "Content-Type", "text/plain" }};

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

/// The header the network was asked to send, if any.
fn sent(step: FetchJob.Step, name: []const u8) ?[]const u8 {
    const needed = switch (step) {
        .network => |n| n,
        else => return null,
    };
    for (needed.request.headers) |h| {
        if (std.ascii.eqlIgnoreCase(h.name, name)) return h.value;
    }
    return null;
}

fn expectBody(job: *FetchJob, status: u16, want: []const u8) !void {
    var result = job.takeResult();
    defer result.deinit();
    try testing.expectEqual(status, result.response.status);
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

/// `job`, a request for `w`'s key started while `w`'s request is out, whose
/// response has `fields`: it must still wait once `w`'s headers are in and
/// part of its body, end its wait when the body ends, and then begin again -
/// the step it gives is returned.
fn waitThenRevalidate(w: *Writer, job: *FetchJob, fields: []const Field) !FetchJob.Step {
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!job.httpCacheReady(1_000));
    try w.headers(fields);
    // GitHub #588: the response on its way will be stored, and its
    // validator can revalidate it for this request - keep waiting (before:
    // the wait ended here and the request went out with no validator).
    try testing.expect(!job.httpCacheReady(1_001));
    w.source.?.push("the stored ");
    try testing.expect(!job.httpCacheReady(1_002));
    w.source.?.push("body");
    w.source.?.finish();
    // Stored: the wait ends, and the request begins again.
    try testing.expect(job.httpCacheReady(1_003));
    return job.resumeHttpCache();
}

test "net10 validator wait: an ETag and no freshness - the waiter waits for the write to end, revalidates with If-None-Match, and a 304 serves the stored body" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/etag";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    const step = try waitThenRevalidate(&w, job, &etag_only);
    try testing.expectEqualStrings("network", tagOf(step));
    try testing.expectEqualStrings("\"v1\"", sent(step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    // 11.4: the 304 hands on the stored response, its body the writer's.
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try head(304, &.{.{ "ETag", "\"v1\"" }}))));
    try expectBody(job, 200, "the stored body");
}

test "net10 validator wait: the fast case - a body whole at its headers is stored at once, and the waiter revalidates it" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/fast";
    const wr = try fx.request(url);
    defer wr.deinit();
    const writer = try FetchJob.create(allocator, wr, false, .{});
    defer writer.destroy();
    try testing.expectEqualStrings("network", tagOf(try writer.start()));
    writer.observeRequestSent();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!job.httpCacheReady(1_000));
    // The whole response at once: published, then settled.
    try testing.expectEqualStrings("done", tagOf(try writer.resumeNetwork(try whole(200, &etag_only, "whole"))));
    try expectBody(writer, 200, "whole");
    try testing.expect(job.httpCacheReady(1_001));
    const step = try job.resumeHttpCache();
    try testing.expectEqualStrings("\"v1\"", sent(step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try head(304, &.{.{ "ETag", "\"v1\"" }}))));
    try expectBody(job, 200, "whole");
}

test "net10 validator wait: a weak ETag revalidates the same way" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/weak";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    const step = try waitThenRevalidate(&w, job, &weak_etag);
    try testing.expectEqualStrings("W/\"v1\"", sent(step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try head(304, &.{.{ "ETag", "W/\"v1\"" }}))));
    try expectBody(job, 200, "the stored body");
}

test "net10 validator wait: Cache-Control no-cache with an ETag - the waiter revalidates the stored response" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/no-cache";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    const step = try waitThenRevalidate(&w, job, &no_cache_etag);
    try testing.expectEqualStrings("\"v1\"", sent(step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try head(304, &.{.{ "ETag", "\"v1\"" }}))));
    try expectBody(job, 200, "the stored body");
}

test "net10 validator wait: a Last-Modified with no freshness - the waiter revalidates with If-Modified-Since" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/modified";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    const step = try waitThenRevalidate(&w, job, &modified_now);
    try testing.expectEqualStrings("Fri, 18 Dec 2026 10:00:00 GMT", sent(step, "If-Modified-Since") orelse return error.TestExpectedAConditionalRequest);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try head(304, &.{}))));
    try expectBody(job, 200, "the stored body");
}

test "net10 validator wait: a changed resource - the conditional request's 200 is the response" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/changed";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    const step = try waitThenRevalidate(&w, job, &etag_only);
    try testing.expectEqualStrings("\"v1\"", sent(step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &.{.{ "ETag", "\"v2\"" }}, "new"))));
    try expectBody(job, 200, "new");
}

test "net10 validator wait: the writer's body fails - the waiter asks the network, with nothing to revalidate" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/cut";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try w.headers(&etag_only);
    try testing.expect(!job.httpCacheReady(1_001));
    w.source.?.push("half");
    w.source.?.fail(.{ .kind = .aborted });
    // Nothing was stored: the request goes once, as it is, and its answer
    // is the response - no conditional request, no third request.
    try testing.expect(job.httpCacheReady(1_002));
    const step = try job.resumeHttpCache();
    try testing.expectEqualStrings("network", tagOf(step));
    try testing.expect(sent(step, "If-None-Match") == null);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &etag_only, "again"))));
    try expectBody(job, 200, "again");
}

test "net10 validator wait: a validated response too big to store - the wait ends at its headers, unconditionally" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/big";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    var length: [32]u8 = undefined;
    const declared = try std.fmt.bufPrint(&length, "{d}", .{fx.cache().maxEntryBytes() + 1});
    try w.headers(&.{ .{ "ETag", "\"v1\"" }, .{ "Content-Length", declared } });
    // Never stored: nothing to wait for.
    try testing.expect(job.httpCacheReady(1_001));
    const step = try job.resumeHttpCache();
    try testing.expectEqualStrings("network", tagOf(step));
    try testing.expect(sent(step, "If-None-Match") == null);
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &etag_only, "big"))));
    try expectBody(job, 200, "big");
}

test "net10 validator wait: no validator - the wait still ends at the headers (GitHub #583 unchanged)" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/bare";
    var w = try Writer.start(&fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    try testing.expectEqualStrings("http_cache", tagOf(try job.start()));
    try testing.expect(!job.httpCacheReady(1_000));
    try w.headers(&bare);
    try testing.expect(job.httpCacheReady(1_001));
    const step = try job.resumeHttpCache();
    try testing.expectEqualStrings("network", tagOf(step));
    try testing.expect(sent(step, "If-None-Match") == null);
    try testing.expect(sent(step, "If-Modified-Since") == null);
    w.source.?.push("x");
    w.source.?.finish();
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &bare, "x"))));
    try expectBody(job, 200, "x");
}

test "net10 validator wait: the next pair of the key revalidates at once, side by side - neither waits on the other's 304" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/round2";
    {
        var w = try Writer.start(&fx, url);
        defer w.deinit();
        const r = try fx.request(url);
        defer r.deinit();
        const job = try waitingJob(r);
        defer job.destroy();
        const step = try waitThenRevalidate(&w, job, &etag_only);
        try testing.expect(sent(step, "If-None-Match") != null);
        try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try head(304, &.{.{ "ETag", "\"v1\"" }}))));
        try expectBody(job, 200, "the stored body");
    }
    // A stale response with an ETag is stored. The key's response could not
    // answer the request that waited without its own round trip, so the
    // cache remembers it (#583's memo): the next two requests both
    // revalidate now, rather than the second queueing behind the first's
    // 304 to revalidate after it (Chrome 159 and Firefox 161 serialize
    // them; Safari 27.3 sends both at once; [ruling net10-2]).
    try testing.expect(fx.cache().remembersNotReusable("http://a.test", url, true));
    const a = try fx.request(url);
    defer a.deinit();
    const first = try waitingJob(a);
    defer first.destroy();
    const first_step = try first.start();
    try testing.expectEqualStrings("\"v1\"", sent(first_step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    first.observeRequestSent();
    const b = try fx.request(url);
    defer b.deinit();
    const second = try waitingJob(b);
    defer second.destroy();
    const second_step = try second.start();
    try testing.expectEqualStrings("network", tagOf(second_step));
    try testing.expectEqualStrings("\"v1\"", sent(second_step, "If-None-Match") orelse return error.TestExpectedAConditionalRequest);
    try testing.expectEqualStrings("done", tagOf(try first.resumeNetwork(try head(304, &.{.{ "ETag", "\"v1\"" }}))));
    try testing.expectEqualStrings("done", tagOf(try second.resumeNetwork(try head(304, &.{.{ "ETag", "\"v1\"" }}))));
    try expectBody(first, 200, "the stored body");
    try expectBody(second, 200, "the stored body");
}
