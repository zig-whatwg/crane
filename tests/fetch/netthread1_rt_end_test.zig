//! Resource Timing's responseEnd is the network's time (lane netthread1,
//! batch 2; [ruling netthread1-1] (3)).
//!
//! Fetch's processResponseEndOfBody takes "the unsafe shared current time"
//! when the body ends (fetch response handover step 4.1), and every browser
//! takes it where its network reads that end, not where the page's thread
//! gets to it: a 300 ms busy loop run right after fetch() left responseStart
//! and responseEnd at 1-3 ms after startTime in Chrome 158, Firefox 126 and
//! Safari 27.0.1 (lane netthread1's probe on chat2, 2026-11-30). With the
//! Browser's network thread Crane reads the end while its agent runs script;
//! this pins that the end time it reports is that read's.
//!
//! Decided by order, not by a clock: the agent runs no network step until
//! the network thread has published the transfer's end; only then does it
//! note the time and stay busy a while before delivering it. An end time
//! taken at delivery is after that note; the network's is before it.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const algorithms = fetch.algorithms;
const AsyncFetch = algorithms.AsyncFetch;
const AgentFetches = algorithms.AgentFetches;
const InternalRequest = fetch.internal.InternalRequest;
const TestServer = @import("test_server.zig").TestServer;

const Reports = struct {
    count: usize = 0,
    end_time: f64 = 0,

    fn reporter(self: *Reports) fetch.internal.request.TimingReporter {
        return .{ .context = self, .report = receive };
    }

    fn receive(context: *anyopaque, timing: *const fetch.internal.request.TimingReport) void {
        const self: *Reports = @ptrCast(@alignCast(context));
        self.count += 1;
        self.end_time = timing.timing_info.end_time;
    }
};

const Recorder = struct {
    done_calls: usize = 0,
    finished: bool = false,

    fn client(self: *Recorder) AsyncFetch.Client {
        return .{ .context = self, .done = done, .alive = alive, .gone = gone, .finished = finish };
    }

    fn done(context: *anyopaque, result: algorithms.FetchError!algorithms.FetchResult) void {
        const self: *Recorder = @ptrCast(@alignCast(context));
        self.done_calls += 1;
        var r = result catch return;
        r.deinit();
    }

    fn alive(_: *anyopaque) bool {
        return true;
    }

    fn gone(_: *anyopaque) void {}

    fn finish(context: *anyopaque) void {
        const self: *Recorder = @ptrCast(@alignCast(context));
        self.finished = true;
    }
};

/// Whether the network thread has published the end of a transfer of
/// `fetches` (read on the agent's thread, as its pump would).
fn endPublished(fetches: *AgentFetches) bool {
    for (fetches.scheduler.jobs.items) |job| {
        const ex = job.exchange;
        std.Io.Threaded.mutexLockUncancelable(&ex.mutex);
        defer std.Io.Threaded.mutexUnlock(&ex.mutex);
        if (ex.end != null) return true;
    }
    return false;
}

fn nowMs() f64 {
    return @as(f64, @floatFromInt(clock.monotonicNanos())) / std.time.ns_per_ms;
}

test "responseEnd is when the network had the body's end, not when a busy agent got to it" {
    try network.globalInit();
    defer network.globalCleanup();
    const server = try TestServer.start(testing.allocator);
    defer server.stop();
    var fetches = AgentFetches.init(testing.allocator);
    defer fetches.deinit();

    var base_buf: [128]u8 = undefined;
    const base = server.getBaseUrl(&base_buf);
    var url_buf: [256]u8 = undefined;
    const url = try std.fmt.bufPrint(&url_buf, "{s}/get", .{base});
    var reports: Reports = .{};
    const request = try InternalRequest.init(testing.allocator, url);
    try request.setOrigin(base);
    request.mode = .same_origin;
    request.initiator_type = .fetch;
    request.timing_reporter = reports.reporter();
    var recorder: Recorder = .{};
    _ = try AsyncFetch.start(testing.allocator, request, .{}, &fetches, recorder.client());

    // Until its transfer is handed to the network, the agent takes steps;
    // from then on it takes none until the end is published.
    const deadline = clock.monotonicMillis() + 10_000;
    while (fetches.scheduler.jobs.items.len == 0 and recorder.done_calls == 0 and clock.monotonicMillis() < deadline) {
        _ = fetches.pump();
        clock.sleep(std.time.ns_per_ms / 2);
    }
    try testing.expectEqual(@as(usize, 1), fetches.scheduler.jobs.items.len);
    while (!endPublished(&fetches) and clock.monotonicMillis() < deadline) clock.sleep(std.time.ns_per_ms / 2);
    try testing.expect(endPublished(&fetches));

    // The agent is busy past this point.
    const busy_from = nowMs();
    clock.sleep(50 * std.time.ns_per_ms);
    while (!recorder.finished and clock.monotonicMillis() < deadline) {
        _ = fetches.pump();
        clock.sleep(std.time.ns_per_ms / 2);
    }
    try testing.expect(recorder.finished);
    try testing.expectEqual(@as(usize, 1), reports.count);
    // The network's time: before the agent was busy.
    try testing.expect(reports.end_time > 0);
    try testing.expect(reports.end_time < busy_from);
}
