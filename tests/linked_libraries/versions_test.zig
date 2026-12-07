//! The TLS and compression libraries Crane links, by the version the BINARY
//! reports - not by what a build.zig.zon declares.
//!
//! Crane's root build.zig.zon once declared mbedTLS 3.6.6 and zlib 1.3.2 while
//! nothing consumed either entry: libcurl linked the curl package's own pins,
//! mbedTLS 3.6.4 and zlib 1.3.1, and the security releases between them never
//! reached the binary (docs/lessons/architecture-link-the-library-your-dependency-actually-built.md).
//! These tests ask the linked code itself, so a pin that stops reaching the link
//! fails here.
//!
//! Built by build.zig's `test-deps` step (and `test`), which links this module
//! against the mbedTLS artifact configureStaticLibcurl returns - the one libcurl
//! and src/webcrypto link - with the same threading macros, against the
//! SQLite artifact kit/sqlite links (src/platform/kit/sqlite/sqlite_build.zig),
//! and against the kit's BoringSSL (src/platform/kit/curl/boringssl_build.zig).

const std = @import("std");
const curl = @import("fetch").network.curl_ffi.c;
// mbedtls/version.h with the library's threading macros (build.zig addCImport).
const mbedtls = @import("mbedtls_version_c");

/// The versions root build.zig.zon pins (`.mbedtls`, `.zlib`). Bump with them.
const expected_mbedtls = "3.6.8";
const expected_zlib = "1.3.2";
/// `.sqlite`'s version, as sqlite_build.zig states it beside the pin.
const expected_sqlite = @import("sqlite_pin").version;

// sqlite.org/c3ref/libversion.html: the library's own answer, from the code
// that is linked - not from a header.
extern fn sqlite3_libversion() [*:0]const u8;
extern fn sqlite3_libversion_number() c_int;
extern fn sqlite3_threadsafe() c_int;
extern fn sqlite3_compileoption_used(name: [*:0]const u8) c_int;

// BoringSSL's own answers (include/openssl/ssl.h), from the code that is
// linked: the kit's network TLS library is the BoringSSL Chromium 157 pins
// (queue 276; src/platform/kit/curl/boringssl_build.zig).
extern fn SSL_get_group_name(group_id: u16) ?[*:0]const u8;
extern fn SSL_get_signature_algorithm_name(sigalg: u16, include_curve: c_int) ?[*:0]const u8;
/// The revision build.zig.zon pins and its BORINGSSL_API_VERSION, as
/// boringssl_build.zig states them beside the pin.
const boringssl_pin = @import("boringssl_pin");
/// openssl/base.h, as the kit's BoringSSL installs it.
const boringssl_headers = @import("boringssl_version_c");

test "libcurl links the BoringSSL and zlib that build.zig.zon pins" {
    const info = curl.curl_version_info(curl.CURLVERSION_NOW);
    try std.testing.expect(info != null);
    // curl's OpenSSL backend over BoringSSL formats ssl_version as
    // "BoringSSL/" and CURL_BORINGSSL_VERSION (lib/vtls/openssl.c
    // ossl_version), which curl_build.zig defines as the pinned revision -
    // BoringSSL keeps no version string of its own (OpenSSL_version answers
    // "BoringSSL"); the linked library itself is asked by the test below.
    const ssl = std.mem.span(info.*.ssl_version orelse return error.NoTlsBackend);
    const libz = std.mem.span(info.*.libz_version orelse return error.NoZlib);
    std.debug.print("linked: libcurl {s}, {s}, zlib {s}\n", .{ std.mem.span(info.*.version), ssl, libz });
    try std.testing.expectEqualStrings("BoringSSL/" ++ boringssl_pin.revision, ssl);
    try std.testing.expectEqualStrings(expected_zlib, libz);
}

test "the mbedTLS headers WebCrypto compiles against match the library it links" {
    // "Should be at least 9 bytes in size" (mbedtls/version.h).
    var buffer: [16]u8 = @splat(0);
    mbedtls.mbedtls_version_get_string(&buffer);
    const library = std.mem.sliceTo(&buffer, 0);
    std.debug.print("linked: mbedtls_version_get_string {s}, MBEDTLS_VERSION_STRING {s}\n", .{ library, mbedtls.MBEDTLS_VERSION_STRING });
    try std.testing.expectEqualStrings(expected_mbedtls, library);
    try std.testing.expectEqualStrings(expected_mbedtls, mbedtls.MBEDTLS_VERSION_STRING);
}

test "kit/sqlite links the SQLite that build.zig.zon pins, compiled in, not the system's" {
    const linked = std.mem.span(sqlite3_libversion());
    std.debug.print("linked: SQLite {s} ({d})\n", .{ linked, sqlite3_libversion_number() });
    // The system's libsqlite3 (Ubuntu 26.04's, macOS's) is another version:
    // the 2026-11-27 nightly loaded it on every target.
    try std.testing.expectEqualStrings(expected_sqlite, linked);
    // The options sqlite_build.zig compiles it with (Chromium's): serialized
    // threading, and no run-time extension loading.
    try std.testing.expectEqual(@as(c_int, 1), sqlite3_threadsafe());
    try std.testing.expectEqual(@as(c_int, 1), sqlite3_compileoption_used("OMIT_LOAD_EXTENSION"));
    try std.testing.expectEqual(@as(c_int, 1), sqlite3_compileoption_used("DEFAULT_FILE_PERMISSIONS=0600"));
}

test "the kit links the BoringSSL Chromium 157 pins, which knows X25519MLKEM768 and ML-DSA" {
    // Chrome 157's ClientHello offers the hybrid group X25519MLKEM768
    // (SSL_GROUP_X25519_MLKEM768, 0x11ec) as its first key share and the
    // ML-DSA signature schemes (SSL_SIGN_ML_DSA_44/65/87, 0x0904-0x0906)
    // first in signature_algorithms (net/socket/ssl_client_socket_impl.cc
    // kVerifyPrefs at 157.0.8103.51): the linked library names both, as
    // BoringSSL at 5b83e5d1abf0 does (ssl/ssl_key_share.cc, ssl/ssl_privkey.cc).
    const group = std.mem.span(SSL_get_group_name(0x11ec) orelse return error.UnknownGroup);
    const sigalg = std.mem.span(SSL_get_signature_algorithm_name(0x0905, 0) orelse return error.UnknownSignatureAlgorithm);
    std.debug.print("linked: BoringSSL group 0x11ec {s}, signature algorithm 0x0905 {s}\n", .{ group, sigalg });
    try std.testing.expectEqualStrings("X25519MLKEM768", group);
    try std.testing.expectEqualStrings("mldsa65", sigalg);
}

test "the BoringSSL headers the kit compiles against are the pinned revision's" {
    // BORINGSSL_API_VERSION moves with BoringSSL's API (include/openssl/
    // base.h): 43 at 5b83e5d1abf0. A pin that moves without the lists and
    // the version beside it fails here, as boringssl_build.zig's package
    // hash check fails the build.
    std.debug.print("linked: BoringSSL {s}, BORINGSSL_API_VERSION {d}\n", .{ boringssl_pin.revision, boringssl_headers.BORINGSSL_API_VERSION });
    try std.testing.expectEqual(boringssl_pin.api_version, boringssl_headers.BORINGSSL_API_VERSION);
}
