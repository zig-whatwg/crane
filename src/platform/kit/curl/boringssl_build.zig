//! The build side of kit/curl's network TLS library (src/platform/kit/
//! kit_build.zig): BoringSSL, Chrome's own TLS library, compiled from the
//! revision Chromium 157 pins - DEPS `boringssl_revision` at 157.0.8103.51,
//! 5b83e5d1abf0 (build.zig.zon `.boringssl`; queue 276, the user 2026-12-06:
//! "yes implement boringssl"). With it Crane's ClientHello can be Chrome's by
//! construction (net/socket/ssl_client_socket_impl.cc sets every knob through
//! BoringSSL's API) and its certificates are verified by Chrome's path
//! builder (pki/). WebCrypto, kit/posix's TLS server and the tests' TLS
//! servers stay on mbedTLS (curl/curl_build.zig buildMbedtls).
//!
//! Three static libraries, as BoringSSL's CMakeLists.txt makes them when
//! FIPS is off: libcrypto (the FIPS module's unity file crypto/fipsmodule/
//! bcm.cc, crypto/, and the generated assembly), libssl and libpki. Their
//! sources are BoringSSL's own checked-in generated lists, read from the
//! pinned package at configure time (gen/sources.json: the `bcm`, `crypto`,
//! `ssl` and `pki` targets, `sourceLists`), so the build runs no Go or Perl
//! and a new pin brings its own lists.
//!
//! Every source is C++ (318 .cc files and bcm.cc at the pin, no .c), and it
//! compiles against the C++ standard library the product holds - the
//! engine's (`kit_build.CxxLibrary`, the engine build protocol's
//! `cxxLibrary`; ruling boringssl1-1): Chromium's libc++ where Chrome's
//! engine is linked, exactly as Chromium compiles BoringSSL in Chrome
//! (build/config/c++/BUILD.gn, use_custom_libcxx). libcrypto and libssl use no C++ runtime
//! (CMakeLists.txt compiles them -fno-exceptions -fno-rtti: "The C++ code in
//! libcrypto shouldn't depend on libstdc++"); libpki does (std::string,
//! std::vector), so an artifact that links it links the library's runtime
//! too (`linkInto`).
//!
//! Every file of the four targets carries the Apache License 2.0 (BoringSSL's
//! LICENSE; third_party/fiat's files theirs, also Apache-2.0), read file by
//! file before this build was written (THIRD_PARTY_NOTICES.md).
const std = @import("std");
const kit_build = @import("../kit_build.zig");

/// The words that name this part's library: what `zig build lint-build`
/// looks for in the root build.zig (kit_build.lint_words).
pub const words = [_][]const u8{"boringssl"};

/// The revision build.zig.zon's `.boringssl` pins: Chromium 157.0.8103.51's
/// DEPS `boringssl_revision`.
pub const revision = "5b83e5d1abf0ae0033ae52ab579d906b67633b2c";
/// BORINGSSL_API_VERSION in include/openssl/base.h at `revision`
/// (tests/linked_libraries/versions_test.zig asks the headers for it, so a
/// pin that moves without these two fails there).
pub const api_version = 43;

/// The three libraries, for one module graph (each call builds its own, in
/// its mode and C sanitizer, as every kit library is: curl_build.zig
/// copyCLibrary says why).
pub const Libraries = struct {
    crypto: *std.Build.Step.Compile,
    ssl: *std.Build.Step.Compile,
    pki: *std.Build.Step.Compile,
    /// kit/curl's verifier (src/platform/kit/curl/boringssl/verify.cc):
    /// Chrome's path building over libpki, which trust.zig calls.
    verifier: *std.Build.Step.Compile,
    /// The C++ standard library they compile against and link (null: the
    /// build's engine names none, and every compile fails saying so).
    cxx: ?kit_build.CxxLibrary,
};

/// The artifact names, which checkLinkedC and the library's installed
/// archive use: libboringssl_crypto.a and the others, never a bare
/// libcrypto.a or libssl.a beside a system's.
pub const crypto_name = "boringssl_crypto";
pub const ssl_name = "boringssl_ssl";
pub const pki_name = "boringssl_pki";
pub const verifier_name = "crane_tls_verifier";

/// kit/curl's verifier, Crane's own C++ over libpki's internal headers.
const verifier_source = "src/platform/kit/curl/boringssl/verify.cc";

/// The runtime's one-time-initialization guards under ThreadSanitizer on
/// Linux (`linkRuntime`; the file says why).
const tsan_guards_source = "src/platform/kit/curl/boringssl/tsan_guards.c";

/// BoringSSL's three libraries for `target`, in `optimize` with `sanitize_c`
/// (null: Zig's default for the mode), compiled against `cxx`, prepared for
/// the target's C (`prepare`). Null when the lazy dependency is not fetched
/// yet.
pub fn build(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    sanitize_c: ?std.zig.SanitizeC,
    cxx: ?kit_build.CxxLibrary,
    prepare: ?kit_build.PrepareC,
) ?Libraries {
    const upstream = b.lazyDependency("boringssl", .{}) orelse return null;
    const lists = sourceLists(b, upstream);
    const os = target.result.os.tag;
    const crypto = library(b, upstream, crypto_name, target, optimize, sanitize_c, cxx);
    // The FIPS module's unity file and crypto/, as CMakeLists.txt's `crypto`
    // takes them with FIPS off (CRYPTO_SOURCES and the bcm objects).
    const crypto_sources = std.mem.concat(b.allocator, []const u8, &.{ lists.bcm.srcs, lists.crypto.srcs }) catch @panic("OOM");
    crypto.root_module.addCSourceFiles(.{ .root = upstream.path(""), .files = crypto_sources, .flags = cxxFlags(b, cxx, &no_cxx_runtime) });
    // Every assembly file of the targets but another operating system's
    // flavour: each one is guarded by its architecture and OS inside
    // (`#if defined(OPENSSL_AARCH64) && defined(__APPLE__)`), as
    // CMakeLists.txt adds the whole list (CRYPTO_SOURCES_ASM_USED).
    var asm_files: std.ArrayList([]const u8) = .empty;
    for ([_][]const []const u8{ lists.bcm.@"asm", lists.crypto.@"asm" }) |files| for (files) |file| {
        if (std.mem.endsWith(u8, file, "-win.S") and os != .windows) continue;
        if (std.mem.endsWith(u8, file, "-apple.S") and !os.isDarwin()) continue;
        if (std.mem.endsWith(u8, file, "-linux.S") and os != .linux) continue;
        asm_files.append(b.allocator, file) catch @panic("OOM");
    };
    crypto.root_module.addCSourceFiles(.{ .root = upstream.path(""), .files = asm_files.items, .flags = &.{"-DBORINGSSL_IMPLEMENTATION"} });
    // crypto/thread_pthread.cc; glibc before 2.34 keeps pthreads apart.
    if (os == .linux) crypto.root_module.linkSystemLibrary("pthread", .{});

    const ssl = library(b, upstream, ssl_name, target, optimize, sanitize_c, cxx);
    ssl.root_module.addCSourceFiles(.{ .root = upstream.path(""), .files = lists.ssl.srcs, .flags = cxxFlags(b, cxx, &no_cxx_runtime) });
    ssl.root_module.linkLibrary(crypto);

    const pki = library(b, upstream, pki_name, target, optimize, sanitize_c, cxx);
    // CMakeLists.txt's PKI_CXX_FLAGS on Apple: -fno-aligned-new. Chromium
    // compiles pki without exceptions or RTTI too.
    const pki_extra: []const []const u8 = if (os.isDarwin()) &.{ "-fno-exceptions", "-fno-rtti", "-fno-aligned-new" } else &no_cxx_runtime;
    pki.root_module.addCSourceFiles(.{ .root = upstream.path(""), .files = lists.pki.srcs, .flags = cxxFlags(b, cxx, pki_extra) });
    pki.root_module.linkLibrary(crypto);

    // kit/curl's verifier: Crane's C++ over libpki's own headers (pki/*.h,
    // which BoringSSL does not install: Chrome includes them from the
    // source tree, as this does), compiled as libpki is.
    const verifier = library(b, upstream, verifier_name, target, optimize, sanitize_c, cxx);
    verifier.root_module.addIncludePath(upstream.path(""));
    const verifier_flags = std.mem.concat(b.allocator, []const u8, &.{ if (cxx) |given| given.flags else &.{}, &.{"-std=c++17"}, pki_extra }) catch @panic("OOM");
    verifier.root_module.addCSourceFile(.{ .file = b.path(verifier_source), .flags = verifier_flags });
    verifier.root_module.linkLibrary(pki);
    verifier.root_module.linkLibrary(crypto);

    for ([_]*std.Build.Step.Compile{ crypto, ssl }) |lib| lib.installHeadersDirectory(upstream.path("include/openssl"), "openssl", .{});
    if (cxx == null) {
        crypto.step.dependOn(&b.addFail("BoringSSL is C++ and compiles against the C++ standard library the product holds, which this build's engine does not name (the engine build protocol's cxxLibrary): its archive cannot be built").step);
    }
    if (prepare) |p| {
        p.graph(&ssl.step);
        p.graph(&verifier.step);
    }
    return .{ .crypto = crypto, .ssl = ssl, .pki = pki, .verifier = verifier, .cxx = cxx };
}

/// One target's lists in gen/sources.json (others there - `hdrs`,
/// `internal_hdrs`, `nasm`, `data` - are not compiled).
const SourceTarget = struct {
    srcs: []const []const u8 = &.{},
    @"asm": []const []const u8 = &.{},
};

/// The four targets the three libraries are made of.
const SourceLists = struct {
    bcm: SourceTarget,
    crypto: SourceTarget,
    ssl: SourceTarget,
    pki: SourceTarget,
};

/// gen/sources.json of the pinned package, read at configure time: a file of
/// an immutable package, declared to the configure cache as an input
/// (`dependOnFileContents` takes a path in any package root). BoringSSL
/// regenerates it with every change (gen/README.md: `go run ./util/
/// pregenerate`, checked on its CI), so the lists are the revision's own.
fn sourceLists(b: *std.Build, upstream: *std.Build.Dependency) SourceLists {
    const path = "gen/sources.json";
    const text = upstream.builder.root.root_dir.handle.readFileAlloc(b.graph.io, path, b.allocator, .limited(1 << 22)) catch |err|
        std.debug.panic("BoringSSL's {s} cannot be read from the pinned package: {t}", .{ path, err });
    b.dependOnFileContents(upstream.path(path));
    return std.json.parseFromSliceLeaky(SourceLists, b.allocator, text, .{ .ignore_unknown_fields = true }) catch |err|
        std.debug.panic("BoringSSL's {s} does not have the shape boringssl_build.zig reads (bcm, crypto, ssl, pki: srcs, asm): {t}", .{ path, err });
}

/// What CMakeLists.txt compiles libcrypto and libssl with: no C++ runtime
/// (NO_CXX_RUNTIME_FLAGS).
const no_cxx_runtime = [_][]const u8{ "-fno-exceptions", "-fno-rtti" };

/// One of the libraries, empty: its module compiles against `cxx`'s headers
/// first, then BoringSSL's include/.
fn library(
    b: *std.Build,
    upstream: *std.Build.Dependency,
    name: []const u8,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    sanitize_c: ?std.zig.SanitizeC,
    cxx: ?kit_build.CxxLibrary,
) *std.Build.Step.Compile {
    const lib = b.addLibrary(.{
        .name = name,
        .linkage = .static,
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .sanitize_c = sanitize_c }),
    });
    // As -I, before Zig's own -isystem directories (the engine adapter that
    // brings Chromium's libc++ compiles its wrapper the same way, and says
    // why: as -isystem, <cstdio> would find the C library's <stdio.h> first).
    if (cxx) |given| for (given.include_dirs) |dir| lib.root_module.addIncludePath(dir);
    lib.root_module.addIncludePath(upstream.path("include"));
    return lib;
}

/// A C++ source's flags: the C++ library's (its -D configuration and
/// -nostdinc++), BoringSSL's standard (CMAKE_CXX_STANDARD 17), its
/// implementation define, then `extra`.
fn cxxFlags(b: *std.Build, cxx: ?kit_build.CxxLibrary, extra: []const []const u8) []const []const u8 {
    const own = [_][]const u8{ "-std=c++17", "-DBORINGSSL_IMPLEMENTATION" };
    const from_library: []const []const u8 = if (cxx) |given| given.flags else &.{};
    return std.mem.concat(b.allocator, []const u8, &.{ from_library, &own, extra }) catch @panic("OOM");
}

/// Link the three libraries into `module` - an artifact's module, or one
/// that an artifact takes - with the C++ library's runtime (`linkRuntime`).
pub fn linkInto(module: *std.Build.Module, libraries: Libraries) void {
    module.linkLibrary(libraries.verifier);
    module.linkLibrary(libraries.pki);
    module.linkLibrary(libraries.ssl);
    module.linkLibrary(libraries.crypto);
    linkRuntime(module, libraries);
}

/// The C++ library's runtime the libraries compile against, on `module`:
/// libpki needs it (std::string, std::vector) and libcrypto and libssl may
/// reach its out-of-line pieces (its hardening's assertion handler). An
/// artifact that links the engine links it already, and a linker reads an
/// archive's member once; one that links the kit's libcurl alone (a test of
/// the network) gets it here. With it tsan_guards.c, which is empty unless
/// `module` is instrumented (-Dsanitize-thread) on Linux: then its weak
/// __cxa_guard functions keep the archive's from being linked beside the
/// static sanitizer runtime's, as the engine adapter's own C++ does for an
/// artifact that links the engine.
pub fn linkRuntime(module: *std.Build.Module, libraries: Libraries) void {
    const cxx = libraries.cxx orelse return;
    module.addCSourceFile(.{ .file = module.owner.path(tsan_guards_source), .flags = &.{} });
    for (cxx.link_objects) |object| module.addObjectFile(object);
    for (cxx.system_libraries) |name| module.linkSystemLibrary(name, .{});
}
