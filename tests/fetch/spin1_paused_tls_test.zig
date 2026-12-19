//! A transfer the network thread has paused on a TLS connection - its body
//! held at the bound (`scheduler.max_buffered`), or its reader behind
//! (`NetworkScheduler.pause`) - and the peer still sending: the thread waits
//! until it is unpaused, and does not turn meanwhile (GitHub #203).
//!
//! The thread pauses a transfer with curl_easy_pause(CURLPAUSE_RECV)
//! (kit/curl multi.zig `setReceiving`); curl then asks to poll no socket for
//! it, and the TCP window holds the peer back - as a browser stops reading a
//! socket whose consumer is full: Chromium's URLLoader::ReadMore stops
//! calling URLRequest::Read while its data pipe is full
//! (services/network/url_loader.cc), and SocketPosix watches the descriptor
//! only while a read is pending (net/socket/socket_posix.cc ReadIfReady);
//! Firefox's nsSocketTransport::OnSocketReady drops PR_POLL_READ until an
//! AsyncWait asks again, which nsHttpConnection does only once its
//! transaction takes data (netwerk/base/nsSocketTransport2.cpp,
//! netwerk/protocol/http/nsHttpConnection.cpp OnSocketReadable).
//!
//! libcurl 8.18.0 asked the connection's filters for the paused transfer's
//! sockets all the same (lib/cfilters.c Curl_conn_adjust_pollset), and its
//! TLS filter adds POLLIN whenever its last read wanted more
//! (lib/vtls/vtls.c Curl_ssl_adjust_pollset, `io_need`): the socket stayed
//! in the poll set while nothing read it, every curl_multi_poll returned at
//! once, and the thread turned about a million times a second at a whole
//! core - reddit.com's spin, whose page left its bodies unread. Plain HTTP
//! has no TLS filter, so netthread1_thread_test.zig's bound test never saw
//! it. curl#21671, fixed upstream by 5e4e62962c0f (curl 8.21.0) and
//! backported to Crane's curl fork.
//!
//! The assertion counts what the loop records - its turns, one per wait -
//! over at least `paused_ms` (a lower bound: a loaded host only lengthens
//! it), never a time; the give-up limits are tests/support/give_up's.

const std = @import("std");
const testing = std.testing;
const clock = @import("clock");
const give_up = @import("give_up");
const fetch = @import("fetch");
const network = fetch.network;
const NetworkScheduler = network.NetworkScheduler;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const Exchange = network.scheduler.Exchange;
const NetworkThread = network.scheduler.NetworkThread;
const kit = @import("kit_curl_share");
const http2 = @import("platform_options").http2;
const tls = @import("spin1_tls_server.zig");

/// Every response's body: far past the bound and the sockets' buffers.
const body_len: u64 = 16 * 1024 * 1024;
/// Where the paused-reader cases' server holds the body until the reader
/// has paused: under the bound, so the thread itself never stops at it.
/// The bound cases' server holds it at the bound.
const hold_at: u64 = 1024 * 1024;
/// How long, at least, the thread is watched with every transfer paused.
const paused_ms: u64 = 300;
/// The turns it may take meanwhile: none is due - no timer, no post, no
/// socket it reads - but a turn that was under way as the look began.
const max_paused_turns: u64 = 2;
/// Body bytes past what the client has taken that the server must have
/// handed to TLS before the look: then they are on their way, and the
/// paused connection's socket is readable (an HTTP/2 DATA frame the server
/// counts may not have left yet: at most 16 KiB).
const in_flight: u64 = 64 * 1024;

const Collect = struct {
    bytes: u64 = 0,
    ended: bool = false,
    err: ?NetworkError = null,

    fn head(_: ?*anyopaque, response: NetworkResponse) void {
        var r = response;
        r.deinit();
    }
    fn data(context: ?*anyopaque, bytes: []const u8) void {
        const self: *Collect = @ptrCast(@alignCast(context.?));
        self.bytes += bytes.len;
    }
    fn end(context: ?*anyopaque, result: NetworkError!void) void {
        const self: *Collect = @ptrCast(@alignCast(context.?));
        self.ended = true;
        result catch |err| {
            self.err = err;
        };
    }
    fn client(self: *Collect) network.scheduler.StreamClient {
        return .{ .context = self, .head = head, .data = data, .end = end };
    }
};

/// A Browser's network, trusting the test server's root, and a GET of the
/// server's long body.
const Setup = struct {
    server: *tls.Server,
    context: network.NetworkContext,
    scheduler: NetworkScheduler,
    url_buf: [128]u8 = undefined,
    request: NetworkRequest = undefined,
    collect: Collect = .{},

    fn init(self: *Setup, protocols: tls.Protocols, server_hold_at: u64) !void {
        self.server = try tls.Server.start(testing.allocator, .{ .protocols = protocols, .body_len = body_len, .hold_at = server_hold_at });
        errdefer self.server.deinit();
        self.context = network.NetworkContext.init(testing.allocator);
        errdefer self.context.deinit();
        try self.context.configure(.{ .ca_bundle_path = tls.root_pem });
        self.scheduler = NetworkScheduler.init(testing.allocator);
        self.collect = .{};
        // HTTP/2 where the handshake's ALPN chooses it, as fetch asks.
        self.request = .{ .url = try self.server.url(&self.url_buf, "/long"), .method = "GET", .headers = &.{}, .body = null, .http_version = .http_2 };
        self.request.network = &self.context;
        self.request.cert_options = self.context.certOptions();
    }

    fn deinit(self: *Setup) void {
        self.scheduler.deinit();
        self.context.deinit();
        self.server.deinit();
    }

    fn start(self: *Setup) !*NetworkScheduler.Job {
        return self.scheduler.startStreaming(testing.allocator, &self.request, self.collect.client());
    }

    fn thread(self: *Setup) *NetworkThread {
        return self.context.networkThread().?;
    }

    /// The agent takes what arrives until `reached`.
    fn pumpUntil(self: *Setup, what: []const u8, comptime reached: fn (*Setup) bool) !void {
        const deadline = give_up.Deadline.default();
        while (!reached(self)) {
            try deadline.check(what);
            _ = self.scheduler.pump();
            self.scheduler.waitForSockets(5);
        }
    }

    /// The agent takes the rest of the body, to its end: whatever paused
    /// the thread, taking it (or unpausing) must wake it.
    fn drain(self: *Setup) !void {
        try self.pumpUntil("the body's end", struct {
            fn f(s: *Setup) bool {
                return s.collect.ended;
            }
        }.f);
        if (self.collect.err) |err| std.debug.print("spin1: the body ended with {s}\n", .{@errorName(err)});
        try testing.expectEqual(@as(?NetworkError, null), self.collect.err);
        try testing.expectEqual(body_len, self.collect.bytes);
    }
};

/// Wait, at most the give-up limit, for `reached(context)`; the thread and
/// the server move it, not the test.
fn waitUntil(what: []const u8, context: anytype, comptime reached: fn (@TypeOf(context)) bool) !void {
    const deadline = give_up.Deadline.default();
    while (!reached(context)) {
        try deadline.check(what);
        clock.sleep(std.time.ns_per_ms / 2);
    }
}

fn lockedExchange(ex: *Exchange) void {
    std.Io.Threaded.mutexLockUncancelable(&ex.mutex);
}

fn unlockedExchange(ex: *Exchange) void {
    std.Io.Threaded.mutexUnlock(&ex.mutex);
}

/// The server has handed TLS `in_flight` bytes past `taken`.
const Ahead = struct {
    server: *tls.Server,
    taken: u64,

    fn reached(self: Ahead) bool {
        return self.server.written.load(.acquire) >= self.taken + in_flight;
    }
};

/// The turns `thread` takes in at least `paused_ms` from now.
fn turnsWhilePaused(thread: *NetworkThread) u64 {
    const before = thread.turns.load(.acquire);
    // The watch lasts at least `paused_ms` (a sleep never ends early); a
    // loaded host only lengthens it, and a spinning thread turns in any
    // slice of it that it is given.
    clock.sleep(paused_ms * std.time.ns_per_ms);
    return thread.turns.load(.acquire) - before;
}

fn expectAsleep(label: []const u8, thread: *NetworkThread) !void {
    const turns = turnsWhilePaused(thread);
    if (turns > max_paused_turns) std.debug.print("spin1 {s}: the network thread turned {d} times in at least {d} ms with its only transfer paused and the peer's bytes waiting (at most {d} expected)\n", .{ label, turns, paused_ms, max_paused_turns });
    try testing.expect(turns <= max_paused_turns);
}

/// The agent takes nothing: the thread stops reading at the bound, the
/// peer's next bytes wait in the socket, and the thread waits for the
/// agent - then taking the body wakes it, to the end.
///
/// The server sends the bound's worth, then the rest once the thread has
/// stopped: the thread's last read found the socket empty, as when a page
/// leaves a response unread while its server is between writes. The busy
/// loop needs the TLS filter's last call to have wanted more input (curl's
/// `io_need`). Over HTTP/1.1 the thread's last call before stopping is that
/// read. Over HTTP/2 this case did not turn even before the fix, in both red
/// runs (d93e7a664, bd36f2a71); a candidate, not traced, is that the last
/// call there is the connection's WINDOW_UPDATE write, which clears it. It
/// stays as a guard; the paused-reader case, stopped while the connection
/// is idle, is HTTP/2's red.
fn heldAtTheBound(label: []const u8, protocols: tls.Protocols) !void {
    try network.globalInit();
    defer network.globalCleanup();
    var setup: Setup = undefined;
    try setup.init(protocols, network.scheduler.max_buffered);
    defer setup.deinit();

    const job = try setup.start();
    const ex = job.exchange;
    try waitUntil("the body to reach the bound", ex, struct {
        fn f(e: *Exchange) bool {
            lockedExchange(e);
            defer unlockedExchange(e);
            return e.buffer_full;
        }
    }.f);
    lockedExchange(ex);
    const taken = ex.body_len;
    unlockedExchange(ex);
    setup.server.release();
    try waitUntil("the peer's bytes past the bound", Ahead{ .server = setup.server, .taken = taken }, Ahead.reached);
    try expectAsleep(label, setup.thread());
    try setup.drain();
}

/// The reader pauses (NetworkScheduler.pause) once it has the body's first
/// `hold_at` bytes; the server sends more; the thread waits until the reader
/// unpauses - then goes on, to the end.
fn readerPaused(label: []const u8, protocols: tls.Protocols) !void {
    try network.globalInit();
    defer network.globalCleanup();
    var setup: Setup = undefined;
    try setup.init(protocols, hold_at);
    defer setup.deinit();

    const job = try setup.start();
    try setup.pumpUntil("the body's first part", struct {
        fn f(s: *Setup) bool {
            return s.collect.bytes == hold_at;
        }
    }.f);
    // Everything sent so far is taken and the server holds the rest: the
    // thread waits on its socket, and only the pause's poke wakes it. The
    // turn that poke starts applies the pause (`attend`) before it reads.
    const thread = setup.thread();
    const before = thread.turns.load(.acquire);
    setup.scheduler.pause(job);
    try waitUntil("the turn that applies the pause", Turned{ .thread = thread, .past = before }, Turned.reached);
    setup.server.release();
    try waitUntil("the peer's bytes past the pause", Ahead{ .server = setup.server, .taken = hold_at }, Ahead.reached);
    try expectAsleep(label, thread);
    setup.scheduler.unpause(job);
    try setup.drain();
}

const Turned = struct {
    thread: *NetworkThread,
    past: u64,

    fn reached(self: Turned) bool {
        return self.thread.turns.load(.acquire) > self.past;
    }
};

test "a body held at the bound on an HTTPS HTTP/1.1 connection: the network thread waits for its agent, and taking the body wakes it" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try heldAtTheBound("bound, HTTP/1.1", .http1_only);
}

test "a body held at the bound on an HTTP/2 connection: the network thread waits for its agent, and taking the body wakes it" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    try heldAtTheBound("bound, HTTP/2", .h2);
}

test "a reader that pauses on an HTTPS HTTP/1.1 connection: the network thread waits until it unpauses" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try readerPaused("paused reader, HTTP/1.1", .http1_only);
}

test "a reader that pauses on an HTTP/2 connection: the network thread waits until it unpauses" {
    if (!http2 or !kit.trust.enabled) return error.SkipZigTest;
    try readerPaused("paused reader, HTTP/2", .h2);
}
