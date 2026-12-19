//! The network scheduler: an agent's side of its transfers. Each agent - the
//! window agent, and each worker on its own thread - has one
//! (fetch.algorithms.AgentFetches, on the agent's host), and hears its
//! transfers from its event loop's network step, `pump`.
//!
//! The transfers themselves run on the Browser's network thread
//! (`NetworkThread` below, lane netthread1): resolving, connecting, sending and
//! receiving go on while the agent runs script, as every browser's network
//! does (Chromium's network service, Gecko's socket thread, WebKit curl's
//! curlThread). A transfer started here is configured on the agent's thread
//! (curl_backend's Transfer: a request is configured, and its response built,
//! one way on every path) and handed to the thread; what the thread receives
//! it publishes in the transfer's Exchange and lists in this scheduler's
//! Port, which wakes the agent's event loop (`setWake`); `pump` hands each
//! client what arrived, in the order it arrived - never inside a curl call,
//! never on another thread. A request with no network context (a unit
//! test's) runs on a network thread of this scheduler's own.
//!
//! The scheduler's contract is what it was when it drove its own multi handle
//! from the event loop (WebKit's curl port, CurlRequestScheduler, then less
//! its thread): a transfer is finalized exactly once, completed or cancelled;
//! the completion reaches its requester as a separate step - WebKit's
//! callOnMainThread, here the caller's own task queueing.
//!
//! ## The network thread
//!
//! A Browser's network thread: every transfer of the Browser - its windows',
//! its frames' and its workers' - moves here, while their agents run script
//! (lane netthread1, queue items 64 and 86; [ruling netthread1-1]).
//!
//! Fetch runs "in parallel" (Fetch 4.1 main fetch; HTTP-network fetch's
//! "obtain a connection"), and every browser runs its network off the page's
//! thread: Chromium's network service, in process on its dedicated
//! "NetworkService" thread with an IO message pump (content/browser/
//! network_service_instance_impl.cc, GetNetworkServiceDedicatedThread,
//! CreateInProcessNetworkService); Gecko's "Socket Thread"
//! (netwerk/base/nsSocketTransportService2.cpp, nsSocketTransportService::Run
//! -> DoPollIteration -> Poll, woken by a PollableEvent); WebKit's curl port,
//! whose CurlRequestScheduler drives every transfer on one "curlThread"
//! (Source/WebCore/platform/network/curl/CurlRequestScheduler.cpp: add ->
//! startTransfer + startOrWakeUpThread, workerThread's executeTasks / poll /
//! perform / readInfo -> completeTransfer). This is WebKit curl's shape,
//! reproduced, not copied: one curl multi handle per Browser (kit/curl
//! multi.zig), driven only by this thread.
//!
//! What runs here is the TRANSFER: resolving, connecting, TLS, sending,
//! receiving (curl's callbacks: curl_backend's CallbackContext, content
//! codings undone as the body arrives - Chromium's network service does too,
//! URLRequestHttpJob::SetUpSourceStream), the response's head and end read
//! from curl, the Browser's connection slots (a slot given back goes to its
//! destination's oldest waiter, which starts at once), CDP's emulated
//! latency. What an agent hears stays the
//! agent's: every Fetch algorithm and every task run on its own thread, from
//! its event loop's network step (NetworkScheduler.pump).
//!
//! The seam:
//! - an `Exchange` per transfer, counted (the agent's job, the thread, and a
//!   port's list while it holds news): what the thread has PUBLISHED and the
//!   agent not yet taken - the response's head, decoded body bytes, the end -
//!   under its own lock, and what the agent asks (cancelled, its reader
//!   paused);
//! - a `Port` per agent scheduler, counted: the exchanges with news, in the
//!   order the news came, and the agent's wake target (its event loop's
//!   TaskSink), told on the first news since the agent last looked - so a
//!   response that arrives while the loop waits ends the wait (queue 86).
//!
//! Lifetimes ([ruling netthread1-1]; lesson architecture-an-answer-from-
//! another-thread-can-outlive-the-loop-its-owner-waits-on.md): nothing that
//! crosses holds an engine resource - exchanges carry bytes and
//! NetworkResponse values made with the thread's allocator (the Browser's:
//! NetworkContext.allocator, thread-safe), which outlives every agent and
//! the thread. The agent ends its jobs (cancel) and closes its port before
//! it goes; nothing reaches it after that. The thread is the context's,
//! stopped and joined at the context's end, after every agent's.
//!
//! A response's body waits for its agent at most `max_buffered` bytes: past
//! that the thread stops reading it (CURLPAUSE_RECV) until the agent takes
//! what it has - Chromium's network service reads into a 2 MiB data pipe and
//! waits while it is full (services/network/url_loader.cc,
//! URLLoader::ContinueOnResponseStarted, GetDataPipeDefaultAllocationSize(
//! kLargerSizeIfPossible); URLLoader::ReadMore, MOJO_RESULT_SHOULD_WAIT).
//!
//! A body crosses without a copy of its own. Chromium's network service reads
//! straight into the data pipe's shared buffer and the renderer reads straight
//! out of it (mojo's two-phase BeginWriteData / BeginReadData,
//! URLLoader::ReadMore, ResponseBodyLoader); here the buffer curl's writes
//! fill (the transfer's) moves to the exchange whole, the agent hands its
//! client slices of it, and the emptied buffer goes back to the thread to be
//! filled again (`Exchange.spare`). A body's bytes are copied once on each
//! side - into the transfer by curl's write, out by the agent's client - as
//! when the agent drove curl itself, and a steady stream allocates nothing
//! (cost pair costpair-b14b57373: fetch.loopback-stream's instructions 1.292
//! when the exchange copied the body into buffers of its own, grown as it
//! came, and the agent copied each piece again; [ruling netthread1-2]).

const std = @import("std");
const Allocator = std.mem.Allocator;
const platform = @import("platform");
const curl_backend = @import("curl_backend.zig");
const backend = @import("backend.zig");
const Transfer = curl_backend.Transfer;
const NetworkRequest = backend.NetworkRequest;
const NetworkResponse = backend.NetworkResponse;
const NetworkError = backend.NetworkError;
const network_context = @import("network_context.zig");
const kit_curl = @import("kit_curl_share");
const Multi = kit_curl.multi.Multi;
const NetworkContext = network_context.NetworkContext;

const log = std.log.scoped(.network_scheduler);

/// Each transfer's way through the scheduler and the network thread, one
/// line per step on the `network_scheduler` scope at debug level (lane
/// netpend1, GitHub #119): queued (with a connection slot or waiting for
/// one), handed a slot, added to curl, curl's end, head read, over, and what
/// the agent took when - with the monotonic time in ms, the transfer's
/// address as its name and its destination. A build
/// that enables the scope at debug (`std_options.log_scope_levels`) prints
/// it; every other build compiles the lines out, arguments included: each
/// call stands behind `traced`.
const traced = std.log.logEnabled(.debug, .network_scheduler);

fn traceMs() u64 {
    return platform.monotonicNow().ns / std.time.ns_per_ms;
}

/// The transfer's URL, cut short, for a trace line.
fn traceUrl(ex: *const Exchange) []const u8 {
    const t = ex.transfer orelse return "?";
    return t.url[0..@min(t.url.len, 160)];
}

fn lock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexLockUncancelable(mutex);
}

fn unlock(mutex: *std.Io.Mutex) void {
    std.Io.Threaded.mutexUnlock(mutex);
}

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
    /// What the network thread read as the transfer ended: called just
    /// before `end`. Fetch's end time is its `at_ns` - every browser stamps
    /// responseEnd where its network reads the body's end, not where the
    /// page's thread gets to it (lane netthread1) - and its `requests_sent`
    /// says whether the network already resent the request
    /// (FetchJob.retryEmptyResponse).
    ended: ?*const fn (context: ?*anyopaque, end: Ended) void = null,

    pub const Ended = struct {
        /// When the network thread saw the transfer end (the monotonic
        /// clock, ns).
        at_ns: u64,
        /// How many times curl sent the request: 2 when libcurl itself
        /// resent a reused connection's request that received nothing
        /// (curl_backend `Transfer.requestsSent`).
        requests_sent: u32,
    };
};

pub const NetworkScheduler = struct {
    allocator: Allocator,
    /// Where the network thread lists this agent's news; made on the first
    /// `start` (or `setWake`).
    port: ?*Port = null,
    /// A wake target given before the port was made: the port takes it.
    wake: ?Wake = null,
    /// Every transfer not yet finalized.
    jobs: std.ArrayListUnmanaged(*Job) = .empty,
    /// The network thread of the requests that carry no network context (a
    /// unit test's): this scheduler's own, made on first use.
    private_thread: ?*NetworkThread = null,
    /// How many `pump`s are running: a client's callback may pump again
    /// (a nested wait). Only the outermost gives delivered buffers back.
    pump_depth: u32 = 0,

    /// A wake target: the agent's event loop, whose wait the network ends
    /// when it has something for the agent (`WakeTarget`).
    pub const Wake = WakeTarget;

    /// The agent's record of a transfer the network thread drives, and who
    /// hears it.
    pub const Job = struct {
        /// The caller's allocator, which made this job.
        allocator: Allocator,
        exchange: *Exchange,
        /// Who hears it: the whole response at the end, or a stream.
        client: union(enum) {
            complete: struct { callback: Completion, context: ?*anyopaque },
            stream: StreamClient,
        },
        /// A streamed transfer's `head` has been delivered.
        head_delivered: bool = false,
        /// Its reader asked the network to stop (`pause`).
        paused: bool = false,
    };

    pub fn init(allocator: Allocator) NetworkScheduler {
        return .{ .allocator = allocator };
    }

    /// Cancel every transfer, with no callbacks; close the port, which lets
    /// the wake target go; end this scheduler's own network thread, if it
    /// made one.
    pub fn deinit(self: *NetworkScheduler) void {
        while (self.jobs.items.len > 0) self.cancel(self.jobs.items[self.jobs.items.len - 1]);
        self.jobs.deinit(self.allocator);
        if (self.port) |port| {
            port.close();
            port.release();
            self.port = null;
        }
        if (self.wake) |old| if (old.release) |release| release(old.context);
        self.wake = null;
        if (self.private_thread) |thread| thread.destroy();
        self.private_thread = null;
    }

    /// Who to wake when the network has something for this agent (null:
    /// no one); the previous target is let go.
    pub fn setWake(self: *NetworkScheduler, target: ?Wake) void {
        if (self.port) |port| return port.setWake(target);
        if (self.wake) |old| if (old.release) |release| release(old.context);
        self.wake = target;
    }

    /// The port, made on first use with `allocator` - the network thread's
    /// (the Browser's, NetworkContext.allocator): the port's last reference
    /// may go on that thread, with the last exchange that names it.
    fn ensurePort(self: *NetworkScheduler, allocator: Allocator) NetworkError!*Port {
        if (self.port) |port| return port;
        const port = Port.create(allocator) catch return NetworkError.OutOfMemory;
        self.port = port;
        const target = self.wake;
        self.wake = null;
        port.setWake(target);
        return port;
    }

    /// The network thread `request`'s transfer runs on: its Browser's, or -
    /// with no network context - this scheduler's own.
    /// curl's global state must be initialized first (Transfer.create does).
    fn threadFor(self: *NetworkScheduler, request: *const NetworkRequest) NetworkError!*NetworkThread {
        if (request.network) |context| return context.networkThread() orelse NetworkError.Unknown;
        if (self.private_thread) |thread| return thread;
        const thread = NetworkThread.create(self.allocator) catch return NetworkError.OutOfMemory;
        self.private_thread = thread;
        return thread;
    }

    /// Start a transfer for `request`, whose response `on_complete` receives.
    /// The job is made with `allocator`; the transfer and the response with
    /// the network thread's. It is under way when this returns, but only
    /// `pump` delivers its end; and `request` is not needed after this
    /// returns - the transfer copies what curl reads.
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
        // Configured here, on the agent's thread, with the network thread's
        // allocator (the Browser's: NetworkContext.allocator; a context-less
        // request's, this scheduler's); driven from the hand-over on by the
        // network thread alone. Made first: it takes curl's global state,
        // which the thread's multi handle needs too.
        const thread_allocator = if (request.network) |context| context.allocator else self.allocator;
        const port = try self.ensurePort(thread_allocator);
        const transfer = try Transfer.create(thread_allocator, request, .{});
        const thread = self.threadFor(request) catch |err| {
            transfer.destroy();
            return err;
        };
        const ex = thread.allocator.create(Exchange) catch {
            transfer.destroy();
            return NetworkError.OutOfMemory;
        };
        ex.* = .{
            .allocator = thread.allocator,
            .thread = thread,
            .port = port.retain(),
            .streamed = client == .stream,
            .navigation = request.navigation,
            .slot_ask = .{
                .class = if (request.urgent_start) .urgent else .normal,
                // Its internal priority (Fetch "fetch" step 15), as on the
                // HTTP/2 wire: its place among its destination's waiters.
                .urgency = if (request.priority) |p| p.urgency else network_context.default_urgency,
            },
            .transfer = transfer,
        };
        // From here the exchange's end frees the transfer.
        errdefer ex.release();
        // HTTP/1.x connections to one destination under one connection key
        // are limited per Browser (network_context.max_connections_per_host,
        // connectionGroupOf): the context counts them, across its agents.
        if (request.network) |context| {
            if (network_context.connectionGroupOf(&ex.destination_buf, request.url, request.connection_key)) |found| {
                ex.network = context;
                ex.destination_len = found.len;
            }
        }
        const now = platform.monotonicNow().ns;
        // Emulated network latency (CDP Network.emulateNetworkConditions*):
        // the thread holds the transfer until `start_at_ns`.
        if (request.emulated_latency_ms > 0) ex.start_at_ns = now + @as(u64, request.emulated_latency_ms) * std.time.ns_per_ms;

        const job = allocator.create(Job) catch return NetworkError.OutOfMemory;
        errdefer allocator.destroy(job);
        job.* = .{ .allocator = allocator, .exchange = ex, .client = client };
        self.jobs.append(self.allocator, job) catch return NetworkError.OutOfMemory;
        errdefer _ = self.jobs.pop();

        // Every slot of its destination is taken (network_context.
        // ConnectionSlots: a freed slot is handed to the oldest waiter at
        // once, so a transfer started later never finds it free): it waits,
        // in order, for the thread to start it. Fetch "obtain a connection"
        // has not begun, so none of its connection timing has either (step
        // 4.1 sets the domain lookup start time when the lookup starts).
        // Asked here, on the agent's thread, so that the transfer's place
        // among its destination's waiters is its start's.
        const has_slot = ex.takeSlot();
        if (!has_slot) {
            ex.slot_wait_since_ns = now;
            ex.slot_waiting.store(true, .release);
        }
        if (traced) log.debug("{d} queued {x} slot={s} {s} {s}", .{ now / std.time.ns_per_ms, @intFromPtr(ex), if (has_slot) "yes" else "waits", ex.destination(), traceUrl(ex) });
        ex.job = job;
        thread.submit(ex.retain()) catch {
            ex.releaseSlot();
            ex.release();
            return NetworkError.OutOfMemory;
        };
        return job;
    }

    /// End `job` now. Its callback never runs, and what it received is
    /// dropped. Safe from a completion callback, including for a job whose
    /// news is listed and not yet delivered. `job` must not have been
    /// delivered: its callback is the end of it.
    pub fn cancel(self: *NetworkScheduler, job: *Job) void {
        if (self.indexOf(job) == null) return;
        const ex = job.exchange;
        if (traced) log.debug("{d} cancelled {x}", .{ traceMs(), @intFromPtr(ex) });
        lock(&ex.mutex);
        ex.cancelled = true;
        unlock(&ex.mutex);
        ex.thread.poke();
        self.finalize(job);
    }

    /// Stop receiving `job`'s body for now - its reader is behind. The
    /// network thread stops reading the socket (CURLPAUSE_RECV), so the peer
    /// is held back by TCP flow control; what arrived already waits in the
    /// exchange until `unpause`.
    pub fn pause(self: *NetworkScheduler, job: *Job) void {
        if (self.indexOf(job) == null or job.paused) return;
        job.paused = true;
        const ex = job.exchange;
        lock(&ex.mutex);
        ex.reader_paused = true;
        unlock(&ex.mutex);
        ex.thread.poke();
    }

    /// Go on receiving after `pause`: what waited in the exchange is listed
    /// for the next `pump`.
    pub fn unpause(self: *NetworkScheduler, job: *Job) void {
        if (self.indexOf(job) == null or !job.paused) return;
        job.paused = false;
        const ex = job.exchange;
        lock(&ex.mutex);
        ex.reader_paused = false;
        const waiting = ex.taken_head < ex.taken.items.len or ex.body.items.len > 0 or ex.end != null;
        unlock(&ex.mutex);
        if (waiting) ex.port.post(ex);
        ex.thread.poke();
    }

    /// Transfers not yet finalized.
    pub fn inFlight(self: *const NetworkScheduler) usize {
        return self.jobs.items.len;
    }

    /// Whether a navigation's transfer has news for `pump` (Port.
    /// navigation_news).
    pub fn hasNavigationNews(self: *const NetworkScheduler) bool {
        const port = self.port orelse return false;
        return port.hasNavigationNews();
    }

    /// Transfers waiting for a connection slot (counted in `inFlight`).
    pub fn waitingForSlot(self: *const NetworkScheduler) usize {
        var n: usize = 0;
        for (self.jobs.items) |job| {
            if (job.exchange.slot_waiting.load(.acquire)) n += 1;
        }
        return n;
    }

    /// With nothing to do: wait at most `ms` for the network to have
    /// something for this agent. Returns at once with nothing in flight, or
    /// with news waiting.
    pub fn waitForSockets(self: *NetworkScheduler, ms: u32) void {
        if (self.jobs.items.len == 0) return;
        const port = self.port orelse return;
        port.waitForNews(ms);
    }

    /// Hand each client what the network thread published since the last
    /// pump, in the order it arrived: a streamed transfer's head, its body,
    /// its end; a whole response at its end. Returns whether any callback
    /// ran.
    pub fn pump(self: *NetworkScheduler) bool {
        const port = self.port orelse return false;
        var news: std.ArrayListUnmanaged(*Exchange) = .empty;
        defer news.deinit(self.allocator);
        // Out of memory: the news stays listed for the next pump.
        port.take(&news, self.allocator) catch return false;
        self.pump_depth += 1;
        defer self.pump_depth -= 1;
        var delivered = false;
        for (news.items) |ex| {
            // A callback may cancel the job, or any other: the job is looked
            // up afresh before each delivery, and the list's reference keeps
            // the exchange - and the buffer a piece was handed from.
            while (ex.job) |opaque_job| {
                const job: *Job = @ptrCast(@alignCast(opaque_job));
                if (!self.deliverOne(job, ex)) break;
                delivered = true;
            }
            // Every callback that was handed a piece has returned.
            if (self.pump_depth == 1) ex.recycle();
            ex.release();
        }
        return delivered;
    }

    /// One thing `ex` has for `job`'s client. Whether it delivered one.
    fn deliverOne(self: *NetworkScheduler, job: *Job, ex: *Exchange) bool {
        switch (job.client) {
            .stream => |client| {
                // The buffers handed on before this call are done with: in the
                // outermost pump the callback that read the last piece of each
                // has returned. They go back to the thread at once, so a body
                // that keeps arriving while one pump delivers it reuses them.
                if (self.pump_depth == 1) ex.recycle();
                // The body taken from the exchange, a piece at a time: a reader
                // that falls behind pauses between pieces (its pipe's high-water
                // mark), not a whole take later.
                if (ex.taken_head < ex.taken.items.len) {
                    if (job.paused) return false;
                    // A slice of the buffer the thread filled, not a copy: the
                    // buffer is the exchange's, which outlives a callback that
                    // cancels this very job (the pump holds the exchange), and
                    // it goes back to the thread only once every callback
                    // handed a piece of it has returned (`Exchange.recycle`).
                    const buffer = ex.taken.items[ex.taken_head].items;
                    const n = @min(buffer.len - ex.taken_off, delivery_piece);
                    const piece = buffer[ex.taken_off..][0..n];
                    ex.taken_off += n;
                    if (ex.taken_off == buffer.len) {
                        ex.taken_head += 1;
                        ex.taken_off = 0;
                    }
                    if (client.encoded) |report| report(client.context, ex.taken_encoded);
                    client.data(client.context, piece);
                    return true;
                }
                lock(&ex.mutex);
                if (ex.head) |head| {
                    ex.head = null;
                    unlock(&ex.mutex);
                    job.head_delivered = true;
                    if (traced) log.debug("{d} agent took head {x}", .{ traceMs(), @intFromPtr(ex) });
                    client.head(client.context, head);
                    return true;
                }
                // Its reader is behind: what arrived waits in the exchange (up
                // to `max_buffered`; the thread stopped reading), as a
                // browser's body waits in its data pipe while the page's stream
                // does not read it. `unpause` lists it again.
                if (job.paused) {
                    unlock(&ex.mutex);
                    return false;
                }
                if (ex.body.items.len > 0) {
                    // Out of memory: the body stays published, for the next
                    // pump.
                    ex.taken.appendSlice(ex.allocator, ex.body.items) catch {
                        unlock(&ex.mutex);
                        return false;
                    };
                    ex.body.clearRetainingCapacity();
                    ex.body_len = 0;
                    ex.taken_encoded = ex.encoded;
                    const drained = ex.buffer_full;
                    ex.buffer_full = false;
                    unlock(&ex.mutex);
                    // The thread stopped reading at its bound: go on.
                    if (drained) ex.thread.poke();
                    return self.deliverOne(job, ex);
                }
                if (ex.end) |end| {
                    ex.end = null;
                    const encoded = ex.encoded;
                    unlock(&ex.mutex);
                    self.finalize(job);
                    if (traced) log.debug("{d} agent took end {x}", .{ traceMs(), @intFromPtr(ex) });
                    if (client.encoded) |report| report(client.context, encoded);
                    if (client.ended) |report| report(client.context, .{ .at_ns = end.at_ns, .requests_sent = end.requests_sent });
                    client.end(client.context, end.result.stream);
                    return true;
                }
                unlock(&ex.mutex);
                return false;
            },
            .complete => |client| {
                lock(&ex.mutex);
                const end = ex.end orelse {
                    unlock(&ex.mutex);
                    return false;
                };
                ex.end = null;
                unlock(&ex.mutex);
                if (traced) log.debug("{d} agent took end {x}", .{ traceMs(), @intFromPtr(ex) });
                self.finalize(job);
                client.callback(client.context, end.result.complete);
                return true;
            },
        }
    }

    /// How much of a body one `data` call hands on at most.
    const delivery_piece: usize = 64 * 1024;

    /// Take `job` out of the scheduler and free it, before its last callback
    /// runs: the exchange forgets it, and the agent's reference goes.
    fn finalize(self: *NetworkScheduler, job: *Job) void {
        const index = self.indexOf(job).?;
        _ = self.jobs.orderedRemove(index);
        const ex = job.exchange;
        ex.job = null;
        ex.release();
        job.allocator.destroy(job);
    }

    fn indexOf(self: *const NetworkScheduler, job: *const Job) ?usize {
        for (self.jobs.items, 0..) |j, i| {
            if (j == job) return i;
        }
        return null;
    }
};

/// The futex calls' Io: a futex wait and wake are plain system calls on an
/// address (runtime.task_sink's choice).
fn futexIo() std.Io {
    return std.Io.Threaded.global_single_threaded.io();
}

fn nowNs() u64 {
    return platform.monotonicNow().ns;
}

/// How many decoded body bytes a transfer holds for its agent before the
/// thread stops reading it: Chromium's data pipe on 64-bit desktop
/// (services/network/public/cpp/loading_params.cc,
/// kLargerDataPipeAllocationSize).
pub const max_buffered: usize = 2 * 1024 * 1024;

/// Who hears that the network has something for an agent: its event loop,
/// whose wait it ends. `wake` from any thread, until the port lets the
/// target go, when it calls `release` (the reference it was handed with).
pub const WakeTarget = struct {
    context: *anyopaque,
    wake: *const fn (context: *anyopaque) void,
    release: ?*const fn (context: *anyopaque) void = null,
};

/// An agent scheduler's door from the network thread: the exchanges with
/// news since the agent last looked, in the order the news came.
pub const Port = struct {
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    mutex: std.Io.Mutex = .init,
    /// Each holds a reference (`Exchange.listed` says it is here).
    ready: std.ArrayListUnmanaged(*Exchange) = .empty,
    target: ?WakeTarget = null,
    closed: bool = false,
    /// Bumped by every news: the word `waitForNews` waits on.
    seq: std.atomic.Value(u32) = .init(0),
    /// How many `waitForNews` are waiting: news wakes the word only then.
    /// The event loop waits in its TaskSink, not here, so most news needs
    /// no futex call at all.
    waiters: std.atomic.Value(u32) = .init(0),
    /// A navigation's exchange has news not taken yet: what the window
    /// loop reads, without the lock, at every task boundary, to hand a
    /// navigation its response then and not once the turn's tasks have all
    /// run (browser/event_loop.zig `runBetweenTasks`; GH #220). Cleared by
    /// `take`, which takes every news with it.
    navigation_news: std.atomic.Value(u32) = .init(0),

    pub fn create(allocator: Allocator) Allocator.Error!*Port {
        const self = try allocator.create(Port);
        self.* = .{ .allocator = allocator };
        return self;
    }

    pub fn retain(self: *Port) *Port {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    pub fn release(self: *Port) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        std.debug.assert(self.ready.items.len == 0);
        self.ready.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    /// Who to wake from now on (null: no one); the previous target is let go.
    pub fn setWake(self: *Port, target: ?WakeTarget) void {
        lock(&self.mutex);
        const old = self.target;
        self.target = if (self.closed) null else target;
        unlock(&self.mutex);
        if (old) |t| if (t.release) |r| r(t.context);
        if (self.closed) if (target) |t| if (t.release) |r| r(t.context);
    }

    /// The agent's end: nothing is listed or woken from now on; what was
    /// listed is let go.
    pub fn close(self: *Port) void {
        lock(&self.mutex);
        self.closed = true;
        const old = self.target;
        self.target = null;
        var listed = self.ready;
        self.ready = .empty;
        for (listed.items) |ex| ex.listed = false;
        unlock(&self.mutex);
        if (old) |t| if (t.release) |r| r(t.context);
        for (listed.items) |ex| ex.release();
        listed.deinit(self.allocator);
        self.bump();
    }

    /// The thread: `ex` has news. Listed once until the agent takes it; the
    /// first news since the agent last looked wakes it.
    pub fn post(self: *Port, ex: *Exchange) void {
        lock(&self.mutex);
        if (self.closed or ex.listed) {
            unlock(&self.mutex);
            return;
        }
        self.ready.append(self.allocator, ex.retain()) catch {
            // Out of memory: not listed now; the next news lists it.
            unlock(&self.mutex);
            ex.release();
            return;
        };
        ex.listed = true;
        if (ex.navigation) self.navigation_news.store(1, .release);
        const first = self.ready.items.len == 1;
        const target = self.target;
        if (first) if (target) |t| t.wake(t.context);
        unlock(&self.mutex);
        self.bump();
    }

    fn bump(self: *Port) void {
        _ = self.seq.fetchAdd(1, .release);
        // A waiter counts itself before it looks for news (under the mutex
        // the news was listed under): one that counted itself after this
        // read finds the news and does not wait.
        if (self.waiters.load(.seq_cst) == 0) return;
        futexIo().futexWake(u32, &self.seq.raw, std.math.maxInt(u32));
    }

    /// The agent: every exchange listed so far, in order, moved to `out`
    /// with its reference. On OutOfMemory nothing moves.
    pub fn take(self: *Port, out: *std.ArrayListUnmanaged(*Exchange), out_allocator: Allocator) Allocator.Error!void {
        lock(&self.mutex);
        defer unlock(&self.mutex);
        if (self.ready.items.len == 0) return;
        try out.appendSlice(out_allocator, self.ready.items);
        for (self.ready.items) |ex| ex.listed = false;
        self.ready.clearRetainingCapacity();
        self.navigation_news.store(0, .release);
    }

    /// Whether a navigation's exchange has news not taken yet: one atomic
    /// load, any thread.
    pub fn hasNavigationNews(self: *const Port) bool {
        return self.navigation_news.load(.acquire) != 0;
    }

    /// Whether news waits.
    pub fn hasNews(self: *Port) bool {
        lock(&self.mutex);
        defer unlock(&self.mutex);
        return self.ready.items.len > 0;
    }

    /// The agent, with nothing to do: wait until news comes or `ms` pass.
    /// Spurious returns are allowed.
    pub fn waitForNews(self: *Port, ms: u32) void {
        const seen = self.seq.load(.acquire);
        _ = self.waiters.fetchAdd(1, .seq_cst);
        defer _ = self.waiters.fetchSub(1, .release);
        if (self.hasNews()) return;
        const timeout: std.Io.Timeout = .{ .duration = .{
            .raw = .fromNanoseconds(@as(u64, ms) * std.time.ns_per_ms),
            .clock = .awake,
        } };
        futexIo().futexWaitTimeout(u32, &self.seq.raw, seen, timeout) catch {};
    }
};

/// One transfer, between the thread that drives it and the agent that hears
/// it. Made by the agent (`create`), handed to the thread (`NetworkThread.
/// submit`), freed with its last reference.
/// The network thread's record, for its current turn, of the connection of
/// each destination that first carried an HTTP/2 request
/// (curl_backend.zig `beforeEachRequest`). Owned by the thread; reset at each turn
/// (`reset`); its destinations are BORROWED from the transfers it drives.
pub const SessionRace = struct {
    allocator: Allocator,
    claims: std.ArrayListUnmanaged(Claim) = .empty,

    const Claim = struct {
        destination: []const u8,
        connection: i64,
    };

    /// Whether `connection` carries this turn's HTTP/2 requests to
    /// `destination`: the first connection to ask does.
    pub fn claim(self: *SessionRace, destination: []const u8, connection: i64) bool {
        for (self.claims.items) |c| {
            if (std.mem.eql(u8, c.destination, destination)) return c.connection == connection;
        }
        // Out of memory: no record, so no request is held back.
        self.claims.append(self.allocator, .{ .destination = destination, .connection = connection }) catch {};
        return true;
    }

    pub fn reset(self: *SessionRace) void {
        self.claims.clearRetainingCapacity();
    }

    pub fn deinit(self: *SessionRace) void {
        self.claims.deinit(self.allocator);
    }
};

pub const Exchange = struct {
    /// The thread's allocator: this, the transfer, and every byte published.
    allocator: Allocator,
    refs: std.atomic.Value(u32) = .init(1),
    /// The thread that drives it.
    thread: *NetworkThread,
    port: *Port,
    /// Streamed: head, body, end as they come; else only the end, with the
    /// whole response.
    streamed: bool,
    /// A navigation's (NetworkRequest.navigation): its news raises its
    /// port's `navigation_news`.
    navigation: bool = false,

    // -- Shared, under `mutex` --------------------------------------------
    mutex: std.Io.Mutex = .init,
    /// The head, published, not taken yet (a streamed transfer's).
    head: ?NetworkResponse = null,
    /// Decoded body bytes published and not taken (a streamed transfer's),
    /// in order: each a buffer the transfer filled, moved here whole
    /// (Transfer.takeBody).
    body: std.ArrayListUnmanaged(Bytes) = .empty,
    /// The bytes in `body`: what `max_buffered` bounds.
    body_len: usize = 0,
    /// Buffers the agent has handed on, emptied with their capacity kept:
    /// the thread gives the transfer the next one to fill. At most
    /// `max_buffered` bytes of capacity wait here; past that a buffer is
    /// freed.
    spare: std.ArrayListUnmanaged(Bytes) = .empty,
    spare_capacity: usize = 0,
    /// The body's encoded size so far (HTTP-network fetch 18.1.1.1.8).
    encoded: u64 = 0,
    /// The end, published, not taken yet.
    end: ?End = null,
    /// The agent wants nothing more: the thread drops the transfer.
    cancelled: bool = false,
    /// The agent's reader is behind (NetworkScheduler.pause).
    reader_paused: bool = false,
    /// The thread stopped reading because `body` reached `max_buffered`.
    buffer_full: bool = false,

    // -- Under the port's mutex --------------------------------------------
    listed: bool = false,

    // -- The thread's alone ------------------------------------------------
    transfer: ?*Transfer,
    in_multi: bool = false,
    head_published: bool = false,
    /// Its destination was noted as speaking HTTP/2 (`noteVersion`): from
    /// its connection's handshake, or from its response.
    multiplex_noted: bool = false,
    /// Added to curl waiting for a connection that carries it as one more
    /// HTTP/2 stream (CURLOPT_PIPEWAIT), its destination known to speak
    /// HTTP/2 - since `added_at_ns`. Its wait ends `session_wait_ns` later
    /// (`NetworkThread.endThrottles`).
    waits_for_session: bool = false,
    added_at_ns: u64 = 0,
    /// Its wait for a session ended (`NetworkThread.endThrottles`): added
    /// again, it connects when no connection can take it.
    throttle_over: bool = false,
    /// The first of its destination's waiters when their throttle ended:
    /// curl keeps it on the connection it is making, which the others
    /// waited on (`NetworkThread.endThrottles`, `joinSession`).
    makes_connection: bool = false,
    /// The receiving state last applied to the handle.
    receiving: bool = true,
    ended: ?c_uint = null,
    /// Held until then: CDP's emulated latency (Network.emulateNetworkConditions).
    start_at_ns: u64 = 0,
    /// Waiting for one of its destination's connection slots. Set by the
    /// agent before the hand-over, cleared by the thread when it starts: an
    /// atomic, so the agent can count its waiters (`NetworkScheduler.
    /// waitingForSlot`).
    slot_waiting: std.atomic.Value(bool) = .init(false),
    slot_wait_since_ns: u64 = 0,
    /// Which of its destination's limits it is held to - a top-level
    /// navigation's (NetworkRequest.urgent_start) may take a spare
    /// connection past the six and waits ahead of the others (GH #523) -
    /// and its urgency, which orders the others (GH #561).
    slot_ask: network_context.SlotAsk = .normal,
    network: ?*NetworkContext = null,
    destination_buf: [network_context.max_group_key]u8 = undefined,
    destination_len: usize = 0,

    // -- The agent's alone ---------------------------------------------------
    /// The agent's record of it (NetworkScheduler.Job); null once cancelled.
    job: ?*anyopaque = null,
    /// Buffers taken from `body`: `taken.items[taken_head]` is being handed
    /// on from `taken_off`; those before it are handed on, kept until
    /// `recycle`. Here, not on the job, so that a piece handed to a callback
    /// that ends its job stays valid until the callback returns.
    taken: std.ArrayListUnmanaged(Bytes) = .empty,
    taken_head: usize = 0,
    taken_off: usize = 0,
    /// The encoded size when the agent last took the body.
    taken_encoded: u64 = 0,

    /// A body buffer: the transfer's `response_body` (curl_backend), with the
    /// thread's allocator.
    pub const Bytes = std.ArrayList(u8);

    pub const End = struct {
        result: union(enum) {
            stream: NetworkError!void,
            complete: NetworkError!NetworkResponse,
        },
        /// When the thread saw it end (the monotonic clock, ns).
        at_ns: u64,
        /// How many times curl sent the request (`Transfer.requestsSent`):
        /// 2 when libcurl itself resent it; 0 for one never sent.
        requests_sent: u32 = 0,
    };

    pub fn retain(self: *Exchange) *Exchange {
        _ = self.refs.fetchAdd(1, .monotonic);
        return self;
    }

    pub fn release(self: *Exchange) void {
        if (self.refs.fetchSub(1, .acq_rel) != 1) return;
        self.destroy();
    }

    fn destroy(self: *Exchange) void {
        // The thread destroyed the transfer when it ended or was dropped;
        // one never handed over is destroyed here.
        if (self.transfer) |t| t.destroy();
        if (self.head) |*h| h.deinit();
        for ([_]*std.ArrayListUnmanaged(Bytes){ &self.body, &self.spare, &self.taken }) |list| {
            for (list.items) |*b| b.deinit(self.allocator);
            list.deinit(self.allocator);
        }
        if (self.end) |*e| switch (e.result) {
            .complete => |*r| if (r.*) |*response| response.deinit() else |_| {},
            .stream => {},
        };
        self.port.release();
        self.allocator.destroy(self);
    }

    /// The agent: give the buffers it has handed on back to the thread, to
    /// be filled again (`spare`), and keep the rest. Only where no callback
    /// handed a piece of them can still be running (NetworkScheduler.pump).
    fn recycle(self: *Exchange) void {
        const done = self.taken_head;
        if (done == 0) return;
        const delivered = self.taken.items[0..done];
        var kept: usize = 0;
        lock(&self.mutex);
        for (delivered) |*b| {
            if (self.spare_capacity + b.capacity > max_buffered) break;
            b.clearRetainingCapacity();
            self.spare.append(self.allocator, b.*) catch break;
            self.spare_capacity += b.capacity;
            b.* = .empty;
            kept += 1;
        }
        unlock(&self.mutex);
        for (delivered[kept..]) |*b| b.deinit(self.allocator);
        const rest = self.taken.items.len - done;
        std.mem.copyForwards(Bytes, self.taken.items[0..rest], self.taken.items[done..]);
        self.taken.shrinkRetainingCapacity(rest);
        self.taken_head = 0;
    }

    fn destination(self: *const Exchange) []const u8 {
        return self.destination_buf[0..self.destination_len];
    }

    /// One of its destination's slots, if one is free or it needs none. Out
    /// of memory it goes ahead: a slot not recorded is a connection too
    /// many, never a transfer that cannot start.
    pub fn takeSlot(self: *Exchange) bool {
        const context = self.network orelse return true;
        return context.tryTakeConnectionSlot(self.destination(), self, self.slot_ask) catch true;
    }

    pub fn releaseSlot(self: *Exchange) void {
        if (self.network) |context| context.releaseConnectionSlot(self);
    }

    /// The transfer's connection speaks `version`: an HTTP/2 destination
    /// shares one connection among all its requests, so they take no slots
    /// from now on, and its waiters start (Chromium's HttpStreamFactory hands
    /// an existing SPDY session's streams out without a socket). Known as the
    /// request goes out on a connection whose handshake chose h2
    /// (`NetworkThread.publish`), and again from the response's head.
    fn noteVersion(self: *Exchange, version: backend.HttpVersion) void {
        if (version != .http_2 or self.multiplex_noted) return;
        self.multiplex_noted = true;
        const context = self.network orelse return;
        if (traced) log.debug("{d} multiplexes {x} {s}", .{ traceMs(), @intFromPtr(self), self.destination() });
        context.noteMultiplexed(self.destination()) catch {};
    }
};

/// The thread and its multi handle.
pub const NetworkThread = struct {
    allocator: Allocator,
    multi: Multi,
    thread: platform.Thread,
    /// Guards `incoming` and `stopping`.
    mutex: std.Io.Mutex = .init,
    /// Handed over, not yet taken by the thread (each with the reference
    /// the thread keeps).
    incoming: std.ArrayListUnmanaged(*Exchange) = .empty,
    stopping: bool = false,
    /// The thread's: every transfer it drives, until it ends or is dropped.
    driving: std.ArrayListUnmanaged(*Exchange) = .empty,
    /// Which connection of each destination first carried an HTTP/2
    /// request in the current turn (`SessionRace`; reset at each
    /// turn): a request of the same race on another new connection is held
    /// back to join it.
    session_race: SessionRace,
    /// The thread's loop turns: a test's probe that an idle thread does not
    /// spin (ruling netthread1-1 (b)).
    turns: std.atomic.Value(u64) = .init(0),

    /// How long the thread waits when nothing it drives has a timer: curl
    /// wakes it for its sockets and timers, and a hand-over or a request of
    /// an agent's wakes it (`wakeup`). An idle thread sleeps this long.
    const idle_wait_ms: c_int = std.math.maxInt(c_int);
    /// How long a transfer to a destination known to speak HTTP/2 waits for
    /// a session before it may connect on its own: Chromium's
    /// kHTTP2ThrottleMs (net/http/http_stream_factory_job.h), 300 ms
    /// (`endThrottles`).
    const session_wait_ns: u64 = 300 * std.time.ns_per_ms;
    /// The shortest wait for a TLS handshake's cap (`waitMs`): its deadline
    /// is checked in the perform that follows the wait, so one already past
    /// waits this long rather than none.
    const handshake_check_floor_ns: u64 = 10 * std.time.ns_per_ms;

    /// The thread's stack (2 MiB of address space; pages only as touched):
    /// curl's state machines and BoringSSL's handshakes (with kit/curl's
    /// verifier, Chrome's path builder) run on it.
    const stack_size: usize = 2 * 1024 * 1024;

    /// Start a network thread whose exchanges are made with `allocator`,
    /// which must be safe to call from any thread. curl's global state must
    /// be initialized first.
    pub fn create(allocator: Allocator) (Allocator.Error || error{ThreadFailed})!*NetworkThread {
        const self = try allocator.create(NetworkThread);
        errdefer allocator.destroy(self);
        const multi = Multi.create() orelse return error.OutOfMemory;
        errdefer multi.destroy();
        self.* = .{ .allocator = allocator, .multi = multi, .thread = undefined, .session_race = .{ .allocator = allocator } };
        self.thread = platform.spawnThread(.{ .name = .from("crane-network"), .stack_size = stack_size, .qos = .user_initiated }, threadMain, self) catch return error.ThreadFailed;
        return self;
    }

    /// The end: the thread drops what it still drives (with no news) and
    /// its multi handle, and is joined.
    pub fn destroy(self: *NetworkThread) void {
        lock(&self.mutex);
        self.stopping = true;
        unlock(&self.mutex);
        self.multi.wakeup();
        platform.joinThread(self.thread);
        // Never taken: handed over as the thread stopped.
        for (self.incoming.items) |ex| self.drop(ex);
        self.incoming.deinit(self.allocator);
        self.driving.deinit(self.allocator);
        self.session_race.deinit();
        self.multi.destroy();
        self.allocator.destroy(self);
    }

    /// Hand `ex` (made with this thread's allocator; its transfer configured)
    /// to the thread, which takes the reference it is handed with. Any
    /// thread.
    pub fn submit(self: *NetworkThread, ex: *Exchange) Allocator.Error!void {
        lock(&self.mutex);
        self.incoming.append(self.allocator, ex) catch |err| {
            unlock(&self.mutex);
            return err;
        };
        unlock(&self.mutex);
        self.multi.wakeup();
    }

    /// Look at what the agents asked (a cancel, a pause, a drained buffer)
    /// now. Any thread.
    pub fn poke(self: *NetworkThread) void {
        self.multi.wakeup();
    }

    fn threadMain(context: ?*anyopaque) callconv(.c) void {
        const self: *NetworkThread = @ptrCast(@alignCast(context.?));
        self.run();
    }

    fn run(self: *NetworkThread) void {
        while (true) {
            _ = self.turns.fetchAdd(1, .monotonic);
            lock(&self.mutex);
            const stopping = self.stopping;
            var incoming = self.incoming;
            self.incoming = .empty;
            unlock(&self.mutex);
            for (incoming.items) |ex| {
                self.driving.append(self.allocator, ex) catch {
                    // Out of memory: the transfer cannot be driven - its
                    // agent hears it fail.
                    self.failNow(ex, NetworkError.OutOfMemory);
                };
            }
            incoming.deinit(self.allocator);
            if (stopping) break;

            var again = true;
            while (again) {
                again = false;
                const now = nowNs();
                self.session_race.reset();
                if (self.endThrottles(now)) again = true;
                if (self.attend(now)) again = true;
                _ = self.multi.perform();
                self.noteEnded();
                // A slot that came free this round went to a waiter: start it
                // in this same turn, not after the next wait.
                if (self.publishAll()) again = true;
            }
            self.multi.poll(self.waitMs(nowNs()));
        }
        // The Browser's end: what is still driven is dropped, with no news.
        for (self.driving.items) |ex| self.drop(ex);
        self.driving.clearRetainingCapacity();
    }

    /// Drop `ex` from the thread: off the multi handle, its slot given back,
    /// its transfer destroyed, the thread's reference let go.
    fn drop(self: *NetworkThread, ex: *Exchange) void {
        if (ex.in_multi) if (ex.transfer) |t| self.multi.remove(t.handle);
        ex.in_multi = false;
        ex.releaseSlot();
        if (ex.transfer) |t| t.destroy();
        ex.transfer = null;
        ex.release();
    }

    /// End `ex` at once with `err` (it was never driven).
    fn failNow(self: *NetworkThread, ex: *Exchange, err: NetworkError) void {
        _ = self;
        ex.releaseSlot();
        if (ex.transfer) |t| t.destroy();
        ex.transfer = null;
        lock(&ex.mutex);
        if (!ex.cancelled) ex.end = .{ .result = if (ex.streamed) .{ .stream = err } else .{ .complete = err }, .at_ns = nowNs() };
        unlock(&ex.mutex);
        ex.port.post(ex);
        ex.release();
    }

    /// Cancelled ones go; each other one is given its slot, its start, its
    /// receiving state.
    /// Whether a cancelled transfer gave a connection slot back (its waiter
    /// starts in this same turn).
    fn attend(self: *NetworkThread, now: u64) bool {
        var freed = false;
        var i: usize = 0;
        while (i < self.driving.items.len) {
            const ex = self.driving.items[i];
            lock(&ex.mutex);
            const cancelled = ex.cancelled;
            const want_receiving = !(ex.reader_paused or ex.buffer_full);
            unlock(&ex.mutex);
            if (cancelled) {
                if (traced) log.debug("{d} dropped {x} in_curl={} waited_for_slot={}", .{ now / std.time.ns_per_ms, @intFromPtr(ex), ex.in_multi, ex.slot_waiting.load(.acquire) });
                _ = self.driving.orderedRemove(i);
                if (ex.network != null and !ex.slot_waiting.load(.acquire)) freed = true;
                self.drop(ex);
                continue;
            }
            i += 1;
            if (ex.ended != null) continue;
            // Waiting for a connection slot: it starts once it holds one -
            // handed to it, the oldest waiter, when another transfer of the
            // Browser gave one back (network_context.ConnectionSlots).
            if (ex.slot_waiting.load(.acquire)) {
                if (!ex.takeSlot()) continue;
                ex.slot_waiting.store(false, .release);
                if (traced) log.debug("{d} slot {x} after {d} ms", .{ now / std.time.ns_per_ms, @intFromPtr(ex), (now -| ex.slot_wait_since_ns) / std.time.ns_per_ms });
                // Its wait goes with its measurements (Transfer.queue_wait_ms):
                // Resource Timing shows it before domainLookupStart.
                if (ex.transfer) |t| t.queue_wait_ms = @as(f64, @floatFromInt(now -| ex.slot_wait_since_ns)) / std.time.ns_per_ms;
            }
            if (!ex.in_multi) {
                if (ex.start_at_ns > now) continue;
                const t = ex.transfer.?;
                // A destination known to speak HTTP/2: the transfer waits for
                // a connection that can carry it as one more stream - one
                // still being made, or one that frees a stream - rather than
                // open its own (kit_curl.multi.waitForMultiplexing). Chromium
                // lets one job connect to a server it believes speaks HTTP/2
                // and holds the others for that session
                // (HttpStreamFactory::Job::ShouldThrottleConnectForSpdy), and
                // queues streams past the session's limit
                // (SpdySession::pending_create_stream_queues_). Without it
                // curl opened a connection for every transfer added while the
                // destination's connection was full or another was still
                // connecting: 102 TLS connections for 300 images from one
                // host (lane netpend1). A destination not known yet keeps
                // opening up to six at once, as Chromium does for a server of
                // unknown support.
                ex.waits_for_session = false;
                ex.makes_connection = false;
                if (t.joinsSession()) t.rejoin();
                if (ex.throttle_over) {
                    // Its wait for a session ended (`endThrottles`).
                    kit_curl.multi.stopWaitingForMultiplexing(t.handle);
                } else if (ex.network) |context| {
                    if (context.multiplexes(ex.destination())) {
                        kit_curl.multi.waitForMultiplexing(t.handle);
                        ex.waits_for_session = true;
                    }
                }
                if (ex.network != null) t.raceFor(&self.session_race, ex.destination(), !ex.waits_for_session);
                if (!self.multi.add(t.handle)) {
                    ex.ended = kit_curl.multi.code_out_of_memory;
                    continue;
                }
                ex.in_multi = true;
                ex.added_at_ns = now;
                ex.receiving = true;
                if (traced) log.debug("{d} added {x}", .{ now / std.time.ns_per_ms, @intFromPtr(ex) });
            }
            if (want_receiving != ex.receiving) {
                kit_curl.multi.setReceiving(ex.transfer.?.handle, want_receiving);
                ex.receiving = want_receiving;
            }
        }
        return freed;
    }

    /// Read what curl says ended. A connection that could not be made ends
    /// the transfer, as in every browser: Chromium returns
    /// ERR_CONNECTION_REFUSED from the connect (OnStreamFailed; HttpNetwork-
    /// Transaction::HandleIOError resends only on a reused socket that failed
    /// before any response, which libcurl does itself); Firefox's
    /// nsSocketTransport recovers only by trying the name's next address.
    /// (Crane retried it twice, 100 ms and 200 ms later, for `wpt serve`
    /// under load - 33b45908c, then 6f4faaef1 - a path no browser has.)
    fn noteEnded(self: *NetworkThread) void {
        while (self.multi.nextDone()) |done| {
            const ex = for (self.driving.items) |e| {
                if (e.in_multi and e.transfer != null and @as(*anyopaque, e.transfer.?.handle) == done.easy) break e;
            } else continue;
            if (traced) log.debug("{d} curl ended {x} code={d}", .{ traceMs(), @intFromPtr(ex), done.result });
            self.multi.remove(done.easy);
            ex.in_multi = false;
            // Held back by its pre-request callback to join its
            // destination's session (`SessionRace`): not an end -
            // `attend` adds it again, to wait for that connection.
            if (ex.transfer.?.joinsSession()) continue;
            ex.ended = done.result;
        }
    }

    /// Publish what each transfer received since the last turn - its head,
    /// its body, its end - and let go of those that ended. Whether a
    /// connection slot came free.
    fn publishAll(self: *NetworkThread) bool {
        var freed = false;
        var i: usize = 0;
        while (i < self.driving.items.len) {
            const ex = self.driving.items[i];
            const result = self.publish(ex);
            // Its destination speaks HTTP/2 from now on: its waiters start in
            // this same turn, and its transfers still connecting become
            // streams of this connection (`joinSession`).
            if (result.multiplexed) {
                freed = true;
                self.joinSession(ex);
            }
            if (!result.over) {
                if (result.news) ex.port.post(ex);
                i += 1;
                continue;
            }
            _ = self.driving.orderedRemove(i);
            if (traced) log.debug("{d} over {x}", .{ traceMs(), @intFromPtr(ex) });
            if (ex.network != null) freed = true;
            // Its connection slot goes back before its agent hears the end,
            // as a browser's socket returns to its pool before the loader
            // completes: a transfer the agent starts on hearing it finds the
            // slot free.
            ex.releaseSlot();
            if (result.news) ex.port.post(ex);
            if (ex.transfer) |t| t.destroy();
            ex.transfer = null;
            ex.release();
        }
        return freed;
    }

    /// The connection `winner`'s request went out on chose HTTP/2 in its
    /// handshake: every other transfer to its destination whose own
    /// connection is still being made - in curl, its request not sent - is
    /// taken off it, which closes that half-made connection, and the next
    /// `attend` adds it again to wait for a connection that carries it as
    /// one more stream (CURLOPT_PIPEWAIT, the destination now multiplexing).
    ///
    /// Chromium's design (BSD-3; reproduced, not copied): neither it nor
    /// Firefox holds the connections to a server whose HTTP/2 support is not
    /// known yet (net/http/http_stream_factory_job.cc
    /// HttpStreamFactory::Job::ShouldThrottleConnectForSpdy asks
    /// HttpServerProperties::GetSupportsSpdy; Gecko's
    /// ConnectionEntry::RestrictConnections needs mUsingSpdy), so a first
    /// contact starts up to six. When the first handshake chooses h2,
    /// SpdySessionPool::InsertSession posts UpdatePendingRequests
    /// (net/spdy/spdy_session_pool.cc), which hands the session to every
    /// request waiting for that host, and each one's
    /// HttpStreamFactory::Job::OnSpdySessionAvailable closes the connection
    /// it was making ("No need for the connection any more ...
    /// connection_->ResetAndCloseSocket()"). Measured with Chrome 157: six
    /// TCP connections, one TLS handshake, every request of a burst on one
    /// connection; Crane finished all six handshakes and spread the burst
    /// over six (lane net2, queue 221). A transfer already added waiting
    /// for a session is left (it will be one), and so is one whose request
    /// went out: it has its connection.
    fn joinSession(self: *NetworkThread, winner: *Exchange) void {
        const destination = winner.destination();
        for (self.driving.items) |ex| {
            // A transfer waiting for a session is left - curl gives it the
            // first connection that can carry it - but the one making the
            // connection the others waited on (`makes_connection`), whose
            // own connection curl keeps it on: Chromium's blocking request
            // takes the session too (UpdatePendingRequests hands it to every
            // request of the key) and its ConnectJob goes.
            if (ex == winner or !ex.in_multi or ex.ended != null) continue;
            if (ex.waits_for_session and !ex.makes_connection) continue;
            if (ex.network != winner.network or !std.mem.eql(u8, ex.destination(), destination)) continue;
            const t = ex.transfer orelse continue;
            if (t.requestsSent() != 0) continue;
            if (traced) log.debug("{d} joins the session {x}", .{ traceMs(), @intFromPtr(ex) });
            self.multi.remove(t.handle);
            ex.in_multi = false;
        }
    }

    /// Chromium holds a job for a server it believes speaks HTTP/2 at most
    /// kHTTP2ThrottleMs, 300 ms (net/http/http_stream_factory_job.h): then
    /// HttpStreamFactory::Job::ResumeInitConnection lets it connect too, and
    /// the socket pool keeps the host's connections within its six
    /// (ClientSocketPool's per-group limit). So here: a transfer that has
    /// waited `session_wait_ns` for a session, with no request out and no
    /// connection of its destination yet carrying HTTP/2, is taken off curl
    /// to connect on its own (`throttle_over`) - as many as keep the
    /// destination within `max_connections_per_host` connections being
    /// made; the rest wait on, for whichever connection answers first, and
    /// `joinSession` then gathers what is still connecting. Without it every
    /// request to a known HTTP/2 host waited for one slow handshake.
    /// Whether any was taken off.
    fn endThrottles(self: *NetworkThread, now: u64) bool {
        var any = false;
        for (self.driving.items, 0..) |ex, index| {
            if (!ex.in_multi or !ex.waits_for_session or ex.throttle_over or ex.ended != null) continue;
            if (now -| ex.added_at_ns < session_wait_ns) continue;
            const t = ex.transfer orelse continue;
            if (t.requestsSent() != 0) {
                ex.throttle_over = true;
                continue;
            }
            // The first of its destination's waiters is the one whose
            // connection the others wait on (curl gives a PIPEWAIT transfer
            // that finds no connection a new one; `attend` adds them in this
            // order): it keeps making it, as Chromium's blocking request
            // does (SpdySessionPool::RequestSession's
            // is_blocking_request_for_session).
            const maker = for (self.driving.items[0..index]) |other| {
                if (other.in_multi and other.waits_for_session and other.ended == null and other.network == ex.network and
                    std.mem.eql(u8, other.destination(), ex.destination())) break false;
            } else true;
            if (maker) {
                ex.throttle_over = true;
                ex.makes_connection = true;
                continue;
            }
            // Its destination's connections: one already carries HTTP/2 -
            // the transfer waits for a stream of it, as Chromium queues
            // streams past a session's limit (SpdySession::
            // pending_create_stream_queues_) - or count those being made.
            var connecting: usize = 1; // the one the waiters wait on
            var carries_http2 = false;
            for (self.driving.items) |other| {
                if (other == ex or !other.in_multi or other.ended != null) continue;
                if (other.network != ex.network or !std.mem.eql(u8, other.destination(), ex.destination())) continue;
                const ot = other.transfer orelse continue;
                if (ot.requestsSent() != 0 and ot.connectionSpeaksHttp2()) {
                    carries_http2 = true;
                    break;
                }
                if (ot.requestsSent() == 0 and !other.waits_for_session) connecting += 1;
            }
            // And those this pass already let go, which connect when added
            // again.
            for (self.driving.items) |other| {
                if (other != ex and !other.in_multi and other.throttle_over and other.ended == null and other.transfer != null and
                    other.network == ex.network and std.mem.eql(u8, other.destination(), ex.destination())) connecting += 1;
            }
            ex.throttle_over = true;
            if (carries_http2 or connecting >= network_context.max_connections_per_host) continue;
            if (traced) log.debug("{d} throttle over {x}", .{ now / std.time.ns_per_ms, @intFromPtr(ex) });
            self.multi.remove(t.handle);
            ex.in_multi = false;
            any = true;
        }
        return any;
    }

    /// `ex`'s news, published (the caller posts it): whether there is any,
    /// and whether the transfer is over.
    fn publish(self: *NetworkThread, ex: *Exchange) struct { news: bool, over: bool, multiplexed: bool = false } {
        _ = self;
        const t = ex.transfer orelse return .{ .news = false, .over = false };
        var news = false;
        var over = false;
        // The request went out on a connection whose handshake chose h2: the
        // destination speaks HTTP/2 from this moment - before any response,
        // as Chromium's session exists from the handshake (HttpStreamFactory::
        // Job builds it from the socket, CreateAvailableSessionFromSocketHandle,
        // and SpdySessionPool::InsertSession hands it to every request waiting
        // for that host, UpdatePendingRequests). Its waiters start in this
        // same turn. From the response's head alone, six requests that had not
        // been answered - a long poll, a slow server - held the destination's
        // six slots and every other request to it waited for one of them to
        // end (lane netpend1, GitHub #119).
        var multiplexed = false;
        if (!ex.multiplex_noted and t.connectionSpeaksHttp2()) {
            ex.noteVersion(.http_2);
            multiplexed = ex.network != null;
        }
        if (ex.streamed) {
            if (!ex.head_published and (t.headersComplete() or ex.ended != null)) {
                // A transfer that ended cleanly mid-header-block: the
                // connection's close ends the block. (One that failed - curl
                // refusing a header line with a NUL in it, say - is the
                // failure it is.)
                const closed_cleanly = if (ex.ended) |result| result == kit_curl.multi.code_ok else false;
                if (t.headersComplete() or (closed_cleanly and t.endHeadersAtClose())) {
                    ex.head_published = true;
                    if (traced) log.debug("{d} head {x}", .{ traceMs(), @intFromPtr(ex) });
                    const head = t.head();
                    if (head) |h| ex.noteVersion(h.http_version) else |_| {}
                    lock(&ex.mutex);
                    if (head) |h| {
                        if (ex.cancelled) {
                            var dropped = h;
                            dropped.deinit();
                        } else ex.head = h;
                    } else |err| {
                        if (!ex.cancelled) ex.end = .{ .result = .{ .stream = err }, .at_ns = nowNs(), .requests_sent = t.requestsSent() };
                        over = true;
                    }
                    unlock(&ex.mutex);
                    news = true;
                }
            }
            if (!over and ex.head_published and t.bodyReceived().len > 0) {
                // Read under the lock: the agent clears it when it takes the
                // body.
                var full = false;
                lock(&ex.mutex);
                if (ex.cancelled) {
                    t.consumeBody();
                } else if (ex.body.ensureUnusedCapacity(ex.allocator, 1)) |_| {
                    // The transfer's buffer moves here whole, and the transfer
                    // goes on in one the agent has handed on (or a new one).
                    var next = ex.spare.pop() orelse Exchange.Bytes.empty;
                    ex.spare_capacity -= next.capacity;
                    // A new one, for a body still arriving, starts at the size of
                    // what the last perform brought (at most a piece), so that a
                    // stream's seldom grows (each growth a copy) and a small
                    // body's costs a small block: a 64 KiB block for every small
                    // response read fetch.loopback-small's instructions 1.065
                    // (costpair-be6cf4db0-fetch) against 1.044 without one. A
                    // transfer that is over needs none.
                    if (next.capacity == 0 and ex.ended == null) {
                        const want = std.math.ceilPowerOfTwo(usize, t.bodyReceived().len) catch NetworkScheduler.delivery_piece;
                        next.ensureTotalCapacityPrecise(ex.allocator, @min(want, NetworkScheduler.delivery_piece)) catch {};
                    }
                    const filled = t.takeBody(next);
                    ex.body.appendAssumeCapacity(filled);
                    ex.body_len += filled.items.len;
                    ex.encoded = t.encodedBodyBytes();
                    if (ex.body_len >= max_buffered) ex.buffer_full = true;
                    full = ex.buffer_full;
                } else |_| {
                    t.consumeBody();
                    ex.end = .{ .result = .{ .stream = NetworkError.OutOfMemory }, .at_ns = nowNs() };
                    over = true;
                }
                unlock(&ex.mutex);
                news = true;
                // Past the bound: stop reading now, before the next perform.
                if (full and ex.receiving and ex.in_multi) {
                    kit_curl.multi.setReceiving(t.handle, false);
                    ex.receiving = false;
                }
            }
            if (!over) if (ex.ended) |result| {
                const outcome = t.outcome(result);
                lock(&ex.mutex);
                ex.encoded = t.encodedBodyBytes();
                if (!ex.cancelled) ex.end = .{ .result = .{ .stream = outcome }, .at_ns = nowNs(), .requests_sent = t.requestsSent() };
                unlock(&ex.mutex);
                over = true;
                news = true;
            };
        } else if (ex.ended) |result| {
            const response = t.finish(result);
            if (response) |r| ex.noteVersion(r.http_version) else |_| {}
            lock(&ex.mutex);
            if (ex.cancelled) {
                if (response) |r| {
                    var dropped = r;
                    dropped.deinit();
                } else |_| {}
            } else ex.end = .{ .result = .{ .complete = response }, .at_ns = nowNs(), .requests_sent = t.requestsSent() };
            unlock(&ex.mutex);
            over = true;
            news = true;
        }
        return .{ .news = news, .over = over, .multiplexed = multiplexed };
    }

    /// How long the next wait may last: until the next emulated latency
    /// comes due, a TLS handshake under way reaches its cap, or as long as
    /// curl's own sockets and timers say.
    fn waitMs(self: *NetworkThread, now: u64) c_int {
        var wait: u64 = std.math.maxInt(u64);
        for (self.driving.items) |ex| {
            // A wait for a session ends at its throttle (`endThrottles`).
            if (ex.in_multi and ex.waits_for_session and !ex.throttle_over and ex.ended == null) {
                wait = @min(wait, (ex.added_at_ns + session_wait_ns) -| now);
                continue;
            }
            // A TLS handshake under way ends at its own cap (Chrome's
            // kSSLHandshakeTimeout: backend.tls_handshake_cap_ms), which
            // curl knows nothing of: its next timer is the connect cap,
            // minutes away. The progress callback ends the handshake in the
            // perform after this wait (Transfer.tlsHandshakeDeadlineNs) - a
            // wait of at least `handshake_check_floor_ns`, so that a
            // deadline already past is never a busy loop.
            if (ex.in_multi and ex.ended == null) {
                if (ex.transfer) |transfer| if (transfer.tlsHandshakeDeadlineNs()) |deadline| {
                    wait = @min(wait, @max(deadline -| now, handshake_check_floor_ns));
                };
                continue;
            }
            if (ex.in_multi or ex.ended != null or ex.slot_waiting.load(.acquire)) continue;
            if (ex.start_at_ns == 0) continue;
            wait = @min(wait, ex.start_at_ns -| now);
        }
        if (wait == std.math.maxInt(u64)) return idle_wait_ms;
        const ms = (wait + std.time.ns_per_ms - 1) / std.time.ns_per_ms;
        return @intCast(@min(ms, @as(u64, @intCast(idle_wait_ms))));
    }
};
