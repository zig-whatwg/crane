//! libcurl never changes a signal's disposition in a Crane process (GH #228).
//!
//! macOS's sigaction writes a signal's new action before it clears the
//! signal's pending instances, without the lock that delivery holds
//! (xnu bsd/kern/kern_sig.c setsigvec and kern_fork.c
//! proc_set_sigact_trampact), and delivery reads the action again after it
//! chose the signal (postsig_locked). So a SIGPIPE being delivered to one
//! thread while another sets SIGPIPE to SIG_IGN reaches the catcher SIG_IGN,
//! address 1: the process dies with SIGBUS at pc 0x1. SIGPIPE there is
//! process-directed (xnu soo_write and dofilewrite: psignal on the process),
//! so any thread may take it - a test's main thread sleeping in nanosleep
//! did. libcurl wrote SIG_IGN and back on the network thread around every
//! perform, cleanup and send of a handle that allows signals (lib/sigpipe.h
//! sigpipe_ignore / sigpipe_restore): Crane's fetch handles did, and curl's
//! own admin handles of a multi and a share always do (their no_signal is
//! FALSE until a handle is added, and a share's never changes).
//!
//! Chrome sets SIGPIPE's disposition once at start and nothing changes it
//! after (content/app/content_main.cc SetupSignalHandlers). Crane's process
//! does the same through std's Io.Threaded, and its libcurl is built with no
//! SIGPIPE switching at all (kit/curl curl_build.zig: HAVE_SIGACTION left
//! undefined), and every handle Crane configures asks curl for no signals
//! (CURLOPT_NOSIGNAL, kit/curl options.zig `apply`), so curl's alarm-based
//! DNS timeout (SIGALRM, lib/hostip.c Curl_resolv_timeout - live wherever
//! curl's resolver is synchronous, as on macOS until GH #231) is never armed
//! either. (Every curl Crane builds now resolves on threads of its own, which
//! compiles that path out: tests/fetch/dns1_resolver_test.zig.)
//!
//! Each test reads the disposition from inside curl - a callback curl runs
//! in the middle of a transfer - and compares it with the process's own. The
//! transfers go nowhere: the socket-open callback refuses every socket, so
//! no network is needed.

const std = @import("std");
const testing = std.testing;
const posix = std.posix;
const fetch = @import("fetch");
const network = fetch.network;
const curl = network.curl_ffi;
const kit = @import("kit_curl_share");

/// curl.h's CURL_SOCKET_BAD.
const socket_bad: c_int = -1;

/// A signal's action now: its handler's address (0 SIG_DFL, 1 SIG_IGN).
fn disposition(sig: posix.SIG) usize {
    var action: posix.Sigaction = undefined;
    posix.sigaction(sig, null, &action);
    return if (action.handler.handler) |h| @intFromPtr(h) else 0;
}

/// What curl's callbacks saw, on the thread curl runs them on (the test's).
const Probe = struct {
    sig: posix.SIG,
    /// The disposition when the probe last ran; how many times it ran.
    seen: usize = std.math.maxInt(usize),
    calls: u32 = 0,

    fn look(probe: *Probe) void {
        probe.seen = disposition(probe.sig);
        probe.calls += 1;
    }
};

/// CURLOPT_OPENSOCKETFUNCTION: look, then refuse the socket - the transfer
/// ends there (CURLE_COULDNT_CONNECT) without touching the network.
fn openSocket(clientp: ?*anyopaque, purpose: c_uint, address: ?*anyopaque) callconv(.c) c_int {
    _ = purpose;
    _ = address;
    const probe: *Probe = @ptrCast(@alignCast(clientp.?));
    probe.look();
    return socket_bad;
}

/// CURLOPT_RESOLVER_START_FUNCTION: look, and let the resolve go on. curl
/// runs it inside the resolve - after Curl_resolv_timeout armed its alarm,
/// when it arms one.
fn resolverStart(resolver_state: ?*anyopaque, reserved: ?*anyopaque, userdata: ?*anyopaque) callconv(.c) c_int {
    _ = resolver_state;
    _ = reserved;
    const probe: *Probe = @ptrCast(@alignCast(userdata.?));
    probe.look();
    return 0;
}

fn get(url: []const u8) network.NetworkRequest {
    return .{ .url = url, .method = "GET", .headers = &.{}, .body = null };
}

test "curl as Crane builds it leaves SIGPIPE's disposition alone in a transfer on the network thread's multi handle, even on a handle that allows signals" {
    try network.globalInit();
    defer network.globalCleanup();
    // The process's SIGPIPE disposition (std's Io.Threaded no-op handler, or
    // the default): anything but SIG_IGN, so a switch to SIG_IGN shows.
    const before = disposition(.PIPE);
    try testing.expect(before != 1);

    // curl's defaults: this handle allows signals (no CURLOPT_NOSIGNAL), as
    // curl's own admin handles do.
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    var probe: Probe = .{ .sig = .PIPE };
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_URL, @as([*:0]const u8, "http://127.0.0.1:1/"));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_OPENSOCKETFUNCTION, &openSocket);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_OPENSOCKETDATA, @as(*anyopaque, &probe));

    // Driven as the network thread drives every transfer (kit/curl multi.zig).
    const multi = kit.multi.Multi.create() orelse return error.OutOfMemory;
    defer multi.destroy();
    try testing.expect(multi.add(handle));
    var rounds: usize = 0;
    while (multi.perform() > 0 and rounds < 500) : (rounds += 1) multi.poll(10);
    const done = multi.nextDone() orelse return error.TransferDidNotEnd;
    multi.remove(handle);

    try testing.expectEqual(@as(c_uint, curl.c.CURLE_COULDNT_CONNECT), done.result);
    try testing.expect(probe.calls >= 1);
    // Inside curl_multi_perform: the process's disposition, not SIG_IGN.
    try testing.expectEqual(before, probe.seen);
    try testing.expectEqual(before, disposition(.PIPE));
}

test "curl as Crane builds it leaves SIGPIPE's disposition alone in curl_easy_perform, even on a handle that allows signals" {
    try network.globalInit();
    defer network.globalCleanup();
    const before = disposition(.PIPE);
    try testing.expect(before != 1);

    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    var probe: Probe = .{ .sig = .PIPE };
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_URL, @as([*:0]const u8, "http://127.0.0.1:1/"));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_OPENSOCKETFUNCTION, &openSocket);
    _ = curl.easy_setopt(handle, curl.c.CURLOPT_OPENSOCKETDATA, @as(*anyopaque, &probe));

    try testing.expectEqual(@as(c_uint, curl.c.CURLE_COULDNT_CONNECT), curl.easy_perform(handle));
    try testing.expect(probe.calls >= 1);
    try testing.expectEqual(before, probe.seen);
    try testing.expectEqual(before, disposition(.PIPE));
}

test "a fetch transfer's handle asks curl for no signals: no SIGALRM handler is installed for its name resolve" {
    try network.globalInit();
    defer network.globalCleanup();
    const before = disposition(.ALRM);

    const request = get("http://127.0.0.1:1/");
    const transfer = try network.Transfer.create(testing.allocator, &request, .{});
    defer transfer.destroy();
    var resolve_probe: Probe = .{ .sig = .ALRM };
    var socket_probe: Probe = .{ .sig = .PIPE };
    _ = curl.easy_setopt(transfer.handle, curl.c.CURLOPT_PROXY, @as([*:0]const u8, ""));
    _ = curl.easy_setopt(transfer.handle, curl.c.CURLOPT_RESOLVER_START_FUNCTION, &resolverStart);
    _ = curl.easy_setopt(transfer.handle, curl.c.CURLOPT_RESOLVER_START_DATA, @as(*anyopaque, &resolve_probe));
    _ = curl.easy_setopt(transfer.handle, curl.c.CURLOPT_OPENSOCKETFUNCTION, &openSocket);
    _ = curl.easy_setopt(transfer.handle, curl.c.CURLOPT_OPENSOCKETDATA, @as(*anyopaque, &socket_probe));

    try testing.expectEqual(@as(c_uint, curl.c.CURLE_COULDNT_CONNECT), curl.easy_perform(transfer.handle));
    try testing.expect(resolve_probe.calls >= 1);
    // Inside the resolve: the process's SIGALRM disposition. A handle that
    // allows signals, on a curl whose resolver is synchronous (macOS until
    // GH #231), has curl's alarmfunc there - and alarm() armed for the
    // process.
    try testing.expectEqual(before, resolve_probe.seen);
    try testing.expectEqual(before, disposition(.ALRM));
}

test "kit/curl's no-signals option is curl.h's CURLOPT_NOSIGNAL" {
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_NOSIGNAL), kit.options.CURLOPT_NOSIGNAL);
}
