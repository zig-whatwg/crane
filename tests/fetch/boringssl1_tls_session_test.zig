//! kit/curl asks the TLS library what a connection's handshake chose
//! (src/platform/kit/curl/tls_session.zig) through curl's
//! CURLINFO_TLS_SSL_PTR, declared there by value rather than translated from
//! curl.h: the values must be curl.h's, and the bundled libcurl must report
//! the backend tls_session.zig reads (queue 276: BoringSSL, through curl's
//! OpenSSL backend).

const std = @import("std");
const testing = std.testing;
const fetch = @import("fetch");
const kit = @import("kit_curl_share");
const curl = fetch.network.curl_ffi;

test "kit/curl's TLS session query uses curl.h's CURLINFO_TLS_SSL_PTR and backend id" {
    try testing.expectEqual(@as(c_uint, curl.c.CURLINFO_TLS_SSL_PTR), kit.tls_session.CURLINFO_TLS_SSL_PTR);
    try testing.expectEqual(@as(c_int, curl.c.CURLSSLBACKEND_OPENSSL), kit.tls_session.CURLSSLBACKEND_OPENSSL);
}

test "kit/curl's per-connection SSL callback option is the curl fork's CURLOPT_SSL_FUNCTION" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try testing.expectEqual(@as(c_uint, curl.c.CURLOPT_SSL_FUNCTION), kit.options.CURLOPT_SSL_FUNCTION);
}

test "the bundled libcurl's TLS backend is the one kit/curl's TLS session query reads" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    // Before any connection curl answers with its backend and no session
    // (lib/vtls/vtls.c Curl_ssl_get_internals' caller, lib/getinfo.c).
    var info: [*c]curl.c.struct_curl_tlssessioninfo = null;
    try testing.expectEqual(@as(curl.CURLcode, curl.CURLE_OK), curl.easy_getinfo(handle, curl.c.CURLINFO_TLS_SSL_PTR, &info));
    try testing.expect(info != null);
    try testing.expectEqual(@as(c_uint, @intCast(kit.tls_session.CURLSSLBACKEND_OPENSSL)), @as(c_uint, @intCast(info.*.backend)));
    try testing.expect(info.*.internals == null);
}

test "a handle that has made no connection has no negotiated protocol" {
    if (!kit.trust.enabled) return error.SkipZigTest;
    try fetch.network.globalInit();
    defer fetch.network.globalCleanup();
    const handle = curl.easy_init() orelse return error.CurlInitFailed;
    defer curl.easy_cleanup(handle);
    try testing.expectEqual(@as(?[]const u8, null), kit.tls_session.negotiatedAlpn(handle));
    try testing.expect(!kit.tls_session.negotiatedHttp2(handle));
}
