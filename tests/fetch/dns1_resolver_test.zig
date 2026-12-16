//! A Browser's network thread never waits for a name lookup (GH #231).
//!
//! libcurl resolves a host name inside curl_multi_perform unless it is built
//! with an asynchronous resolver - its threaded one (lib/asyn-thrdd.c: one
//! thread per lookup, a pipe that wakes the multi handle) or c-ares. The curl
//! package left the threaded resolver off on Darwin (its build.zig gated
//! USE_THREADS_POSIX on `!isBSD()`, and Zig's isBSD() counts Darwin), so on
//! macOS one slow getaddrinfo held every transfer of the Browser: fetches,
//! navigations, WebSockets - with no timeout once every handle asked curl for
//! no signals (GH #228: curl timed a synchronous lookup with alarm()). And
//! with the threaded resolver, curl_easy_cleanup of a handle whose lookup
//! still runs waited for the lookup (Curl_async_thrdd_destroy joins the
//! thread) unless the handle allows curl to leave it (CURLOPT_QUICK_EXIT), so
//! a cancel, a connect timeout during the lookup or the Browser's end held the
//! network thread on Linux too.
//!
//! Browsers never wait for a lookup on their network loop: Chrome posts
//! getaddrinfo to a thread-pool worker (net/dns/host_resolver_system_task.cc
//! PostSystemDnsResolutionTaskAndReply) or uses its own async DNS client, and
//! a cancelled task's lookup runs on there while its result is dropped
//! (~HostResolverSystemTask: "Any outstanding resolve attempts cannot be
//! cancelled, but they will post back ... to find that this task is
//! cancelled"; chromium 441df8442626); Firefox resolves on nsHostResolver's
//! thread pool; Safari through CFNetwork.
//!
//! THE RESOLVER STUB is a symbol: this file exports `getaddrinfo` for the
//! tests/fetch executable, which links libcurl statically, so curl's call
//! binds to it. It is not a testing-adapter control because no platform code
//! of Crane's resolves the name: curl calls getaddrinfo itself, from inside
//! the transfer. Chrome's tests replace the system resolver at the same point:
//! net/dns/host_resolver_proc.h HostResolverProc is "a getaddrinfo()-like
//! procedure ... used by tests to control the underlying resolutions", whose
//! chain ends in the system resolver as "the final fallback"
//! (mock_host_resolver.h RuleBasedHostResolverProc,
//! ScopedDefaultHostResolverProc; chromium 441df8442626). Every
//! name but two reserved .test names (RFC 6761: they never resolve in DNS) is
//! handed unchanged to the system's getaddrinfo, found with dlsym(RTLD_NEXT):
//! the next definition after this executable's, libc's - or, under
//! -Dsanitize-thread, the one TSan's runtime puts in front of it, never this
//! one again. `quick.dns1.test` answers at once; `held.dns1.test` waits until
//! the test lets it go (or a cap passes), then answers. Both answer with the
//! system's own answer for 127.0.0.1, so curl frees them with freeaddrinfo.
//!
//! The stub's state is the test's: each test begins with `Stub.begin` and
//! ends with `Stub.end`, which lets every held lookup go and waits until no
//! thread is inside the stub, so neither the next test of the launcher's
//! shuffled batch nor the process's end finds a lookup still held.
//!
//! Every wait is for a recorded state, with real time only as a guard; the
//! assertions read what the stub and the transfers recorded, never how long
//! something took.

const std = @import("std");
const builtin = @import("builtin");
const testing = std.testing;
const clock = @import("clock");
const fetch = @import("fetch");
const network = fetch.network;
const curl = network.curl_ffi;
const NetworkScheduler = network.NetworkScheduler;
const NetworkRequest = network.NetworkRequest;
const NetworkResponse = network.NetworkResponse;
const NetworkError = network.NetworkError;
const LoopbackListener = @import("loopback_listener").LoopbackListener;
const kit = @import("kit_curl_share");
const log = std.log.scoped(.dns1_resolver_test);

const quick_name = "quick.dns1.test";
const held_name = "held.dns1.test";

/// The resolver stub's record. One per process, because getaddrinfo is; a
/// test resets it at its start (`begin`) and leaves it open (`end`).
const Stub = struct {
    /// Whether a lookup of `held_name` may answer.
    open: std.atomic.Value(bool) = .init(true),
    /// Lookups of `held_name` that came into the stub, and those still in it.
    began: std.atomic.Value(u32) = .init(0),
    inside: std.atomic.Value(u32) = .init(0),
    /// Held lookups the cap let go - the test never did.
    capped: std.atomic.Value(u32) = .init(0),
    /// Lookups of the IP literal 127.0.0.1 that came to the stub (forwarded
    /// unchanged): curl's, not the stub's own answers.
    literals: std.atomic.Value(u32) = .init(0),
    /// How long a held lookup waits for the test at most.
    cap_ms: std.atomic.Value(u32) = .init(default_cap_ms),
    /// libc's getaddrinfo (dlsym RTLD_NEXT), found on first use.
    next: std.atomic.Value(usize) = .init(0),
    /// The threads that looked up one of the stub's names or the literal
    /// 127.0.0.1 - curl's resolver threads, one per lookup - and those of
    /// them that have ended (`noteLookupThread`). A resolver thread closes
    /// its lookup's wakeup descriptor itself when it is the last holder of
    /// the lookup (lib/asyn-thrdd.c addr_ctx_unlink), which with
    /// CURLOPT_QUICK_EXIT is any lookup whose transfer let go before the
    /// thread finished (async_thrdd_destroy detaches it): that close lands
    /// whenever the thread gets there, on its own thread. Its end is the
    /// recorded moment after it (GH #278).
    threads_entered: std.atomic.Value(u32) = .init(0),
    threads_ended: std.atomic.Value(u32) = .init(0),
    /// The thread-exit key `noteLookupThread` sets (pthread_key_create's
    /// destructor counts `threads_ended`): 0 none yet, 1 being made, 2 made.
    key_state: std.atomic.Value(u8) = .init(0),
    key: std.c.pthread_key_t = undefined,

    const default_cap_ms: u32 = 30_000;

    /// A test's start: no lookup of a previous test is in the stub, and
    /// `held_name` is held until `release`.
    fn begin(self: *Stub, cap_ms: u32) !void {
        if (self.inside.load(.acquire) != 0) return error.StubStillHoldsALookup;
        self.began.store(0, .release);
        self.capped.store(0, .release);
        self.cap_ms.store(cap_ms, .release);
        self.open.store(false, .release);
    }

    /// Let every held lookup answer.
    fn release(self: *Stub) void {
        self.open.store(true, .release);
    }

    /// A test's end: every held lookup answers, and has left the stub - and
    /// every lookup thread has ended, its descriptors closed, so none of
    /// them closes one while the next test reads the process's descriptors.
    fn end(self: *Stub) void {
        self.release();
        const deadline = clock.monotonicMillis() + 70_000;
        while (self.inside.load(.acquire) != 0) {
            if (clock.monotonicMillis() >= deadline) std.debug.panic("a held lookup never left the resolver stub", .{});
            clock.sleep(std.time.ns_per_ms);
        }
        self.waitForLookupThreads(70_000) catch std.debug.panic("a lookup thread never ended", .{});
        self.cap_ms.store(default_cap_ms, .release);
    }

    /// The calling thread is a lookup thread: counted once, and its end
    /// counted by the thread-exit key's destructor (`lookupThreadEnded`),
    /// which runs after the thread's function has returned.
    fn noteLookupThread(self: *Stub) void {
        if (self.key_state.load(.acquire) != 2) {
            if (self.key_state.cmpxchgStrong(0, 1, .acq_rel, .acquire) == null) {
                if (std.c.pthread_key_create(&self.key, lookupThreadEnded) != .SUCCESS) std.debug.panic("pthread_key_create failed", .{});
                self.key_state.store(2, .release);
            } else while (self.key_state.load(.acquire) != 2) std.atomic.spinLoopHint();
        }
        if (std.c.pthread_getspecific(self.key) != null) return;
        _ = self.threads_entered.fetchAdd(1, .acq_rel);
        _ = std.c.pthread_setspecific(self.key, @ptrCast(self));
    }

    /// Until every lookup thread so far has ended, `guard_ms` at most (a
    /// guard against a thread that never ends, not a bound under test).
    fn waitForLookupThreads(self: *Stub, guard_ms: i64) !void {
        const deadline = clock.monotonicMillis() + guard_ms;
        while (true) {
            const entered = self.threads_entered.load(.acquire);
            if (self.threads_ended.load(.acquire) >= entered) return;
            if (clock.monotonicMillis() >= deadline) return error.LookupThreadNeverEnded;
            clock.sleep(std.time.ns_per_ms);
        }
    }

    fn hold(self: *Stub) void {
        _ = self.inside.fetchAdd(1, .acq_rel);
        defer _ = self.inside.fetchSub(1, .acq_rel);
        _ = self.began.fetchAdd(1, .acq_rel);
        const deadline = clock.monotonicMillis() + self.cap_ms.load(.acquire);
        while (!self.open.load(.acquire)) {
            if (clock.monotonicMillis() >= deadline) {
                _ = self.capped.fetchAdd(1, .acq_rel);
                return;
            }
            clock.sleep(std.time.ns_per_ms);
        }
    }

    /// The getaddrinfo this executable would call without the stub.
    /// - Under -Dsanitize-thread on Linux, ThreadSanitizer's runtime is
    ///   linked into the executable, and its `getaddrinfo` is a weak alias
    ///   of its interceptor that the stub's strong one replaces; the
    ///   interceptor itself stays reachable as `__interceptor_getaddrinfo`
    ///   (compiler-rt interception.h, DECLARE_WRAPPER) and calls libc's
    ///   (REAL(getaddrinfo), found with dlsym(RTLD_NEXT) from the runtime,
    ///   which is in this executable: never the stub). It is the one to
    ///   call: it hides getaddrinfo's own malloc and free from the race
    ///   detector (tsan_interceptors_posix.cpp), as for any other caller.
    /// - Otherwise libc's, through dlsym(RTLD_NEXT): the next definition
    ///   after this executable's. On macOS a sanitizer runtime is a library
    ///   of its own whose interceptor replaces libSystem's by interposing
    ///   and calls libSystem's itself; whichever of the two dlsym answers,
    ///   it is not this executable's.
    /// Neither path reaches this executable's `getaddrinfo` again.
    fn nextGetaddrinfo(self: *Stub) *const Getaddrinfo {
        const known = self.next.load(.acquire);
        if (known != 0) return @ptrFromInt(known);
        const found: *const anyopaque = sanitizer: {
            // Named only in a sanitized build: the linker refuses the name
            // where no runtime defines it, weak or not.
            if (builtin.os.tag == .linux and builtin.sanitize_thread) {
                break :sanitizer @extern(*const Getaddrinfo, .{ .name = "__interceptor_getaddrinfo" });
            }
            // RTLD_NEXT: (void *)-1 in glibc's and Darwin's dlfcn.h.
            const rtld_next: *anyopaque = @ptrFromInt(std.math.maxInt(usize));
            break :sanitizer std.c.dlsym(rtld_next, "getaddrinfo") orelse std.debug.panic("dlsym(RTLD_NEXT, getaddrinfo) found nothing", .{});
        };
        if (@intFromPtr(found) == @intFromPtr(&getaddrinfo)) std.debug.panic("the next getaddrinfo is the stub itself", .{});
        self.next.store(@intFromPtr(found), .release);
        return @ptrCast(@alignCast(found));
    }
};

const Getaddrinfo = fn (
    noalias node: ?[*:0]const u8,
    noalias service: ?[*:0]const u8,
    noalias hints: ?*const std.c.addrinfo,
    noalias res: *?*std.c.addrinfo,
) callconv(.c) std.c.EAI;

// The stub's record: getaddrinfo is one per process, so its record is too.
// Test-only (this file is built into the tests/fetch executable alone).
var stub: Stub = .{};

/// A lookup thread ended (the destructor of `Stub.key`).
fn lookupThreadEnded(_: *anyopaque) callconv(.c) void {
    _ = stub.threads_ended.fetchAdd(1, .acq_rel);
}

/// The tests/fetch executable's getaddrinfo (see the file's doc comment).
export fn getaddrinfo(
    noalias node: ?[*:0]const u8,
    noalias service: ?[*:0]const u8,
    noalias hints: ?*const std.c.addrinfo,
    noalias res: *?*std.c.addrinfo,
) callconv(.c) std.c.EAI {
    const next = stub.nextGetaddrinfo();
    const name = node orelse return next(node, service, hints, res);
    const host = std.mem.span(name);
    if (std.ascii.eqlIgnoreCase(host, held_name)) {
        stub.noteLookupThread();
        stub.hold();
        return next("127.0.0.1", service, hints, res);
    }
    if (std.ascii.eqlIgnoreCase(host, quick_name)) {
        stub.noteLookupThread();
        return next("127.0.0.1", service, hints, res);
    }
    if (std.mem.eql(u8, host, "127.0.0.1")) {
        stub.noteLookupThread();
        _ = stub.literals.fetchAdd(1, .acq_rel);
    }
    return next(node, service, hints, res);
}

/// A loopback HTTP/1.1 server answering "ok" to every request, a thread per
/// connection (keep-alive).
const Server = struct {
    listener: LoopbackListener,
    accept_thread: ?std.Thread = null,
    live: std.atomic.Value(u32) = .init(0),

    fn start(self: *Server) !void {
        self.* = .{ .listener = try LoopbackListener.open(.{}) };
        errdefer self.listener.close();
        self.accept_thread = try std.Thread.spawn(.{}, acceptLoop, .{self});
    }

    fn stop(self: *Server) void {
        self.listener.stop();
        if (self.accept_thread) |t| t.join();
        self.listener.close();
        var waited: usize = 0;
        while (self.live.load(.acquire) != 0 and waited < 20_000) : (waited += 1) clock.sleep(std.time.ns_per_ms / 2);
    }

    /// "http://<host>:<port>/".
    fn url(self: *Server, buf: []u8, host: []const u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "http://{s}:{d}/", .{ host, self.listener.port() });
    }

    fn acceptLoop(self: *Server) void {
        while (self.listener.accept()) |stream| {
            _ = self.live.fetchAdd(1, .acq_rel);
            const t = std.Thread.spawn(.{}, serve, .{ self, stream }) catch {
                _ = self.live.fetchSub(1, .acq_rel);
                stream.close(std.testing.io);
                continue;
            };
            t.detach();
        }
    }

    fn serve(self: *Server, stream: std.Io.net.Stream) void {
        const io = std.testing.io;
        defer _ = self.live.fetchSub(1, .acq_rel);
        defer stream.close(io);
        var in_buf: [4096]u8 = undefined;
        var reader = stream.reader(io, &in_buf);
        var out_buf: [0]u8 = .{};
        var writer = stream.writer(io, &out_buf);
        while (!self.listener.isStopping()) {
            const end = while (true) {
                const buffered = reader.interface.buffered();
                if (std.mem.indexOf(u8, buffered, "\r\n\r\n")) |at| break at + 4;
                reader.interface.fillMore() catch return;
            };
            reader.interface.toss(end);
            writer.interface.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 2\r\n\r\nok") catch return;
            writer.interface.flush() catch return;
        }
    }
};

/// A GET with no proxy (whatever the host's environment says).
fn get(url: []const u8, context: *network.NetworkContext) NetworkRequest {
    return .{ .url = url, .method = "GET", .headers = &.{}, .body = null, .proxy = .{ .url = "" }, .network = context };
}

/// One transfer's end, as its agent heard it, and whether the stub still
/// held the other lookup at that moment.
const Outcome = struct {
    ended: bool = false,
    err: ?NetworkError = null,
    body_ok: bool = false,
    /// Lookups of `held_name` still inside the stub when the end came.
    held_inside: u32 = 0,

    fn record(context: ?*anyopaque, result: NetworkError!NetworkResponse) void {
        const self: *Outcome = @ptrCast(@alignCast(context.?));
        self.held_inside = stub.inside.load(.acquire);
        self.ended = true;
        var response = result catch |err| {
            self.err = err;
            return;
        };
        defer response.deinit();
        self.body_ok = response.status == 200 and response.body != null and std.mem.eql(u8, response.body.?, "ok");
    }
};

/// Deliver the scheduler's news until `outcome` has ended, at most
/// `guard_ms` (a guard against a hang, not a bound under test).
fn waitForEnd(scheduler: *NetworkScheduler, outcome: *const Outcome, guard_ms: i64) bool {
    const deadline = clock.monotonicMillis() + guard_ms;
    while (!outcome.ended) {
        if (clock.monotonicMillis() >= deadline) return false;
        _ = scheduler.pump();
        scheduler.waitForSockets(5);
    }
    return true;
}

/// Wait until `held_name`'s lookup has come into the stub (10 s guard).
fn waitForHeldLookup() !void {
    const deadline = clock.monotonicMillis() + 10_000;
    while (stub.began.load(.acquire) == 0) {
        if (clock.monotonicMillis() >= deadline) return error.HeldLookupNeverStarted;
        clock.sleep(std.time.ns_per_ms / 2);
    }
}

/// A transfer to `quick_name` completes while `held_name`'s lookup is still
/// held: the network thread is not waiting for it.
fn quickTransferCompletesWhileHeld(scheduler: *NetworkScheduler, context: *network.NetworkContext, server: *Server) !void {
    var buf: [96]u8 = undefined;
    const request = get(try server.url(&buf, quick_name), context);
    var outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &request, Outcome.record, &outcome);
    if (!waitForEnd(scheduler, &outcome, 10_000)) return error.NetworkThreadWaitedForAnotherHostsLookup;
    try testing.expectEqual(@as(?NetworkError, null), outcome.err);
    try testing.expect(outcome.body_ok);
    // Answered while the other lookup was still in the stub.
    try testing.expectEqual(@as(u32, 1), outcome.held_inside);
    try testing.expectEqual(@as(u32, 0), stub.capped.load(.acquire));
}

test "a loopback transfer looks its IP literal up on macOS, and only there" {
    // curl resolves an IP literal through getaddrinfo on Apple systems
    // (lib/curl_setup.h USE_RESOLVE_ON_IPS: on an IPv6-only network with
    // NAT64, getaddrinfo synthesizes the IPv6 address of an IPv4 literal);
    // elsewhere Curl_resolv turns the literal into an address itself
    // (Curl_str2addr). So on macOS every connection to 127.0.0.1 - every
    // WPT and perf page - starts a lookup, on a resolver thread since GH
    // #231, once per Browser and literal while curl's DNS cache keeps it.
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    try stub.begin(Stub.default_cap_ms);
    defer stub.end();

    const before = stub.literals.load(.acquire);
    var buf: [96]u8 = undefined;
    const request = get(try server.url(&buf, "127.0.0.1"), &context);
    var outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &request, Outcome.record, &outcome);
    if (!waitForEnd(&scheduler, &outcome, 10_000)) return error.LoopbackTransferNeverEnded;
    try testing.expect(outcome.body_ok);
    const looked_up = stub.literals.load(.acquire) - before;
    if (builtin.os.tag.isDarwin()) {
        try testing.expect(looked_up >= 1);
    } else {
        try testing.expectEqual(@as(u32, 0), looked_up);
    }
}

test "libcurl as Crane builds it resolves names off the thread that drives its transfers (AsynchDNS)" {
    const info = curl.c.curl_version_info(curl.c.CURLVERSION_NOW);
    try testing.expect(info != null);
    try testing.expect(info.*.features & curl.c.CURL_VERSION_ASYNCHDNS != 0);
}

test "while one host's lookup is held, a transfer to another host completes on the same network thread" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    try stub.begin(Stub.default_cap_ms);
    defer stub.end();

    var held_buf: [96]u8 = undefined;
    const held = get(try server.url(&held_buf, held_name), &context);
    var held_outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &held, Outcome.record, &held_outcome);
    try waitForHeldLookup();

    try quickTransferCompletesWhileHeld(&scheduler, &context, &server);
    try testing.expect(!held_outcome.ended);

    // Let it answer: the held transfer completes too.
    stub.release();
    if (!waitForEnd(&scheduler, &held_outcome, 10_000)) return error.HeldTransferNeverEnded;
    try testing.expectEqual(@as(?NetworkError, null), held_outcome.err);
    try testing.expect(held_outcome.body_ok);
}

test "a lookup that does not answer fails its transfer at the request's connect timeout, and the network thread goes on" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    try stub.begin(Stub.default_cap_ms);
    defer stub.end();

    var held_buf: [96]u8 = undefined;
    var held = get(try server.url(&held_buf, held_name), &context);
    // curl's connect timeout covers the name lookup (CURLOPT_CONNECTTIMEOUT:
    // "the entire connection phase - name resolves, connect, handshakes").
    held.connect_timeout_ms = 300;
    const started_ms = clock.monotonicMillis();
    var held_outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &held, Outcome.record, &held_outcome);
    try waitForHeldLookup();
    if (!waitForEnd(&scheduler, &held_outcome, 10_000)) return error.LookupHadNoTimeout;
    try testing.expectEqual(@as(?NetworkError, NetworkError.RequestTimeout), held_outcome.err);
    // Its end came while the lookup was still in the stub: the timeout, not
    // the answer, ended it - and no sooner than the timeout (a lower bound).
    try testing.expectEqual(@as(u32, 1), held_outcome.held_inside);
    try testing.expect(clock.monotonicMillis() - started_ms >= 300);

    // The timed-out transfer is gone from the thread, its lookup still held:
    // the thread drives the next transfer.
    try quickTransferCompletesWhileHeld(&scheduler, &context, &server);
}

test "a transfer cancelled during its lookup leaves the network thread free while the lookup goes on" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    defer context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    defer scheduler.deinit();
    try stub.begin(Stub.default_cap_ms);
    defer stub.end();

    var held_buf: [96]u8 = undefined;
    const held = get(try server.url(&held_buf, held_name), &context);
    var held_outcome: Outcome = .{};
    const job = try scheduler.start(testing.allocator, &held, Outcome.record, &held_outcome);
    try waitForHeldLookup();
    scheduler.cancel(job);

    try quickTransferCompletesWhileHeld(&scheduler, &context, &server);
    // A cancelled job hears nothing.
    try testing.expect(!held_outcome.ended);
}

// THE ABANDONED LOOKUP'S DESCRIPTORS. A lookup holds one thing the system
// gives it: its wakeup, which curl makes with lib/socketpair.h's
// wakeup_create in addr_ctx_create (lib/asyn-thrdd.c) - an eventfd where curl
// has one (USE_EVENTFD: Linux), a pipe elsewhere (HAVE_PIPE: macOS). The
// abandoned-lookup test finds the held lookup's as the descriptors of that
// kind that opened between two reads, and checks them closed in a third.
//
// A read compares what each descriptor IS, its identity, never its number
// alone: the kernel hands a freed number out again at once (GH #278). And an
// identity is compared only where it names one file, because the launcher
// runs a directory's tests in shared processes, so another thread - one a test
// left, or the system's - may open and close descriptors while the test reads
// them (GH #502):
// - Only the wakeup's kind counts. On macOS fstat gives every socket and
//   kqueue device 0 and inode 0 (XNU: soo_stat, kqueue_stat), as the old
//   reads gave a descriptor that closed between their fcntl scan and their
//   fstat, so a socket another thread had open between the first two reads
//   and another at its number in the third read as one descriptor kept open.
// - A read takes each descriptor's identity as it finds it open: one that
//   closes during the read is read as closed, never as open with no identity.
// - An identity is compared only while its file is held (`Pins`): Linux hands
//   a closed eventfd's eventfd-id to the next eventfd at once (the kernel's
//   ida gives out its lowest free id: 1,000 of 1,000 back-to-back), and a
//   pipe's inode on macOS is its kernel address, which "may be recycled
//   relatively quickly" (XNU bsd/kern/sys_pipe.c pipe_stat).

/// The descriptor numbers a read looks at: a test process's own are far
/// below it (a pin taking a number past it fails the test, `Pins.hold`).
const fd_limit = 1024;
const FdSet = std.bit_set.StaticBitSet(fd_limit);

/// What a wakeup-kind descriptor is: on Linux an eventfd's own id from
/// /proc/self/fdinfo/<fd> ("eventfd-id"; every eventfd shares one /proc link,
/// "anon_inode:[eventfd]"), on macOS a pipe's device and inode.
const Identity = struct { dev: u64 = 0, ino: u64 = 0, eventfd: u64 = 0 };

/// The identity of `fd` if it is open now and of the wakeup's kind; null if
/// it is closed, another kind, or one whose identity cannot be told (an
/// eventfd on a kernel that shows no eventfd-id: such a kernel finds no
/// lookup descriptor at all, and the test says so).
fn wakeupIdentity(fd: usize) ?Identity {
    if (builtin.os.tag == .linux) {
        var path_buf: [64]u8 = undefined;
        const text = std.fmt.bufPrint(path_buf[0..63], "/proc/self/fd/{d}", .{fd}) catch return null;
        path_buf[text.len] = 0;
        var link_buf: [64]u8 = undefined;
        const n = std.c.readlink(@ptrCast(&path_buf), &link_buf, link_buf.len);
        if (n <= 0) return null;
        if (!std.mem.eql(u8, link_buf[0..@intCast(n)], "anon_inode:[eventfd]")) return null;
        // 0: closed since the readlink, or no eventfd-id shown.
        const id = eventfdId(fd);
        if (id == 0) return null;
        return .{ .eventfd = id };
    }
    var st: std.c.Stat = undefined;
    if (std.c.fstat(@intCast(fd), &st) != 0) return null;
    if (@as(u32, @intCast(st.mode)) & std.c.S.IFMT != std.c.S.IFIFO) return null;
    // A kqueue reads as a FIFO too, with inode 0 (XNU kern_event.c
    // kqueue_stat); a pipe's inode is a hash of its kernel address.
    if (st.ino == 0) return null;
    return .{ .dev = wide(st.dev), .ino = wide(st.ino) };
}

/// Duplicates that hold files while the test compares their identities, so
/// that no other file takes one of them meanwhile (see above). Reads skip
/// the duplicates themselves.
const Pins = struct {
    held: FdSet = .empty,

    /// Hold the file of every descriptor of `which` that is still the one
    /// `read` found there (one that has closed since holds nothing).
    fn hold(self: *Pins, which: FdSet, read: *const Descriptors) !void {
        var it = which.iterator(.{});
        while (it.next()) |fd| {
            const dup = std.c.fcntl(@intCast(fd), std.c.F.DUPFD_CLOEXEC, @as(c_int, 0));
            if (dup < 0) continue;
            const id = wakeupIdentity(@intCast(dup));
            if (id == null or !std.meta.eql(id.?, read.ids[fd])) {
                _ = std.c.close(dup);
                continue;
            }
            if (dup >= fd_limit) {
                _ = std.c.close(dup);
                return error.PinPastFdLimit;
            }
            self.held.set(@intCast(dup));
        }
    }

    fn release(self: *Pins) void {
        var it = self.held.iterator(.{});
        while (it.next()) |fd| _ = std.c.close(@intCast(fd));
        self.held = .empty;
    }
};

/// A descriptor of the kind curl makes a lookup's wakeup with: an eventfd on
/// Linux, a pipe elsewhere.
const Wakeup = struct {
    fds: [2]std.c.fd_t = .{ -1, -1 },

    fn open() !Wakeup {
        var self: Wakeup = .{};
        if (builtin.os.tag == .linux) {
            const fd = std.c.eventfd(0, 0);
            if (fd < 0) return error.EventfdFailed;
            self.fds[0] = fd;
        } else if (std.c.pipe(&self.fds) != 0) return error.PipeFailed;
        return self;
    }

    fn close(self: *Wakeup) void {
        for (&self.fds) |*fd| {
            if (fd.* >= 0) _ = std.c.close(fd.*);
            fd.* = -1;
        }
    }
};

/// The process's open descriptors of the wakeup's kind, each with its
/// identity - read one descriptor at a time, each as it is found.
const Descriptors = struct {
    open: FdSet,
    ids: [fd_limit]Identity,

    /// Every descriptor but `pins`' own duplicates.
    fn read(pins: *const Pins) Descriptors {
        var self: Descriptors = .{ .open = .empty, .ids = @splat(.{}) };
        for (0..fd_limit) |fd| {
            if (pins.held.isSet(fd)) continue;
            const id = wakeupIdentity(fd) orelse continue;
            self.open.set(fd);
            self.ids[fd] = id;
        }
        return self;
    }

    /// Whether `fd` is open in both reads as the same file.
    fn same(self: *const Descriptors, other: *const Descriptors, fd: usize) bool {
        if (!self.open.isSet(fd) or !other.open.isSet(fd)) return false;
        return std.meta.eql(self.ids[fd], other.ids[fd]);
    }

    /// The descriptors of this read that `before` did not have: a number
    /// closed then, or open then as another file.
    fn newSince(self: *const Descriptors, before: *const Descriptors) FdSet {
        var set: FdSet = .empty;
        var it = self.open.iterator(.{});
        while (it.next()) |fd| if (!self.same(before, fd)) set.set(fd);
        return set;
    }

    /// Whether any of `which`, as this read found them, is still open as
    /// the same file in `now` - exact while `which` is pinned.
    fn anyStillOpen(self: *const Descriptors, which: FdSet, now: *const Descriptors) bool {
        var it = which.iterator(.{});
        while (it.next()) |fd| if (self.same(now, fd)) return true;
        return false;
    }
};

fn wide(value: anytype) u64 {
    return switch (@typeInfo(@TypeOf(value)).int.signedness) {
        .signed => @bitCast(@as(i64, value)),
        .unsigned => @intCast(value),
    };
}

/// The "eventfd-id:" line of /proc/self/fdinfo/<fd>, or 0 (not an eventfd,
/// or a kernel that does not show it).
fn eventfdId(fd: usize) u64 {
    var path_buf: [64]u8 = undefined;
    const text = std.fmt.bufPrint(path_buf[0..63], "/proc/self/fdinfo/{d}", .{fd}) catch return 0;
    path_buf[text.len] = 0;
    const info = std.c.open(@ptrCast(&path_buf), .{}, @as(std.c.mode_t, 0));
    if (info < 0) return 0;
    defer _ = std.c.close(info);
    var buf: [512]u8 = undefined;
    const n = std.c.read(info, &buf, buf.len);
    if (n <= 0) return 0;
    const content = buf[0..@intCast(n)];
    const key = "eventfd-id:";
    const at = std.mem.indexOf(u8, content, key) orelse return 0;
    var rest = std.mem.trimStart(u8, content[at + key.len ..], " \t");
    if (std.mem.indexOfScalar(u8, rest, '\n')) |end| rest = rest[0..end];
    return std.fmt.parseUnsigned(u64, std.mem.trim(u8, rest, " \t"), 10) catch 0;
}

test "the abandoned-lookup check counts only what the lookup holds, however the process hands out numbers and identities" {
    // The launcher runs a directory's tests in shared processes (tests/
    // AGENTS.md, "A test directory is one executable"), so a thread another
    // test left - or one of the system's - may open and close descriptors
    // while a test reads them. This test's own thread stands in for it,
    // around the three reads the abandoned-lookup test makes (GH #502).
    var pins: Pins = .{};
    defer pins.release();
    const before = Descriptors.read(&pins);
    try pins.hold(before.open, &before);
    // Between the first two reads: a socket, and a file of the kind a
    // lookup's wakeup is.
    const socket_a = std.c.socket(std.c.AF.INET, std.c.SOCK.STREAM, 0);
    if (socket_a < 0) return error.SocketFailed;
    var socket_a_open = true;
    defer if (socket_a_open) {
        _ = std.c.close(socket_a);
    };
    var wakeup_a = try Wakeup.open();
    defer wakeup_a.close();
    const after = Descriptors.read(&pins);
    const opened = after.newSince(&before);
    try pins.hold(opened, &after);

    // Both close, and the process opens new ones in their places:
    // - another socket takes the first one's number (dup2 replaces it in one
    //   step, so no other thread can take the number between);
    const socket_b = std.c.socket(std.c.AF.INET, std.c.SOCK.STREAM, 0);
    if (socket_b < 0) return error.SocketFailed;
    if (std.c.dup2(socket_b, socket_a) != socket_a) return error.Dup2Failed;
    _ = std.c.close(socket_b);
    // - the wakeup closes before the next one is made, which takes its
    //   number - the kernel's lowest free one - and may take what it was:
    //   Linux hands a closed eventfd's eventfd-id to the next eventfd.
    const wakeup_a_fd = wakeup_a.fds[0];
    wakeup_a.close();
    var wakeup_b = try Wakeup.open();
    defer wakeup_b.close();
    const now = Descriptors.read(&pins);
    _ = std.c.close(socket_a);
    socket_a_open = false;

    // Neither new one is what was open between the first two reads.
    if (after.anyStillOpen(opened, &now)) {
        log.err("descriptors opened between the reads read as still open: the socket at {d}, the wakeup at {d} (its successor at {d})", .{ socket_a, wakeup_a_fd, wakeup_b.fds[0] });
        return error.ReplacedDescriptorReadAsKept;
    }
}

test "a Browser's network ends without waiting for a lookup in flight, and the lookup frees what it holds when it answers" {
    try network.globalInit();
    defer network.globalCleanup();
    var server: Server = undefined;
    try server.start();
    defer server.stop();
    var context = network.NetworkContext.init(testing.allocator);
    var context_ended = false;
    defer if (!context_ended) context.deinit();
    var scheduler = NetworkScheduler.init(testing.allocator);
    var scheduler_ended = false;
    defer if (!scheduler_ended) scheduler.deinit();
    // The cap is this test's guard: the network's end cannot be interrupted,
    // so a network that waits for the lookup waits until the cap lets it go.
    try stub.begin(10_000);
    defer stub.end();

    // The network thread, its multi handle and a kept connection exist
    // before the held lookup starts: what opens after is the lookup's. The
    // warm-up goes to the IP literal: a name's lookup would leave its context
    // - and its wakeup descriptor - on the easy handle (lib/asyn-thrdd.c:
    // Curl_async_is_resolved keeps it), and the held transfer's start on that
    // handle closes it and makes the new one in its place: the same number,
    // and on Linux an eventfd with the same eventfd-id, so the held lookup
    // would seem to open nothing (GH #278). curl resolves a literal itself
    // on Linux; on macOS it asks getaddrinfo (USE_RESOLVE_ON_IPS), with a
    // wakeup pipe that the network thread closes with the warm-up's handle
    // after its agent heard the end - so it may still be open at the first
    // read, which pins it: the held lookup's pipe may take its number, never
    // its identity.
    var quick_buf: [96]u8 = undefined;
    const quick = get(try server.url(&quick_buf, "127.0.0.1"), &context);
    var quick_outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &quick, Outcome.record, &quick_outcome);
    if (!waitForEnd(&scheduler, &quick_outcome, 10_000)) return error.QuickTransferNeverEnded;
    try testing.expect(quick_outcome.body_ok);
    var pins: Pins = .{};
    defer pins.release();
    const before = Descriptors.read(&pins);
    try pins.hold(before.open, &before);
    var held_buf: [96]u8 = undefined;
    const held = get(try server.url(&held_buf, held_name), &context);
    var held_outcome: Outcome = .{};
    _ = try scheduler.start(testing.allocator, &held, Outcome.record, &held_outcome);
    try waitForHeldLookup();
    // The lookup's own descriptors: its wakeup - the descriptors of that kind
    // open now that were not, as the same file, before ("THE ABANDONED
    // LOOKUP'S DESCRIPTORS" above). Pinned, so that no other file can take
    // their identities before the last read.
    const after = Descriptors.read(&pins);
    const lookup_fds = after.newSince(&before);
    try pins.hold(lookup_fds, &after);

    // The agent ends, then the Browser's network - with the lookup held.
    scheduler.deinit();
    scheduler_ended = true;
    context.deinit();
    context_ended = true;
    try testing.expectEqual(@as(u32, 0), stub.capped.load(.acquire));
    try testing.expectEqual(@as(u32, 1), stub.inside.load(.acquire));
    try testing.expect(!held_outcome.ended);

    // The lookup answers after its handle is gone: its thread frees the
    // lookup's context - and closes its descriptors with it (lib/asyn-thrdd.c
    // addr_ctx_unlink: the last reference closes the wakeup pipe and frees).
    try testing.expect(lookup_fds.count() >= 1);
    stub.release();
    // Its thread's end is the moment after its last unlink.
    stub.waitForLookupThreads(10_000) catch return error.AbandonedLookupNeverEnded;
    const now = Descriptors.read(&pins);
    if (after.anyStillOpen(lookup_fds, &now)) {
        var it = lookup_fds.iterator(.{});
        while (it.next()) |fd| if (after.same(&now, fd)) log.err("the abandoned lookup's descriptor {d} is still open: {any}", .{ fd, now.ids[fd] });
        return error.AbandonedLookupKeptItsDescriptors;
    }
}

test "kit/curl's quick-exit option is curl.h's CURLOPT_QUICK_EXIT" {
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_QUICK_EXIT), kit.options.CURLOPT_QUICK_EXIT);
}
