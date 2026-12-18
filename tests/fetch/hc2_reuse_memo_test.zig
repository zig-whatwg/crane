//! Concurrent requests for one HTTP cache key whose response could not be
//! reused (GitHub #583, lane hc2, [ruling hc2-1]). Since #570 a request for a
//! key whose response is on its way waits for that response's headers - as
//! Chrome 159 and Firefox 161 do (Safari 27.3 never waits) - and goes to the
//! network at once when they say it cannot answer it. The cache now
//! remembers a key whose last response could not be reused while a request
//! waited for it, and a later write of that key makes nobody wait: a pair of
//! polls of one uncacheable URL serializes once, not every round. A response
//! of the key that can be reused forgets it.
//!
//! Driven in the fetch job by hand, as hc1_in_flight_test.zig is: each
//! `.network` step answered by the test, each body fed through a pipe. The
//! memo's own paths (a collision, the fixed array's turnover) are driven on
//! the cache directly. Written to run red before the memo existed: its new
//! members are reached through `@hasDecl`, so the red run fails on what
//! happened (the later request waited), not on a compile error.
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

/// One round of two requests for `url`: a writer, and a request that comes
/// while the writer's request is out. Answers the second request's first
/// step (`http_cache`: it waits; `network`: it goes itself). When it waits,
/// the writer's headers (`fields`) are answered and the wait must end at
/// them. Each request ends its body.
fn pair(fx: *Fixture, url: []const u8, fields: []const Field) ![]const u8 {
    var w = try Writer.start(fx, url);
    defer w.deinit();
    const r = try fx.request(url);
    defer r.deinit();
    const job = try waitingJob(r);
    defer job.destroy();
    const first = tagOf(try job.start());
    if (std.mem.eql(u8, first, "http_cache")) {
        try testing.expect(!job.httpCacheReady(1_000));
        try w.headers(fields);
        // The headers say this response cannot answer it: no wait for the body.
        try testing.expect(job.httpCacheReady(1_001));
        try testing.expectEqualStrings("network", tagOf(try job.resumeHttpCache()));
    } else {
        try testing.expectEqualStrings("network", first);
        try w.headers(fields);
    }
    w.source.?.push("polled");
    w.source.?.finish();
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, fields, "polled"))));
    try expectBody(job, "polled");
    return first;
}

test "hc2 reuse memo: a pair of requests for a URL with no cache headers waits for the first one's headers, then asks the network" {
    var fx = try Fixture.init();
    defer fx.deinit();
    // The browsers' first round: Chrome 159 sent the second request when
    // the first one's headers came (+1010 ms), Firefox 161 likewise.
    try testing.expectEqualStrings("http_cache", try pair(&fx, "http://a.test/poll", &bare));
}

test "hc2 reuse memo: once a waited-for response could not be reused, a later pair of the key overlaps" {
    var fx = try Fixture.init();
    defer fx.deinit();
    try testing.expectEqualStrings("http_cache", try pair(&fx, "http://a.test/poll", &bare));
    // The key's last response could not answer the request that waited for
    // it: the next writer is registered as one nobody waits on (before #583: the
    // second request waited again, every round).
    try testing.expectEqualStrings("network", try pair(&fx, "http://a.test/poll", &bare));
    try testing.expectEqualStrings("network", try pair(&fx, "http://a.test/poll", &bare));
    // Another key is untouched.
    try testing.expectEqualStrings("http_cache", try pair(&fx, "http://a.test/other", &bare));
}

test "hc2 reuse memo: a response that could not be reused, with nobody waiting for it, is not remembered" {
    var fx = try Fixture.init();
    defer fx.deinit();
    {
        // A writer alone.
        var w = try Writer.start(&fx, "http://a.test/alone");
        defer w.deinit();
        try w.headers(&bare);
        w.source.?.push("x");
        w.source.?.finish();
    }
    // The first contended round still waits.
    try testing.expectEqualStrings("http_cache", try pair(&fx, "http://a.test/alone", &bare));
}

test "hc2 reuse memo: no-store and no-cache responses that a request waited for are remembered too" {
    for ([_][]const u8{ "no-store", "no-cache", "max-age=0" }) |directive| {
        var fx = try Fixture.init();
        defer fx.deinit();
        const fields = [_]Field{.{ "Cache-Control", directive }};
        try testing.expectEqualStrings("http_cache", try pair(&fx, "http://a.test/directive", &fields));
        try testing.expectEqualStrings("network", try pair(&fx, "http://a.test/directive", &fields));
    }
}

test "hc2 reuse memo: a reusable response of a remembered key forgets it - the next pair collapses again" {
    return if (comptime @hasDecl(HttpCache, "ReuseMemo")) forgetsOnReusable() else error.TestExpectedTheReuseMemo;
}

fn forgetsOnReusable() !void {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/flips";
    try testing.expectEqualStrings("http_cache", try pair(&fx, url, &bare));
    try testing.expect(fx.cache().remembersNotReusable("http://a.test", url, true));
    {
        // The key's next response can be reused (nobody waits for its
        // writer), and its body arrives whole.
        var w = try Writer.start(&fx, url);
        defer w.deinit();
        try w.headers(&cacheable);
        w.source.?.push("fresh");
        try testing.expect(fx.cache().remembersNotReusable("http://a.test", url, true));
        w.source.?.finish();
    }
    try testing.expect(!fx.cache().remembersNotReusable("http://a.test", url, true));
    // Stored fresh: the next request is a hit; a writer of the key is
    // waited on again.
    const record = fx.cache().beginWrite("http://a.test", url, true, 0xbeef) orelse return error.TestExpectedARegistration;
    defer fx.cache().endWrite(record);
    try testing.expect(record.waitable);
}

test "hc2 reuse memo: a reusable response stored whole at its headers forgets the key too" {
    return if (comptime @hasDecl(HttpCache, "ReuseMemo")) forgetsOnWholeResponse() else error.TestExpectedTheReuseMemo;
}

fn forgetsOnWholeResponse() !void {
    var fx = try Fixture.init();
    defer fx.deinit();
    const url = "http://a.test/whole";
    try testing.expectEqualStrings("http_cache", try pair(&fx, url, &bare));
    try testing.expect(fx.cache().remembersNotReusable("http://a.test", url, true));
    const r = try fx.request(url);
    defer r.deinit();
    const job = try FetchJob.create(allocator, r, false, .{});
    defer job.destroy();
    try testing.expectEqualStrings("network", tagOf(try job.start()));
    job.observeRequestSent();
    try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &cacheable, "whole"))));
    try expectBody(job, "whole");
    try testing.expect(!fx.cache().remembersNotReusable("http://a.test", url, true));
}

test "hc2 reuse memo: a write that ends with no response (aborted, failed) neither remembers nor forgets" {
    return if (comptime @hasDecl(HttpCache, "ReuseMemo")) abortedLeavesMemo() else error.TestExpectedTheReuseMemo;
}

fn abortedLeavesMemo() !void {
    var fx = try Fixture.init();
    defer fx.deinit();
    const store = fx.cache();
    // Waited for, then cut before any response: nothing was learned.
    const record = store.beginWrite("http://a.test", "http://a.test/cut", true, 0x1).?;
    record.noteWaiter();
    store.endWrite(record);
    try testing.expect(!store.remembersNotReusable("http://a.test", "http://a.test/cut", true));
    // Remembered, then a write of the key fails mid-body: still remembered.
    const marked = store.beginWrite("http://a.test", "http://a.test/cut", true, 0x2).?;
    marked.noteWaiter();
    store.endWriteAs(marked, .not_reusable);
    try testing.expect(store.remembersNotReusable("http://a.test", "http://a.test/cut", true));
    // A remembered key's next writer is registered, but not waited on; it
    // too ending with no response changes nothing.
    const next = store.beginWrite("http://a.test", "http://a.test/cut", true, 0x3).?;
    try testing.expect(!next.waitable);
    store.endWriteAs(next, .unknown);
    try testing.expect(store.remembersNotReusable("http://a.test", "http://a.test/cut", true));
}

test "hc2 reuse memo: a collision costs one collapse - the other key's writes are not waited on until it is reused" {
    return if (comptime @hasDecl(HttpCache, "ReuseMemo")) collision() else error.TestExpectedTheReuseMemo;
}

fn collision() !void {
    var fx = try Fixture.init();
    defer fx.deinit();
    const store = fx.cache();
    // A key the memo holds only because another key's tag equals its own:
    // forged here, since no two test URLs collide in 64 bits.
    store.reuse_memo.remember(HttpCache.ReuseMemo.tagOf("http://a.test", "http://a.test/innocent", true));
    try testing.expect(store.remembersNotReusable("http://a.test", "http://a.test/innocent", true));
    // Nobody waits on its writer - a request meanwhile asks the network
    // (one request more than a collapse; the answer is the same).
    try testing.expectEqualStrings("network", try pair(&fx, "http://a.test/innocent", &cacheable));
    // That writer's response was reusable: the tag is gone.
    try testing.expect(!store.remembersNotReusable("http://a.test", "http://a.test/innocent", true));
}

test "hc2 reuse memo: the memo is a fixed array - the oldest key goes when a new one needs its slot" {
    return if (comptime @hasDecl(HttpCache, "ReuseMemo")) turnover() else error.TestExpectedTheReuseMemo;
}

fn turnover() !void {
    var fx = try Fixture.init();
    defer fx.deinit();
    const store = fx.cache();
    var buffer: [64]u8 = undefined;
    const len = HttpCache.ReuseMemo.len;
    for (0..len + 1) |i| {
        const url = try std.fmt.bufPrint(&buffer, "http://a.test/k{d}", .{i});
        const record = store.beginWrite("http://a.test", url, true, i + 1).?;
        record.noteWaiter();
        store.endWriteAs(record, .not_reusable);
        try testing.expect(store.remembersNotReusable("http://a.test", url, true));
    }
    // The first key's slot went to the last one; every other key stays.
    try testing.expect(!store.remembersNotReusable("http://a.test", "http://a.test/k0", true));
    for (1..len + 1) |i| {
        const url = try std.fmt.bufPrint(&buffer, "http://a.test/k{d}", .{i});
        try testing.expect(store.remembersNotReusable("http://a.test", url, true));
    }
    // A remembered key's writer is not waited on.
    const unwaited = store.beginWrite("http://a.test", "http://a.test/k9", true, 0x9a).?;
    try testing.expect(!unwaited.waitable);
    store.endWrite(unwaited);
    // The slots turn in order: k0 again takes the oldest, k1's.
    const again = store.beginWrite("http://a.test", "http://a.test/k0", true, 0x99).?;
    again.noteWaiter();
    store.endWriteAs(again, .not_reusable);
    try testing.expect(!store.remembersNotReusable("http://a.test", "http://a.test/k1", true));
    try testing.expect(store.remembersNotReusable("http://a.test", "http://a.test/k2", true));
}

test "hc2 reuse memo: remembering a tag twice takes one slot, forgetting frees it" {
    return if (comptime @hasDecl(HttpCache, "ReuseMemo")) memoSlots() else error.TestExpectedTheReuseMemo;
}

fn memoSlots() !void {
    if (comptime !@hasDecl(HttpCache, "ReuseMemo")) return;
    const Memo = HttpCache.ReuseMemo;
    var memo: Memo = .{};
    const a = Memo.tagOf("p", "http://a.test/a", false);
    const b = Memo.tagOf("p", "http://a.test/a", true);
    try testing.expect(a != b);
    memo.remember(a);
    memo.remember(a);
    try testing.expectEqual(@as(usize, 1), memo.count.load(.monotonic));
    memo.remember(b);
    try testing.expect(memo.contains(a) and memo.contains(b));
    memo.forget(a);
    try testing.expect(!memo.contains(a) and memo.contains(b));
    try testing.expectEqual(@as(usize, 1), memo.count.load(.monotonic));
    // Forgetting what it does not hold changes nothing.
    memo.forget(a);
    try testing.expectEqual(@as(usize, 1), memo.count.load(.monotonic));
    // Tag 0 marks an empty slot: no key's tag is 0.
    try testing.expect(Memo.tagOf("", "", false) != 0);
}
