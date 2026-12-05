//! The host's own HTTP requests (platform.hostRequestBlocking): a request a
//! host makes for itself - today the opt-in crash reports (GitHub #129) -
//! never a web fetch. One blocking libcurl easy transfer on the calling
//! thread, with the options every handle of the kit takes (options.apply)
//! and the platform's trust store (platform.systemTrustAnchors for no
//! Browser, GitHub #132: macOS's Keychain roots and "Never Trust", a
//! TLS-inspecting proxy's root), so a crash report trusts what the browser
//! trusts and reaches the servers a page's fetch would.
//! The fetch port that recipe step 2 brings (startTransfer) may absorb it.

const std = @import("std");
const platform = @import("platform");
const share = @import("kit_curl_share");
const options = share.options;
const trust = share.trust;
// curl/curl.h, translated by build.zig (addCImport).
const c = @import("curl_c");

/// The response's body is not kept: the host asks only whether the server
/// took the request.
fn discard(data: [*c]u8, size: usize, count: usize, context: ?*anyopaque) callconv(.c) usize {
    _ = .{ data, context };
    return size * count;
}

/// Where the host's requests take their trust anchors: the platform's trust
/// store for no Browser (lane tls1's wiring; kit/curl cannot import fetch).
pub const host_trust_source: trust.Source = .{ .context = null, .read = readPlatformTrustAnchors };

fn readPlatformTrustAnchors(context: ?*anyopaque, allocator: std.mem.Allocator, collector: *trust.Collector) void {
    _ = context;
    platform.systemTrustAnchors(allocator, null, .{ .context = collector, .add = addPlatformTrustAnchor });
}

fn addPlatformTrustAnchor(context: ?*anyopaque, kind: platform.TrustAnchorKind, der: platform.Bytes) callconv(.c) void {
    const collector: *trust.Collector = @ptrCast(@alignCast(context.?));
    collector.add(switch (kind) {
        .trusted => .trusted,
        .denied => .denied,
    }, der.slice());
}

/// How many trusted certificates the host's requests read from the
/// platform (`host_trust_source`): a test's view of the wiring.
pub fn hostTrustAnchorCount(allocator: std.mem.Allocator) usize {
    var collector: trust.Collector = .{ .allocator = allocator };
    host_trust_source.read(null, allocator, &collector);
    defer {
        for (collector.trusted.items) |certificate| allocator.free(certificate);
        collector.trusted.deinit(allocator);
        collector.denied.deinit(allocator);
    }
    return collector.trusted.items.len;
}

pub fn hostRequestBlocking(allocator: std.mem.Allocator, request: *const platform.HostRequest) platform.HostRequestError!u16 {
    const easy = c.curl_easy_init() orelse return error.NetworkError;
    defer c.curl_easy_cleanup(easy);

    const url = try allocator.dupeSentinel(u8, request.url, 0);
    defer allocator.free(url);
    const method = try allocator.dupeSentinel(u8, request.method, 0);
    defer allocator.free(method);

    var list: ?*c.struct_curl_slist = null;
    defer if (list) |l| c.curl_slist_free_all(l);
    for (request.headers) |header| {
        const line = try std.fmt.allocPrintSentinel(allocator, "{s}: {s}", .{ header.name.slice(), header.value.slice() }, 0);
        defer allocator.free(line);
        // curl_slist_append copies the string.
        list = c.curl_slist_append(list, line.ptr) orelse return error.OutOfMemory;
    }

    // The platform's trust store, as a Browser's connections read it
    // (fetch.network.network_context.platformTrustSource), for no Browser.
    var store = trust.Store.init(allocator);
    store.source = host_trust_source;
    defer store.deinit();
    try options.apply(easy, allocator, .{ .trust = &store });

    const ok = c.CURLE_OK;
    if (c.curl_easy_setopt(easy, c.CURLOPT_URL, url.ptr) != ok or
        c.curl_easy_setopt(easy, c.CURLOPT_CUSTOMREQUEST, method.ptr) != ok or
        // No signals: the timeouts must not raise SIGALRM in a host's threads.
        c.curl_easy_setopt(easy, c.CURLOPT_NOSIGNAL, @as(c_long, 1)) != ok or
        c.curl_easy_setopt(easy, c.CURLOPT_FOLLOWLOCATION, @as(c_long, 0)) != ok or
        c.curl_easy_setopt(easy, c.CURLOPT_CONNECTTIMEOUT_MS, @as(c_long, request.connect_timeout_ms)) != ok or
        c.curl_easy_setopt(easy, c.CURLOPT_TIMEOUT_MS, @as(c_long, request.total_timeout_ms)) != ok or
        c.curl_easy_setopt(easy, c.CURLOPT_WRITEFUNCTION, discard) != ok or
        c.curl_easy_setopt(easy, c.CURLOPT_HTTPHEADER, list) != ok)
        return error.NetworkError;
    if (request.body.len != 0 or std.ascii.eqlIgnoreCase(request.method, "POST")) {
        // POSTFIELDS is not copied: the body outlives the perform below.
        if (c.curl_easy_setopt(easy, c.CURLOPT_POSTFIELDSIZE_LARGE, @as(c.curl_off_t, @intCast(request.body.len))) != ok or
            c.curl_easy_setopt(easy, c.CURLOPT_POSTFIELDS, request.body.ptr) != ok)
            return error.NetworkError;
    }

    const result = c.curl_easy_perform(easy);
    if (result != ok) return switch (result) {
        c.CURLE_COULDNT_RESOLVE_HOST, c.CURLE_COULDNT_RESOLVE_PROXY => error.DnsFailed,
        c.CURLE_COULDNT_CONNECT => error.ConnectFailed,
        c.CURLE_OPERATION_TIMEDOUT => error.TimedOut,
        c.CURLE_SSL_CONNECT_ERROR, c.CURLE_PEER_FAILED_VERIFICATION, c.CURLE_SSL_CERTPROBLEM, c.CURLE_SSL_CACERT_BADFILE => error.TlsFailed,
        c.CURLE_OUT_OF_MEMORY => error.OutOfMemory,
        else => error.NetworkError,
    };
    var status: c_long = 0;
    if (c.curl_easy_getinfo(easy, c.CURLINFO_RESPONSE_CODE, &status) != ok) return error.NetworkError;
    return @intCast(@max(0, @min(status, 999)));
}
