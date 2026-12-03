//! A service worker's answer sets the fetch's timing where the browsers set
//! it (lane swtiming1, GitHub #24; rulings swtiming1-1..3):
//!
//! - HTTP fetch step 3.5, a worker's response: the final network-request
//!   start time is the fetch event's dispatch time and the final
//!   network-response start time the moment fetch received the response
//!   (Chrome; w3c/resource-timing#119). The spec leaves both 0, so
//!   requestStart and responseStart read below fetchStart.
//! - HTTP fetch step 3, each hop a worker may see: the worker timing of an
//!   earlier hop goes (Chrome NavigationURLLoaderImpl::FollowRedirect, WebKit
//!   NetworkResourceLoader::continueWillSendRequest).
//! - HTTP fetch step 3.6, a fallback after the fetch event: the worker's
//!   timing info and start time are kept (Chrome, Safari).
const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const FetchJob = fetch.algorithms.FetchJob;
const InternalRequest = fetch.internal.InternalRequest;
const InternalResponse = fetch.internal.InternalResponse;
const ServiceWorkerTimingInfo = fetch.internal.ServiceWorkerTimingInfo;
const service_worker_fetch = fetch.internal.service_worker_fetch;
const getCurrentTimeMs = fetch.algorithms.http_fetch.getCurrentTimeMs;

/// Every request goes to the "service worker" the test plays - or, with
/// `handles` false, to none (Handle Fetch returns null at once).
const Workers = struct {
    handles: bool = true,
    call: ?*service_worker_fetch.Call = null,

    fn route(self: *Workers) fetch.internal.ServiceWorkerRoute {
        return .{ .context = self, .client = 3, .handle = handle };
    }

    fn handle(context: *anyopaque, _: *const InternalRequest, _: u64) std.mem.Allocator.Error!service_worker_fetch.Route.Start {
        const self: *Workers = @ptrCast(@alignCast(context));
        if (!self.handles) return .network;
        const call = try service_worker_fetch.Call.create(testing.allocator);
        self.call = call;
        return .{ .call = call };
    }

    fn answer(self: *Workers, value: service_worker_fetch.Call.Answer) void {
        const call = self.call.?;
        self.call = null;
        call.answer(value);
        call.release();
    }
};

fn request(workers: *Workers) !*InternalRequest {
    const made = try InternalRequest.init(testing.allocator, "https://a.test/x");
    errdefer made.deinit();
    try made.setOrigin("https://a.test");
    made.service_worker = workers.route();
    return made;
}

/// A worker's new Response(), with the service worker timing info Create
/// Fetch Event and Dispatch step 18 gives it (or none: a raced network
/// response's).
fn workerResponse(timing: ?ServiceWorkerTimingInfo) !*InternalResponse {
    const response = try InternalResponse.init(testing.allocator);
    response.status = 200;
    response.service_worker_timing_info = timing;
    return response;
}

/// The job's result's timing info after the worker answered `response`.
fn timingAfterResponse(response: *InternalResponse, received_after: *f64) !fetch.internal.FetchTimingInfo {
    var workers: Workers = .{};
    const req = try request(&workers);
    defer req.deinit();
    const job = try FetchJob.create(testing.allocator, req, false, .{});
    defer job.destroy();
    const step = try job.start();
    try testing.expect(step == .service_worker);
    workers.answer(.{ .response = .{ .response = response } });
    const answer = step.service_worker.take().?;
    received_after.* = getCurrentTimeMs();
    try testing.expect(try job.resumeServiceWorker(.{ .response = answer.response.response }) == .done);
    var result = job.takeResult();
    result.response.deinit();
    return result.timing_info;
}

test "swtiming1 HTTP fetch step 3.5: a worker's response has its fetch event's dispatch as its request start and the moment fetch received it as its response start" {
    var received_after: f64 = 0;
    var timing = try timingAfterResponse(try workerResponse(.{ .start_time = 100, .fetch_event_dispatch_time = 200 }), &received_after);
    defer timing.deinit();
    // requestStart: the fetch event's dispatch time (ruling swtiming1-3).
    try testing.expectEqual(@as(f64, 200), timing.final_network_request_start_time);
    // responseStart: when HTTP fetch step 3.5 received the response - after
    // the test handed it over, and before the job's result was taken.
    try testing.expect(timing.final_network_response_start_time >= received_after);
    try testing.expect(timing.final_network_response_start_time <= getCurrentTimeMs());
    // No interim response.
    try testing.expectEqual(@as(f64, 0), timing.first_interim_network_response_start_time);
}

test "swtiming1 HTTP fetch step 3.5: a response with no fetch event dispatch time has the moment fetch received it as both its request and its response start" {
    var received_after: f64 = 0;
    var timing = try timingAfterResponse(try workerResponse(null), &received_after);
    defer timing.deinit();
    try testing.expect(timing.final_network_response_start_time >= received_after);
    try testing.expectEqual(timing.final_network_response_start_time, timing.final_network_request_start_time);
}

test "swtiming1 HTTP fetch step 3: a hop a worker may see starts with no worker timing of an earlier hop" {
    var workers: Workers = .{ .handles = false };
    const req = try request(&workers);
    defer req.deinit();
    // A navigation's redirect hop: its request still "all" (manual
    // redirects keep the mode), its timing info holding the worker timing
    // the previous hop's worker left (a fallback's, or a response's).
    req.redirect_mode = .manual;
    const job = try FetchJob.create(testing.allocator, req, false, .{});
    defer job.destroy();
    job.timing_info.final_service_worker_start_time = 5;
    job.timing_info.service_worker_timing_info = .{ .start_time = 5, .fetch_event_dispatch_time = 6 };
    // Handle Fetch returns null for this hop: the network answers it.
    try testing.expect(try job.start() == .network);
    try testing.expectEqual(@as(f64, 0), job.timing_info.final_service_worker_start_time);
    try testing.expect(job.timing_info.service_worker_timing_info == null);
}

test "swtiming1 HTTP fetch step 3: a request whose service-workers mode is none keeps the timing info it has" {
    var workers: Workers = .{};
    const req = try request(&workers);
    defer req.deinit();
    // A subresource's hop after the network's redirect (step 4.2 made it
    // "none"): no worker sees it, and the worker that fell back on its first
    // hop is still the one that handled it.
    req.service_workers_mode = .none;
    const job = try FetchJob.create(testing.allocator, req, false, .{});
    defer job.destroy();
    job.timing_info.final_service_worker_start_time = 5;
    job.timing_info.service_worker_timing_info = .{ .start_time = 5, .fetch_event_dispatch_time = 6 };
    try testing.expect(try job.start() == .network);
    try testing.expectEqual(@as(f64, 5), job.timing_info.final_service_worker_start_time);
    try testing.expectEqual(@as(f64, 6), job.timing_info.service_worker_timing_info.?.fetch_event_dispatch_time);
}

test "swtiming1 HTTP fetch step 3.6: a fallback after the fetch event keeps the worker's timing info and start time for the network's response" {
    var workers: Workers = .{};
    const req = try request(&workers);
    defer req.deinit();
    const job = try FetchJob.create(testing.allocator, req, false, .{});
    defer job.destroy();
    const step = try job.start();
    try testing.expect(step == .service_worker);
    // Step 3.3's serviceWorkerStartTime, taken as the worker was asked.
    const start_time = job.service_worker_start_time;
    try testing.expect(start_time > 0);
    const timing: ServiceWorkerTimingInfo = .{ .start_time = start_time + 1, .fetch_event_dispatch_time = start_time + 2 };
    workers.answer(.{ .timing_info = timing });
    const answer = step.service_worker.take().?;
    try testing.expect(answer == .timing_info);
    // Step 4: the network answers it.
    try testing.expect(try job.resumeServiceWorker(.{ .timing_info = answer.timing_info }) == .network);
    try testing.expectEqual(start_time, job.timing_info.final_service_worker_start_time);
    const kept = job.timing_info.service_worker_timing_info.?;
    try testing.expectEqual(timing.start_time, kept.start_time);
    try testing.expectEqual(timing.fetch_event_dispatch_time, kept.fetch_event_dispatch_time);
}

test "swtiming1 HTTP fetch step 3: a fallback with no fetch event (Handle Fetch returned null) records no worker timing" {
    var workers: Workers = .{};
    const req = try request(&workers);
    defer req.deinit();
    const job = try FetchJob.create(testing.allocator, req, false, .{});
    defer job.destroy();
    const step = try job.start();
    workers.answer(.fallback);
    _ = step.service_worker.take().?;
    try testing.expect(try job.resumeServiceWorker(.fallback) == .network);
    try testing.expectEqual(@as(f64, 0), job.timing_info.final_service_worker_start_time);
    try testing.expect(job.timing_info.service_worker_timing_info == null);
}

/// Whether a navigation of `url` from a container of `origin`, answered by a
/// worker with a response of `kind` (its own timing allow passed flag
/// `passed`, its Timing-Allow-Origin `tao` if any), keeps the timing
/// allowed for the container.
fn navigationTimingAllowed(origin: []const u8, url: []const u8, kind: fetch.internal.ResponseType, passed: bool, tao: ?[]const u8) !bool {
    var workers: Workers = .{};
    const req = try InternalRequest.init(testing.allocator, url);
    defer req.deinit();
    try req.setOrigin(origin);
    req.service_worker = workers.route();
    req.mode = .navigate;
    req.redirect_mode = .manual;
    req.destination = .iframe;
    const job = try FetchJob.create(testing.allocator, req, false, .{});
    defer job.destroy();
    const step = try job.start();
    try testing.expect(step == .service_worker);
    const response = try InternalResponse.init(testing.allocator);
    response.status = 200;
    response.response_type = kind;
    response.timing_allow_passed = passed;
    try response.addUrl(url);
    if (tao) |value| try response.header_list.append("Timing-Allow-Origin", value);
    workers.answer(.{ .response = .{ .response = response } });
    const answer = step.service_worker.take().?;
    try testing.expect(try job.resumeServiceWorker(.{ .response = answer.response.response }) == .done);
    var result = job.takeResult();
    defer result.deinit();
    return !req.timing_allow_failed;
}

test "swtiming1 HTTP fetch step 3.5: a worker's response to a cross-origin navigation keeps the container's timing only with a Timing-Allow-Origin that names it" {
    // The worker of the navigated origin fetched it itself: a basic
    // response, its own timing allow check passed - but the container is
    // another origin (ruling swtiming1-5; Chromium ServiceWorkerMainResource
    // Loader::StartResponse, Gecko CheckTimingAllowedForOrigin).
    try testing.expect(!try navigationTimingAllowed("https://a.test", "https://b.test/x", .basic, true, null));
    try testing.expect(try navigationTimingAllowed("https://a.test", "https://b.test/x", .basic, true, "https://a.test"));
    try testing.expect(try navigationTimingAllowed("https://a.test", "https://b.test/x", .basic, true, "*"));
    try testing.expect(!try navigationTimingAllowed("https://a.test", "https://b.test/x", .basic, true, "https://c.test"));
    // The worker's own fetch failed its check: no header brings it back.
    try testing.expect(!try navigationTimingAllowed("https://a.test", "https://b.test/x", .basic, false, "*"));
    // A constructed Response for another origin's container is no different.
    try testing.expect(!try navigationTimingAllowed("https://a.test", "https://b.test/x", .default, false, null));
}

test "swtiming1 HTTP fetch step 3.5: a worker's response to a same-origin navigation keeps the timing allowed, a constructed Response's too" {
    try testing.expect(try navigationTimingAllowed("https://a.test", "https://a.test/x", .basic, true, null));
    // A constructed Response's flag starts unset in Crane; Blink's
    // FetchResponseData starts it passed (timing_allow_passed_(true)).
    try testing.expect(try navigationTimingAllowed("https://a.test", "https://a.test/x", .default, false, null));
}
