//! An HTTP/2 connection opens, and each request goes out on it, as Chrome
//! 157's do (queue 248-H2, [ruling net2-13]).
//!
//! What a server reads of an HTTP/2 client before any request means
//! anything - the SETTINGS it sends, in order, the connection's
//! WINDOW_UPDATE, the pseudo-header fields' order - is the "Akamai" HTTP/2
//! fingerprint, written `settings|window|priority frames|pseudo order`.
//! Chrome 157's, measured with a frame echo (wpt-results/lanes/net2/probes/
//! fingerprint-248):
//!
//!     1:65536;2:0;4:6291456;6:262144|15663105|0|m,a,s,p
//!
//! HEADER_TABLE_SIZE 64 KiB, ENABLE_PUSH 0, INITIAL_WINDOW_SIZE 6 MiB,
//! MAX_HEADER_LIST_SIZE 256 KiB (net/http/http_network_session.cc
//! AddDefaultHttp2Settings), the connection window raised to 15 MiB
//! (kSpdySessionMaxRecvWindowSize: 15728640 - 65535), no PRIORITY frames,
//! and :method :authority :scheme :path (net/spdy/spdy_http_utils.cc
//! CreateSpdyHeadersFromHttpRequest).
//! Each request then carries RFC 9218's `priority` field from its internal
//! priority (fetch.internal.load_priority) - last, and only on HTTP/2.
//!
//! The requests here go through fetch - FetchJob's "fetch", main fetch and
//! HTTP-network-or-cache fetch - and a Browser's network stack to a TLS
//! server (net2_h2_server.zig) that logs the frames and fields it reads.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const InternalRequest = fetch.internal.InternalRequest;
const FetchJob = fetch.algorithms.FetchJob;
const kit = @import("kit_curl_share");
const http2 = @import("platform_options").http2;
const h2 = @import("net2_h2_server.zig");

const chrome_157 = "1:65536;2:0;4:6291456;6:262144|15663105|0|m,a,s,p";

const Outcome = struct {
    calls: usize = 0,
    status: u16 = 0,
    body_len: usize = 0,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        var response = result catch return;
        defer response.deinit();
        self.status = response.status;
        self.body_len = if (response.body) |body| body.len else 0;
    }
};

/// A server, and a Browser's network context and scheduler that reach it:
/// the requests a test sends share its connection pool.
const Harness = struct {
    server: *h2.Server,
    context: network.NetworkContext,
    scheduler: network.NetworkScheduler,

    fn init(self: *Harness, options: h2.Server.Options) !void {
        try network.globalInit();
        errdefer network.globalCleanup();
        self.server = try h2.Server.start(testing.allocator, options);
        errdefer self.server.deinit();
        self.context = network.NetworkContext.init(testing.allocator);
        errdefer self.context.deinit();
        try self.context.configure(.{ .ca_bundle_path = h2.root_pem });
        self.scheduler = network.NetworkScheduler.init(testing.allocator);
    }

    fn deinit(self: *Harness) void {
        self.scheduler.deinit();
        self.context.deinit();
        self.server.deinit();
        network.globalCleanup();
    }

    /// Run `request` through fetch up to the network, then send what fetch
    /// hands over to the server's `path`; wait for its response.
    fn send(self: *Harness, request: *InternalRequest, path: []const u8) !Outcome {
        const job = try FetchJob.create(testing.allocator, request, false, .{});
        defer job.destroy();
        const step = switch (try job.start()) {
            .network => |step| step,
            else => return error.TestExpectedNetworkStep,
        };
        var url_buf: [256]u8 = undefined;
        var wire = step.request.*;
        wire.url = try self.server.url(&url_buf, path);
        wire.network = &self.context;
        wire.cert_options = self.context.certOptions();
        var outcome: Outcome = .{};
        _ = try self.scheduler.start(testing.allocator, &wire, Outcome.record, &outcome);
        const deadline = clock.monotonicMillis() + 10_000;
        while (outcome.calls == 0) {
            if (clock.monotonicMillis() >= deadline) return error.TestTimedOut;
            _ = self.scheduler.pump();
            clock.sleep(std.time.ns_per_ms);
        }
        try testing.expectEqual(@as(u16, 200), outcome.status);
        return outcome;
    }

    /// The record of the request for `path`.
    fn record(self: *Harness, path: []const u8) !h2.Record {
        var buffer: [16]h2.Record = undefined;
        for (self.server.records(&buffer)) |r| if (std.mem.eql(u8, r.path(), path)) return r;
        return error.TestRequestNotRecorded;
    }
};

/// A document's request for `url`: same-origin as its page, its referrer.
fn documentRequest(url: []const u8) !*InternalRequest {
    const request = try InternalRequest.init(testing.allocator, url);
    errdefer request.deinit();
    try request.setOrigin("https://localhost");
    try request.setReferrerUrl("https://localhost/nav");
    return request;
}

fn stylesheet() !*InternalRequest {
    const request = try documentRequest("https://localhost/r/style.css");
    request.destination = .style;
    request.mode = .no_cors;
    request.initiator_type = .link;
    return request;
}

/// The fingerprint string of the first connection's frames, and its first
/// request's pseudo-header fields (`names`, one per line).
fn akamai(frames: []const h2.Frame, names: []const u8, buffer: []u8) ![]const u8 {
    var w: std.Io.Writer = .fixed(buffer);
    // SETTINGS: the client's first (not an ACK).
    for (frames) |frame| if (frame.kind == h2.frame_settings and frame.flags & 0x1 == 0) {
        for (frame.settingsSlice(), 0..) |setting, i| try w.print("{s}{d}:{d}", .{ if (i == 0) "" else ";", setting.id, setting.value });
        break;
    };
    try w.writeAll("|");
    // The connection's first WINDOW_UPDATE ("00" when none).
    for (frames) |frame| {
        if (frame.kind == h2.frame_window_update and frame.stream == 0) {
            try w.print("{d}", .{frame.increment});
            break;
        }
    } else try w.writeAll("00");
    try w.writeAll("|");
    // PRIORITY frames, as stream:exclusive:dependency:weight ("0": none).
    var priority_frames: usize = 0;
    for (frames) |frame| if (frame.kind == h2.frame_priority) {
        const p = frame.priority.?;
        try w.print("{s}{d}:{d}:{d}:{d}", .{ if (priority_frames == 0) "" else ",", frame.stream, @intFromBool(p.exclusive), p.dependency, p.weight });
        priority_frames += 1;
    };
    if (priority_frames == 0) try w.writeAll("0");
    try w.writeAll("|");
    var lines = std.mem.splitScalar(u8, names, '\n');
    var pseudo: usize = 0;
    while (lines.next()) |name| {
        if (name.len < 2 or name[0] != ':') continue;
        try w.print("{s}{c}", .{ if (pseudo == 0) "" else ",", name[1] });
        pseudo += 1;
    }
    return w.buffered();
}

test "an HTTP/2 connection opens as Chrome 157's: its SETTINGS, its WINDOW_UPDATE, the pseudo-header order" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    var harness: Harness = undefined;
    try harness.init(.{});
    defer harness.deinit();
    const request = try stylesheet();
    defer request.deinit();
    _ = try harness.send(request, "/r/style.css");

    var frame_buffer: [128]h2.Frame = undefined;
    const frames = harness.server.frames(&frame_buffer);
    const first = try harness.record("/r/style.css");
    var buffer: [256]u8 = undefined;
    try testing.expectEqualStrings(chrome_157, try akamai(frames, first.names(), &buffer));
    // In Chrome's order: SETTINGS, the connection's WINDOW_UPDATE, then the
    // first request's HEADERS.
    try testing.expect(frames.len >= 3);
    try testing.expectEqual(h2.frame_settings, frames[0].kind);
    try testing.expectEqual(h2.frame_window_update, frames[1].kind);
    try testing.expectEqual(@as(u32, 0), frames[1].stream);
    try testing.expectEqual(h2.frame_headers, frames[2].kind);
}

test "a stream's window is the SETTINGS one: a response's body brings no stream WINDOW_UPDATE" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    var harness: Harness = undefined;
    try harness.init(.{ .body = "body{}" });
    defer harness.deinit();
    for ([_][]const u8{ "/r/a.css", "/r/b.css" }) |path| {
        const request = try stylesheet();
        defer request.deinit();
        const outcome = try harness.send(request, path);
        try testing.expectEqual(@as(usize, 6), outcome.body_len);
    }
    // Chrome keeps each stream's receive window at the 6 MiB it announced
    // and updates it as the page reads the body (SpdyStream's
    // IncreaseRecvWindowSize at half the window); libcurl raised each
    // stream's 64 KiB to 10 MiB with a WINDOW_UPDATE on its response's
    // headers (lib/http2.c cf_h2_update_local_win).
    var frame_buffer: [128]h2.Frame = undefined;
    for (harness.server.frames(&frame_buffer)) |frame| {
        if (frame.kind == h2.frame_window_update) try testing.expectEqual(@as(u32, 0), frame.stream);
    }
}

test "each request's priority field on HTTP/2, as Chrome 157 sends it" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    var harness: Harness = undefined;
    try harness.init(.{});
    defer harness.deinit();

    const style = try stylesheet();
    defer style.deinit();
    _ = try harness.send(style, "/r/style.css");

    const script = try documentRequest("https://localhost/r/head.js");
    defer script.deinit();
    script.destination = .script;
    script.mode = .no_cors;
    script.initiator_type = .script;
    _ = try harness.send(script, "/r/head.js");

    const image = try documentRequest("https://localhost/r/i1.gif");
    defer image.deinit();
    image.destination = .image;
    image.mode = .no_cors;
    image.initiator_type = .img;
    _ = try harness.send(image, "/r/i1.gif");

    const fetched = try documentRequest("https://localhost/r/fetch-get");
    defer fetched.deinit();
    fetched.mode = .cors;
    fetched.initiator_type = .fetch;
    _ = try harness.send(fetched, "/r/fetch-get");

    const beacon = try documentRequest("https://localhost/r/beacon");
    defer beacon.deinit();
    beacon.mode = .no_cors;
    beacon.keepalive = true;
    beacon.initiator_type = .beacon;
    _ = try harness.send(beacon, "/r/beacon");

    // u=0: a stylesheet, HIGHEST and whole; u=1: a script, MEDIUM; "i": an
    // image, LOWEST (urgency 3, the default, is not written) and
    // incremental; "u=1, i": fetch(); "u=4, i": a beacon, IDLE.
    for ([_][2][]const u8{
        .{ "/r/style.css", "u=0" },
        .{ "/r/head.js", "u=1" },
        .{ "/r/i1.gif", "i" },
        .{ "/r/fetch-get", "u=1, i" },
        .{ "/r/beacon", "u=4, i" },
    }) |want| {
        const got = try harness.record(want[0]);
        try testing.expectEqualStrings(want[1], got.priority() orelse "(none)");
        // Last, after the request's own fields (spdy_http_utils.cc adds it
        // after the HttpRequestHeaders).
        try testing.expect(std.mem.endsWith(u8, got.names(), "\npriority\n"));
    }
}

test "each request's HEADERS carries Chrome's priority: weight by urgency, exclusive, on the newest open stream as urgent or more" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    var harness: Harness = undefined;
    try harness.init(.{});
    defer harness.deinit();
    // One request first, so the connection is up and known to be HTTP/2:
    // the five below share it (its stream has closed when they start).
    const warm = try stylesheet();
    defer warm.deinit();
    _ = try harness.send(warm, "/r/warm.css");

    // Five requests in flight at once, started one after another: a
    // stylesheet (urgency 0), a script (1), an image (3), fetch() (1) and
    // a beacon (4).
    harness.server.hold();
    const Kind = struct { path: []const u8, destination: fetch.internal.Destination, initiator_type: fetch.internal.InitiatorType };
    const kinds = [_]Kind{
        .{ .path = "/r/s.css", .destination = .style, .initiator_type = .link },
        .{ .path = "/r/s.js", .destination = .script, .initiator_type = .script },
        .{ .path = "/r/s.gif", .destination = .image, .initiator_type = .img },
        .{ .path = "/r/s-fetch", .destination = .empty, .initiator_type = .fetch },
        .{ .path = "/r/s-beacon", .destination = .empty, .initiator_type = .beacon },
    };
    var requests: [kinds.len]*InternalRequest = undefined;
    var jobs: [kinds.len]*FetchJob = undefined;
    var wires: [kinds.len]NetworkRequest = undefined;
    var outcomes: [kinds.len]Outcome = @splat(.{});
    var url_bufs: [kinds.len][256]u8 = undefined;
    var made: usize = 0;
    defer for (0..made) |i| {
        jobs[i].destroy();
        requests[i].deinit();
    };
    for (kinds, 0..) |kind, i| {
        var url_buf: [128]u8 = undefined;
        const url = try std.fmt.bufPrint(&url_buf, "https://localhost{s}", .{kind.path});
        requests[i] = try documentRequest(url);
        requests[i].destination = kind.destination;
        requests[i].mode = .no_cors;
        requests[i].initiator_type = kind.initiator_type;
        jobs[i] = FetchJob.create(testing.allocator, requests[i], false, .{}) catch |err| {
            requests[i].deinit();
            return err;
        };
        made += 1;
        const step = switch (try jobs[i].start()) {
            .network => |step| step,
            else => return error.TestExpectedNetworkStep,
        };
        wires[i] = step.request.*;
        wires[i].url = try harness.server.url(&url_bufs[i], kind.path);
        wires[i].network = &harness.context;
        wires[i].cert_options = harness.context.certOptions();
        const before = harness.server.counts().requests;
        _ = try harness.scheduler.start(testing.allocator, &wires[i], Outcome.record, &outcomes[i]);
        const deadline = clock.monotonicMillis() + 10_000;
        while (harness.server.counts().requests == before) {
            if (clock.monotonicMillis() >= deadline) return error.TestTimedOut;
            _ = harness.scheduler.pump();
            clock.sleep(std.time.ns_per_ms);
        }
    }

    var streams: [kinds.len]u32 = undefined;
    for (kinds, 0..) |kind, i| streams[i] = @intCast((try harness.record(kind.path)).stream);
    var frame_buffer: [128]h2.Frame = undefined;
    const frames = harness.server.frames(&frame_buffer);
    // Chromium net/spdy/http2_priority_dependencies.cc OnStreamCreation: the
    // parent is the newest open stream of the least urgent non-empty
    // urgency at or above the new stream's; weight is
    // Spdy3PriorityToHttp2Weight(urgency): 256, 220, 183, 147, 110.
    const want = [_]struct { weight: u16, parent: ?usize }{
        .{ .weight = 256, .parent = null }, // the stylesheet: nothing as urgent is open
        .{ .weight = 220, .parent = 0 }, // the script, on the stylesheet
        .{ .weight = 147, .parent = 1 }, // the image, on the script
        .{ .weight = 220, .parent = 1 }, // fetch(), on the script (urgency 1's newest)
        .{ .weight = 110, .parent = 2 }, // the beacon, on the image
    };
    for (want, 0..) |w, i| {
        const headers = for (frames) |frame| {
            if (frame.kind == h2.frame_headers and frame.stream == streams[i]) break frame;
        } else return error.TestHeadersNotLogged;
        const priority = headers.priority orelse return error.TestNoPriorityFields;
        try testing.expect(priority.exclusive);
        try testing.expectEqual(w.weight, priority.weight);
        try testing.expectEqual(if (w.parent) |p| streams[p] else 0, priority.dependency);
    }

    harness.server.release();
    const deadline = clock.monotonicMillis() + 10_000;
    for (&outcomes) |*outcome| while (outcome.calls == 0) {
        if (clock.monotonicMillis() >= deadline) return error.TestTimedOut;
        _ = harness.scheduler.pump();
        clock.sleep(std.time.ns_per_ms);
    };
}

test "a header block the server sends before its SETTINGS ACK may already use the table size Crane advertised" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    // Crane advertises Chrome's SETTINGS_HEADER_TABLE_SIZE, 65536. A server
    // that applies it to its encoder and sends a header block - with a
    // dynamic table size update to 65536 - before its SETTINGS ACK reaches
    // us (wptserve's HTTP/2 server does, on a fresh connection's interim
    // responses: resource-timing/interim-response-times.h2.html) is read as
    // Chrome reads it: Chrome sets its HPACK decoder's limit to the size it
    // advertises when the session starts (net/spdy/spdy_session.cc
    // SpdySession::InitializeInternal, UpdateHeaderDecoderTableSize). nghttp2
    // 1.70 raised the limit only at the ACK: COMPRESSION_ERROR, a failed fetch.
    var harness: Harness = undefined;
    try harness.init(.{ .table_update_before_ack = true, .body = "body{}" });
    defer harness.deinit();
    const request = try stylesheet();
    defer request.deinit();
    const outcome = try harness.send(request, "/r/early.css");
    try testing.expectEqual(@as(usize, 6), outcome.body_len);
}

test "a page's own priority field is the one that goes out" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    var harness: Harness = undefined;
    try harness.init(.{});
    defer harness.deinit();
    const request = try documentRequest("https://localhost/r/own");
    defer request.deinit();
    request.mode = .cors;
    request.initiator_type = .fetch;
    try request.header_list.append("priority", "u=5");
    _ = try harness.send(request, "/r/own");
    const got = try harness.record("/r/own");
    try testing.expectEqualStrings("u=5", got.priority() orelse "(none)");
    try testing.expectEqual(@as(u8, 1), got.priority_count);
}

test "HTTP/1.1 carries no priority field" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    var harness: Harness = undefined;
    try harness.init(.{ .protocols = .http1_only });
    defer harness.deinit();
    const request = try stylesheet();
    defer request.deinit();
    _ = try harness.send(request, "/r/style.css");
    const got = try harness.record("/r/style.css");
    try testing.expect(got.priority() == null);
}

test "kit/curl's HTTP/2 options are curl.h's" {
    const curl = fetch.network.curl_ffi;
    // hasdecl: curl.c is the @cImport of the curl.h the build links - the
    // zig-whatwg/curl fork's declares CURLOPT_STREAM_URGENCY, a system
    // libcurl's (-Dsystem-curl) does not.
    if (!@hasDecl(curl.c, "CURLOPT_STREAM_URGENCY")) return error.SkipZigTest;
    const options = kit.options;
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_HTTP2_SETTINGS), options.CURLOPT_HTTP2_SETTINGS);
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_HTTP2_CONNECTION_WINDOW), options.CURLOPT_HTTP2_CONNECTION_WINDOW);
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_HTTP2_PSEUDO_HEADER_ORDER), options.CURLOPT_HTTP2_PSEUDO_HEADER_ORDER);
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_STREAM_URGENCY), options.CURLOPT_STREAM_URGENCY);
    try testing.expectEqual(@as(c_long, curl.c.CURLURGENCY_INCREMENTAL), options.CURLURGENCY_INCREMENTAL);
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_HTTP1_CONNECTION_IN_PLACE), options.CURLOPT_HTTP1_CONNECTION_IN_PLACE);
}
