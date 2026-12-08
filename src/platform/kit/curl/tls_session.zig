//! What a connection's TLS handshake chose, asked of the TLS library itself:
//! curl hands out its session (CURLINFO_TLS_SSL_PTR), a type per backend -
//! the bundled libcurl's is BoringSSL's SSL (curl's OpenSSL backend,
//! lib/vtls/openssl.c ossl_get_internals; queue 276). fetch's curl_backend
//! and the WebSocket transport ask here, so neither knows the library.

const std = @import("std");
const trust = @import("trust.zig");
const c = trust.boringssl;

/// Declared with the types translate-c gives curl.h's (CURL is void, the
/// info and the result C enums), so it is the same extern as `fetch`'s
/// translation of it.
extern fn curl_easy_getinfo(curl: ?*anyopaque, info: c_uint, ...) c_uint;

/// curl.h's CURLINFO_TLS_SSL_PTR: CURLINFO_PTR (0x400000) + 45
/// (tests/fetch/boringssl1_tls_session_test.zig checks it against curl.h).
pub const CURLINFO_TLS_SSL_PTR: c_uint = 0x400000 + 45;
/// curl.h's CURLSSLBACKEND_OPENSSL, which a BoringSSL build reports
/// (CURLSSLBACKEND_BORINGSSL is an alias of it).
pub const CURLSSLBACKEND_OPENSSL: c_int = 1;

/// curl.h's struct curl_tlssessioninfo.
const TlsSessionInfo = extern struct {
    backend: c_int,
    internals: ?*anyopaque,
};

/// The protocol ALPN chose in the TLS handshake of `easy`'s connection
/// (SSL_get0_alpn_selected), or null: no TLS, no ALPN, another library.
/// Read while the transfer holds its connection (curl's
/// CURLOPT_PREREQFUNCTION, or after it). BORROWED from the session.
pub fn negotiatedAlpn(easy: *anyopaque) ?[]const u8 {
    if (comptime !trust.enabled) return null;
    var info: ?*const TlsSessionInfo = null;
    if (curl_easy_getinfo(easy, CURLINFO_TLS_SSL_PTR, &info) != 0) return null;
    const session = info orelse return null;
    if (session.backend != CURLSSLBACKEND_OPENSSL) return null;
    const ssl: *const c.SSL = @ptrCast(session.internals orelse return null);
    var protocol: [*c]const u8 = null;
    var len: c_uint = 0;
    c.SSL_get0_alpn_selected(ssl, &protocol, &len);
    if (protocol == null or len == 0) return null;
    return protocol[0..len];
}

/// Whether ALPN chose HTTP/2 ("h2") for `easy`'s connection: curl reports
/// the version only once a response arrives (CURLINFO_HTTP_VERSION), and a
/// CONNECT_ONLY connection gets no HTTP/2 layer of curl's at all.
pub fn negotiatedHttp2(easy: *anyopaque) bool {
    const protocol = negotiatedAlpn(easy) orelse return false;
    return std.mem.eql(u8, protocol, "h2");
}
