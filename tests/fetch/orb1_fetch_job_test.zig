//! HTTP fetch step 4.4, the opaque-response-safelist check (whatwg/fetch
//! #1755; GitHub #569 and #562, lane orb1), as the fetch job runs it: a
//! cross-origin no-cors response is checked where it enters HTTP fetch, the
//! job waits for its body when the check reads it (the `.opaque_response`
//! step), and a blocked response is a network error - for `fetch()` a null
//! body - and is never stored in the HTTP cache: its store is held for the
//! check's answer ([ruling orb1-3]). Driven by hand, as hc1's in-flight test
//! drives the job: each `.network` step answered by the test, each body fed
//! through a pipe, so every interleaving is chosen.
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const FetchJob = fetch.algorithms.FetchJob;
const InternalRequest = fetch.internal.InternalRequest;
const NetworkContext = fetch.network.NetworkContext;
const NetworkResponse = fetch.network.NetworkResponse;
const PipeSource = fetch.internal.body_pipe.PipeSource;
const orb = fetch.algorithms.orb;

const allocator = testing.allocator;

const Field = struct { []const u8, []const u8 };

const html_cacheable = [_]Field{ .{ "Content-Type", "text/html" }, .{ "Cache-Control", "public, max-age=3600" } };
const png_cacheable = [_]Field{ .{ "Content-Type", "image/png" }, .{ "Cache-Control", "max-age=3600" } };
const png = "\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x06\x00\x00\x00\x1f\x15\xc4\x89";
const html = "<!DOCTYPE html><title>secret</title>";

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

    /// A request from a page of http://a.test (its network partition): an
    /// `<img>`'s, unless the caller changes it - no-cors, so cross-origin
    /// its response tainting is "opaque".
    fn request(self: *Fixture, url: []const u8) !*InternalRequest {
        const r = try InternalRequest.init(allocator, url);
        errdefer r.deinit();
        try r.setOrigin("http://a.test");
        r.network = &self.network;
        r.network_partition_key = try allocator.dupe(u8, "http://a.test");
        r.mode = .no_cors;
        r.destination = .image;
        r.initiator_type = .img;
        return r;
    }

    fn entries(self: *Fixture) usize {
        return self.network.http_cache.?.entryCount();
    }
};

fn tagOf(step: FetchJob.Step) []const u8 {
    return @tagName(step);
}

/// Stands in for the engine's ParseText(sourceText, Script): a source that
/// starts with '<', '{' or '.' is not a Script, as HTML, an object literal
/// and a run of dots are not. With `streams`, also its streaming parse
/// (engine.scriptStream*): a stream is rejected - its parser stopped on an
/// error before the input's end - as soon as its text so far is no Script by
/// that rule, and ends with the rule's answer.
const Parser = struct {
    calls: usize = 0,
    streams: bool = false,
    begun: usize = 0,
    released: usize = 0,
    finished: usize = 0,
    /// The one stream (a test's job has one check).
    text: std.ArrayListUnmanaged(u8) = .empty,
    ended: bool = false,

    fn isScript(text: []const u8) bool {
        return !(text.len > 0 and (text[0] == '<' or text[0] == '{' or text[0] == '.'));
    }

    fn of(context: *anyopaque) *Parser {
        return @ptrCast(@alignCast(context));
    }

    fn parse(context: *anyopaque, source_text: []const u8) error{ NotSupported, OutOfMemory }!bool {
        of(context).calls += 1;
        return isScript(source_text);
    }

    fn begin(context: *anyopaque) error{ NotSupported, Busy, OutOfMemory }!*anyopaque {
        const self = of(context);
        if (!self.streams) return error.NotSupported;
        self.begun += 1;
        return self;
    }

    fn push(context: *anyopaque, _: *anyopaque, utf8: []const u8) error{OutOfMemory}!void {
        try of(context).text.appendSlice(allocator, utf8);
    }

    fn end(context: *anyopaque, _: *anyopaque) void {
        of(context).ended = true;
    }

    fn state(context: *anyopaque, _: *anyopaque) orb.StreamState {
        const self = of(context);
        if (!isScript(self.text.items)) return .rejected;
        return if (self.ended) .ended else .parsing;
    }

    fn finish(context: *anyopaque, _: *anyopaque, source_text: []const u8) error{OutOfMemory}!bool {
        of(context).finished += 1;
        return isScript(source_text);
    }

    fn release(context: *anyopaque, _: *anyopaque) void {
        of(context).released += 1;
    }

    const steps: orb.ScriptSteps = .{ .parse = parse, .streaming = .{
        .begin = begin,
        .push = push,
        .end = end,
        .state = state,
        .finish = finish,
        .release = release,
    } };

    fn hook(self: *Parser) orb.ScriptParser {
        return .{ .context = self, .steps = &steps };
    }

    fn deinit(self: *Parser) void {
        self.text.deinit(allocator);
    }
};

/// A job whose request went out (its driver handed it to the network), as
/// AsyncFetch's are: it can wait, and it registered its key in flight. Its
/// body's source is the test's while the body arrives, as AsyncFetch's is:
/// `source` is cleared when the body ends (`finish`, `fail`) or nobody is
/// left to read it (the producer's `cancel`), after which the source may be
/// gone.
const Exchange = struct {
    request: *InternalRequest,
    job: *FetchJob,
    source: ?*PipeSource = null,
    parser: Parser = .{},
    cancelled: bool = false,

    fn cancel(context: *anyopaque) void {
        const self: *Exchange = @ptrCast(@alignCast(context));
        self.source = null;
        self.cancelled = true;
    }

    fn push(self: *Exchange, bytes: []const u8) void {
        self.source.?.push(bytes);
    }

    fn finish(self: *Exchange) void {
        const source = self.source.?;
        self.source = null;
        source.finish();
    }

    fn fail(self: *Exchange) void {
        const source = self.source.?;
        self.source = null;
        source.fail(.{ .kind = .network });
    }

    fn start(fx: *Fixture, url: []const u8) !*Exchange {
        const self = try allocator.create(Exchange);
        errdefer allocator.destroy(self);
        const r = try fx.request(url);
        errdefer r.deinit();
        self.* = .{ .request = r, .job = undefined };
        return self;
    }

    /// Begin, expecting the network, and send.
    fn send(self: *Exchange) !void {
        self.job = try FetchJob.create(allocator, self.request, false, .{});
        self.job.can_wait_for_http_cache = true;
        self.job.script_parser = self.parser.hook();
        try testing.expectEqualStrings("network", tagOf(try self.job.start()));
        self.job.observeRequestSent();
    }

    /// The response's headers come; its body follows through `source`.
    fn headers(self: *Exchange, fields: []const Field) !FetchJob.Step {
        const source = try PipeSource.create(allocator);
        source.producer = .{ .context = self, .cancel = cancel };
        self.source = source;
        return self.job.resumeNetworkHead(try head(200, fields), try source.branch());
    }

    fn deinit(self: *Exchange) void {
        // A body never ended fails, as a transfer cancelled at teardown.
        if (self.source) |s| {
            self.source = null;
            s.fail(.{ .kind = .aborted });
        }
        self.job.destroy();
        self.request.deinit();
        self.parser.deinit();
        allocator.destroy(self);
    }
};

/// The response fetch handed over: whether it is a network error, and its
/// internal response's body (null for none).
fn outcome(job: *FetchJob) !struct { network_error: bool, body: ?[]u8 } {
    var result = job.takeResult();
    defer result.deinit();
    const r = result.response;
    if (r.response_type == .@"error") return .{ .network_error = true, .body = null };
    const internal = r.internal orelse r;
    const body = internal.body orelse return .{ .network_error = false, .body = null };
    return .{ .network_error = false, .body = try allocator.dupe(u8, body.getBytes()) };
}

/// What a new request for `url` does first: "network", "done" (the cache
/// answered) or "http_cache" (it waits for a response on its way).
fn lookFor(fx: *Fixture, url: []const u8) ![]const u8 {
    const r = try fx.request(url);
    defer r.deinit();
    const job = try FetchJob.create(allocator, r, false, .{});
    defer job.destroy();
    job.can_wait_for_http_cache = true;
    return tagOf(try job.start());
}

test "orb1 job: a cross-origin no-cors <img> of HTML waits for its body, is a network error, and is never stored" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/page.html");
    defer x.deinit();
    try x.send();
    // The check reads the body: the job waits for it.
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&html_cacheable)));
    try testing.expect(!x.job.opaqueResponseReady());
    x.push(html);
    try testing.expect(!x.job.opaqueResponseReady());
    x.finish();
    // Ended under 8 KiB, before the answer: nothing is stored, and a
    // request for the key waits for the answer.
    try testing.expectEqual(@as(usize, 0), fx.entries());
    try testing.expectEqualStrings("http_cache", try lookFor(&fx, "http://b.test/page.html"));
    try testing.expect(x.job.opaqueResponseReady());
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    const got = try outcome(x.job);
    try testing.expect(got.network_error);
    try testing.expectEqual(@as(usize, 1), x.parser.calls);
    try testing.expectEqual(@as(usize, 0), fx.entries());
    // The next request for it goes to the network.
    try testing.expectEqualStrings("network", try lookFor(&fx, "http://b.test/page.html"));
}

test "orb1 job: a request waiting on a blocked response's key is sent to the network, never served it" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/waited.html");
    defer x.deinit();
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&html_cacheable)));
    x.push(html);
    x.finish();

    const r = try fx.request("http://b.test/waited.html");
    defer r.deinit();
    const waiter = try FetchJob.create(allocator, r, false, .{});
    defer waiter.destroy();
    waiter.can_wait_for_http_cache = true;
    try testing.expectEqualStrings("http_cache", tagOf(try waiter.start()));
    try testing.expect(!waiter.httpCacheReady(1_000));
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    _ = try outcome(x.job);
    try testing.expect(waiter.httpCacheReady(1_001));
    try testing.expectEqualStrings("network", tagOf(try waiter.resumeHttpCache()));
}

test "orb1 job: a cross-origin no-cors fetch() that is blocked resolves with a null body, and is not stored" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/data.html");
    defer x.deinit();
    x.request.destination = .empty;
    x.request.initiator_type = .fetch;
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&html_cacheable)));
    x.push(html);
    x.finish();
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    const got = try outcome(x.job);
    try testing.expect(!got.network_error);
    try testing.expect(got.body == null);
    try testing.expectEqual(@as(usize, 0), fx.entries());
}

test "orb1 job: a blocked cross-origin no-cors <link rel=prefetch> (destination \"\") gets a null body, not a network error, and is not stored" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/prefetch-info.py?key=e");
    defer x.deinit();
    x.request.destination = .empty;
    x.request.initiator = .prefetch;
    x.request.initiator_type = .link;
    try x.send();
    // text/plain "123": a Script, and a valid JSON text - blocked.
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{ .{ "Content-Type", "text/plain" }, .{ "Cache-Control", "max-age=3600" } })));
    x.push("123");
    x.finish();
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    const got = try outcome(x.job);
    try testing.expect(!got.network_error);
    try testing.expect(got.body == null);
    try testing.expectEqual(@as(usize, 0), fx.entries());
}

test "orb1 job: a no-cors font preload's font bytes are allowed and stored; HTML at a font destination is blocked" {
    var fx = try Fixture.init();
    defer fx.deinit();
    {
        const x = try Exchange.start(&fx, "http://b.test/font.woff2");
        defer x.deinit();
        x.request.destination = .font;
        x.request.initiator_type = .link;
        try x.send();
        try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{ .{ "Content-Type", "font/woff2" }, .{ "Cache-Control", "max-age=3600" } })));
        x.push("wOF2\x00\x01\x00\x00\x00\x00\x04\x00");
        x.finish();
        try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
        const got = try outcome(x.job);
        defer if (got.body) |b| allocator.free(b);
        try testing.expect(!got.network_error);
        try testing.expectEqual(@as(usize, 1), fx.entries());
    }
    {
        const x = try Exchange.start(&fx, "http://b.test/not-a-font.woff2");
        defer x.deinit();
        x.request.destination = .font;
        x.request.initiator_type = .link;
        try x.send();
        try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&html_cacheable)));
        x.push(html);
        x.finish();
        try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
        try testing.expect((try outcome(x.job)).network_error);
        try testing.expectEqual(@as(usize, 1), fx.entries());
    }
}

test "orb1 job: a cross-origin image is allowed on its first bytes, handed over with its body, and stored at its end" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/image.png");
    defer x.deinit();
    try x.send();
    // Labeled HTML, but an image: the head cannot decide, the bytes do.
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{ .{ "Content-Type", "text/html" }, .{ "Cache-Control", "max-age=3600" } })));
    x.push(png);
    x.finish();
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    try testing.expectEqual(@as(usize, 0), x.parser.calls);
    try testing.expectEqual(@as(usize, 1), fx.entries());
    var result = x.job.takeResult();
    defer result.deinit();
    try testing.expect(result.response.response_type == .@"opaque");
    try testing.expectEqualStrings("done", try lookFor(&fx, "http://b.test/image.png"));
}

test "orb1 job: a safelisted type is decided on its head - no wait, stored as it would have been" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/script.js");
    defer x.deinit();
    x.request.destination = .script;
    x.request.initiator_type = .script;
    try x.send();
    try testing.expectEqualStrings("done", tagOf(try x.headers(&.{ .{ "Content-Type", "text/javascript" }, .{ "Cache-Control", "max-age=3600" } })));
    x.push("var a = 1;");
    x.finish();
    try testing.expectEqual(@as(usize, 1), fx.entries());
    var result = x.job.takeResult();
    result.deinit();
}

test "orb1 job: same-origin and CORS responses are not checked" {
    var fx = try Fixture.init();
    defer fx.deinit();
    {
        const x = try Exchange.start(&fx, "http://a.test/same.html");
        defer x.deinit();
        try x.send();
        try testing.expectEqualStrings("done", tagOf(try x.headers(&html_cacheable)));
        var result = x.job.takeResult();
        result.deinit();
    }
    {
        const x = try Exchange.start(&fx, "http://b.test/cors.html");
        defer x.deinit();
        x.request.mode = .cors;
        try x.send();
        try testing.expectEqualStrings("done", tagOf(try x.headers(&.{ .{ "Content-Type", "text/html" }, .{ "Access-Control-Allow-Origin", "*" } })));
        var result = x.job.takeResult();
        result.deinit();
    }
}

test "orb1 job: step 15 reads the whole body - a script served as text/plain is allowed with its body whole; HTML as text/plain is blocked" {
    var fx = try Fixture.init();
    defer fx.deinit();
    {
        const x = try Exchange.start(&fx, "http://b.test/script.txt");
        defer x.deinit();
        x.request.destination = .script;
        x.request.initiator_type = .script;
        try x.send();
        try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{.{ "Content-Type", "text/plain" }})));
        // Its first bytes settle every signature at once - no image or
        // media - and the job reads on to the end, with no turn of its own.
        const chunk = @as([5000]u8, @splat(' '));
        x.push("var a = 1;");
        try testing.expect(!x.job.opaqueResponseReady());
        x.push(&chunk);
        x.push(&chunk);
        try testing.expect(!x.job.opaqueResponseReady());
        x.push("f(a);");
        x.finish();
        try testing.expect(x.job.opaqueResponseReady());
        try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
        try testing.expectEqual(@as(usize, 1), x.parser.calls);
        const got = try outcome(x.job);
        defer if (got.body) |b| allocator.free(b);
        try testing.expect(!got.network_error);
        try testing.expectEqual(@as(usize, 10 + 10_000 + 5), got.body.?.len);
        try testing.expect(std.mem.startsWith(u8, got.body.?, "var a = 1;"));
        try testing.expect(std.mem.endsWith(u8, got.body.?, "f(a);"));
    }
    {
        const x = try Exchange.start(&fx, "http://b.test/page.txt");
        defer x.deinit();
        try x.send();
        try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{.{ "Content-Type", "text/plain" }})));
        x.push(html);
        x.finish();
        try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
        try testing.expect((try outcome(x.job)).network_error);
    }
}

test "orb1 job: a body that fails before its first bytes are in is blocked" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/cut.bin");
    defer x.deinit();
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{.{ "Content-Type", "application/octet-stream" }})));
    x.push("\x00\x01");
    x.fail();
    try testing.expect(x.job.opaqueResponseReady());
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    try testing.expect((try outcome(x.job)).network_error);
}

test "orb1 job: a job that goes while the check waits stores nothing and leaks nothing" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/left.html");
    defer x.deinit();
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&html_cacheable)));
    x.push(html);
    x.finish();
    // `deinit` destroys the job with the check unanswered.
}

test "orb1 job: the blocking driver's whole body is checked at once - blocked HTML is not stored, an allowed image is" {
    var fx = try Fixture.init();
    defer fx.deinit();
    {
        const r = try fx.request("http://b.test/whole.html");
        defer r.deinit();
        const job = try FetchJob.create(allocator, r, false, .{});
        defer job.destroy();
        var parser: Parser = .{};
        defer parser.deinit();
        job.script_parser = parser.hook();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
        job.observeRequestSent();
        try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &html_cacheable, html))));
        try testing.expect((try outcome(job)).network_error);
        try testing.expectEqual(@as(usize, 0), fx.entries());
    }
    {
        const r = try fx.request("http://b.test/whole.png");
        defer r.deinit();
        const job = try FetchJob.create(allocator, r, false, .{});
        defer job.destroy();
        try testing.expectEqualStrings("network", tagOf(try job.start()));
        job.observeRequestSent();
        try testing.expectEqualStrings("done", tagOf(try job.resumeNetwork(try whole(200, &png_cacheable, png))));
        const got = try outcome(job);
        defer if (got.body) |b| allocator.free(b);
        try testing.expect(!got.network_error);
        try testing.expectEqualStrings(png, got.body.?);
        try testing.expectEqual(@as(usize, 1), fx.entries());
    }
}

test "orb1 job: #562 - a same-site cross-origin no-cors document prefetch is blocked and not stored, so the navigation to it asks the network" {
    var fx = try Fixture.init();
    defer fx.deinit();
    // preload/prefetch-document.html's request: <link rel=prefetch>, no as,
    // its crossOrigin misspelled so no CORS - no-cors, credentials include.
    const x = try Exchange.start(&fx, "http://www1.a.test/prefetch-info.py?key=k");
    defer x.deinit();
    x.request.destination = .empty;
    x.request.initiator = .prefetch;
    x.request.initiator_type = .link;
    x.request.credentials_mode = .include;
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&html_cacheable)));
    x.push("<!doctype html><script>prefetched</script>");
    x.finish();
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    // Destination "": a null body, not a network error ([ruling orb1-12]).
    const got = try outcome(x.job);
    try testing.expect(!got.network_error);
    try testing.expect(got.body == null);
    try testing.expectEqual(@as(usize, 0), fx.entries());

    // The popup's navigation, in the same partition (same site).
    const nav = try fx.request("http://www1.a.test/prefetch-info.py?key=k");
    defer nav.deinit();
    nav.mode = .navigate;
    nav.destination = .document;
    nav.initiator_type = null;
    nav.credentials_mode = .include;
    const job = try FetchJob.create(allocator, nav, false, .{});
    defer job.destroy();
    job.can_wait_for_http_cache = true;
    try testing.expectEqualStrings("network", tagOf(try job.start()));
}

test "orb1 job: a trickling text/plain body of dots is blocked on its first chunk - its body never has to end, and its transfer is cancelled" {
    var fx = try Fixture.init();
    defer fx.deinit();
    // fetch/api/abort/general.any.js's no-cors response
    // (web-platform-tests/wpt#66863): dots, one more every 10 ms, forever.
    const x = try Exchange.start(&fx, "http://b.test/infinite-slow-response.py");
    defer x.deinit();
    x.parser.streams = true;
    x.request.destination = .empty;
    x.request.initiator_type = .fetch;
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{.{ "Content-Type", "text/plain" }})));
    x.push(&@as([2048]u8, @splat('.')));
    try testing.expect(x.job.opaqueResponseReady());
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    // fetch(): a null body ([ruling orb1-12]); the parse was streamed, never
    // whole, and the transfer is over.
    const got = try outcome(x.job);
    try testing.expect(!got.network_error);
    try testing.expect(got.body == null);
    try testing.expectEqual(@as(usize, 1), x.parser.begun);
    try testing.expectEqual(@as(usize, 1), x.parser.released);
    try testing.expectEqual(@as(usize, 0), x.parser.calls);
    try testing.expect(x.cancelled);
    try testing.expectEqual(@as(usize, 0), fx.entries());
}

test "orb1 job: a large script trickling in as text/plain is allowed at its end, its body whole, parsed as it came" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/big-script.txt");
    defer x.deinit();
    x.parser.streams = true;
    x.request.destination = .script;
    x.request.initiator_type = .script;
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{.{ "Content-Type", "text/plain" }})));
    const line = "var a = 1; function f(x) { return x * 2; }\n";
    var sent: usize = 0;
    while (sent < 100_000) : (sent += line.len) {
        x.push(line);
        try testing.expect(!x.job.opaqueResponseReady());
    }
    x.finish();
    try testing.expect(x.job.opaqueResponseReady());
    try testing.expectEqualStrings("done", tagOf(try x.job.resumeOpaqueResponse()));
    const got = try outcome(x.job);
    defer if (got.body) |b| allocator.free(b);
    try testing.expect(!got.network_error);
    try testing.expectEqual(sent, got.body.?.len);
    try testing.expectEqual(@as(usize, 1), x.parser.finished);
    try testing.expectEqual(@as(usize, 0), x.parser.calls);
    try testing.expectEqual(@as(usize, 1), x.parser.released);
}

test "orb1 job: a job that goes mid-parse releases its stream" {
    var fx = try Fixture.init();
    defer fx.deinit();
    const x = try Exchange.start(&fx, "http://b.test/half-script.txt");
    defer x.deinit();
    x.parser.streams = true;
    try x.send();
    try testing.expectEqualStrings("opaque_response", tagOf(try x.headers(&.{.{ "Content-Type", "text/plain" }})));
    x.push("var a = 1;");
    try testing.expect(!x.job.opaqueResponseReady());
    try testing.expectEqual(@as(usize, 1), x.parser.begun);
    x.job.destroy();
    x.job = try FetchJob.create(allocator, x.request, false, .{});
    try testing.expectEqual(@as(usize, 1), x.parser.released);
}
