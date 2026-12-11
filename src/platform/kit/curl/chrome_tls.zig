//! Chrome 157's TLS client configuration, on every TLS connection kit/curl
//! makes (queue 276 step 5): the settings Chromium gives BoringSSL in
//! net/socket/ssl_client_socket_impl.cc at 157.0.8103.51 - SSLContext's
//! constructor for the SSL_CTX (`configureContext`), SSLClientSocketImpl::
//! Init for each SSL (`configureConnection`) - so that Crane's ClientHello
//! is Chrome's by construction. Reproduced, not copied (BSD-3-Clause, The
//! Chromium Authors: THIRD_PARTY_NOTICES.md). curl makes the SSL_CTX and the
//! SSL; kit/curl's options hand both callbacks to every handle
//! (CURLOPT_SSL_CTX_FUNCTION, and Crane's curl fork's CURLOPT_SSL_FUNCTION,
//! which curl calls after its own setup of the SSL - SNI, session reuse,
//! ALPN "h2" then "http/1.1", as Chrome's - and before the handshake).
//!
//! curl builds the SSL of an HTTPS proxy's connection the same way
//! (ossl_init_ssl), so the proxy's TLS gets these settings too - as
//! Chrome's does: net/socket/connect_job_params_factory.cc wraps the proxy
//! hop in MakeSSLSocketParams (proxy_server.is_secure_http_like()), whose
//! SSLConnectJob runs SSLClientSocketImpl::Init with the proxy's SSLConfig,
//! ALPN kHttpAll ("Always enable ALPN for proxies"). One difference stays
//! curl's: it offers an HTTPS proxy http/1.1 alone, where Chrome offers h2
//! and http/1.1, so on that connection ALPS for h2 goes out beside an ALPN
//! list without h2 (which a server ignores: ALPS applies to the protocol
//! ALPN selects).
//!
//! Chrome's features as 157 ships them, measured in its own ClientHello
//! (lane net2's fingerprint-248 probe, chrome1.jsonl): GREASE in signature
//! algorithms (kTlsGreaseSigalgs), ALPS for HTTP/2 on the new codepoint
//! (kAlpsForHttp2, kUseNewAlpsCodepointHttp2), ECH (GREASE, with no
//! ECHConfigList from DNS), trust anchor IDs (kTLSTrustAnchorIDs), post-
//! quantum key agreement (X25519MLKEM768 first); no server padding request,
//! no CNSA compliance policy.

const std = @import("std");
const trust = @import("trust.zig");
const c = trust.boringssl;

/// Whether a Brotli decoder is linked for certificate decompression
/// (kit_build.zig, `cert_compression`).
const cert_compression = @import("kit_curl_options").cert_compression;
const brotli = if (cert_compression) @import("brotli_decode_c") else struct {};

/// SSLContextConfig::GetSupportedGroups with post-quantum key agreement
/// enabled (net/ssl/ssl_config_service.cc): X25519MLKEM768, X25519, P-256,
/// P-384.
const supported_groups = [_]u16{ c.SSL_GROUP_X25519_MLKEM768, c.SSL_GROUP_X25519, c.SSL_GROUP_SECP256R1, c.SSL_GROUP_SECP384R1 };
/// GetSupportedGroups(key_shares_only): the two the ClientHello carries a
/// share for.
const key_shares = [_]u16{ c.SSL_GROUP_X25519_MLKEM768, c.SSL_GROUP_X25519 };

/// kVerifyPrefs: the signature algorithms the server may sign with, SHA-1
/// left out (ssl_client_socket_impl.cc).
const verify_prefs = [_]u16{
    c.SSL_SIGN_ML_DSA_44,
    c.SSL_SIGN_ML_DSA_65,
    c.SSL_SIGN_ML_DSA_87,
    c.SSL_SIGN_ECDSA_SECP256R1_SHA256,
    c.SSL_SIGN_RSA_PSS_RSAE_SHA256,
    c.SSL_SIGN_RSA_PKCS1_SHA256,
    c.SSL_SIGN_ECDSA_SECP384R1_SHA384,
    c.SSL_SIGN_RSA_PSS_RSAE_SHA384,
    c.SSL_SIGN_RSA_PKCS1_SHA384,
    c.SSL_SIGN_RSA_PSS_RSAE_SHA512,
    c.SSL_SIGN_RSA_PKCS1_SHA512,
};

/// "Use BoringSSL defaults, but disable 3DES and HMAC-SHA1 ciphers in
/// ECDSA" (Init; `require_ecdhe` and disabled_cipher_suites are off by
/// default).
const cipher_list = "ALL:!aPSK:!ECDSA+SHA1:!3DES";

/// SSLContext::SSLContext's settings on an SSL_CTX: GREASE, GREASE in
/// signature algorithms, a one-hour session lifetime, and Brotli
/// certificate decompression (net/ssl/cert_compression.cc
/// ConfigureCertificateCompression). Verification is trust.zig's
/// (SSL_CTX_set_custom_verify, reverify on resume), session caching curl's.
pub fn configureContext(ctx: *c.SSL_CTX) void {
    if (comptime !trust.enabled) return;
    _ = c.SSL_CTX_set_timeout(ctx, 1 * 60 * 60);
    // curl's context sets SSL_OP_NO_TICKET (lib/vtls/openssl.c
    // ossl_init_ctx: SSL_OP_ALL | SSL_OP_NO_TICKET | SSL_OP_NO_COMPRESSION);
    // Chrome's keeps BoringSSL's default, TLS 1.2 session tickets on, and
    // its ClientHello carries an empty session_ticket extension. (Its other
    // bits do nothing in BoringSSL.)
    _ = c.SSL_CTX_clear_options(ctx, c.SSL_OP_NO_TICKET);
    c.SSL_CTX_set_grease_enabled(ctx, 1);
    c.SSL_CTX_set_grease_sigalgs_enabled(ctx, 1);
    if (cert_compression) _ = c.SSL_CTX_add_cert_compression_alg(ctx, c.TLSEXT_cert_compression_brotli, null, decompressBrotliCert);
}

/// SSLClientSocketImpl::Init's settings on an SSL, in its order, after curl
/// set the name (SNI) and ALPN. `offers_http2`: curl's ALPN offers h2 -
/// ALPS goes only with an offered protocol (Init's loop over alpn_protos).
/// `trust_anchor_ids`: the Browser's (trust.Anchors), sent when not empty.
/// False when BoringSSL refused one (Init's ERR_UNEXPECTED).
pub fn configureConnection(ssl: *c.SSL, offers_http2: bool, trust_anchor_ids: []const u8) bool {
    if (comptime !trust.enabled) return true;
    if (c.SSL_set1_group_ids(ssl, &supported_groups, supported_groups.len) != 1) return false;
    if (c.SSL_set1_client_key_shares(ssl, &key_shares, key_shares.len) != 1) return false;
    if (c.SSL_set_min_proto_version(ssl, c.TLS1_2_VERSION) != 1 or c.SSL_set_max_proto_version(ssl, c.TLS1_3_VERSION) != 1) return false;
    // ssl_config_.early_data_enabled: off but for requests that allow it.
    c.SSL_set_early_data_enabled(ssl, 0);
    _ = c.SSL_set_options(ssl, c.SSL_OP_LEGACY_SERVER_CONNECT);
    _ = c.SSL_set_mode(ssl, c.SSL_MODE_CBC_RECORD_SPLITTING | c.SSL_MODE_ENABLE_FALSE_START);
    if (c.SSL_set_strict_cipher_list(ssl, cipher_list) != 1) return false;
    if (c.SSL_set_verify_algorithm_prefs(ssl, &verify_prefs, verify_prefs.len) != 1) return false;
    c.SSL_set_alps_use_new_codepoint(ssl, 1);
    // ALPS for HTTP/2 "with empty data" (HttpNetworkSession's
    // application_settings_, kAlpsForHttp2), when curl's ALPN offers h2
    // (h2, http/1.1); an HTTP/1.1-only connection offers no ALPS.
    if (offers_http2 and c.SSL_add_application_settings(ssl, "h2", 2, null, 0) != 1) return false;
    c.SSL_enable_signed_cert_timestamps(ssl);
    c.SSL_enable_ocsp_stapling(ssl);
    // Init sets ssl_renegotiate_explicit and puts back the default,
    // ssl_renegotiate_never, when the handshake completes and the
    // connection may not renegotiate (DoHandshakeComplete): curl never
    // renegotiates, so the default stays. Neither touches the ClientHello.
    c.SSL_set_shed_handshake_config(ssl, 1);
    // ConfigureEch with no ECHConfigList: GREASE.
    c.SSL_set_enable_ech_grease(ssl, 1);
    c.SSL_set_permute_extensions(ssl, 1);
    if (trust_anchor_ids.len != 0 and c.SSL_set1_requested_trust_anchors(ssl, trust_anchor_ids.ptr, trust_anchor_ids.len) != 1) return false;
    return true;
}

/// net/ssl/cert_compression.cc DecompressBrotliCert: the certificate
/// message must decode to exactly the length the server announced.
fn decompressBrotliCert(_: ?*c.SSL, out: [*c]?*c.CRYPTO_BUFFER, uncompressed_len: usize, in: [*c]const u8, in_len: usize) callconv(.c) c_int {
    if (comptime !cert_compression) return 0;
    var data: [*c]u8 = null;
    const buffer = c.CRYPTO_BUFFER_alloc(&data, uncompressed_len) orelse return 0;
    var output_size: usize = uncompressed_len;
    if (brotli.BrotliDecoderDecompress(in_len, in, &output_size, data) != brotli.BROTLI_DECODER_RESULT_SUCCESS or output_size != uncompressed_len) {
        c.CRYPTO_BUFFER_free(buffer);
        return 0;
    }
    out.* = buffer;
    return 1;
}

/// The SSL callback (Crane's curl fork's CURLOPT_SSL_FUNCTION, with
/// CURLOPT_SSL_CTX_DATA) for a handle whose ALPN offers h2: `ssl` is the
/// connection's SSL, `data` the Browser's trust store or null (a handle
/// outside a Browser).
pub fn connection(curl: ?*anyopaque, ssl: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    return connectionOffering(curl, ssl, data, true);
}

/// The same for a handle that speaks HTTP/1.1 alone.
pub fn connectionHttp11(curl: ?*anyopaque, ssl: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    return connectionOffering(curl, ssl, data, false);
}

fn connectionOffering(curl: ?*anyopaque, ssl: ?*anyopaque, data: ?*anyopaque, offers_http2: bool) c_uint {
    if (comptime !trust.enabled) return 0;
    // The TCP connection is made and the handshake begins now: the TLS cap
    // is timed from here (options.Handshakes).
    @import("options.zig").noteHandshakeBegins(curl);
    const connection_ssl: *c.SSL = @ptrCast(ssl orelse return 0);
    const ids: []const u8 = blk: {
        const store: *trust.Store = @ptrCast(@alignCast(data orelse break :blk &.{}));
        const anchors = store.preparedAnchors() orelse break :blk &.{};
        break :blk anchors.trust_anchor_ids;
    };
    // CURLE_SSL_CONNECT_ERROR (35), as curl fails a context it cannot set up.
    return if (configureConnection(connection_ssl, offers_http2, ids)) 0 else 35;
}

/// curl's SSL context callback (CURLOPT_SSL_CTX_FUNCTION) for a handle of a
/// Browser that verifies its server and the server's name: Chrome's context
/// settings, then the Browser's verifier (trust.zig `attachVerifying`).
pub fn contextVerifyingName(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    if (comptime !trust.enabled) return 0;
    configureContext(@ptrCast(ssl_ctx orelse return 0));
    return trust.attachVerifying(curl, ssl_ctx, data);
}

/// The same for a handle that verifies its server but not the name
/// (trust.zig `attach`).
pub fn contextVerifying(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    if (comptime !trust.enabled) return 0;
    configureContext(@ptrCast(ssl_ctx orelse return 0));
    return trust.attach(curl, ssl_ctx, data);
}

/// The same for a handle that does not verify with a Browser's trust store
/// (WebDriver's acceptInsecureCerts; a handle outside a Browser, which
/// curl verifies against its CA file): Chrome's context settings alone.
pub fn contextOnly(curl: ?*anyopaque, ssl_ctx: ?*anyopaque, data: ?*anyopaque) callconv(.c) c_uint {
    _ = .{ curl, data };
    if (comptime !trust.enabled) return 0;
    configureContext(@ptrCast(ssl_ctx orelse return 0));
    return 0;
}
