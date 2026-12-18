//! Fetch 2.6: a connection is identified by a key (the network partition
//! key), an origin and credentials, and "obtain a connection" reuses only a
//! connection whose key equals the request's, whose origin is the URL's and
//! whose credentials are the request's (steps 1.2-1.3). So a connection that
//! carried a credentialed request is never reused for an uncredentialed one,
//! nor for another top-level site's request - a server could link them - and
//! the HTTP/1.1 limits a Browser keeps per destination are kept per key
//! (GH #611, [rulings net11-1, net11-2]).
//!
//! Measured 2026-12-18 with a server that logs the connection each request
//! arrives on (wpt-results/lanes/net11/probes/611): Chrome 159, Firefox 161
//! and Safari 27.3 each open separate connections for a credentialed and an
//! anonymous fetch to one host and for two top-level sites' fetches to one
//! third-party host, reuse one within a key, and hold six requests per key -
//! six held credentialed requests, or six of another top-level site, delay
//! no request of another key.
//!
//! The signals are the transfer's own word on its connection (a reused
//! one's `connection_reused`) and the server's counts (HoldServer), never a
//! clock.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkScheduler = network.NetworkScheduler;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const HoldServer = @import("netthread1_hold_server.zig").HoldServer;
const give_up_mod = @import("give_up");

/// What a completion callback saw.
const Outcome = struct {
    calls: usize = 0,
    status: u16 = 0,
    err: ?NetworkError = null,
    connection_reused: ?bool = null,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.calls += 1;
        var response = result catch |err| {
            self.err = err;
            return;
        };
        defer response.deinit();
        self.status = response.status;
        self.connection_reused = response.connection_reused;
    }

    fn done(ctx: *anyopaque) bool {
        const self: *Outcome = @ptrCast(@alignCast(ctx));
        return self.calls > 0;
    }
};

const top_a = "http://a.test";
const top_b = "http://b.test";

/// A GET of `url` for `network`, under the connection key of a request whose
/// client's top-level site is `partition` and whose includeCredentials is
/// `credentials`.
fn get(url: []const u8, context: *network.NetworkContext, partition: ?[]const u8, credentials: bool) NetworkRequest {
    return .{
        .url = url,
        .method = "GET",
        .headers = &.{},
        .body = null,
        .network = context,
        .connection_key = .{ .partition = partition, .credentials = credentials },
    };
}

/// Pump until `done` holds, as an event loop would; a wait past the give-up
/// limit is a hang.
fn pumpUntil(scheduler: *NetworkScheduler, done: *const fn (*anyopaque) bool, ctx: *anyopaque) !void {
    var give_up = give_up_mod.Deadline.default();
    while (!done(ctx)) {
        try give_up.check("the transfers to end");
        _ = scheduler.pump();
        clock.sleep(std.time.ns_per_ms);
    }
}

/// One request to its end; its outcome.
fn run(scheduler: *NetworkScheduler, request: *const NetworkRequest) !Outcome {
    var outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, request, Outcome.record, &outcome);
    try pumpUntil(scheduler, Outcome.done, &outcome);
    try testing.expectEqual(@as(usize, 1), outcome.calls);
    try testing.expectEqual(@as(?NetworkError, null), outcome.err);
    try testing.expectEqual(@as(u16, 200), outcome.status);
    return outcome;
}

/// Wait until the server has seen `count` held requests arrive; a wait past
/// the give-up limit fails.
fn waitForHolds(server: *HoldServer, count: u32) !u32 {
    var give_up = give_up_mod.Deadline.default();
    while (server.holds.load(.acquire) < count) {
        try give_up.check("the held requests to reach the server");
        clock.sleep(std.time.ns_per_ms);
    }
    return server.holds.load(.acquire);
}

fn allDone(ctx: *anyopaque) bool {
    const outcomes: *[]Outcome = @ptrCast(@alignCast(ctx));
    for (outcomes.*) |o| if (o.calls == 0) return false;
    return true;
}

test "a credentialed and an anonymous request to one host never share a connection" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [256]u8 = undefined;
    const url = try server.url(&url_buf, "/mark");
    const credentialed = get(url, &context, top_a, true);
    const anonymous = get(url, &context, top_a, false);

    // The credentialed request opens a connection; the anonymous one, with
    // that connection idle in the pool, must not take it (obtain a
    // connection step 1.2: credentials is part of what a connection is).
    try testing.expectEqual(@as(?bool, false), (try run(&scheduler, &credentialed)).connection_reused);
    try testing.expectEqual(@as(?bool, false), (try run(&scheduler, &anonymous)).connection_reused);
    // Each reuses its own (step 1.3).
    try testing.expectEqual(@as(?bool, true), (try run(&scheduler, &credentialed)).connection_reused);
    try testing.expectEqual(@as(?bool, true), (try run(&scheduler, &anonymous)).connection_reused);
}

test "two top-level sites' requests to one third-party host never share a connection" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [256]u8 = undefined;
    const url = try server.url(&url_buf, "/mark");
    // The server is a third party to both top-level sites: a.test's
    // connection, idle, is never b.test's, whatever the credentials.
    for ([_]bool{ false, true }) |credentials| {
        const from_a = get(url, &context, top_a, credentials);
        const from_b = get(url, &context, top_b, credentials);
        try testing.expectEqual(@as(?bool, false), (try run(&scheduler, &from_a)).connection_reused);
        try testing.expectEqual(@as(?bool, false), (try run(&scheduler, &from_b)).connection_reused);
        try testing.expectEqual(@as(?bool, true), (try run(&scheduler, &from_a)).connection_reused);
        try testing.expectEqual(@as(?bool, true), (try run(&scheduler, &from_b)).connection_reused);
    }
    // A request with no client has no network partition key (Fetch 2.7
    // "determine the network partition key" step 3): its connections are
    // no top-level site's either.
    const keyless = get(url, &context, null, false);
    try testing.expectEqual(@as(?bool, false), (try run(&scheduler, &keyless)).connection_reused);
    try testing.expectEqual(@as(?bool, true), (try run(&scheduler, &keyless)).connection_reused);
}

test "requests under one key keep reusing one connection" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [256]u8 = undefined;
    const request = get(try server.url(&url_buf, "/mark"), &context, top_a, true);
    try testing.expectEqual(@as(?bool, false), (try run(&scheduler, &request)).connection_reused);
    for (0..5) |_| try testing.expectEqual(@as(?bool, true), (try run(&scheduler, &request)).connection_reused);
    // One connection reached the server for all six.
    try testing.expectEqual(@as(u32, 1), server.live.load(.acquire));
}

test "six held connections of one key hold back no request of another key" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [256]u8 = undefined;
    const url = try server.url(&url_buf, "/hold");
    // a.test's six anonymous connections to the host, all held.
    const held = get(url, &context, top_a, false);
    var outcomes: [9]Outcome = @splat(.{});
    for (outcomes[0..6]) |*outcome| _ = try scheduler.start(testing.allocator, &held, Outcome.record, outcome);
    try testing.expectEqual(@as(u32, 6), try waitForHolds(&server, 6));
    // A seventh of that key waits for one of them (the six per destination,
    // network_context.max_connections_per_host)...
    _ = try scheduler.start(testing.allocator, &held, Outcome.record, &outcomes[6]);
    try testing.expectEqual(@as(usize, 1), scheduler.waitingForSlot());
    // ...but a.test's credentialed request and b.test's anonymous one are
    // other keys, with six of their own: both reach the server now.
    const credentialed = get(url, &context, top_a, true);
    const other_site = get(url, &context, top_b, false);
    _ = try scheduler.start(testing.allocator, &credentialed, Outcome.record, &outcomes[7]);
    _ = try scheduler.start(testing.allocator, &other_site, Outcome.record, &outcomes[8]);
    try testing.expectEqual(@as(usize, 1), scheduler.waitingForSlot());
    try testing.expectEqual(@as(u32, 8), try waitForHolds(&server, 8));

    server.release();
    var all: []Outcome = &outcomes;
    try pumpUntil(&scheduler, allDone, @ptrCast(&all));
    for (outcomes) |o| {
        try testing.expectEqual(@as(usize, 1), o.calls);
        try testing.expectEqual(@as(?NetworkError, null), o.err);
    }
    try testing.expectEqual(@as(usize, 0), scheduler.inFlight());
}

test "a top-level navigation's three spare connections are its own key's" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [256]u8 = undefined;
    const url = try server.url(&url_buf, "/hold");
    const held = get(url, &context, top_a, true);
    var urgent = get(url, &context, top_a, true);
    urgent.urgent_start = true;
    var urgent_elsewhere = get(url, &context, top_b, true);
    urgent_elsewhere.urgent_start = true;

    // a.test's six, then its three spares past them (GH #523): all nine in
    // flight; a tenth urgent transfer of the key waits.
    var outcomes: [11]Outcome = @splat(.{});
    for (outcomes[0..6]) |*outcome| _ = try scheduler.start(testing.allocator, &held, Outcome.record, outcome);
    for (outcomes[6..9]) |*outcome| _ = try scheduler.start(testing.allocator, &urgent, Outcome.record, outcome);
    try testing.expectEqual(@as(u32, 9), try waitForHolds(&server, 9));
    _ = try scheduler.start(testing.allocator, &urgent, Outcome.record, &outcomes[9]);
    try testing.expectEqual(@as(usize, 1), scheduler.waitingForSlot());
    // b.test's navigation to the host spends none of a.test's spares.
    _ = try scheduler.start(testing.allocator, &urgent_elsewhere, Outcome.record, &outcomes[10]);
    try testing.expectEqual(@as(usize, 1), scheduler.waitingForSlot());
    try testing.expectEqual(@as(u32, 10), try waitForHolds(&server, 10));

    server.release();
    var all: []Outcome = &outcomes;
    try pumpUntil(&scheduler, allDone, @ptrCast(&all));
    for (outcomes) |o| {
        try testing.expectEqual(@as(usize, 1), o.calls);
        try testing.expectEqual(@as(?NetworkError, null), o.err);
    }
}

test "HTTP/2 known for one key's connections lifts no other key's six" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: HoldServer = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();

    var url_buf: [256]u8 = undefined;
    const url = try server.url(&url_buf, "/hold");
    // a.test's connections to the host answered over HTTP/2, as a head
    // records it (Chromium keys what it knows of a server's HTTP/2 support
    // by NetworkAnonymizationKey too: HttpServerProperties).
    var group_a: [network.network_context.max_group_key]u8 = undefined;
    var group_b: [network.network_context.max_group_key]u8 = undefined;
    const a = network.network_context.connectionGroupOf(&group_a, url, .{ .partition = top_a }).?;
    const b = network.network_context.connectionGroupOf(&group_b, url, .{ .partition = top_b }).?;
    try context.noteMultiplexed(a);
    try testing.expect(context.multiplexes(a));
    try testing.expect(!context.multiplexes(b));

    // b.test's transfers to the same host keep their six: the seventh waits.
    const from_b = get(url, &context, top_b, false);
    var outcomes: [7]Outcome = @splat(.{});
    for (&outcomes) |*outcome| _ = try scheduler.start(testing.allocator, &from_b, Outcome.record, outcome);
    try testing.expectEqual(@as(u32, 6), try waitForHolds(&server, 6));
    try testing.expectEqual(@as(usize, 1), scheduler.waitingForSlot());

    server.release();
    var all: []Outcome = &outcomes;
    try pumpUntil(&scheduler, allDone, @ptrCast(&all));
    for (outcomes) |o| {
        try testing.expectEqual(@as(usize, 1), o.calls);
        try testing.expectEqual(@as(?NetworkError, null), o.err);
    }
}
