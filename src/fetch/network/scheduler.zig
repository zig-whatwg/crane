//! The network scheduler: every asynchronous transfer, driven by one libcurl
//! multi handle, a step at a time from the event loop.
//!
//! `LibcurlBackend.send` blocks in `curl_easy_perform` until its response has
//! arrived, and everything on the thread - script, timers, other fetches -
//! waits with it. A transfer started here instead is added to the multi
//! handle, and `pump` moves every transfer as far as its sockets allow
//! without waiting (`curl_multi_perform`), then hands each one that finished
//! to its completion callback. The event loop calls `pump` once per turn.
//!
//! The design is WebKit's curl port (`CurlRequestScheduler`,
//! `Source/WebCore/platform/network/curl/`), less its thread: a scheduler owns
//! the multi handle and the map from easy handle to client; a transfer is
//! finalized exactly once, whether it completed or was cancelled; the easy
//! handle is removed outside curl's own iteration; and the completion reaches
//! its requester as a separate step - WebKit's `callOnMainThread`, here the
//! caller's own task queueing. WebKit runs the multi handle on a network
//! thread. Here each agent - the window agent, and each worker on its own
//! thread - has a scheduler of its own (fetch.algorithms.AgentFetches, on the
//! agent's host), driven from that agent's event loop, so it needs no lock.
//! The transfers of one Browser share its connections all the same: each
//! joins its request's network context's connection share.
//!
//! A transfer is the same `Transfer` a blocking send performs, so a request is
//! configured and its response built one way on both paths.

const std = @import("std");
const Allocator = std.mem.Allocator;
const clock = @import("clock");
const curl = @import("curl_ffi.zig");
const curl_backend = @import("curl_backend.zig");
const backend = @import("backend.zig");
const Transfer = curl_backend.Transfer;
const NetworkRequest = backend.NetworkRequest;
const NetworkResponse = backend.NetworkResponse;
const NetworkError = backend.NetworkError;
const network_context = @import("network_context.zig");
const NetworkContext = network_context.NetworkContext;

const log = std.log.scoped(.network_scheduler);

/// Called once when a transfer ends, with its response or the reason there is
/// none. The response is the callee's. It runs inside `pump`, so it must not
/// block; it may start and cancel other transfers.
pub const Completion = *const fn (context: ?*anyopaque, result: NetworkError!NetworkResponse) void;

/// Who hears a streamed transfer: its response as soon as the headers are
/// in, its body as it arrives, and how it ended. Each runs inside `pump`,
/// never inside a curl call; each may start and cancel transfers, this one
/// included - after cancelling it, nothing more is heard.
pub const StreamClient = struct {
    context: ?*anyopaque,
    /// The response's status and header fields are in. The response has no
    /// body - that comes through `data` - and is the callee's.
    head: *const fn (context: ?*anyopaque, response: NetworkResponse) void,
    /// More of the body. Borrowed for the call.
    data: *const fn (context: ?*anyopaque, bytes: []const u8) void,
    /// The transfer is over: the body ended cleanly, or why not. The last
    /// call. A transfer that failed before its headers were in ends here
    /// without a `head`.
    end: *const fn (context: ?*anyopaque, result: NetworkError!void) void,
    /// How many bytes of the body have arrived so far, before their content
    /// codings were undone (`data` hands on decoded bytes): the body info's
    /// encoded size (HTTP-network fetch 18.1.1.1.8). Called before each
    /// `data` and once more before `end` - the last bytes, a gzip trailer
    /// say, may decode to nothing.
    encoded: ?*const fn (context: ?*anyopaque, total: u64) void = null,
};

pub const NetworkScheduler = struct {
    allocator: Allocator,
    /// Who hears that the network has something for this scheduler's agent:
    /// the agent's event loop, whose wait it ends (its TaskSink). Null: no
    /// one - the agent finds it at its next `pump`.
    wake: ?Wake = null,
    /// Made on the first `start`.
    multi: ?*curl.CURLM = null,
    /// Every transfer not yet finalized: in the multi handle, or waiting out
    /// a retry's backoff.
    jobs: std.ArrayListUnmanaged(*Job) = .empty,

    /// A wake target: `wake` may be called from any thread, until the
    /// scheduler lets it go (`setWake`, `deinit`), which then calls
    /// `release` (the reference the target was handed with), if any.
    pub const Wake = struct {
        context: *anyopaque,
        wake: *const fn (context: *anyopaque) void,
        release: ?*const fn (context: *anyopaque) void = null,
    };

    /// Who to wake when the network has something for this agent (null:
    /// no one). The previous target is let go.
    pub fn setWake(self: *NetworkScheduler, target: ?Wake) void {
        if (self.wake) |old| if (old.release) |release| release(old.context);
        self.wake = target;
    }

    /// A transfer the scheduler drives, and who hears when it ends.
    pub const Job = struct {
        /// The transfer's allocator, which made this job too.
        allocator: Allocator,
        transfer: *Transfer,
        /// Who hears it: the whole response at the end, or a stream.
        client: union(enum) {
            complete: struct { callback: Completion, context: ?*anyopaque },
            stream: StreamClient,
        },
        /// A streamed transfer's `head` has been delivered.
        head_delivered: bool = false,
        /// Attempts that ended without a connection.
        attempt: u8 = 0,
        /// In the multi handle. False while a retry waits for `retry_at_ns`,
        /// and once the transfer has ended.
        running: bool = false,
        retry_at_ns: i128 = 0,
        /// Receiving is paused (`pause`): curl reads nothing more from the
        /// socket until `unpause`.
        paused: bool = false,
        /// How the last attempt ended, from the moment curl reports it until
        /// `pump` delivers it.
        ended: ?curl.CURLcode = null,
        /// Waiting for one of its destination's connection slots
        /// (network_context.max_connections_per_host, Browser-wide): not in
        /// the multi handle yet. `pump` starts it, in turn, once one is free.
        slot_wait: bool = false,
        /// When it began to wait (the monotonic clock, ns).
        slot_wait_since_ns: i128 = 0,
        /// The context whose slot it holds or waits for; null when it is not
        /// limited (a request with no context - a unit test's - or no
        /// destination, a URL `destinationOf` cannot read).
        network: ?*NetworkContext = null,
        destination_buf: [network_context.max_host_key]u8 = undefined,
        destination_len: usize = 0,

        fn destination(self: *const Job) []const u8 {
            return self.destination_buf[0..self.destination_len];
        }

        /// One of its destination's slots, if one is free or it needs none.
        /// Out of memory it goes ahead: a slot not recorded is a connection
        /// too many, never a transfer that cannot start.
        fn takeSlot(self: *Job) bool {
            const context = self.network orelse return true;
            return context.tryTakeConnectionSlot(self.destination(), self) catch true;
        }

        fn releaseSlot(self: *Job) void {
            if (self.network) |context| context.releaseConnectionSlot(self);
        }

        /// The response came over `version`: an HTTP/2 destination shares one
        /// connection among all its requests, so they take no slots from now
        /// on (Chromium's HttpStreamFactory hands an existing SPDY session's
        /// streams out without a socket).
        fn noteVersion(self: *Job, version: backend.HttpVersion) void {
            if (version != .http_2) return;
            const context = self.network orelse return;
            context.noteMultiplexed(self.destination()) catch {};
        }
    };

    pub fn init(allocator: Allocator) NetworkScheduler {
        return .{ .allocator = allocator };
    }

    /// Cancel every transfer, with no callbacks, and close the multi handle.
    pub fn deinit(self: *NetworkScheduler) void {
        self.setWake(null);
        while (self.jobs.items.len > 0) self.cancel(self.jobs.items[self.jobs.items.len - 1]);
        self.jobs.deinit(self.allocator);
        if (self.multi) |multi| _ = curl.multi_cleanup(multi);
        self.multi = null;
    }

    /// Start a transfer for `request`, whose response `on_complete` receives.
    /// The transfer and the response are made with `allocator`. It is under
    /// way when this returns, but only `pump` delivers its end; and `request`
    /// is not needed after this returns - the transfer copies what curl reads.
    pub fn start(
        self: *NetworkScheduler,
        allocator: Allocator,
        request: *const NetworkRequest,
        on_complete: Completion,
        context: ?*anyopaque,
    ) NetworkError!*Job {
        return self.startJob(allocator, request, .{ .complete = .{ .callback = on_complete, .context = context } });
    }

    /// Start a transfer for `request` whose response `client` hears as it
    /// arrives: headers first, then the body in pieces. Otherwise as `start`.
    pub fn startStreaming(
        self: *NetworkScheduler,
        allocator: Allocator,
        request: *const NetworkRequest,
        client: StreamClient,
    ) NetworkError!*Job {
        return self.startJob(allocator, request, .{ .stream = client });
    }

    fn startJob(
        self: *NetworkScheduler,
        allocator: Allocator,
        request: *const NetworkRequest,
        client: @FieldType(Job, "client"),
    ) NetworkError!*Job {
        // The transfer first: making it takes curl's global state if no
        // process holds it yet, which the multi handle needs too.
        const transfer = try Transfer.create(allocator, request, .{});
        errdefer transfer.destroy();
        const multi = self.multi orelse blk: {
            const m = curl.multi_init() orelse return NetworkError.OutOfMemory;
            self.multi = m;
            break :blk m;
        };

        const job = allocator.create(Job) catch return NetworkError.OutOfMemory;
        errdefer allocator.destroy(job);
        job.* = .{
            .allocator = allocator,
            .transfer = transfer,
            .client = client,
        };
        // HTTP/1.x connections to one destination are limited per Browser
        // (network_context.max_connections_per_host): the context counts
        // them, across its agents' schedulers.
        if (request.network) |context| {
            if (network_context.destinationOf(&job.destination_buf, request.url)) |found| {
                job.network = context;
                job.destination_len = found.len;
            }
        }
        self.jobs.append(self.allocator, job) catch return NetworkError.OutOfMemory;
        errdefer _ = self.jobs.pop();

        // Emulated network latency (CDP Network.emulateNetworkConditions*):
        // hold the transfer in the scheduler without blocking the event loop,
        // starting it from `pump` once `retry_at_ns` elapses.
        if (request.emulated_latency_ms > 0) {
            job.retry_at_ns = monotonicNs() + @as(i128, request.emulated_latency_ms) * std.time.ns_per_ms;
        }

        // Every slot of its destination is taken (network_context.
        // ConnectionSlots: a freed slot is handed to the oldest waiter at
        // once, so a transfer started later never finds it free): it waits,
        // in order, for `pump` to start it. Fetch "obtain a connection" has
        // not begun, so none of its connection timing has either (step 4.1
        // sets the domain lookup start time when the lookup starts).
        if (!job.takeSlot()) {
            job.slot_wait = true;
            job.slot_wait_since_ns = monotonicNs();
            return job;
        }
        if (job.retry_at_ns > 0) return job;
        if (!self.addToMulti(job)) {
            job.releaseSlot();
            return NetworkError.OutOfMemory;
        }

        kick(multi, transfer);
        return job;
    }

    /// The clock the scheduler reads: retry backoffs and slot waits.
    fn monotonicNs() i128 {
        return clock.monotonicNanos();
    }

    /// Start an attempt of `job`'s transfer: into the multi handle, running.
    fn addToMulti(self: *NetworkScheduler, job: *Job) bool {
        job.transfer.prepareAttempt();
        if (curl.multi_add_handle(self.multi.?, job.transfer.handle) != curl.CURLM_OK) return false;
        job.running = true;
        return true;
    }

    /// Rounds `kick` gives a new transfer to put its request on the wire, and
    /// the longest each waits for its sockets.
    const kick_rounds = 4;
    const kick_wait_ms = 1;

    /// Get a new transfer under way - resolve, connect, send its request - as
    /// far as that goes without waiting. A browser's network thread would;
    /// left for the next pump, the request would not leave until the script
    /// that made it had finished, and a long task would count against a
    /// timeout time the server never had (xhr/xhr-timeout-longtask.any.js).
    /// A non-blocking connect is not writable within the `perform` that
    /// started it, so this goes a few rounds - perform, then ask the sockets
    /// without waiting - and stops once the request is sent. Across a DNS
    /// lookup or a TLS handshake it gets no further than those allow. What
    /// ends here is delivered by `pump`: nothing is read from the queue.
    fn kick(multi: *curl.CURLM, transfer: *Transfer) void {
        var round: usize = 0;
        while (round < kick_rounds) : (round += 1) {
            var still_running: c_int = 0;
            _ = curl.multi_perform(multi, &still_running);
            var sent: c_long = 0;
            _ = curl.easy_getinfo(transfer.handle, curl.c.CURLINFO_REQUEST_SIZE, &sent);
            if (sent > 0 or still_running == 0) return;
            var ready: c_int = 0;
            _ = curl.multi_poll(multi, kick_wait_ms, &ready);
        }
    }

    /// Wait at most `ms` for a socket of any transfer to be ready, moving no
    /// transfer: `pump` does the reading. Returns at once with nothing in
    /// flight. The kick's wait (`kick_wait_ms`), for `AgentFetches.catchUp`.
    pub fn waitForSockets(self: *NetworkScheduler, ms: u32) void {
        const multi = self.multi orelse return;
        if (self.jobs.items.len == 0) return;
        var wait_ms: u32 = ms;
        const now = monotonicNs();
        for (self.jobs.items) |job| {
            if (job.running or job.slot_wait or job.ended != null or job.retry_at_ns == 0) continue;
            const remaining_ns = job.retry_at_ns - now;
            if (remaining_ns <= 0) return;
            const remaining_ms: u32 = @intCast(@min(@as(i128, wait_ms), @divTrunc(remaining_ns + std.time.ns_per_ms - 1, std.time.ns_per_ms)));
            wait_ms = @min(wait_ms, remaining_ms);
        }
        var ready: c_int = 0;
        _ = curl.multi_poll(multi, @intCast(wait_ms), &ready);
    }

    /// End `job` now. Its callback never runs, and what it received is
    /// dropped. Safe from a completion callback, including for a job that
    /// ended in the same `pump` and has not been delivered yet. `job` must not
    /// have been delivered: its callback is the end of it.
    pub fn cancel(self: *NetworkScheduler, job: *Job) void {
        const index = self.indexOf(job) orelse return;
        _ = self.jobs.orderedRemove(index);
        if (job.running) _ = curl.multi_remove_handle(self.multi.?, job.transfer.handle);
        job.releaseSlot();
        job.transfer.destroy();
        job.allocator.destroy(job);
    }

    /// Stop receiving `job`'s body for now - its reader is behind. curl
    /// stops reading the socket (CURLPAUSE_RECV), so the peer is held back
    /// by TCP flow control; what curl already read is still delivered. Not
    /// from inside a curl callback.
    pub fn pause(self: *NetworkScheduler, job: *Job) void {
        if (self.indexOf(job) == null or job.paused) return;
        job.paused = true;
        if (job.running) _ = curl.easy_pause(job.transfer.handle, curl.CURLPAUSE_RECV);
    }

    /// Go on receiving after `pause`. curl may hand over bytes it held
    /// before this returns; they wait for the next `pump`, as all do.
    pub fn unpause(self: *NetworkScheduler, job: *Job) void {
        if (self.indexOf(job) == null or !job.paused) return;
        job.paused = false;
        if (job.running) _ = curl.easy_pause(job.transfer.handle, curl.CURLPAUSE_CONT);
    }

    /// Transfers not yet finalized.
    pub fn inFlight(self: *const NetworkScheduler) usize {
        return self.jobs.items.len;
    }

    /// Transfers waiting for a connection slot (counted in `inFlight`).
    pub fn waitingForSlot(self: *const NetworkScheduler) usize {
        var n: usize = 0;
        for (self.jobs.items) |job| {
            if (job.slot_wait) n += 1;
        }
        return n;
    }

    /// Move every transfer as far as it can go without waiting, and deliver
    /// the ones that finished. Returns whether any callback ran.
    pub fn pump(self: *NetworkScheduler) bool {
        const multi = self.multi orelse return false;
        if (self.jobs.items.len == 0) return false;

        const now = monotonicNs();
        // A transfer waiting for a connection slot starts once it holds one:
        // a transfer that ended - this agent's, or another agent's of the
        // Browser - handed its slot to its destination's oldest waiter, and
        // a transfer started since (by the script a completion ran, before
        // this pump) could not take it.
        // Its wait goes with its measurements (Transfer.queue_wait_ms): the
        // connection's times start after it, and Resource Timing shows it
        // between fetchStart and domainLookupStart, as a stalled request.
        for (self.jobs.items) |job| {
            if (!job.slot_wait or !job.takeSlot()) continue;
            job.slot_wait = false;
            job.transfer.queue_wait_ms = @as(f64, @floatFromInt(now - job.slot_wait_since_ns)) / std.time.ns_per_ms;
            // Not added (out of memory) or still waiting on emulated latency:
            // the loop below starts it once `retry_at_ns <= now`.
            if (job.retry_at_ns <= now) _ = self.addToMulti(job);
        }

        // A retry whose backoff has run out goes back in the multi handle.
        for (self.jobs.items) |job| {
            if (job.running or job.slot_wait or job.ended != null or job.retry_at_ns > now) continue;
            _ = self.addToMulti(job);
        }

        var still_running: c_int = 0;
        _ = curl.multi_perform(multi, &still_running);

        // Note what ended. A message does not survive the removal of its
        // handle, so each is read out first; and no callback runs while curl
        // is iterating its queue.
        while (true) {
            var queued: c_int = 0;
            const msg = curl.multi_info_read(multi, &queued) orelse break;
            if (msg.msg != curl.CURLMSG_DONE) continue;
            const handle: *curl.CURL = @ptrCast(msg.easy_handle orelse continue);
            const result = msg.data.result;
            const job = for (self.jobs.items) |j| {
                if (j.running and j.transfer.handle == handle) break j;
            } else continue;
            _ = curl.multi_remove_handle(multi, handle);
            job.running = false;
            job.ended = result;
        }

        // A connection that failed goes back for another attempt, if it has
        // one left, before anything is delivered.
        for (self.jobs.items) |job| {
            const result = job.ended orelse continue;
            const backoff_ns = Transfer.retryBackoffNs(result, job.attempt) orelse continue;
            job.ended = null;
            job.attempt += 1;
            job.retry_at_ns = monotonicNs() + backoff_ns;
            log.debug("{s} {s}: connection failed, retrying in {d}ms", .{ job.transfer.method, job.transfer.url, backoff_ns / std.time.ns_per_ms });
        }

        // Deliver one thing at a time, finding the next afresh each time: a
        // callback may cancel a job it has not heard from yet, or start one
        // that takes a freed job's address. A streamed transfer's headers and
        // body go before its end.
        var delivered = false;
        while (self.nextToDeliver()) |job| {
            delivered = true;
            switch (job.client) {
                .stream => |client| {
                    if (!job.head_delivered and (job.transfer.headersComplete() or job.ended != null)) {
                        // A transfer that ended cleanly mid-header-block:
                        // the connection's close ends the block. (One that
                        // failed - curl refusing a header line with a NUL
                        // in it, say - is the failure it is.)
                        const closed_cleanly = if (job.ended) |result| result == curl.CURLE_OK else false;
                        if (job.transfer.headersComplete() or (closed_cleanly and job.transfer.endHeadersAtClose())) {
                            job.head_delivered = true;
                            const head = job.transfer.head() catch |err| {
                                self.finalize(job);
                                client.end(client.context, err);
                                continue;
                            };
                            job.noteVersion(head.http_version);
                            client.head(client.context, head);
                            continue;
                        }
                    }
                    if (job.head_delivered and job.transfer.bodyReceived().len > 0) {
                        // Taken out first: the callback may cancel this very
                        // job, which frees the transfer.
                        const bytes = job.allocator.dupe(u8, job.transfer.bodyReceived()) catch {
                            self.finalize(job);
                            client.end(client.context, NetworkError.OutOfMemory);
                            continue;
                        };
                        const allocator = job.allocator;
                        defer allocator.free(bytes);
                        job.transfer.consumeBody();
                        if (client.encoded) |encoded| encoded(client.context, job.transfer.encodedBodyBytes());
                        client.data(client.context, bytes);
                        continue;
                    }
                    const result = job.ended.?;
                    const outcome = job.transfer.outcome(result);
                    const encoded_total = job.transfer.encodedBodyBytes();
                    self.finalize(job);
                    if (client.encoded) |encoded| encoded(client.context, encoded_total);
                    client.end(client.context, outcome);
                },
                .complete => |client| {
                    const result = job.ended.?;
                    const response = job.transfer.finish(result);
                    if (response) |r| job.noteVersion(r.http_version) else |_| {}
                    self.finalize(job);
                    client.callback(client.context, response);
                },
            }
        }
        return delivered;
    }

    /// The next job with something to deliver: a streamed transfer's headers
    /// or body, or any transfer's end.
    fn nextToDeliver(self: *const NetworkScheduler) ?*Job {
        for (self.jobs.items) |job| {
            switch (job.client) {
                .stream => {
                    if (!job.head_delivered and job.transfer.headersComplete()) return job;
                    if (job.head_delivered and job.transfer.bodyReceived().len > 0) return job;
                },
                .complete => {},
            }
            if (job.ended != null) return job;
        }
        return null;
    }

    /// Take `job` - no longer in the multi handle - out of the scheduler and
    /// free it, before its last callback runs.
    fn finalize(self: *NetworkScheduler, job: *Job) void {
        if (job.running) _ = curl.multi_remove_handle(self.multi.?, job.transfer.handle);
        job.releaseSlot();
        const index = self.indexOf(job).?;
        _ = self.jobs.orderedRemove(index);
        job.transfer.destroy();
        job.allocator.destroy(job);
    }

    fn indexOf(self: *const NetworkScheduler, job: *const Job) ?usize {
        for (self.jobs.items, 0..) |j, i| {
            if (j == job) return i;
        }
        return null;
    }
};
