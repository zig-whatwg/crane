//! A top-level navigation is not held behind its destination's six busy
//! HTTP/1.1 connections (GH #523, [ruling net8-1]): its transfer
//! (NetworkRequest.urgent_start) may open one of three spare connections
//! past the six, as Firefox's urgent start does
//! (network.http.max-urgent-start-excessive-connections-per-host,
//! nsHttpConnectionMgr::AtActiveConnectionLimit). Every other transfer -
//! a child navigable's navigation included - keeps the six, and the
//! destination never has more than nine.
//!
//! The signals are the server's counts and the scheduler's count of
//! transfers waiting for a slot, never a clock: a transfer that waits is
//! marked so on the agent's thread before it is handed to the network
//! thread (NetworkScheduler.startJob), and only the thread's hand-off of a
//! slot clears the mark. Each wait for the server has a bound (10 s) no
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
const HoldServer = @import("netthread1_hold_server.zig").HoldServer;

const six = network.network_context.max_connections_per_host;
const spares = network.network_context.urgent_spare_connections_per_host;

/// Wait until `counter` reaches `want`, at most `limit_ms`.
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

/// Deliver until every outcome has its answer, at most `limit_ms`.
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

fn expectAllAnswered(outcomes: []const Outcome) !void {
    for (outcomes) |o| {
        try testing.expectEqual(@as(usize, 1), o.calls);
        try testing.expectEqual(@as(?NetworkError, null), o.err);
        try testing.expectEqual(@as(u16, 200), o.status);
    }
}

/// The parts of a test: a server, a Browser's network context, an agent's
/// scheduler.
const Rig = struct {
    server: HoldServer = undefined,
    context: network.NetworkContext = undefined,
    scheduler: NetworkScheduler = undefined,
    hold_buf: [64]u8 = undefined,
    mark_buf: [64]u8 = undefined,

    fn start(self: *Rig) !void {
        try self.server.start();
        errdefer self.server.stop();
        self.context = network.NetworkContext.init(testing.allocator);
        self.scheduler = NetworkScheduler.init(testing.allocator);
    }

    /// The scheduler's transfers end before the context they ran in, and the
    /// context's connections close before the server stops.
    fn stop(self: *Rig) void {
        self.server.release();
        self.scheduler.deinit();
        self.context.deinit();
        self.server.stop();
    }

    /// A request the server holds until `release`: an image that hangs.
    fn hold(self: *Rig) !NetworkRequest {
        return .{ .url = try self.server.url(&self.hold_buf, "/hold"), .method = "GET", .headers = &.{}, .body = null, .network = &self.context };
    }

    /// A request the server counts as it arrives and answers at once.
    fn mark(self: *Rig) !NetworkRequest {
        return .{ .url = try self.server.url(&self.mark_buf, "/mark"), .method = "GET", .headers = &.{}, .body = null, .network = &self.context };
    }
};

/// What http_fetch makes of a top-level navigation's request (mode
/// "navigate", destination "document").
fn topLevelNavigation(request: NetworkRequest) NetworkRequest {
    var r = request;
    r.navigation = true;
    r.urgent_start = true;
    return r;
}

/// What it makes of a child navigable's (destination "iframe").
fn childNavigation(request: NetworkRequest) NetworkRequest {
    var r = request;
    r.navigation = true;
    return r;
}

test "a top-level navigation's request reaches a destination whose six connections hold hanging requests; an ordinary request still waits" {
    try network.globalInit();
    defer network.globalCleanup();
    var rig: Rig = .{};
    try rig.start();
    defer rig.stop();

    var outcomes: [six + 2]Outcome = @splat(.{});
    const hold = try rig.hold();
    for (outcomes[0..six]) |*o| _ = try rig.scheduler.start(testing.allocator, &hold, Outcome.record, o);
    try testing.expect(waitFor(&rig.server.holds, six, 10_000));

    // An ordinary request waits for one of the six.
    const plain = try rig.mark();
    _ = try rig.scheduler.start(testing.allocator, &plain, Outcome.record, &outcomes[six]);
    try testing.expectEqual(@as(usize, 1), rig.scheduler.waitingForSlot());

    // The navigation's goes out on a spare connection, the six still held.
    const navigation = topLevelNavigation(try rig.mark());
    _ = try rig.scheduler.start(testing.allocator, &navigation, Outcome.record, &outcomes[six + 1]);
    const reached = waitFor(&rig.server.marks, 1, 10_000);
    const ordinary_waited = rig.scheduler.waitingForSlot() == 1;
    try testing.expectEqual(@as(u32, six), rig.server.holds.load(.acquire));

    rig.server.release();
    pumpUntilAll(&rig.scheduler, &outcomes, 10_000);
    try testing.expect(reached);
    try testing.expect(ordinary_waited);
    try expectAllAnswered(&outcomes);
}

test "a child navigable's navigation waits for one of its destination's six like any request" {
    try network.globalInit();
    defer network.globalCleanup();
    var rig: Rig = .{};
    try rig.start();
    defer rig.stop();

    var outcomes: [six + 1]Outcome = @splat(.{});
    const hold = try rig.hold();
    for (outcomes[0..six]) |*o| _ = try rig.scheduler.start(testing.allocator, &hold, Outcome.record, o);
    try testing.expect(waitFor(&rig.server.holds, six, 10_000));

    // An iframe's navigation: no spare connection for it.
    const frame = childNavigation(try rig.mark());
    _ = try rig.scheduler.start(testing.allocator, &frame, Outcome.record, &outcomes[six]);
    try testing.expectEqual(@as(usize, 1), rig.scheduler.waitingForSlot());
    try testing.expectEqual(@as(u32, 0), rig.server.marks.load(.acquire));

    // The six end: it goes.
    rig.server.release();
    pumpUntilAll(&rig.scheduler, &outcomes, 10_000);
    try expectAllAnswered(&outcomes);
    try testing.expectEqual(@as(u32, 1), rig.server.marks.load(.acquire));
}

test "a destination never has more than nine transfers: three navigations take the spares, a fourth waits" {
    try network.globalInit();
    defer network.globalCleanup();
    var rig: Rig = .{};
    try rig.start();
    defer rig.stop();

    var outcomes: [six + spares + 1]Outcome = @splat(.{});
    const hold = try rig.hold();
    for (outcomes[0..six]) |*o| _ = try rig.scheduler.start(testing.allocator, &hold, Outcome.record, o);
    try testing.expect(waitFor(&rig.server.holds, six, 10_000));

    // Three navigations that hang too: each on a spare connection.
    const hanging_navigation = topLevelNavigation(try rig.hold());
    for (outcomes[six..][0..spares]) |*o| _ = try rig.scheduler.start(testing.allocator, &hanging_navigation, Outcome.record, o);
    const spares_used = waitFor(&rig.server.holds, six + spares, 10_000);

    // A fourth navigation: nine are in flight, so it waits.
    const navigation = topLevelNavigation(try rig.mark());
    _ = try rig.scheduler.start(testing.allocator, &navigation, Outcome.record, &outcomes[six + spares]);
    const fourth_waited = rig.scheduler.waitingForSlot() == 1;
    const marks_while_nine = rig.server.marks.load(.acquire);

    rig.server.release();
    pumpUntilAll(&rig.scheduler, &outcomes, 10_000);
    try testing.expect(spares_used);
    try testing.expect(fourth_waited);
    try testing.expectEqual(@as(u32, 0), marks_while_nine);
    try testing.expectEqual(@as(u32, six + spares), rig.server.holds.load(.acquire));
    try expectAllAnswered(&outcomes);
}
