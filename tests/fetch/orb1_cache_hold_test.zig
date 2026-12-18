//! A held store (GitHub #569, [ruling orb1-3]): the HTTP cache keeps the
//! response HTTP fetch's opaque-response-safelist check has still to decide
//! about unpublished - and its in-flight record unsettled - until the fetch
//! commits it (allowed) or drops it (blocked). The check decides only after
//! the body's first 8096 bytes or its end, so a small body has ended, and
//! would have been published, before it is blocked. Driven through the
//! cache transaction as HTTP-network-or-cache fetch drives it:
//! - a whole body held is not stored until committed, and never if dropped;
//! - a body still arriving that ends before the verdict waits for it;
//! - a verdict before the body's end is kept at the end;
//! - a request for the key meanwhile waits, and after a drop asks the
//!   network - it is never answered with the dropped response.
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const cache = fetch.cache;
const Transaction = cache.Transaction;
const HeaderView = cache.HeaderView;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const NetworkContext = fetch.network.NetworkContext;
const body_pipe = fetch.internal.body_pipe;

const allocator = testing.allocator;
const t0: i64 = 1_800_000_000;
const cacheable = [_]Field{ .{ "Cache-Control", "max-age=600" }, .{ "Content-Type", "text/html" } };

const Field = struct { []const u8, []const u8 };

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
        r.network = &self.network;
        r.network_partition_key = try allocator.dupe(u8, "http://top.test");
        return r;
    }

    fn entries(self: *Fixture) usize {
        return self.network.http_cache.?.entryCount();
    }

    /// What `begin` answers a new request for `url` now: "hit", "network"
    /// or "wait".
    fn lookFor(self: *Fixture, url: []const u8, now: i64) ![]const u8 {
        const r = try self.request(url);
        defer r.deinit();
        const answer = try Transaction.beginWith(allocator, r, .{ .author = r.header_list.iterator() }, now, .{ .may_wait = true });
        return switch (answer) {
            .response => |hit| blk: {
                hit.deinit();
                break :blk "hit";
            },
            .network => |n| blk: {
                var t = n.transaction;
                t.deinit();
                break :blk "network";
            },
            .wait => |f| blk: {
                f.release();
                break :blk "wait";
            },
            else => "other",
        };
    }
};

/// The writer's own exchange up to its response: begin (the network), its
/// request out (registered in flight), and the response as the network
/// gave it - not yet handed to the cache.
fn begun(fx: *Fixture, url: []const u8) !struct { request: *InternalRequest, transaction: Transaction } {
    const r = try fx.request(url);
    errdefer r.deinit();
    switch (try Transaction.begin(allocator, r, .{ .author = r.header_list.iterator() }, t0)) {
        .network => |n| {
            var t = n.transaction;
            t.requestSent();
            return .{ .request = r, .transaction = t };
        },
        else => return error.TestExpectedNetwork,
    }
}

fn wholeResponse(body: []const u8) !*InternalResponse {
    const r = try InternalResponse.init(allocator);
    errdefer r.deinit();
    for (cacheable) |f| try r.header_list.append(f[0], f[1]);
    r.body = try fetch.internal.Body.fromBytes(allocator, body);
    return r;
}

const Streamed = struct {
    source: *body_pipe.PipeSource,
    cancelled: bool = false,

    fn cancel(context: *anyopaque) void {
        const self: *Streamed = @ptrCast(@alignCast(context));
        self.cancelled = true;
    }

    fn response(self: *Streamed) !*InternalResponse {
        self.source = try body_pipe.PipeSource.create(allocator);
        self.source.producer = .{ .context = self, .cancel = cancel };
        const pipe = try self.source.branch();
        const r = try InternalResponse.init(allocator);
        for (cacheable) |f| try r.header_list.append(f[0], f[1]);
        r.body = try fetch.internal.Body.fromPipe(allocator, pipe);
        return r;
    }
};

test "orb1 hold: a whole body held is stored only once committed - and a request meanwhile waits" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try begun(&fx, "http://b.test/whole");
    defer w.request.deinit();
    const handed = try w.transaction.afterNetworkWith(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try wholeResponse("<p>ok</p>"), t0, .{ .hold = true });
    defer handed.deinit();
    try testing.expect(w.transaction.isHolding());
    try testing.expectEqual(@as(usize, 0), fx.entries());
    try testing.expectEqualStrings("wait", try fx.lookFor("http://b.test/whole", t0 + 1));
    w.transaction.commit();
    try testing.expect(!w.transaction.isHolding());
    try testing.expectEqual(@as(usize, 1), fx.entries());
    try testing.expectEqualStrings("hit", try fx.lookFor("http://b.test/whole", t0 + 2));
    w.transaction.deinit();
    try testing.expectEqual(@as(usize, 1), fx.entries());
}

test "orb1 hold: a whole body held and dropped is never stored, and the request waiting asks the network" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try begun(&fx, "http://b.test/dropped");
    defer w.request.deinit();
    const handed = try w.transaction.afterNetworkWith(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try wholeResponse("<p>secret</p>"), t0, .{ .hold = true });
    defer handed.deinit();
    try testing.expectEqualStrings("wait", try fx.lookFor("http://b.test/dropped", t0 + 1));
    w.transaction.deinit();
    try testing.expectEqual(@as(usize, 0), fx.entries());
    try testing.expectEqualStrings("network", try fx.lookFor("http://b.test/dropped", t0 + 2));
}

test "orb1 hold: a small body that ends before the verdict is not stored until committed" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try begun(&fx, "http://b.test/small");
    defer w.request.deinit();
    var streamed: Streamed = .{ .source = undefined };
    const handed = try w.transaction.afterNetworkWith(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try streamed.response(), t0, .{ .hold = true });
    streamed.source.push("<p>ok</p>");
    streamed.source.finish();
    // Ended under 8 KiB, the check not done: nothing is published, and a
    // request for the key still waits.
    try testing.expectEqual(@as(usize, 0), fx.entries());
    try testing.expectEqualStrings("wait", try fx.lookFor("http://b.test/small", t0 + 1));
    w.transaction.commit();
    try testing.expectEqual(@as(usize, 1), fx.entries());
    try testing.expectEqualStrings("hit", try fx.lookFor("http://b.test/small", t0 + 2));
    handed.deinit();
    w.transaction.deinit();
}

test "orb1 hold: a small body that ends before the verdict and is dropped is never served" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try begun(&fx, "http://b.test/blocked");
    defer w.request.deinit();
    var streamed: Streamed = .{ .source = undefined };
    const handed = try w.transaction.afterNetworkWith(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try streamed.response(), t0, .{ .hold = true });
    streamed.source.push("<html>secret</html>");
    streamed.source.finish();
    try testing.expectEqualStrings("wait", try fx.lookFor("http://b.test/blocked", t0 + 1));
    // Blocked: the fetch drops the store, then its body.
    w.transaction.deinit();
    handed.deinit();
    try testing.expectEqual(@as(usize, 0), fx.entries());
    try testing.expectEqualStrings("network", try fx.lookFor("http://b.test/blocked", t0 + 2));
}

test "orb1 hold: a verdict before the body's end - kept, it is stored at the end; dropped, never, and its waiters go at once" {
    var fx = try Fixture.init();
    defer fx.deinit();
    {
        var w = try begun(&fx, "http://b.test/kept");
        defer w.request.deinit();
        var streamed: Streamed = .{ .source = undefined };
        const handed = try w.transaction.afterNetworkWith(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try streamed.response(), t0, .{ .hold = true });
        streamed.source.push("\x89PNG");
        w.transaction.commit();
        w.transaction.deinit();
        try testing.expectEqual(@as(usize, 0), fx.entries());
        streamed.source.push("rest");
        streamed.source.finish();
        try testing.expectEqual(@as(usize, 1), fx.entries());
        handed.deinit();
    }
    {
        var w = try begun(&fx, "http://b.test/gone");
        defer w.request.deinit();
        var streamed: Streamed = .{ .source = undefined };
        const handed = try w.transaction.afterNetworkWith(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try streamed.response(), t0, .{ .hold = true });
        streamed.source.push("<html>");
        try testing.expectEqualStrings("wait", try fx.lookFor("http://b.test/gone", t0 + 1));
        w.transaction.deinit();
        // Settled at the drop, before the body's end.
        try testing.expectEqualStrings("network", try fx.lookFor("http://b.test/gone", t0 + 2));
        streamed.source.push("more");
        streamed.source.finish();
        try testing.expectEqual(@as(usize, 1), fx.entries());
        handed.deinit();
    }
}

test "orb1 hold: no hold, no change - a body still arriving is published at its end" {
    var fx = try Fixture.init();
    defer fx.deinit();
    var w = try begun(&fx, "http://b.test/plain");
    defer w.request.deinit();
    defer w.transaction.deinit();
    var streamed: Streamed = .{ .source = undefined };
    const handed = try w.transaction.afterNetwork(allocator, w.request, .{ .author = w.request.header_list.iterator() }, try streamed.response(), t0);
    defer handed.deinit();
    try testing.expect(!w.transaction.isHolding());
    streamed.source.push("<p>");
    streamed.source.finish();
    try testing.expectEqual(@as(usize, 1), fx.entries());
}
