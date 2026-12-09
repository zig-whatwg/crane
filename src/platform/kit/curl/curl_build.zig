//! The build side of kit/curl (src/platform/kit/kit_build.zig): the static
//! libcurl the kit's network and fetch link, with the BoringSSL
//! (boringssl_build.zig), zlib and nghttp2 it links, each compiled from the
//! version build.zig.zon pins, and the mbedTLS WebCrypto, kit/posix's TLS
//! server and the tests' TLS servers link. Moved whole from the root
//! build.zig (build migration batch P2).
const std = @import("std");
const kit_build = @import("../kit_build.zig");
const brotli_build = @import("../brotli/brotli_build.zig");
const boringssl_build = @import("boringssl_build.zig");

/// The words that name this part's libraries: what `zig build lint-build`
/// looks for in the root build.zig (kit_build.lint_words).
pub const words = [_][]const u8{ "curl", "mbedtls", "nghttp2", "zlib" };

/// Find a library artifact by name from a dependency
/// This is needed because some packages (like curl) expose both .exe and .lib
/// with the same name, causing ambiguity with the standard artifact() method
fn findLibraryArtifact(dependency: *std.Build.Dependency, name: []const u8) ?*std.Build.Step.Compile {
    for (dependency.builder.install_tls.step.dependencies.items) |dep_step| {
        const inst = dep_step.cast(std.Build.Step.InstallArtifact) orelse continue;
        if (!std.mem.eql(u8, inst.artifact.name, name)) continue;
        if (inst.artifact.kind != .lib) continue;
        return inst.artifact;
    }
    return null;
}

/// The TLS library libcurl uses - chosen here and nowhere else: BoringSSL,
/// Chrome's (queue 276), through curl's OpenSSL backend (lib/vtls/openssl.c,
/// OPENSSL_IS_BORINGSSL). A change of it means the curl options derived from
/// this in buildStaticLibcurl, and the TLS session queries in kit/curl's
/// tls_session.zig and trust.zig, which know the library's types. BoringSSL
/// also has what HTTP/3 (ngtcp2's crypto_boringssl) needs.
pub const TlsBackend = enum { boringssl };
pub const tls_backend: TlsBackend = .boringssl;

/// Configure statically-compiled libcurl for the fetch module
///
/// Compiles libcurl from source using allyourcodebase/curl package.
/// TLS provided by `tls_backend` (cross-platform, no system dependencies).
///
/// Features enabled:
/// - HTTP/HTTPS (with `tls_backend`)
/// - HTTP/2, through nghttp2 built from source (buildNghttp2), with
///   -Dhttp2 (the default)
/// - Compression (gzip via zlib, RFC 7932 Brotli unless compiled out)
///
/// Features disabled (minimize binary size):
/// - LDAP, LDAPS (not needed for Fetch)
/// - libpsl (Public Suffix List - URL module handles this)
/// - libssh2 (SSH/SCP/SFTP)
/// - libidn2 (IDN - URL module handles IDNA)
/// - zstd (additional compression)
/// - FTP, TFTP, Telnet, etc. (non-HTTP protocols)
///
/// Called once per C-library set: build() for the shared graph, and
/// runnerGraph for each runner graph whose C libraries differ from it
/// (runner_build_mode.RunnerModes.ownCLibraries). Every call compiles
/// libraries of its OWN - libcurl, mbedTLS, zlib and nghttp2, each a new
/// artifact (copyCLibrary, buildNghttp2) - in `optimize`, with `sanitize_c`
/// (null: Zig's default for the mode). The dependencies' own artifacts are
/// only read: Zig memoizes a dependency by its arguments, so two graphs in
/// one mode get ONE curl, ONE mbedTLS and ONE zlib artifact, and a setting
/// either graph wrote onto them would be both graphs' (lane buildfix1,
/// 2026-11-10: the bug-finding graph's `.full` overwrote the production
/// graph's `.trap` on mbedTLS and zlib; main's release console failed to link,
/// and generation 214's production runner carried the full sanitizer in them).
/// build() checks every build's linked C libraries against its modes at the
/// end of configuration (checkLinkedC).
///
/// `sanitize_c` is the C sanitizer of mbedTLS, zlib and nghttp2 (libcurl's own
/// sources keep theirs off, `libcurl_sanitize_c`, below).
pub fn buildStaticLibcurl(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    enable_http2: bool,
    sanitize_c: ?std.zig.SanitizeC,
    brotli: ?brotli_build.BrotliLibraries,
    tls: boringssl_build.Libraries,
    prepare: ?kit_build.PrepareC,
) ?StaticLibcurl {
    // Get the curl dependency with appropriate options
    const curl_dep = b.lazyDependency("curl", .{
        .target = target,
        .optimize = optimize,
        // Static linking
        .linkage = .static,
        // TLS backend: `tls_backend`, BoringSSL through curl's OpenSSL
        // backend. Not the package's `use-boringssl`, which links
        // allyourcodebase/boringssl at another revision (0.20260526.0) and
        // adds that package's include path: curl's `openssl` link entry is
        // replaced with Crane's BoringSSL below (ruling boringssl1-1, D4).
        .@"enable-ssl" = true,
        .@"use-openssl" = true,
        .@"use-mbedtls" = false,
        .@"use-schannel" = false,
        .@"use-wolfssl" = false,
        .@"use-gnutls" = false,
        .@"use-rustls" = false,
        // The pinned Brotli build is linked below, not curl's dependency.
        .zlib = true,
        .brotli = false,
        .zstd = false,
        // Disable optional dependencies we don't need
        .libpsl = false, // URL module handles PSL
        .libssh2 = false, // No SSH/SCP/SFTP
        .libssh = false,
        .libidn2 = false, // URL module handles IDNA
        .@"apple-idn" = false,
        .@"win32-idn" = false,
        // Never curl's own: it links a SYSTEM libnghttp2. HTTP/2 comes from
        // buildNghttp2, below.
        .nghttp2 = false,
        .ares = false, // Use threaded resolver
        // Disable non-HTTP protocols
        .@"http-only" = true, // This disables FTP, TFTP, Telnet, etc.
        // No CA bundle or CA directory of curl's own: every TLS connection
        // verifies against Crane's trust store (src/platform/kit/curl/
        // trust.zig - the system roots parsed once per process, with a
        // Browser's extra anchors), which kit/curl's options attach to each
        // handle. "auto", the default, made a native build read the build
        // machine at configure time and compile what it found in: on Linux
        // CURL_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt AND
        // CURL_CA_PATH=/etc/ssl/certs, which curl's mbedTLS backend parses
        // again in every connection's first step (lib/vtls/mbedtls.c
        // mbed_connect_step1: mbedtls_x509_crt_parse_path) - ~100 ms of CPU
        // per HTTPS connection on server1 (lane linux1); on macOS
        // /etc/ssl/cert.pem.
        .@"ca-bundle" = @as([]const u8, "none"),
        .@"ca-path" = @as([]const u8, "none"),
    }) orelse return null; // Lazy dependency not available

    // The curl package declares both a "curl" exe and a "curl" library: its
    // library is the recipe this call's own libcurl is compiled from, in
    // `optimize` with libcurl's own sanitizer (below).
    const libcurl = copyCLibrary(b, findLibraryArtifact(curl_dep, "curl") orelse return null, optimize, libcurl_sanitize_c);
    // "none" above is what upstream curl's CMake takes as "no CA file / no CA
    // directory" (CMakeLists.txt: unset when "none"), but allyourcodebase/curl
    // (5184bb9ff2) writes it into curl_config.h as the PATH "none"
    // (`.CURL_CA_BUNDLE = if (eql(ca_bundle, "auto")) null else ca_bundle`):
    // every connection then failed to read a CA file named "none"
    // (CURLE_SSL_CACERT_BADFILE). Both are left undefined in the header, as
    // CMake leaves them; tests/fetch/trust_store_test.zig pins that curl names
    // neither (CURLINFO_CAINFO, CURLINFO_CAPATH). The header is this libcurl's
    // own copy (copyCLibrary), so the recipe's stays as curl's build wrote it.
    undefineConfigHeaderValue(libcurl.root_module, "curl_config.h", "CURL_CA_BUNDLE");
    undefineConfigHeaderValue(libcurl.root_module, "curl_config.h", "CURL_CA_PATH");
    // libcurl never changes SIGPIPE's disposition (GH #228). With sigaction()
    // and a TLS library, curl's lib/sigpipe.h wrote SIG_IGN and then the old
    // action back around every perform, cleanup and send of a handle that
    // allows signals - which curl's own admin handles always do: a multi's
    // until the first handle is added (curl_multi_perform runs it every
    // call), a share's for good (its connection pool's teardown). On macOS a
    // disposition is written before its pending signals are cleared and
    // without the lock delivery holds (xnu kern_sig.c setsigvec), so a
    // SIGPIPE being delivered to another thread at that moment went to the
    // catcher SIG_IGN, address 1: SIGBUS at pc 0x1. Chrome sets SIGPIPE once
    // at start and nothing changes it after (content/app/content_main.cc
    // SetupSignalHandlers); Crane's process sets it once through std's
    // Io.Threaded. Upstream curl made the same choice after 8.18.0: since
    // 3dd7f5890f ("socket: check result of SO_NOSIGPIPE") sigpipe.h is built
    // only where the system has no SO_NOSIGPIPE, so a curl on macOS switches
    // nothing; this does the same here, and on Linux, where curl sends with
    // MSG_NOSIGNAL. Undefined, sigpipe.h's calls are curl's own no-ops. Its
    // only other reader, lib/hostip.c Curl_resolv_timeout's alarm timeout,
    // is reached only by a handle that allows signals, and every handle
    // Crane makes sets CURLOPT_NOSIGNAL (kit/curl options.zig `apply`).
    // tests/fetch/sig1_curl_signals_test.zig pins both. When Crane's curl
    // fork moves past 8.18.0 (to a curl with 3dd7f5890f), this undefine can
    // go; CURLOPT_NOSIGNAL in options.zig `apply` stays.
    undefineConfigHeaderValue(libcurl.root_module, "curl_config.h", "HAVE_SIGACTION");
    // libcurl resolves host names on threads of its own on Darwin as on Linux
    // (GH #231): curl's threaded resolver (lib/asyn-thrdd.c - a thread per
    // lookup, a pipe that wakes the multi handle), so a slow getaddrinfo
    // holds only its own transfer, and the transfer's connect timeout covers
    // the lookup (no alarm() needed: it is not even compiled, hostip.c
    // USE_ALARM_TIMEOUT wants CURLRES_SYNCH). The curl package turns
    // USE_THREADS_POSIX on where its `threaded-resolver` option is on (the
    // default) and the target is neither Windows nor `isBSD()` - which in
    // Zig counts every Darwin target - so a Crane on macOS called getaddrinfo
    // inside curl_multi_perform, on the Browser's network thread: one slow
    // lookup stalled every fetch, navigation and WebSocket of the Browser,
    // with no timeout once every handle asked for no signals (GH #228).
    // Upstream curl builds it wherever pthreads are (CMakeLists.txt:
    // USE_THREADS_POSIX from CMAKE_USE_PTHREADS_INIT; Apple's own curl
    // reports AsynchDNS), and its configure counts Darwin 6 and later's
    // getaddrinfo as thread-safe (m4/curl-functions.m4) - which the package
    // already records (HAVE_GETADDRINFO_THREADSAFE), with <pthread.h> and
    // the pthread link it gives every target with the option on. Browsers
    // never resolve on their network loop either: Chrome posts getaddrinfo
    // to its thread pool (net/dns/host_resolver_system_task.cc), Firefox to
    // nsHostResolver's threads. Linux is unchanged: the package sets the
    // value there already. tests/fetch/dns1_resolver_test.zig pins it (curl's
    // AsynchDNS feature, and a held lookup that holds nothing else).
    if (target.result.os.tag.isDarwin()) setConfigHeaderValue(libcurl.root_module, "curl_config.h", "USE_THREADS_POSIX", .{ .boolean = true });

    // The TLS library and zlib: the versions build.zig.zon pins, not the curl
    // package's.
    //
    // The curl package pins its own in its build.zig.zon (allyourcodebase/
    // openssl 3.3.2 for `use-openssl`, zlib 1.3.1) and links them with
    // `linkLibrary(dependency.artifact("openssl"))` and `("z")`. Zig's package
    // manager cannot override a transitive pin from build.zig.zon (the build
    // runner's `--fork=<path>` is a command-line override with a local
    // checkout, not a pin), so the override happens here, in the build graph:
    // root's own BoringSSL (boringssl_build.zig: libssl in curl's `openssl`
    // entry, which carries its headers, then libcrypto) and `.zlib` (built
    // with the arguments curl passes) take the place of libcurl's link entries
    // for curl's copies. Nothing else reaches curl's copies: they are fetched
    // (curl's build asks for them) but never compiled or linked. Root's are
    // recipes too: this call compiles its own zlib, in its mode and with its
    // sanitizer (copyCLibrary), and never writes to a dependency's artifact,
    // which every graph in this mode is given.
    // tests/linked_libraries/versions_test.zig asks the linked code which
    // versions it is, and replaceLinkedLibrary fails the build if a curl bump
    // links either library some other way.
    const zlib_dep = b.lazyDependency("zlib", .{
        .target = target,
        .optimize = optimize,
    }) orelse return null;
    // The first configure of a tree whose curl package has not fetched its
    // `openssl` package yet: curl's build linked nothing for it, and the
    // build runner fetches it and configures again.
    if (b.graph.needed_lazy_dependencies.count() != 0 and !linksArtifact(libcurl, "openssl")) return null;
    // WebCrypto's, kit/posix's TLS server's and the tests' TLS servers' (not
    // libcurl's since queue 276).
    const mbedtls = buildMbedtls(b, target, optimize, sanitize_c) orelse return null;
    const zlib = copyCLibrary(b, zlib_dep.artifact("z"), optimize, sanitize_c);
    replaceLinkedLibrary(libcurl, "openssl", tls.ssl);
    libcurl.root_module.linkLibrary(tls.crypto);
    replaceLinkedLibrary(libcurl, "z", zlib);
    // BoringSSL keeps no version string of its own (OpenSSL_version answers
    // "BoringSSL"), so curl reports CURL_BORINGSSL_VERSION when it is defined
    // (lib/vtls/openssl.c ossl_version): the pinned revision.
    libcurl.root_module.addCMacro("CURL_BORINGSSL_VERSION", "\"" ++ boringssl_build.revision ++ "\"");

    // Turn Zig's C UBSan OFF for libcurl's own sources.
    //
    // curl 8.18.0 reads `static bool init_ssl` in Curl_ssl_cleanup (lib/vtls/vtls.c
    // :1042) after curl_global_init wrote it, and the byte is not 0 or 1 - so the
    // -fsanitize=undefined bool check Zig inserts in Debug aborts the process. It is
    // reproducible with nothing but globalInit() followed by globalCleanup(), so it is
    // entirely inside libcurl; bisected against mbedTLS 3.6.4 vs 3.6.6 (identical) and
    // against every Crane-side change in the 0.16 migration.
    //
    // The value is truthy, so `if(init_ssl)` takes the branch TRUE would have taken and
    // the library behaves correctly - `zig build test -Doptimize=ReleaseFast`, where the
    // check is absent, passes every one of these tests. The defect is real C UB but it
    // is upstream's, in a content-hash-pinned dependency we cannot patch from here.
    //
    // This disables the sanitizer for libcurl ONLY (`libcurl_sanitize_c`, given to
    // copyCLibrary above). Every Zig module in Crane keeps its full safety checks.
    // Revisit when a curl release fixes it upstream.

    // HTTP/2: nghttp2 built here from its pinned release and linked into
    // libcurl (curl's `nghttp2` option above stays off).
    //
    // This leans on how allyourcodebase/curl (pinned at c59c65cd) builds: it
    // compiles http2.c and cf-h2-proxy.c unconditionally and gates them on
    // USE_NGHTTP2 from a cmake-style config header, whose `#cmakedefine`
    // leaves the macro undefined, not #undef'd, when its option is off - so
    // defining it here turns them on. Whoever bumps curl re-checks that;
    // `fetch`'s test "libcurl speaks HTTP/2 when the build asked for it"
    // fails if HTTP/2 goes missing.
    if (enable_http2) {
        if (buildNghttp2(b, target, optimize, sanitize_c)) |nghttp2| {
            libcurl.root_module.addCMacro("USE_NGHTTP2", "1");
            libcurl.root_module.addCMacro("NGHTTP2_STATICLIB", "1");
            libcurl.root_module.linkLibrary(nghttp2);
        }
    }

    // Use the same pinned decoder as the platform's Compression Streams codec.
    // The dependency's option stays off to avoid its transitive Brotli pin.
    if (brotli) |codec| {
        libcurl.root_module.addCMacro("HAVE_BROTLI", "1");
        libcurl.root_module.linkLibrary(codec.decoder);
    }

    // (Until queue 276 libcurl spoke mbedTLS, and libcurl's own compile then
    // needed the two threading macros below: kit_build.mbedtls_threading_macros
    // carries them to every translation of mbedTLS's headers since.)
    //
    // buildMbedtls compiles the LIBRARY with these two macros (as the
    // allyourcodebase/mbedtls package did, its build.zig:30-33 under its
    // `threading` option, in the 3.6.4 and 3.6.6 packages) but they do not
    // reach anything that includes the installed headers. MBEDTLS_THREADING_C appends a
    // `mbedtls_threading_mutex_t mutex` to mbedtls_entropy_context and
    // mbedtls_ctr_drbg_context, so the two translation units disagree (aarch64
    // macOS, measured on 3.6.4 and again on 3.6.6 - identical):
    //
    //     libmbedtls.a  (macros on)   entropy_ctx 904   ctr_drbg_ctx 416
    //     libcurl       (macros off)  entropy_ctx 832   ctr_drbg_ctx 344
    //
    // curl sizes its context with the short view, mbedtls_entropy_init writes
    // the mutex 72 bytes past the end of it, a neighbour clears mutex.is_valid,
    // and at connect time mbedtls_entropy_func fails the mutex lock and returns
    // WITHOUT POLLING ANY ENTROPY SOURCE. mbedtls_ctr_drbg_seed then reports
    // -0x0034 CTR_DRBG_ENTROPY_SOURCE_FAILED, surfacing as CURLE_SSL_CONNECT_ERROR.
    //
    // Every `.https.` WPT test failed on this: 0 of 192 produced a single
    // subtest result, 157 of them inside the 0.1 worklist. It presented as a
    // 10-second timeout rather than an error because a network-error response
    // carries no headers, so src/browser/navigation.zig:312 defaults the
    // content type to text/html and parses an empty document as a successful
    // page load.

    // The target's C preparation (iOS: the SDK paths) has to reach the
    // DEPENDENCY's modules too, not just ours. zlib and BoringSSL are artifacts
    // of their own (root's, linked into libcurl above), which the preparation's
    // `graph` reaches through libcurl's link objects; pointing only the
    // top-level module at the SDK left them failing on <stdio.h> and
    // <string.h> - 15 errors and 107 respectively, which read like broken
    // dependencies rather than an unresolved SDK.
    if (prepare) |p| p.graph(&libcurl.step);

    if (prepare) |p| p.graph(&mbedtls.step);
    return .{ .libcurl = libcurl, .mbedtls = mbedtls, .tls = tls };
}

/// libcurl's own C sanitizer, in every mode: off (buildStaticLibcurl says
/// why). checkLinkedC holds libcurl to it.
pub const libcurl_sanitize_c: std.zig.SanitizeC = .off;

/// A C library of the calling graph's own, compiled from `recipe` - a static
/// library a dependency's build.zig declares - in `optimize` with `sanitize_c`
/// (null: Zig's default for the mode).
///
/// Zig memoizes a dependency by its arguments, so every graph that asks for
/// curl, mbedTLS or zlib with the same target and mode is given the SAME
/// artifact, and whatever one graph writes onto it is every graph's. None of
/// the three packages declares an option for the C sanitizer (allyourcodebase/
/// mbedtls 3.6.6 declares `threading`, zlib 1.3.2 `pie`, curl none for it), so
/// no honest argument tells two instances apart. The dependency's artifact is
/// therefore a recipe that is only read - never built, never written: the copy
/// takes its root module whole (its C sources and their flags, its macros,
/// include directories, link entries, system libraries and frameworks, and
/// every other setting) with its own mode and sanitizer, a config header of
/// its own (so an edit to it stays this copy's), and the recipe's installed
/// headers, and is a new artifact. The configuration fails here if the
/// recipe is anything but a static C library, or carries a link entry a copy
/// cannot take.
fn copyCLibrary(b: *std.Build, recipe: *std.Build.Step.Compile, optimize: std.builtin.OptimizeMode, sanitize_c: ?std.zig.SanitizeC) *std.Build.Step.Compile {
    const from = recipe.root_module;
    if (recipe.kind != .lib or recipe.linkage != .static or from.root_source_file != null or from.import_table.count() != 0) {
        std.debug.panic("{s} is not a static C library; re-check copyCLibrary", .{recipe.name});
    }
    const gpa = b.allocator;
    const module = gpa.create(std.Build.Module) catch @panic("OOM");
    module.init(b, .{ .existing = from });
    module.owner = b;
    module.optimize = optimize;
    module.sanitize_c = sanitize_c;
    module.cached_graph = .{ .modules = &.{}, .names = &.{} };
    module.import_table = .empty;
    module.c_macros = from.c_macros.clone(gpa) catch @panic("OOM");
    module.include_dirs = from.include_dirs.clone(gpa) catch @panic("OOM");
    module.lib_paths = from.lib_paths.clone(gpa) catch @panic("OOM");
    module.rpaths = from.rpaths.clone(gpa) catch @panic("OOM");
    module.frameworks = from.frameworks.clone(gpa) catch @panic("OOM");
    module.link_objects = from.link_objects.clone(gpa) catch @panic("OOM");
    for (module.include_dirs.items) |*dir| switch (dir.*) {
        .config_header_step => |header| dir.* = .{ .config_header_step = copyConfigHeader(b, header) },
        else => {},
    };
    for (module.link_objects.items) |object| switch (object) {
        .c_source_files, .c_source_file, .assembly_file, .static_path, .other_step, .system_lib => {},
        .win32_resource_file => std.debug.panic("{s} compiles a Win32 resource; re-check copyCLibrary", .{recipe.name}),
    };
    const lib = b.addLibrary(.{ .name = recipe.name, .linkage = .static, .root_module = module, .version = recipe.version });
    lib.installLibraryHeaders(recipe);
    return lib;
}

/// A config header of its own with `original`'s template and values
/// (copyCLibrary).
fn copyConfigHeader(b: *std.Build, original: *std.Build.Step.ConfigHeader) *std.Build.Step.ConfigHeader {
    if (original.include_guard != .none) std.debug.panic("{s} has an include guard; re-check copyConfigHeader", .{original.include_path});
    const copy = std.Build.Step.ConfigHeader.create(b, .{
        .style = original.style,
        .max_bytes = original.input_size_limit,
        .include_path = original.include_path,
    });
    copy.values = original.values.clone(b.allocator) catch @panic("OOM");
    return copy;
}

/// libcurl, the BoringSSL it links, and the mbedTLS WebCrypto, kit/posix's
/// TLS server and the tests' TLS servers link, built by buildStaticLibcurl
/// for one C-library set.
pub const StaticLibcurl = struct {
    libcurl: *std.Build.Step.Compile,
    mbedtls: *std.Build.Step.Compile,
    tls: boringssl_build.Libraries,
};

/// Link the static libcurl into `module` (one module graph's fetch), with
/// the C++ runtime its BoringSSL compiles against (`boringssl_build.linkRuntime`).
pub fn linkStaticLibcurl(
    module: *std.Build.Module,
    target: std.Build.ResolvedTarget,
    static: StaticLibcurl,
    prepare: ?kit_build.PrepareC,
) void {
    const libcurl = static.libcurl;
    // The importing module is prepared for the target's C too (its curl_c
    // translation gets the same from the C-header translation).
    if (prepare) |p| p.module(module);

    // Link the static library to the module
    module.linkLibrary(libcurl);

    // Required macro for static linking
    module.addCMacro("CURL_STATICLIB", "1");
    boringssl_build.linkRuntime(module, static.tls);

    // Platform-specific system libraries required by curl
    const os = target.result.os.tag;
    if (os == .windows) {
        // Windows: Winsock2 and crypto libraries
        module.linkSystemLibrary("ws2_32", .{});
        module.linkSystemLibrary("bcrypt", .{});
        module.linkSystemLibrary("advapi32", .{});
        module.linkSystemLibrary("crypt32", .{});
    } else if (os == .linux) {
        // Linux: pthread for threaded resolver
        module.linkSystemLibrary("pthread", .{});
    }
    // macOS: no additional libraries (BoringSSL reads entropy with
    // getentropy there: crypto/rand/internal.h OPENSSL_RAND_GETENTROPY;
    // CCRandomGenerateBytes is iOS's).
}

/// Whether `library` links an artifact named `name` (Module.linkLibrary's
/// link entry).
fn linksArtifact(library: *std.Build.Step.Compile, name: []const u8) bool {
    for (library.root_module.link_objects.items) |object| switch (object) {
        .other_step => |other| if (std.mem.eql(u8, other.name, name)) return true,
        else => {},
    };
    return false;
}

/// Point `library` at `replacement` wherever it links the artifact named `name`:
/// its link object (what the linker reads) and its include directory (the
/// installed headers its C sources compile against) - the two entries
/// `Module.linkLibrary` appends. The build runner derives step dependencies
/// from these entries (createModuleDependenciesForStep), so the original
/// artifact is then unreachable and never built.
///
/// Panics unless exactly one of each was replaced: a dependency that links the
/// library some other way must fail the build here, not quietly link its own pin.
fn replaceLinkedLibrary(library: *std.Build.Step.Compile, name: []const u8, replacement: *std.Build.Step.Compile) void {
    var links: usize = 0;
    for (library.root_module.link_objects.items) |*object| switch (object.*) {
        .other_step => |other| if (std.mem.eql(u8, other.name, name)) {
            object.* = .{ .other_step = replacement };
            links += 1;
        },
        else => {},
    };
    var includes: usize = 0;
    for (library.root_module.include_dirs.items) |*dir| switch (dir.*) {
        .other_step => |other| if (std.mem.eql(u8, other.name, name)) {
            dir.* = .{ .other_step = replacement };
            includes += 1;
        },
        else => {},
    };
    if (links != 1 or includes != 1) std.debug.panic(
        "{s} links {d} artifact(s) and {d} header tree(s) named '{s}', expected one of each; " ++
            "the dependency changed how it links '{s}' - re-check buildStaticLibcurl",
        .{ library.name, links, includes, name, name },
    );
    // What Module.linkLibrary records too: the build needs the binary.
    _ = replacement.getEmittedBin();
}

/// Leaves `name` undefined in `module`'s config header `include_path` (a
/// ConfigHeader step a dependency made): for a value the dependency's build
/// writes where its upstream leaves it unset. The build fails if the header or
/// the value is not there, so a dependency bump that renames them is seen.
fn undefineConfigHeaderValue(module: *std.Build.Module, include_path: []const u8, name: []const u8) void {
    setConfigHeaderValue(module, include_path, name, .undef);
}

/// Give `name`, a value the recipe's config header already has, `value` in
/// `module`'s own copy of that header (copyCLibrary).
fn setConfigHeaderValue(module: *std.Build.Module, include_path: []const u8, name: []const u8, value: std.Build.Step.ConfigHeader.Value) void {
    for (module.include_dirs.items) |dir| switch (dir) {
        .config_header_step => |header| if (std.mem.eql(u8, header.include_path, include_path)) {
            const slot = header.values.getPtr(name) orelse std.debug.panic("{s} has no {s}", .{ include_path, name });
            slot.* = value;
            return;
        },
        else => {},
    };
    std.debug.panic("no config header {s} in the module", .{include_path});
}

/// nghttp2 - the HTTP/2 library libcurl speaks HTTP/2 through - compiled from
/// Crane's fork at the commit build.zig.zon pins (`nghttp2`: zig-whatwg/nghttp2
/// crane/1.70.0, 1.70.0 plus nghttp2_option_set_send_rfc7540_priorities and the
/// decoder's table-size limit raised at submission),
/// never a system library. Only lib/ is built, as upstream's --enable-lib-only
/// does: lib/CMakeLists.txt's NGHTTP2_SOURCES and definitions; nghttp2ver.h is
/// configured from its .in, as a git tree has no generated one.
fn buildNghttp2(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, sanitize_c: ?std.zig.SanitizeC) ?*std.Build.Step.Compile {
    const upstream = b.lazyDependency("nghttp2", .{}) orelse return null;
    const version_h = b.addConfigHeader(.{
        .style = .{ .cmake = upstream.path("lib/includes/nghttp2/nghttp2ver.h.in") },
        .include_path = "nghttp2/nghttp2ver.h",
    }, .{
        .PACKAGE_VERSION = "1.70.0",
        .PACKAGE_VERSION_NUM = 0x014600,
    });
    const lib = b.addLibrary(.{
        .name = "nghttp2",
        .linkage = .static,
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .sanitize_c = sanitize_c }),
    });
    lib.root_module.addIncludePath(upstream.path("lib/includes"));
    lib.root_module.addConfigHeader(version_h);
    lib.root_module.addCMacro("BUILDING_NGHTTP2", "1");
    lib.root_module.addCMacro("NGHTTP2_STATICLIB", "1");
    // What upstream's configure finds on a POSIX system (there is no
    // config.h: nothing defines HAVE_CONFIG_H).
    lib.root_module.addCMacro("HAVE_ARPA_INET_H", "1");
    lib.root_module.addCMacro("HAVE_NETINET_IN_H", "1");
    lib.root_module.addCMacro("HAVE_CLOCK_GETTIME", "1");
    lib.root_module.addCMacro("HAVE_DECL_CLOCK_MONOTONIC", "1");
    lib.root_module.addCSourceFiles(.{ .root = upstream.path("lib"), .files = &nghttp2_sources });
    lib.installHeadersDirectory(upstream.path("lib/includes/nghttp2"), "nghttp2", .{});
    lib.installConfigHeader(version_h);
    return lib;
}

const nghttp2_sources = [_][]const u8{
    "nghttp2_pq.c",            "nghttp2_map.c",             "nghttp2_queue.c",
    "nghttp2_frame.c",         "nghttp2_buf.c",             "nghttp2_stream.c",
    "nghttp2_outbound_item.c", "nghttp2_session.c",         "nghttp2_submit.c",
    "nghttp2_helper.c",        "nghttp2_alpn.c",            "nghttp2_hd.c",
    "nghttp2_hd_huffman.c",    "nghttp2_hd_huffman_data.c", "nghttp2_version.c",
    "nghttp2_priority_spec.c", "nghttp2_option.c",          "nghttp2_callbacks.c",
    "nghttp2_mem.c",           "nghttp2_http.c",            "nghttp2_rcbuf.c",
    "nghttp2_extpri.c",        "nghttp2_ratelim.c",         "nghttp2_time.c",
    "nghttp2_debug.c",         "sfparse.c",
};

/// mbedTLS, compiled from the upstream release build.zig.zon pins
/// (Mbed-TLS/mbedtls, tag mbedtls-3.6.8 at 82e69999f911; Apache-2.0, which
/// Crane takes of its "Apache-2.0 OR GPL-2.0-or-later"), in `optimize` with
/// `sanitize_c`: the sources of its library/ (`mbedtls_sources`) over its
/// include/, and the two threading macros curl asks for (allyourcodebase/curl's
/// build.zig requests `.threading = !(single_threaded orelse false)`, and Crane
/// never builds single-threaded; see MBEDTLS_THREADING_C in
/// buildStaticLibcurl). Its installed headers are mbedtls/ and psa/, which the
/// kit's @cImports of mbedTLS read (kit_build.zig).
///
/// This is the recipe of the allyourcodebase/mbedtls package, which root
/// pinned until 3.6.6 (its build.zig at 55f2af148634: the same 109 sources,
/// include path and macros; MIT): that package has no release past 3.6.6
/// (ruling tls1-1, 2026-12-04: pin upstream and compile it here). 3.6.6 was
/// the release whose TLS 1.2 client refused a ServerKeyExchange signed with an
/// rsa_pss_rsae_* scheme it had offered (MBEDTLS_ERR_SSL_ILLEGAL_PARAMETER,
/// -0x6600; GitHub #122, Mbed-TLS/mbedtls#10668), fixed upstream by #10672,
/// the 3.6 backport #10674, released in 3.6.7. The list is upstream's
/// library/*.c at the pinned tag (3.6.8 has the same 109 files as 3.6.6);
/// compare it with library/CMakeLists.txt when the pin moves.
///
/// Until queue 276 step 4 library/x509_crt.c was Crane's patched copy, so
/// that mbedTLS's X.509 path building found a server's issuers whatever
/// their order (GitHub #135, ruling net2-1, Mbed-TLS/mbedtls#11121). Since
/// then the network verifies with Chrome's path builder over BoringSSL
/// (trust.zig), and nothing verifies a server's chain with mbedTLS:
/// WebCrypto, kit/posix's TLS server and the tests' TLS servers only parse
/// their own certificates. Upstream's file is compiled again.
fn buildMbedtls(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, sanitize_c: ?std.zig.SanitizeC) ?*std.Build.Step.Compile {
    const upstream = b.lazyDependency("mbedtls", .{}) orelse return null;
    const lib = b.addLibrary(.{
        .name = "mbedtls",
        .linkage = .static,
        .root_module = b.createModule(.{ .target = target, .optimize = optimize, .link_libc = true, .sanitize_c = sanitize_c }),
    });
    lib.root_module.addIncludePath(upstream.path("include"));
    lib.root_module.addCSourceFiles(.{ .root = upstream.path("library"), .files = &mbedtls_sources });
    lib.root_module.addCMacro("MBEDTLS_THREADING_C", "");
    lib.root_module.addCMacro("MBEDTLS_THREADING_PTHREAD", "");
    // explicit_bzero is declared only with __BSD_VISIBLE there (the package's).
    if (target.result.os.tag == .freebsd) lib.root_module.addCMacro("__BSD_VISIBLE", "1");
    lib.installHeadersDirectory(upstream.path("include/mbedtls"), "mbedtls", .{});
    lib.installHeadersDirectory(upstream.path("include/psa"), "psa", .{});
    return lib;
}

/// Upstream's library/*.c at the pinned tag.
const mbedtls_sources = [_][]const u8{
    "aes.c",                         "aesce.c",               "aesni.c",
    "aria.c",                        "asn1parse.c",           "asn1write.c",
    "base64.c",                      "bignum_core.c",         "bignum_mod_raw.c",
    "bignum_mod.c",                  "bignum.c",              "block_cipher.c",
    "camellia.c",                    "ccm.c",                 "chacha20.c",
    "chachapoly.c",                  "cipher_wrap.c",         "cipher.c",
    "cmac.c",                        "constant_time.c",       "ctr_drbg.c",
    "debug.c",                       "des.c",                 "dhm.c",
    "ecdh.c",                        "ecdsa.c",               "ecjpake.c",
    "ecp_curves_new.c",              "ecp_curves.c",          "ecp.c",
    "entropy_poll.c",                "entropy.c",             "error.c",
    "gcm.c",                         "hkdf.c",                "hmac_drbg.c",
    "lmots.c",                       "lms.c",                 "md.c",
    "md5.c",                         "memory_buffer_alloc.c", "mps_reader.c",
    "mps_trace.c",                   "net_sockets.c",         "nist_kw.c",
    "oid.c",                         "padlock.c",             "pem.c",
    "pk_ecc.c",                      "pk_wrap.c",             "pk.c",
    "pkcs12.c",                      "pkcs5.c",               "pkcs7.c",
    "pkparse.c",                     "pkwrite.c",             "platform_util.c",
    "platform.c",                    "poly1305.c",            "psa_crypto_aead.c",
    "psa_crypto_cipher.c",           "psa_crypto_client.c",   "psa_crypto_driver_wrappers_no_static.c",
    "psa_crypto_ecp.c",              "psa_crypto_ffdh.c",     "psa_crypto_hash.c",
    "psa_crypto_mac.c",              "psa_crypto_pake.c",     "psa_crypto_random.c",
    "psa_crypto_rsa.c",              "psa_crypto_se.c",       "psa_crypto_slot_management.c",
    "psa_crypto_storage.c",          "psa_crypto.c",          "psa_its_file.c",
    "psa_util.c",                    "ripemd160.c",           "rsa_alt_helpers.c",
    "rsa.c",                         "sha1.c",                "sha256.c",
    "sha3.c",                        "sha512.c",              "ssl_cache.c",
    "ssl_ciphersuites.c",            "ssl_client.c",          "ssl_cookie.c",
    "ssl_debug_helpers_generated.c", "ssl_msg.c",             "ssl_ticket.c",
    "ssl_tls.c",                     "ssl_tls12_client.c",    "ssl_tls12_server.c",
    "ssl_tls13_client.c",            "ssl_tls13_generic.c",   "ssl_tls13_keys.c",
    "ssl_tls13_server.c",            "threading.c",           "timing.c",
    "version_features.c",            "version.c",             "x509_create.c",
    "x509_crl.c",                    "x509_crt.c",            "x509_csr.c",
    "x509.c",                        "x509write_crt.c",       "x509write_csr.c",
    "x509write.c",
};
