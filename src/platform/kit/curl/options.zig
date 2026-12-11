//! A Browser's network options on a curl easy handle (kit/curl): its user
//! agent string, its proxy, and its TLS verification - what every transfer
//! and every WebSocket handshake of the Browser is made with. fetch's
//! curl_backend.zig and the platform WebSocket transport apply them here, so
//! neither sets these options itself, and they are set one way for both.
//!
//! Until step 2 of the platform protocol moves transfers behind the port, the
//! fetch still makes its handles in src/fetch/network. curl copies every
//! string option it is given (since 7.17), so the temporaries made here go
//! before `apply` returns.

const std = @import("std");
const Allocator = std.mem.Allocator;
const trust_store = @import("trust.zig");
const chrome_tls = @import("chrome_tls.zig");

/// Declared with the types translate-c gives curl.h's (CURL is void, the
/// option and the result C enums), so it is the same extern as `fetch`'s
/// @cImport of it.
extern fn curl_easy_setopt(curl: ?*anyopaque, option: c_uint, ...) c_uint;

/// curl.h's CURLoption values (CURLOPTTYPE_LONG 0, CURLOPTTYPE_STRINGPOINT
/// 10000, libcurl 8).
const CURLOPT_PROXY: c_uint = 10004;
const CURLOPT_PROXYUSERPWD: c_uint = 10006;
const CURLOPT_USERAGENT: c_uint = 10018;
const CURLOPT_SSL_VERIFYPEER: c_uint = 64;
const CURLOPT_CAINFO: c_uint = 10065;
const CURLOPT_SSL_VERIFYHOST: c_uint = 81;
const CURLOPT_NOPROXY: c_uint = 10177;
const CURLOPT_FRESH_CONNECT: c_uint = 74;
const CURLOPT_FORBID_REUSE: c_uint = 75;
/// CURLOPTTYPE_LONG + 99 (tests/fetch/sig1_curl_signals_test.zig checks it
/// against curl.h).
pub const CURLOPT_NOSIGNAL: c_uint = 99;
/// CURLOPTTYPE_LONG + 322 (tests/fetch/dns1_resolver_test.zig checks it
/// against curl.h).
pub const CURLOPT_QUICK_EXIT: c_uint = 322;
/// CURLOPTTYPE_FUNCTIONPOINT + 108 and CURLOPTTYPE_CBPOINT + 109: the SSL
/// context callback and its data (tests/fetch/trust_store_test.zig checks
/// them against curl.h).
pub const CURLOPT_SSL_CTX_FUNCTION: c_uint = 20108;
pub const CURLOPT_SSL_CTX_DATA: c_uint = 10109;
/// CURLOPTTYPE_FUNCTIONPOINT + 340: the zig-whatwg/curl fork's per-connection
/// SSL callback (Crane's curl fork, queue 276), which curl calls with the
/// connection's SSL after its own setup of it and CURLOPT_SSL_CTX_DATA's
/// pointer (tests/fetch/boringssl1_tls_session_test.zig checks it against
/// curl.h). Only the bundled libcurl is the fork.
pub const CURLOPT_SSL_FUNCTION: c_uint = 20340;
/// CURLOPTTYPE_LONG + 329: the zig-whatwg/curl fork's CURLOPT_HTTP_LENIENT,
/// with both of its bits, CURLHTTPLENIENT_NOCOLON (1 << 0) and
/// CURLHTTPLENIENT_BADCLEN (1 << 1) - tests/fetch/net3_lenient_response_test
/// checks them against curl.h. Only the bundled libcurl is the fork: a
/// system libcurl may give 329 to another option, so it is never set there.
pub const CURLOPT_HTTP_LENIENT: c_uint = 329;
pub const http_lenient_all: c_long = (1 << 0) | (1 << 1);
/// The fork's HTTP/2 options (queue 248-H2; tests/fetch/
/// net2_h2_fingerprint_test checks them against curl.h):
/// CURLOPT_HTTP2_SETTINGS (CURLOPTTYPE_STRINGPOINT + 330),
/// CURLOPT_HTTP2_CONNECTION_WINDOW (CURLOPTTYPE_LONG + 331),
/// CURLOPT_HTTP2_PSEUDO_HEADER_ORDER (STRINGPOINT + 332),
/// CURLOPT_STREAM_URGENCY (LONG + 333, ORed with CURLURGENCY_INCREMENTAL)
/// and CURLOPT_HTTP1_CONNECTION_IN_PLACE (LONG + 334). Like
/// CURLOPT_HTTP_LENIENT, set only on the bundled libcurl.
pub const CURLOPT_HTTP2_SETTINGS: c_uint = 10330;
pub const CURLOPT_HTTP2_CONNECTION_WINDOW: c_uint = 331;
pub const CURLOPT_HTTP2_PSEUDO_HEADER_ORDER: c_uint = 10332;
pub const CURLOPT_STREAM_URGENCY: c_uint = 333;
pub const CURLURGENCY_INCREMENTAL: c_long = 1 << 8;
pub const CURLOPT_HTTP1_CONNECTION_IN_PLACE: c_uint = 334;

/// Chrome 157's HTTP/2 connection, as a server reads it (measured:
/// wpt-results/lanes/net2/probes/fingerprint-248; [ruling net2-13]):
/// - its SETTINGS, in order: HEADER_TABLE_SIZE 65536, ENABLE_PUSH 0,
///   INITIAL_WINDOW_SIZE 6291456, MAX_HEADER_LIST_SIZE 262144
///   (net/http/http_network_session.cc AddDefaultHttp2Settings:
///   kSpdyMaxHeaderTableSize, kSpdyDisablePush,
///   kSpdyStreamMaxRecvWindowSize, kSpdyMaxHeaderListSize, in a
///   spdy::SettingsMap - ordered by id);
/// - its connection receive window, kSpdySessionMaxRecvWindowSize, 15 MiB:
///   the WINDOW_UPDATE after the preface is 15728640 - 65535 = 15663105
///   (net/spdy/spdy_session.h kDefaultInitialWindowSize);
/// - its pseudo-header order, :method :authority :scheme :path
///   (net/spdy/spdy_http_utils.cc CreateSpdyHeadersFromHttpRequest).
/// The same three for the WebSocket's own connection (websocket_h2.zig).
pub const Http2Setting = struct { id: u16, value: u32 };
pub const chrome_http2_settings_list = [_]Http2Setting{
    .{ .id = 1, .value = 65536 }, // SETTINGS_HEADER_TABLE_SIZE
    .{ .id = 2, .value = 0 }, // SETTINGS_ENABLE_PUSH
    .{ .id = 4, .value = 6291456 }, // SETTINGS_INITIAL_WINDOW_SIZE
    .{ .id = 6, .value = 262144 }, // SETTINGS_MAX_HEADER_LIST_SIZE
};
/// The list as CURLOPT_HTTP2_SETTINGS takes it: "1:65536;2:0;4:6291456;6:262144"
/// (tests/fetch/net2_h2_fingerprint_test.zig reads it off the wire).
pub const chrome_http2_settings: [:0]const u8 = blk: {
    var text: []const u8 = "";
    for (chrome_http2_settings_list, 0..) |setting, i| {
        text = text ++ std.fmt.comptimePrint("{s}{d}:{d}", .{ if (i == 0) "" else ";", setting.id, setting.value });
    }
    break :blk std.fmt.comptimePrint("{s}", .{text});
};
pub const chrome_http2_connection_window: c_long = 15728640;
pub const chrome_http2_pseudo_header_order = "masp";
/// CURLOPTTYPE_OBJECTPOINT + 103 and CURLINFO_STRING + 21: a handle's private
/// pointer (tests/fetch/load119_connect_caps_test.zig checks both against
/// curl.h).
///
/// CURLOPT_PRIVATE has ONE owner: `trackHandshakes` sets it to the
/// `Handshakes` record of the handle's maker, and chrome_tls's
/// per-connection SSL callback - which curl hands the easy handle, never the
/// transfer - reads it back to count each handshake. Nothing else may set
/// it: a handle whose private pointer were anything but a `Handshakes` (or
/// null) would have that memory written as one.
pub const CURLOPT_PRIVATE: c_uint = 10103;
pub const CURLINFO_PRIVATE: c_uint = 0x100000 + 21;

/// A handle's TLS handshakes as they begin: chrome_tls's per-connection SSL
/// callback (Crane's curl fork's CURLOPT_SSL_FUNCTION) counts one each time
/// curl has made the TCP connection - or an HTTPS proxy's tunnel - and set
/// up the connection's SSL, right before the ClientHello goes out. curl
/// itself says nothing about a handshake until the whole connect is done
/// (lib/cfilters.c conn_report_connect_stats; an HTTPS-CONNECT filter's
/// chain answers no SSL query while it connects), and the TLS cap is timed
/// from the moment one begins (fetch.network.backend.tls_handshake_cap_ms:
/// Chrome's SSLConnectJob resets its timer to kSSLHandshakeTimeout as its
/// handshake starts). Read and written on the thread that drives the
/// handle, from curl's callbacks.
pub const Handshakes = struct {
    begun: u32 = 0,
};

/// Whether this kit sees a handshake begin at all: only the bundled libcurl
/// is the fork whose SSL callback counts them (`trust_store.enabled`). With
/// a system libcurl nothing counts, and a request's TLS handshake has no cap
/// of its own - only the connect cap covers it.
pub const handshakes_observed = trust_store.enabled;

/// Count `handle`'s TLS handshakes in `record`, which must outlive the
/// handle (CURLOPT_PRIVATE's one use: see above).
pub fn trackHandshakes(handle: *anyopaque, record: *Handshakes) void {
    _ = curl_easy_setopt(handle, CURLOPT_PRIVATE, @as(*anyopaque, @ptrCast(record)));
}

extern fn curl_easy_getinfo(curl: ?*anyopaque, info: c_uint, ...) c_uint;

/// chrome_tls's SSL callback: a TLS handshake of `easy`'s is about to begin.
pub fn noteHandshakeBegins(easy: ?*anyopaque) void {
    var private: ?*anyopaque = null;
    if (curl_easy_getinfo(easy, CURLINFO_PRIVATE, &private) != 0) return;
    const record: *Handshakes = @ptrCast(@alignCast(private orelse return));
    record.begun +%= 1;
}

/// CURLOPTTYPE_OFF_T (30000) + 145 / 146: transfer speed caps in bytes/sec
/// (CDP Network.emulateNetworkConditions*).
pub const CURLOPT_MAX_SEND_SPEED_LARGE: c_uint = 30145;
pub const CURLOPT_MAX_RECV_SPEED_LARGE: c_uint = 30146;

/// A proxy for one transfer.
pub const Proxy = struct {
    /// e.g. "http://proxy.example:8080"; empty: no proxy at all, whatever
    /// the environment says.
    url: []const u8,
    username: ?[]const u8 = null,
    password: ?[]const u8 = null,
    /// Comma-separated hosts that bypass it.
    no_proxy: ?[]const u8 = null,
};

pub const HandleOptions = struct {
    /// The `User-Agent` curl sends unless the request carries one of its
    /// own. Null: none set (fetch adds the header itself).
    user_agent: ?[]const u8 = null,
    /// Null: curl's default - the environment's proxy settings.
    proxy: ?Proxy = null,
    /// Verify the certificate chain, and the host name against it.
    verify_peer: bool = true,
    verify_host: bool = true,
    /// A CA bundle trusted besides the system's (PEM).
    ca_bundle_path: ?[]const u8 = null,
    /// The Browser's trust store (its network context's): the platform's
    /// trust store and `ca_bundle_path`, parsed once for the Browser. BORROWED for the
    /// handle's life. Null - a handle made outside a Browser - trusts the
    /// system bundle file, or `ca_bundle_path` alone, as curl's CA file.
    trust: ?*trust_store.Store = null,
    /// Whether the handle's ALPN offers h2 (CURLOPT_HTTP_VERSION 2TLS or
    /// 2_0, curl's default) - false for one that speaks HTTP/1.1 alone (a
    /// WebSocket that does not offer h2): Chrome sends ALPS only for the
    /// protocols its ALPN offers (SSLClientSocketImpl::Init's loop over
    /// ssl_config_.alpn_protos; ConfigureAlpn's kHttp11Only), and BoringSSL
    /// offers every ALPS protocol it was given.
    offers_http2: bool = true,
};

/// Apply `options` to the curl easy handle `handle`.
pub fn apply(handle: *anyopaque, allocator: Allocator, options: HandleOptions) Allocator.Error!void {
    // No signals (GH #228): curl changes no signal's disposition for this
    // handle and arms no alarm. A signal's disposition belongs to the
    // process, set once at its start - std's Io.Threaded's SIGPIPE and SIGIO
    // handlers, as Chrome sets SIGPIPE once (content/app/content_main.cc
    // SetupSignalHandlers) - because the network thread is one of many
    // (libcurl-thread(3): "set the CURLOPT_NOSIGNAL option to 1L for all
    // handles"). Without it, a curl with a synchronous resolver timed each
    // name resolve with alarm() and a SIGALRM handler that siglongjmps
    // (lib/hostip.c Curl_resolv_timeout), whichever thread took the signal -
    // Crane's macOS curl did until GH #231 (curl_build.zig,
    // USE_THREADS_POSIX); every curl Crane builds now resolves on threads of
    // its own, where the transfer's connect timeout covers the lookup.
    // curl's sockets raise no SIGPIPE either way (lib/cf-socket.c
    // nosigpipe: SO_NOSIGPIPE where the system has it; curl_setup_once.h
    // SEND_4TH_ARG: MSG_NOSIGNAL on each send); its SIGPIPE switching around
    // each call is not built at all (curl_build.zig, HAVE_SIGACTION).
    _ = curl_easy_setopt(handle, CURLOPT_NOSIGNAL, @as(c_long, 1));
    // A handle that ends while its name lookup still runs - a cancel, a
    // connect timeout during the lookup, the Browser's end - leaves the
    // lookup to finish on its own thread (GH #231). Without this,
    // curl_easy_cleanup waits for curl's resolver thread to return from
    // getaddrinfo (lib/asyn-thrdd.c Curl_async_thrdd_destroy ->
    // asyn_thrdd_await joins it), on the thread that ends the handle: the
    // Browser's network thread for a transfer, an agent's for a WebSocket's
    // handshake - one slow lookup held them all again. With it curl detaches
    // the thread (async_thrdd_destroy), which frees what it holds - its
    // answer, its wakeup pipe, its context - when getaddrinfo returns
    // (addr_ctx_unlink drops the last reference); nothing else waits for it,
    // and nothing is left once it has returned. (curl reads the option only
    // there; its docs speak of a program about to exit, for which the
    // detached thread's short life is the cost.) Chrome abandons a cancelled
    // lookup the same way: "Any outstanding resolve attempts cannot be
    // cancelled, but they will post back to the current thread before
    // checking their WeakPtrs to find that this task is cancelled"
    // (net/dns/host_resolver_system_task.cc, ~HostResolverSystemTask, at
    // 441df8442626: getaddrinfo runs on a thread-pool worker,
    // PostSystemDnsResolutionTaskAndReply, CONTINUE_ON_SHUTDOWN).
    _ = curl_easy_setopt(handle, CURLOPT_QUICK_EXIT, @as(c_long, 1));
    // An HTTP/1 response is read the way the browsers read it: a header
    // line with no colon is skipped (Chrome net/http/http_util.cc
    // HttpUtil::HeadersIterator::GetNext; Firefox nsHttpHeaderArray::
    // ParseHeaderLine), and a Content-Length that is not a number is absent
    // (Fetch's "extract a length"; Chrome HttpResponseHeaders::
    // GetInt64HeaderValue; Firefox nsHttpResponseHead::
    // ParseResponseContentLength). libcurl's default fails both transfers
    // with CURLE_WEIRD_SERVER_REPLY. The bundled libcurl is the fork that has
    // the option (build.zig.zon); `trust_store.enabled` is "bundled".
    if (trust_store.enabled) _ = curl_easy_setopt(handle, CURLOPT_HTTP_LENIENT, http_lenient_all);
    // An HTTP/2 connection opens as Chrome 157's (chrome_http2_settings
    // says what and why), and on HTTP/1.1 the request's Connection field
    // goes out where the list has it - after Host, where Chrome's
    // BuildRequestHeaders puts it - not in curl's last slot ([ruling
    // net2-10]). The bundled libcurl is the fork that has the options.
    if (trust_store.enabled) {
        _ = curl_easy_setopt(handle, CURLOPT_HTTP2_SETTINGS, chrome_http2_settings.ptr);
        _ = curl_easy_setopt(handle, CURLOPT_HTTP2_CONNECTION_WINDOW, chrome_http2_connection_window);
        _ = curl_easy_setopt(handle, CURLOPT_HTTP2_PSEUDO_HEADER_ORDER, chrome_http2_pseudo_header_order.ptr);
        _ = curl_easy_setopt(handle, CURLOPT_HTTP1_CONNECTION_IN_PLACE, @as(c_long, 1));
    }
    _ = curl_easy_setopt(handle, CURLOPT_SSL_VERIFYPEER, @as(c_long, if (options.verify_peer) 1 else 0));
    _ = curl_easy_setopt(handle, CURLOPT_SSL_VERIFYHOST, @as(c_long, if (options.verify_host) 2 else 0));
    if (trust_store.enabled) {
        // Every TLS connection is configured as Chrome configures its own
        // (chrome_tls.zig): the context when curl makes it, the connection's
        // SSL after curl's own setup of it (the fork's CURLOPT_SSL_FUNCTION)
        // - whether or not the handle verifies its server.
        //
        // The Browser's trust store (trust.zig): the platform's trust store
        // and its extra bundle, less what the platform denies, parsed once
        // for the Browser, verifying each connection's server with Chrome's
        // verifier from its TLS context (BoringSSL's SSL_CTX) - curl itself
        // loads no CA file or directory (curl_build.zig, "ca-bundle"/
        // "ca-path" "none"). Parsed at the Browser's first handshake
        // (trust.zig `attach`), never here: a handle made for http: reads no
        // trust store. A handle that does not verify (WebDriver's
        // acceptInsecureCerts) verifies against nothing, but its
        // ClientHello still requests the anchors' trust anchor IDs, as
        // Chrome's does. One that verifies the name too has it matched as
        // Chrome matches it (`attachVerifying`).
        const verifying = options.trust != null and options.verify_peer;
        const context_callback = if (!verifying) &chrome_tls.contextOnly else if (options.verify_host) &chrome_tls.contextVerifyingName else &chrome_tls.contextVerifying;
        _ = curl_easy_setopt(handle, CURLOPT_SSL_CTX_FUNCTION, @as(*const anyopaque, @ptrCast(context_callback)));
        const ssl_callback = if (options.offers_http2) &chrome_tls.connection else &chrome_tls.connectionHttp11;
        _ = curl_easy_setopt(handle, CURLOPT_SSL_FUNCTION, @as(*const anyopaque, @ptrCast(ssl_callback)));
        if (options.trust) |store| {
            store.prepare(options.ca_bundle_path);
            _ = curl_easy_setopt(handle, CURLOPT_SSL_CTX_DATA, @as(*anyopaque, @ptrCast(store)));
        } else if (options.ca_bundle_path orelse trust_store.systemBundle()) |path| {
            // No Browser: curl parses one CA file for the connection.
            try setString(handle, allocator, CURLOPT_CAINFO, path);
        }
    } else if (options.ca_bundle_path) |path| try setString(handle, allocator, CURLOPT_CAINFO, path);
    if (options.user_agent) |value| try setString(handle, allocator, CURLOPT_USERAGENT, value);
    if (options.proxy) |proxy| {
        try setString(handle, allocator, CURLOPT_PROXY, proxy.url);
        if (proxy.username != null and proxy.password != null) {
            const userpwd = try std.fmt.allocPrintSentinel(allocator, "{s}:{s}", .{ proxy.username.?, proxy.password.? }, 0);
            defer allocator.free(userpwd);
            _ = curl_easy_setopt(handle, CURLOPT_PROXYUSERPWD, userpwd.ptr);
        }
        if (proxy.no_proxy) |hosts| try setString(handle, allocator, CURLOPT_NOPROXY, hosts);
    }
}

fn setString(handle: *anyopaque, allocator: Allocator, option: c_uint, value: []const u8) Allocator.Error!void {
    const copy = try allocator.dupeSentinel(u8, value, 0);
    defer allocator.free(copy);
    _ = curl_easy_setopt(handle, option, copy.ptr);
}

/// The connection the transfer on `handle` uses is closed when the transfer
/// ends, not kept for another (CURLOPT_FORBID_REUSE). curl reads it when the
/// transfer is done (multi_done), so a header callback may set it for the
/// response it is reading.
/// A transfer's priority on HTTP/2 (CURLOPT_STREAM_URGENCY): RFC 9218's
/// `priority` field, last, and the HEADERS frame's exclusive dependency and
/// weight from its urgency, as Chrome sends them (the fork's lib/http2.c,
/// after net/spdy/http2_priority_dependencies.cc). Nothing on HTTP/1.1.
pub fn setStreamUrgency(handle: *anyopaque, urgency: u3, incremental: bool) void {
    if (!trust_store.enabled) return;
    const value: c_long = @as(c_long, urgency) | (if (incremental) CURLURGENCY_INCREMENTAL else 0);
    _ = curl_easy_setopt(handle, CURLOPT_STREAM_URGENCY, value);
}

pub fn forbidReuse(handle: *anyopaque) void {
    _ = curl_easy_setopt(handle, CURLOPT_FORBID_REUSE, @as(c_long, 1));
}

/// The transfer on `handle` opens a new connection rather than take one from
/// the pool (CURLOPT_FRESH_CONNECT) - Fetch's HTTP-network fetch "obtain a
/// connection" with new "yes", for HTTP-network-or-cache fetch step 17's
/// retry of a 421. The connection it opens joins the pool as any other.
pub fn freshConnect(handle: *anyopaque) void {
    _ = curl_easy_setopt(handle, CURLOPT_FRESH_CONNECT, @as(c_long, 1));
}

/// Cap download and/or upload throughput on `handle` in bytes per second
/// (0 = unlimited). Used by CDP Network.emulateNetworkConditions*.
pub fn setSpeedLimits(handle: *anyopaque, max_recv_bps: u64, max_send_bps: u64) void {
    if (max_recv_bps > 0) {
        const cap: i64 = @intCast(@min(max_recv_bps, @as(u64, std.math.maxInt(i64))));
        _ = curl_easy_setopt(handle, CURLOPT_MAX_RECV_SPEED_LARGE, cap);
    }
    if (max_send_bps > 0) {
        const cap: i64 = @intCast(@min(max_send_bps, @as(u64, std.math.maxInt(i64))));
        _ = curl_easy_setopt(handle, CURLOPT_MAX_SEND_SPEED_LARGE, cap);
    }
}
