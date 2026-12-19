//! curl's multi interface for a Browser's network thread
//! (fetch.network.NetworkThread): one multi handle per Browser, driven by
//! that one thread - curl's rule ("It is not supported to share connections
//! between multiple concurrent threads", docs/libcurl/opts/
//! CURLSHOPT_SHARE.md, CURL_LOCK_DATA_CONNECT; and HTTP/2 multiplexing only
//! adds transfers to a connection "held by the same multi or easy handle").
//! The shape is WebKit's curl port, whose CurlRequestScheduler runs every
//! transfer on one "curlThread": poll, perform, read the finished
//! (Source/WebCore/platform/network/curl/CurlRequestScheduler.cpp,
//! workerThread), woken from other threads through the multi handle's
//! wakeup (wakeUpThreadIfPossible). Reproduced, not copied.
//!
//! Every call but `wakeup` is the network thread's. Easy handles stay
//! opaque here: fetch configures them (its transfers) and hands them over.
//!
//! The kit links no curl headers in this module: curl's multi API is
//! declared here with curl.h's values (libcurl 8), as share.zig declares the
//! share API, and libcurl - linked into `fetch` - provides it at link time.

const std = @import("std");

/// curl.h's CURLM and CURL (`typedef void`).
const CURLM = anyopaque;
const CURL = anyopaque;

/// struct curl_waitfd (unused: no extra descriptors are passed).
const WaitFd = extern struct {
    fd: c_int = 0,
    events: c_short = 0,
    revents: c_short = 0,
};

/// struct CURLMsg.
const Msg = extern struct {
    msg: c_uint,
    easy_handle: ?*CURL,
    data: extern union {
        whatever: ?*anyopaque,
        result: c_uint,
    },
};

extern fn curl_multi_init() ?*CURLM;
extern fn curl_multi_cleanup(multi_handle: ?*CURLM) c_int;
extern fn curl_multi_add_handle(multi_handle: ?*CURLM, curl_handle: ?*CURL) c_int;
extern fn curl_multi_remove_handle(multi_handle: ?*CURLM, curl_handle: ?*CURL) c_int;
extern fn curl_multi_perform(multi_handle: ?*CURLM, running_handles: [*c]c_int) c_int;
extern fn curl_multi_poll(multi_handle: ?*CURLM, extra_fds: [*c]WaitFd, extra_nfds: c_uint, timeout_ms: c_int, ret: [*c]c_int) c_int;
extern fn curl_multi_wakeup(multi_handle: ?*CURLM) c_int;
extern fn curl_multi_info_read(multi_handle: ?*CURLM, msgs_in_queue: [*c]c_int) [*c]Msg;
extern fn curl_easy_pause(handle: ?*CURL, bitmask: c_int) c_uint;
extern fn curl_easy_setopt(handle: ?*CURL, option: c_uint, ...) c_uint;
extern fn curl_easy_getinfo(handle: ?*CURL, info: c_uint, ...) c_uint;

const CURLM_OK: c_int = 0;

/// CURLcode values a driver of transfers names: the clean end, and the
/// failure a transfer the multi handle refused ends with.
pub const code_ok: c_uint = 0;
pub const code_out_of_memory: c_uint = 27;
const CURLMSG_DONE: c_uint = 1;
const CURLPAUSE_RECV: c_int = 1 << 0;
const CURLPAUSE_CONT: c_int = 0;
/// CURLoption CURLOPT_PIPEWAIT (CURLOPTTYPE_LONG + 237).
const CURLOPT_PIPEWAIT: c_uint = 237;
/// CURLoption CURLOPT_FORBID_REUSE (CURLOPTTYPE_LONG + 75).
const CURLOPT_FORBID_REUSE: c_uint = 75;
/// CURLINFO CURLINFO_CONN_ID (CURLINFO_OFF_T 0x600000 + 64; libcurl 8.2).
const CURLINFO_CONN_ID: c_uint = 0x600000 + 64;

/// A multi handle. Made, driven and ended on the network thread; `wakeup`
/// from any thread.
pub const Multi = struct {
    handle: *CURLM,

    /// A multi handle, or null when curl cannot make one (out of memory).
    /// curl's global state must be initialized first.
    pub fn create() ?Multi {
        const handle = curl_multi_init() orelse return null;
        return .{ .handle = handle };
    }

    /// The end: every easy handle was removed first.
    pub fn destroy(self: Multi) void {
        _ = curl_multi_cleanup(self.handle);
    }

    /// Drive `easy` from now on. False: curl refused it (out of memory).
    pub fn add(self: Multi, easy: *anyopaque) bool {
        return curl_multi_add_handle(self.handle, easy) == CURLM_OK;
    }

    /// Drive `easy` no more: nothing more is read or sent for it, and no
    /// callback of its runs after this returns.
    pub fn remove(self: Multi, easy: *anyopaque) void {
        _ = curl_multi_remove_handle(self.handle, easy);
    }

    /// Move every transfer as far as its sockets allow, without waiting.
    /// How many are still running.
    pub fn perform(self: Multi) usize {
        var running: c_int = 0;
        _ = curl_multi_perform(self.handle, &running);
        return @intCast(@max(running, 0));
    }

    /// Wait until a socket of a transfer is ready, curl's own timers say
    /// to act, `timeout_ms` passes, or `wakeup` is called - whichever comes
    /// first.
    pub fn poll(self: Multi, timeout_ms: c_int) void {
        var ready: c_int = 0;
        _ = curl_multi_poll(self.handle, null, 0, timeout_ms, &ready);
    }

    /// End a `poll` now, or the next one at once. Any thread.
    pub fn wakeup(self: Multi) void {
        _ = curl_multi_wakeup(self.handle);
    }

    /// A transfer that ended, and its CURLcode.
    pub const Done = struct { easy: *anyopaque, result: c_uint };

    /// The next transfer that ended since the last call, if any. Read each
    /// out before removing its handle: a message does not outlive it.
    pub fn nextDone(self: Multi) ?Done {
        while (true) {
            var queued: c_int = 0;
            const msg = curl_multi_info_read(self.handle, &queued);
            if (msg == null) return null;
            if (msg.*.msg != CURLMSG_DONE) continue;
            const easy = msg.*.easy_handle orelse continue;
            return .{ .easy = easy, .result = msg.*.data.result };
        }
    }
};

/// Stop reading `easy`'s response (`receiving` false): curl reads nothing
/// more from its socket, so TCP flow control holds the peer back; or go on
/// (`receiving` true). On the thread that drives it; curl may run the
/// transfer's callbacks inside a resume.
///
/// Paused, the transfer adds no socket to the multi handle's poll set, so
/// `poll` sleeps through the peer's bytes until the resume, as a browser
/// leaves a socket unwatched while its consumer is full (Chromium's
/// SocketPosix watches one only while a read is pending; Firefox's
/// nsSocketTransport drops PR_POLL_READ until an AsyncWait asks again).
/// libcurl 8.18.0's TLS filter still asked POLLIN for it whenever its last
/// read wanted more, so every poll returned at once while nothing read the
/// socket - the network thread at a whole core (GitHub #203, curl#21671);
/// Crane's curl fork backports curl 8.21.0's fix (5e4e62962c0f).
pub fn setReceiving(easy: *anyopaque, receiving: bool) void {
    _ = curl_easy_pause(easy, if (receiving) CURLPAUSE_CONT else CURLPAUSE_RECV);
}

/// Have `easy`, not yet added to a multi handle, wait for a connection that
/// may carry it as one more HTTP/2 stream - a connection still being made,
/// whose handshake will say whether it multiplexes, or one that frees a
/// stream - rather than open a connection of its own (CURLOPT_PIPEWAIT). For
/// a destination known to speak HTTP/2: without it curl opens a new
/// connection for every transfer added while the destination's connection
/// carries its most streams or another is still connecting (lib/url.c
/// url_match_multiplex_limits, url_match_fully_connected), which made 100
/// and more TLS connections to one host (lane netpend1). Chromium likewise
/// lets one job connect to a server it believes speaks HTTP/2 and holds the
/// others for that session (net/http/http_stream_factory_job.cc,
/// HttpStreamFactory::Job::ShouldThrottleConnectForSpdy). A transfer that
/// cannot multiplex (HTTP/1.1 only) is not held by it.
pub fn waitForMultiplexing(easy: *anyopaque) void {
    _ = curl_easy_setopt(easy, CURLOPT_PIPEWAIT, @as(c_long, 1));
}

/// Have `easy`, not yet added to a multi handle, open a connection of its own
/// when none can take it now (CURLOPT_PIPEWAIT off): the end of
/// `waitForMultiplexing`'s wait. Chromium holds a job for a server it
/// believes speaks HTTP/2 at most kHTTP2ThrottleMs (300 ms,
/// net/http/http_stream_factory_job.h), then lets it connect too
/// (HttpStreamFactory::Job::ResumeInitConnection), so one slow handshake
/// does not hold every request.
pub fn stopWaitingForMultiplexing(easy: *anyopaque) void {
    _ = curl_easy_setopt(easy, CURLOPT_PIPEWAIT, @as(c_long, 0));
}

/// The id of the connection `easy`'s transfer is on now (CURLINFO_CONN_ID),
/// -1 when it has none. Read from its callbacks, as its pre-request callback
/// does.
pub fn connectionId(easy: *anyopaque) i64 {
    var id: i64 = -1;
    if (curl_easy_getinfo(easy, CURLINFO_CONN_ID, &id) != 0) return -1;
    return id;
}

/// The connection of `easy`'s transfer is not kept for another when the
/// transfer ends (CURLOPT_FORBID_REUSE, read at its end) - or, with `reuse`,
/// it is again, for a transfer added once more.
pub fn setReuse(easy: *anyopaque, reuse: bool) void {
    _ = curl_easy_setopt(easy, CURLOPT_FORBID_REUSE, @as(c_long, if (reuse) 0 else 1));
}
