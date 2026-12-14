//! The BUILD SIDE of the V8 adapter (docs/engine-protocol.md, 7b): the build
//! options that are V8's alone are declared here, by the adapter, and
//! nowhere in the root build.zig (the user, 2026-11-12: "I don't want any of
//! the v8 code in build.zig, the valid flags should be in the js engine
//! protocol").
//!
//! The protocol's build file (src/runtime/engine_build_protocol.zig, which
//! the root build.zig imports) lists the adapters' build files by engine
//! name and calls this interface, the same for every adapter (its
//! conformance check holds each declaration to its type):
//!
//!   - `declareOptions(b, target)` declares the adapter's `-D` options and
//!     returns what the command line gave; an option's default may depend on
//!     the target. An adapter that is not the build's engine is never asked,
//!     so its options do not exist in that build: `zig build` itself refuses
//!     a `-D` nothing declared.
//!   - `apply(options, adapter_options)` puts the values in the adapter's own
//!     options module - `@import("adapter_options")`, which only the engine
//!     adapter's module imports - never in the `build_options` every module
//!     shares, which carries no engine value since batch E5 of
//!     tmp/plans/build-protocol-design.md.
//!   - `isDefaultFor(target)`: whether V8 is the engine of a build for
//!     `target` when -Dengine does not say.
//!   - `resolve(b, target, options)`: which V8 this build links - the
//!     archives, and what an archive keeps beside itself for its consumers -
//!     or the reason it cannot link one: an answer, never an exit, so a build
//!     that cannot link V8 still configures and each step that needs the
//!     engine fails with the reason.
//!   - `link(b, module, resolved, request)`: V8 into one artifact's own root
//!     module - v8_wrapper.cpp with its flags and include paths, then the
//!     archives, their C++ runtime and system libraries. The request is in
//!     the build's words (engine_build.LinkRequest); what each field means
//!     for V8 is decided here.
//!   - `facts`: what the neutral build asks about the adapter - the words
//!     that name it, its Zig module (root file, name, and what it imports,
//!     in order), its build side's own tests.
//!
//! A build file is run by `zig build`'s configure step, not compiled into
//! Crane: it imports std and other build files alone.

const std = @import("std");
const engine_build = @import("../../engine_build_protocol.zig");
/// Which archives -Dv8, -Dv8-build and the target select.
const archives = @import("build/archives.zig");
/// The snapshot generator's fixed mode (`addStartupData`).
const snapshot_generator_mode = @import("build/snapshot_generator_mode.zig");
/// Which generator writes the blob built into the products (`addStartupData`).
const product_startup = @import("build/product_startup.zig");
const configure_absence = @import("../../../../tools/configure_absence.zig");

/// What the command line gave the adapter's options.
pub const Options = struct {
    /// `-Dv8-build`: which build of the V8 to link (archives.Build).
    build: archives.Build,
    /// `-Dv8`: which V8 to link (archives.Version).
    version: archives.Version,
    /// `-Dv8-dir`: override the default V8 archive root directory (`jsengines/v8/15.7.112.43-icu`),
    /// accepting either an absolute path or a path relative to the caller's working directory.
    dir: ?[]const u8,
    /// `-Dv8-link`: whether to link V8 statically (`static`, default) or dynamically (`dynamic`).
    link_mode: archives.LinkMode,
    /// `-Djitless`: V8 without its JIT compilers.
    jitless: bool,
    /// `-Dv8-compilation-cache`: start V8 WITH its compilation cache.
    compilation_cache: bool,
    /// `-Dv8-extra-flags`: V8 flags appended to the set V8 starts with.
    extra_flags: []const u8,
    /// `-Dv8-young-generation-mb`: megabytes of the WHOLE young generation of
    /// each isolate; 0 is V8's own sizing; null, not given, is the adapter's
    /// default (young_generation.zig `default_mb`, which says what the value
    /// means and how it is applied).
    young_generation_mb: ?u32,
    /// `-Dv8-navigation-collection-mb`: how many megabytes V8's heap must
    /// hold for the collection after a main frame's navigation; 0 is never;
    /// null, not given, is the adapter's default (navigation_collection.zig,
    /// which says what it is and why).
    navigation_collection_mb: ?u32,
    /// `-Dv8-wrapper-trace-check`: compile in the node wrapper walk's oracle
    /// (node_wrappers.zig `checkWalk`, the wrapper redesign's P5): in every
    /// major collection's weak processing the trees every kept node wrapper
    /// keeps are walked unpruned, each wrapper they hold must have been kept
    /// and each kept wrapper's node reached by the walk. A diagnosis build's
    /// option: it costs a walk of every live tree per collection. Not given:
    /// off.
    wrapper_trace_check: bool,
    /// `-Dv8-memory-pool-timeout-s`: how many seconds V8's page pool keeps a
    /// page a collection freed before the operating system gets it back; 0
    /// is no pool; null, not given, is the adapter's default - V8's own pool
    /// and no flag (memory_pool.zig, which has the values and what each
    /// measured).
    memory_pool_timeout_s: ?u32,
    /// `-Dsnapshot-generator-optimize`: the snapshot generator's mode, for a
    /// diagnosis; null, not given, is its fixed mode
    /// (build/snapshot_generator_mode.zig, `addStartupData`).
    snapshot_generator_optimize: ?std.builtin.OptimizeMode,
    /// The identity of the V8 build this build links (`engineBuildId`): the
    /// snapshot generator writes it into every blob's stamp and the loader
    /// of every program refuses a blob with another (snapshot_loader.zig).
    build_id: []const u8 = "",
};

/// Declare the V8 adapter's build options. `target`: what the build is for -
/// -Djitless defaults from it.
pub fn declareOptions(b: *std.Build, target: std.Build.ResolvedTarget) Options {
    var options: Options = .{
        // Where this target's V8 archives live.
        //
        // -Dv8-build picks between builds of the same V8: `static` (the default)
        // and `official`, the build with Chrome's official ThinLTO and PGO - which
        // 15.7 does not have (out/official was 13.1.203's and is retired until
        // roadmap item v8-pgo), so `resolve` answers that it is unavailable.
        // build/archives.zig holds the paths and pins them. An iOS target has
        // none: iOS is JavaScriptCore's (the user, 2026-11-10, ruling R4 - no V8
        // for iOS in any form), and the user paused every iOS build until the
        // JavaScriptCore adapter exists (15:55 ET: "skip ios builds and tests for
        // now until we get js core implemented"). So an aarch64-ios build with
        // -Dengine=v8 has no V8 to link, and `resolve` says so; nothing else
        // changes for a host build, and no gate builds for iOS.
        .build = b.option(
            archives.Build,
            "v8-build",
            "Which build of the V8 to link: static (default: the release build, <the V8's directory>/out/static) or official (ThinLTO + PGO as Chrome's official build; V8 15.7 has none yet - roadmap item v8-pgo)",
        ) orelse archives.Build.default,
        // -Dv8: the V8 version (build/archives.zig Version). One value: 15.7
        // is 15.7.112.43, Chrome 157's (the user, 2026-11-10;
        // tmp/plans/v8-update-plan.md), built with ICU (the user,
        // 2026-11-22), from jsengines/v8/15.7.112.43-icu/. 13.1,
        // which the adapter no longer compiles against, is not a value any more
        // (the integrator's ruling Q5 on the build migration: dead pieces are
        // deleted): `zig build` itself refuses -Dv8=13.1 as it refuses any
        // value an option does not list.
        .version = b.option(archives.Version, "v8", "The V8 to link: 15.7 (15.7.112.43, Chrome 157's, with ICU - jsengines/v8/15.7.112.43-icu, scripts/build-v8-15.7.sh)") orelse archives.Version.default,
        // -Dv8-dir: override the default jsengines/v8/15.7.112.43-icu root so CI,
        // release builds, and downstream Zig packages can point directly at an
        // extracted V8 archive tarball anywhere on disk (absolute or CWD-relative).
        .dir = b.option(
            []const u8,
            "v8-dir",
            "Path to extracted V8 archive directory (default: jsengines/v8/15.7.112.43-icu)",
        ),
        // -Dv8-link: static monolith (default) or dynamic component shared libraries
        // (scripts/build-v8-15.7.sh --dynamic, under <v8-dir>/out/dynamic/).
        .link_mode = b.option(
            archives.LinkMode,
            "v8-link",
            "How to link V8: static (default, <v8-dir>/out/static/obj/) or dynamic (shared libraries under <v8-dir>/out/dynamic/)",
        ) orelse archives.LinkMode.default,
        // Phase 8 (mobile): iOS forbids JIT outright - no W^X exception for third-party
        // apps - so V8 must run in its interpreter-only mode there or the process is
        // killed on first code generation. Defaults ON for iOS targets and OFF everywhere
        // else, because --jitless costs a large amount of JS throughput and nothing but
        // the platform restriction justifies paying it.
        .jitless = b.option(
            bool,
            "jitless",
            "Run V8 without JIT (required on iOS; large JS slowdown elsewhere)",
        ) orelse (target.result.os.tag == .ios),
        // Crane starts V8 WITHOUT its compilation cache (the user's ruling, 2026-11-11 16:12 UTC; lane v8up b4).
        // V8 15.7's eval cache serves `new Function(...)` and eval by source text alone (EvalCacheKey: source, outer
        // function, language mode, position - no host-defined options; compiler.cc LookupEval) and stores a compile
        // on its FIRST sighting (13.1: on its second, behind a dummy entry), so a Function built from the same text
        // by a second script imports with the FIRST script's base URL and nonce. WPT
        // html/semantics/scripting-1/the-script-element/module/dynamic-import/code-cache-base-url.html ("beta -
        // Function", "gamma - Function") and code-cache-nonce.html ("Second" and "Third dynamic import should use
        // nonce=...") fail that way in Chrome 157 and pass in Firefox 160 and Safari 27.2 (wpt.fyi stable runs of
        // 2026-11-11): golden rule 2, the majority and the spec. V8 15.7's public API has nothing narrower than the
        // flag (ScriptCompiler::CompileOptions has no cache bypass; Isolate::ClearCachesForTesting is test-only;
        // compilation-cache.h IsEnabledScriptAndEval reads v8_flags.compilation_cache), and the flag turns off the
        // script cache too. Measured before the ruling, flag against no flag at 7ebd08c5001: all 9 subtests of the
        // two files pass x3; the perf suite x5 on chat.local: time 0.9998, memory 0.9987; WPT dom/nodes + html/dom,
        // 522 files x3 on server1: summed per-file time 0.997. Its cost is confined to the adapter's own internal
        // compiles: a page's scripts each carry their own host-defined options, so V8's script cache never hit across
        // them in Crane, but a script the adapter itself compiles more than once is now a real compile every time -
        // which is why the adapter may evaluate a script of its own only where the adapter's script-compiles check,
        // tests/infra/v8up_adapter_script_compiles_test.zig, lists it (lane v8up b8, 2026-11-13: the per-call
        // compile behind ReadableStream's values() cost 21% of that row before it was removed).
        // -Dv8-compilation-cache turns the cache back on, for measurement only (tmp/plans/feature-queue.md says
        // when to re-measure).
        .compilation_cache = b.option(
            bool,
            "v8-compilation-cache",
            "Start V8 WITH its compilation cache (a measurement switch; default off: the cache answers Function() with another script's base URL and nonce)",
        ) orelse false,
        // -Dv8-extra-flags="<flags>": V8 flags a MEASUREMENT build starts V8 with, after the product's (lane v8up
        // b5: the collector's cadence and the young generation's size cannot be read or changed any other way -
        // V8 freezes its flags when it starts). Empty by default, pinned by tests/v8/v8_flags_test.zig; never an
        // environment variable. Chromium's route is the --js-flags switch (gin/v8_initializer.cc).
        .extra_flags = b.option(
            []const u8,
            "v8-extra-flags",
            "V8 flags appended to the set V8 starts with (a measurement route; default none), e.g. \"--trace-gc --max-semi-space-size=8\"",
        ) orelse "",
        .young_generation_mb = b.option(
            u32,
            "v8-young-generation-mb",
            "V8: the most memory each isolate's young generation takes at rest, in MB of the WHOLE young generation: 24 = 8 MB semispaces (the default: src/runtime/engines/v8/young_generation.zig default_mb), 48 = 16 MB, 96 = 32 MB, 0 = V8's own sizing (32 MB semispaces, Chrome's on desktop: for a desktop build)",
        ),
        .navigation_collection_mb = b.option(
            u32,
            "v8-navigation-collection-mb",
            "V8: after a main frame's navigation, collect the page that was left when V8's heap holds at least this many MB (default: 16 with a limited young generation, never with V8's own sizing, -Dv8-young-generation-mb=0); 0 = never",
        ),
        .wrapper_trace_check = b.option(
            bool,
            "v8-wrapper-trace-check",
            "V8: check the node wrapper walk in every major collection (the wrapper redesign's oracle; logs wrapper-trace-check errors, costs a walk of every live tree per collection)",
        ) orelse false,
        .memory_pool_timeout_s = b.option(
            u32,
            "v8-memory-pool-timeout-s",
            "V8: how many seconds its page pool keeps a page a collection freed before the operating system gets it back (default: not given = V8's own pool, 8 s, as Chrome ships - src/runtime/engines/v8/memory_pool.zig default_timeout_s); 0 = no pool: memory back at once, for a host of many short-lived pages",
        ),
        .snapshot_generator_optimize = b.option(
            std.builtin.OptimizeMode,
            "snapshot-generator-optimize",
            "Optimize mode of the V8 snapshot generator (default: Debug, whatever -Doptimize says)",
        ),
    };
    options.build_id = engineBuildId(b, target, options);
    return options;
}

/// The identity of the V8 build `options` select for `target`: the first 16
/// bytes, in hex, of the SHA-256 of the archive set's SHA256SUMS - the file
/// scripts/build-v8-15.7.sh writes over every archive, header and flag file
/// it installs (a static install's at its root, a dynamic one's in
/// out/dynamic/) - read at configure time as a tracked input. Two V8 builds
/// of one version (a static monolith and a component build; a build against
/// the host's glibc and one against Chromium's sysroot) have different sums
/// and so different identities. V8 itself only compares its version string
/// (src/snapshot/snapshot.cc SnapshotImpl::CheckVersion) and then CHECK-fails
/// deep in deserialization when the builds differ - "Check failed:
/// table->address(index) == table->address(encoded_index)" in
/// StartupDeserializer::DeserializeAndCheckExternalReferenceTable, chat.local
/// 2026-11-27, a component build's blob beside a static build. An archive
/// set without sums has the identity "unidentified" (its blobs are then held
/// only to the reference count, as before).
fn engineBuildId(b: *std.Build, target: std.Build.ResolvedTarget, options: Options) []const u8 {
    const selected = archives.selectResolved(b.allocator, .{
        .version = options.version,
        .build = options.build,
        .link_mode = options.link_mode,
        .custom_dir = options.dir,
        .os = target.result.os.tag,
    }) catch return "unidentified";
    const sums = switch (options.link_mode) {
        .dynamic => b.fmt("{s}/SHA256SUMS", .{selected.dir}),
        // out/static -> the install's root.
        .static => b.fmt("{s}/SHA256SUMS", .{std.fs.path.dirnamePosix(std.fs.path.dirnamePosix(selected.dir) orelse ".") orelse "."}),
    };
    const dir_handle = if (selected.cwd_relative) std.Io.Dir.cwd() else b.root.root_dir.handle;
    const text = dir_handle.readFileAlloc(b.graph.io, sums, b.allocator, .limited(16 << 20)) catch |err| {
        if (err == error.FileNotFound) dependOnAbsence(b, sums, selected.cwd_relative) else b.graph.poisonCache();
        return "unidentified";
    };
    b.dependOnFileContents(archiveLazyPath(b, sums, selected.cwd_relative));
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(text, &digest, .{});
    return b.fmt("{x}", .{digest[0..16]});
}

/// Put `options` in the adapter's own options module. The last three - the
/// values snapshot_loader.zig starts V8 with - travelled in the shared
/// `build_options` until batch E5 of tmp/plans/build-protocol-design.md,
/// under the names they keep here; the three engine facts written beside
/// them there (`engine_name`, `has_snapshot_support`,
/// `has_isolate_per_thread`) had no reader - code asks `engine.name` and
/// `engine.capabilities` - and went with that batch.
pub fn apply(options: Options, adapter_options: *std.Build.Step.Options) void {
    adapter_options.addOption(?u32, "young_generation_mb", options.young_generation_mb);
    adapter_options.addOption(?u32, "navigation_collection_mb", options.navigation_collection_mb);
    adapter_options.addOption(bool, "wrapper_trace_check", options.wrapper_trace_check);
    adapter_options.addOption(?u32, "memory_pool_timeout_s", options.memory_pool_timeout_s);
    adapter_options.addOption(bool, "jitless", options.jitless);
    adapter_options.addOption(bool, "v8_compilation_cache", options.compilation_cache);
    adapter_options.addOption([]const u8, "v8_extra_flags", std.mem.trim(u8, options.extra_flags, " "));
    // The V8 build's identity, which every snapshot stamp carries
    // (snapshot_loader.zig): the generator and every program that restores
    // a snapshot read the same value.
    adapter_options.addOption([]const u8, "engine_build_id", options.build_id);
}

/// V8 is the engine of every build but an iOS one: iOS is JavaScriptCore's
/// (the user, 2026-11-10, ruling R4: no V8 for iOS in any form).
pub fn isDefaultFor(target: std.Target) bool {
    return target.os.tag != .ios;
}

/// What this build links: the archives -Dv8, -Dv8-build and the target's OS
/// select (build/archives.zig) and what `resolve` reads from beside them at
/// configure time - the archive is built against Chromium's libc++ and with
/// ICU, and keeps that libc++'s consumer flags, ICU's consumer defines and
/// the system libraries its own link names in three files. Resolved once,
/// so every artifact links the same V8.
pub const Resolved = struct {
    archives: archives.ResolvedArchives,
    /// libcxx/flags.txt's -D defines and -nostdinc++ (its directories are
    /// added by `addSourceTo`, relative and as -I).
    libcxx_flags: []const []const u8,
    /// icu/flags.txt's -D defines: what ICU's headers must see in
    /// v8_wrapper.cpp, which calls ICU's C API (its directory is added by
    /// `addSourceTo`).
    icu_flags: []const []const u8,
    /// system-libs.txt's `-framework X` entries.
    frameworks: []const []const u8,
    /// system-libs.txt's `-lX` entries.
    system_libs: []const []const u8,
};

/// Which V8 this build links, or why it can link none: the archives the
/// options and the target's OS select, and the facts the archive keeps
/// beside itself (scripts/build-v8-15.7.sh writes them from GN's own compile
/// and d8's own link). A host without the archive gets the reason and how
/// to get it as this build's answer.
///
/// The three files are read at configure time, so the configuration depends
/// on them: each is a TRACKED input of the configure
/// (`b.dependOnFileContents`, std/Build.zig - Zig re-runs the configure
/// when its contents change), not a reason to poison the configuration
/// cache, which would make every `zig build` configure afresh (batch E5 of
/// tmp/plans/build-protocol-design.md; design 1.6). A missing file cannot
/// be a contents dependency, but its absence is tracked too: as the listing
/// of its nearest existing directory, which the archive's arrival changes
/// (lane cfg1). Only a file that is there and cannot be read still poisons.
pub fn resolve(b: *std.Build, target: std.Build.ResolvedTarget, options: Options) engine_build.Resolution(Resolved) {
    const selected = archives.selectResolved(b.allocator, .{
        .version = options.version,
        .build = options.build,
        .link_mode = options.link_mode,
        .custom_dir = options.dir,
        .os = target.result.os.tag,
    }) catch |err| return .{
        .unavailable = switch (err) {
            error.NoOfficialBuild => "-Dv8=15.7 has no official build: out/official is retired until roadmap item v8-pgo (the user, 2026-11-10); drop -Dv8-build",
            error.NoV8ForIos => "an iOS target builds nothing yet: iOS uses JavaScriptCore, never V8 (the user, 2026-11-10), and iOS builds wait for the JavaScriptCore adapter (src/runtime/engines/jsc/)",
            error.OutOfMemory => @panic("OOM"),
        },
    };
    const chromium = selected.chromium;
    const flags_text = readTracked(b, chromium.libcxx_flags, selected.cwd_relative) catch |err| return .{ .unavailable = noArchive(b, chromium.libcxx_flags, err) };
    const libs_text = readTracked(b, chromium.system_libs, selected.cwd_relative) catch |err| return .{ .unavailable = noArchive(b, chromium.system_libs, err) };
    const icu_text = readTracked(b, selected.icu.flags, selected.cwd_relative) catch |err| return .{ .unavailable = noArchive(b, selected.icu.flags, err) };
    var flags: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.tokenizeScalar(u8, flags_text, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "-D") or std.mem.eql(u8, line, "-nostdinc++")) flags.append(b.allocator, line) catch @panic("OOM");
    }
    var icu_flags: std.ArrayList([]const u8) = .empty;
    lines = std.mem.tokenizeScalar(u8, icu_text, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "-D")) icu_flags.append(b.allocator, line) catch @panic("OOM");
    }
    var frameworks: std.ArrayList([]const u8) = .empty;
    var system_libs: std.ArrayList([]const u8) = .empty;
    lines = std.mem.tokenizeScalar(u8, libs_text, '\n');
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "-framework ")) {
            frameworks.append(b.allocator, std.mem.trim(u8, line["-framework ".len..], " ")) catch @panic("OOM");
        } else if (std.mem.startsWith(u8, line, "-l")) {
            system_libs.append(b.allocator, line[2..]) catch @panic("OOM");
        }
    }
    return .{ .ready = .{ .archives = selected, .libcxx_flags = flags.items, .icu_flags = icu_flags.items, .frameworks = frameworks.items, .system_libs = system_libs.items } };
}

fn archiveLazyPath(b: *std.Build, path: []const u8, cwd_relative: bool) std.Build.LazyPath {
    return if (cwd_relative) .{ .cwd_relative = path } else b.path(path);
}

/// `path` read at configure time as a tracked input of the configuration
/// (`resolve` says why). When `cwd_relative` is true (`-Dv8-dir`), `path` is
/// resolved against the process working directory (supporting both absolute
/// and CWD-relative overrides); otherwise it is relative to Crane's package
/// root (`b.root.root_dir`). A missing file is tracked through
/// `dependOnAbsence`; a file that is there and cannot be read is the one
/// answer nothing can track - Zig's cache would fail on it too - so that
/// alone poisons the configuration cache.
fn readTracked(b: *std.Build, path: []const u8, cwd_relative: bool) ![]u8 {
    const dir_handle = if (cwd_relative) std.Io.Dir.cwd() else b.root.root_dir.handle;
    const text = dir_handle.readFileAlloc(b.graph.io, path, b.allocator, .limited(1 << 16)) catch |err| {
        if (err == error.FileNotFound) dependOnAbsence(b, path, cwd_relative) else b.graph.poisonCache();
        return err;
    };
    b.dependOnFileContents(archiveLazyPath(b, path, cwd_relative));
    return text;
}

/// The configure found nothing at `path`: what the path's arrival changes
/// is the configuration's input (tools/configure_absence.zig `watches`) -
/// the listing of its nearest existing directory, names and kinds
/// (`dependOnDirectoryContents`); and where the way to it passes a symbolic
/// link whose target is missing, the link's directory by its metadata and
/// the directory on the target's way. A pool mirror's jsengines/v8 is such a
/// link, to the host's own jsengines/v8: on a host that had no archive yet
/// the listing of jsengines/ - the link, unchanged - was the only input, and
/// the archive's arrival left the configuration cached (GitHub #79).
fn dependOnAbsence(b: *std.Build, path: []const u8, cwd_relative: bool) void {
    const dir_handle = if (cwd_relative) std.Io.Dir.cwd() else b.root.root_dir.handle;
    var watches: std.ArrayList(configure_absence.Watch) = .empty;
    configure_absence.watches(b.allocator, b.graph.io, dir_handle, path, &watches) catch @panic("OOM");
    for (watches.items) |w| {
        const lazy: std.Build.LazyPath = if (std.fs.path.isAbsolute(w.dir)) .{ .cwd_relative = w.dir } else archiveLazyPath(b, w.dir, cwd_relative);
        switch (w.kind) {
            .contents => b.dependOnDirectoryContents(lazy),
            .metadata => b.dependOnDirectoryMetadata(lazy),
        }
    }
}

/// Why a host that lacks `path`, a file the archive keeps beside itself, can
/// link no V8, and how to get the archive.
fn noArchive(b: *std.Build, path: []const u8, err: anyerror) []const u8 {
    return b.fmt("-Dv8=15.7 needs {s} ({s}) on this host: pass -Dv8-dir=<path> to an extracted V8 archive, build with scripts/build-v8-15.7.sh (or --dynamic for -Dv8-link=dynamic), or copy jsengines/v8/15.7.112.43-icu from a host of the same OS and check it with its SHA256SUMS", .{ path, @errorName(err) });
}

/// The adapter's V8-facing C++, relative to the build root.
const wrapper_source = "src/runtime/engines/v8/v8_wrapper.cpp";

/// The flags every compile of v8_wrapper.cpp passes: C++20 without exceptions
/// or RTTI, and the defines V8's public headers must see to agree with the
/// archive the artifact links - the V8 ones (pointer compression, the
/// sandbox) and the cppgc ones, which are the archive's ABI, not a choice: the
/// headers inline `cppgc::Member`'s pointer compression, the write barrier's
/// fast path and the cage constants, so they must see what the library was
/// built with or a Member reads back another address than it was given
/// (tests/v8/cpp_heap_test.zig checks the result).
///
/// The archive says all of them itself, so none is kept by hand: its
/// include/ holds the build's v8-gn.h, which v8config.h includes under
/// -DV8_GN_HEADER (V8 BUILD.gn v8_generate_external_defines_header), and its
/// libcxx/flags.txt the defines GN compiles every consumer of its libc++ with
/// (`Resolved.libcxx_flags`, read by `resolve`), and its icu/flags.txt the
/// defines GN compiles ICU's consumers with (`Resolved.icu_flags`): the
/// wrapper includes ICU's unicode/uloc.h to set ICU's default locale.
/// (13.1.203's archive said none of it, and its seven defines were listed
/// here by hand until the value -Dv8=13.1 was deleted.)
///
/// `extra`: flags of the artifact's own.
fn wrapperFlags(b: *std.Build, resolved: *const Resolved, extra: []const []const u8) []const []const u8 {
    const from_archive = [_][]const u8{ "-std=c++20", "-fno-exceptions", "-fno-rtti", "-DV8_GN_HEADER" };
    return std.mem.concat(b.allocator, []const u8, &.{ &from_archive, resolved.libcxx_flags, resolved.icu_flags, extra }) catch @panic("OOM");
}

/// Link V8 into `module`, one artifact's own root module (the protocol's
/// `Engine.link` says why it must be the artifact's alone): the C++ wrapper,
/// and - unless the request is for a compile-only check - V8's archives.
///
/// What the build's words mean for V8:
///   - `request.thread_sanitized`: the wrapper is compiled apart, as a static
///     library of its own, uninstrumented (`addSource`) - so its source is
///     then not among the module's own, and nothing may take "this module
///     compiles v8_wrapper.cpp" for "this artifact links V8" (the protocol's
///     `Engine.isLinkedInto` is the build's record of the call). What
///     ThreadSanitizer then sees of V8 (moved from the root build.zig's
///     tsan_suppressions_path, batch E5): V8 15.7's v8::base::Mutex is an
///     absl::Mutex (src/base/platform/mutex.h), which synchronizes with
///     futexes and atomics in uninstrumented code, so ThreadSanitizer sees
///     none of V8's own locking - only V8's calls into the runtime's
///     interceptors (memcpy, operator new/delete, free) - and reports
///     V8-internal handoffs as races (the first -Dsanitize-thread run on
///     15.7, server1, lane v8up b3e: 336 reports in the snapshot generator,
///     all in V8's DefaultWorkerThreadsTaskRunner and heap). 13.1's
///     base::Mutex was a pthread mutex, which TSAN intercepts. Those reports
///     are suppressed by V8's own frames (tools/test_launcher/
///     tsan_suppressions.txt, section 2), never by dropping the interceptors'
///     accesses (`ignore_interceptors_accesses`, b3e's first answer);
///   - `request.handle_accounting`: the wrapper counts live Global<T> handles
///     (-DCRANE_TRACK_GLOBALS=1). It runs on every handle creation, so only
///     the binary that reports the count pays for it, never a browser;
///   - `request.link` false: the wrapper is compiled and nothing is linked -
///     no V8 archive, no system library is read;
///   - `request.one_of_many` (the test executables): the wrapper is compiled
///     apart too, as the same static library for every one of them - one
///     compile and one cache entry, where its source compiled into each root
///     module was compiled once per executable (GitHub #445, `addSource`).
pub fn link(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved, request: engine_build.LinkRequest) void {
    const extra: []const []const u8 = if (request.handle_accounting) &.{"-DCRANE_TRACK_GLOBALS=1"} else &.{};
    const apart: Apart = if (request.thread_sanitized) .thread_sanitized else if (request.one_of_many) .shared else .no;
    addSource(b, module, resolved, apart, extra);
    if (request.link) addLinkInputs(b, module, resolved);
}

/// Where the wrapper's source is compiled (`addSource`).
const Apart = enum {
    /// Into the artifact's root module: one artifact's own compile.
    no,
    /// Into a static library of its own that every artifact of the link
    /// shares (`request.one_of_many`), compiled exactly as into the root
    /// module - the module's target, mode and C sanitizer.
    shared,
    /// Into a static library, uninstrumented (`request.thread_sanitized`).
    thread_sanitized,
};

/// The V8 wrapper's source and headers on `module`: v8_wrapper.cpp with
/// wrapperFlags, then the include directories. The three directories of
/// Chromium's libc++, which the archive is built against, come first, as -I
/// (addIncludePath): Zig puts its own -isystem directories (clang's builtins,
/// the C library's) before any a module adds, so as -isystem they would follow
/// the C library's and <cstdio> would find its <stdio.h> instead of libc++'s
/// (scripts/build-v8-15.7.sh, step_smoke). Then V8's include/, then ICU's
/// headers (icu/include, for unicode/uloc.h). Zig's own libc++ is not
/// linked: the binary holds Chromium's, alone.
///
/// `apart` (a thread-sanitized artifact): Zig links
/// its ThreadSanitizer runtime with its own libc++ (std::__1) into every
/// compilation that has an instrumented module, and puts that libc++'s -D
/// macros and -isystem directories on every C++ file the compilation builds -
/// against Chromium's libc++ headers v8_wrapper.cpp is compiled with
/// ("_LIBCPP_ABI_NAMESPACE macro redefined"; errno and FP_NAN undeclared).
/// So the wrapper is its own compilation: a static library with no
/// instrumented module and no Zig libc++ - built exactly as without the
/// sanitizer, Chromium's libc++ alone (std::__Cr) - linked into the
/// artifact, where the two libc++ coexist by inline namespace. V8's archive
/// and Chromium's libc++ are uninstrumented too. Chromium's own TSAN builds
/// instrument everything, libc++ and V8 included (build/config/sanitizers/
/// BUILD.gn, use_custom_libcxx with is_tsan), because they look for races in
/// V8 and Blink; verify mode looks for races in Crane's Zig code, which stays
/// instrumented (the root build.zig's instrumentForThreadSanitizer). What
/// this gives up: races inside v8_wrapper.cpp itself, which 13.1's build
/// instrumented, and its UBSan checks in the sanitizer build (sanitize_c off
/// for the library: the UBSan runtime would be a second one beside the
/// artifact's). On Linux the runtime and Chromium's libc++abi both define
/// the __cxa_guard functions: CRANE_V8_WRAPPER_APART_FOR_TSAN gives
/// v8_wrapper.cpp weak ones that keep libc++abi's from being linked, so the
/// runtime's win (see there).
///
/// `.shared` (the test executables, GitHub #445): Zig compiles a C source of
/// an artifact's root module for that artifact alone - a cold `zig build
/// test` compiled v8_wrapper.cpp 26 times, from byte-identical command lines,
/// into 26 cache entries (server2, 0.57 GB and 25 needless compiles). As a
/// static library of identical configuration in every executable it is one
/// compile, which the others find in the cache. The library is compiled as
/// the root module would compile it: the same target and mode, and the
/// module's C sanitizer (in Debug, -fsanitize=undefined), whose runtime the
/// executable links once - so the library bundles none. Nothing else changes:
/// the executable references the wrapper's symbols, so the linker takes the
/// one object whole, as before.
fn addSource(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved, apart: Apart, extra: []const []const u8) void {
    if (apart == .no) return addSourceTo(b, module, resolved, extra);
    const sanitized = apart == .thread_sanitized;
    const wrapper = b.addLibrary(.{
        .name = "v8_wrapper",
        .linkage = .static,
        .root_module = b.createModule(.{
            .target = module.resolved_target,
            .optimize = module.optimize orelse .Debug,
            .link_libc = true,
            .sanitize_c = if (sanitized) .off else module.sanitize_c,
        }),
    });
    if (!sanitized) wrapper.bundle_ubsan_rt = false;
    const flags = if (sanitized) std.mem.concat(b.allocator, []const u8, &.{ extra, &.{"-DCRANE_V8_WRAPPER_APART_FOR_TSAN=1"} }) catch @panic("OOM") else extra;
    addSourceTo(b, wrapper.root_module, resolved, flags);
    module.linkLibrary(wrapper);
    module.link_libc = true;
}

/// `addSource`'s compile of v8_wrapper.cpp into `module`.
fn addSourceTo(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved, extra: []const []const u8) void {
    const cwd_rel = resolved.archives.cwd_relative;
    module.addCSourceFile(.{
        .file = b.path(wrapper_source),
        .flags = wrapperFlags(b, resolved, extra),
    });
    for (resolved.archives.chromium.libcxx_include) |dir| module.addIncludePath(archiveLazyPath(b, dir, cwd_rel));
    module.addIncludePath(archiveLazyPath(b, resolved.archives.include, cwd_rel));
    module.addIncludePath(archiveLazyPath(b, resolved.archives.icu.include, cwd_rel));
    module.link_libc = true;
}

/// V8's link inputs on `module`, and the C++ runtime and system libraries they
/// need:
///   - `static` (default): `libv8_monolith.a`, `libv8_libplatform_fat.a`,
///     `libv8_libbase_fat.a`, Chromium's `libc++_chromium.a`, and Temporal's
///     `librust_v8.a`.
///   - `dynamic`: shared libraries under `<v8-dir>/out/dynamic/` (`libv8`,
///     `libv8_libplatform`, `libv8_libbase`, Chromium's `libc++`, `libicuuc`,
///     `libicui18n`) linked by explicit path (so Chromium's libc++ and ICU are
///     selected over any system copies), plus library search path and RPATH so
///     linked binaries locate both direct and transitive `.dylib`/`.so` files.
fn addLinkInputs(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved) void {
    const cwd_rel = resolved.archives.cwd_relative;
    switch (resolved.archives.link_inputs) {
        .static => |s| {
            module.addObjectFile(archiveLazyPath(b, s.monolith, cwd_rel));
            module.addObjectFile(archiveLazyPath(b, s.libplatform, cwd_rel));
            module.addObjectFile(archiveLazyPath(b, s.libbase, cwd_rel));
            module.addObjectFile(archiveLazyPath(b, s.libcxx, cwd_rel));
            module.addObjectFile(archiveLazyPath(b, s.rust, cwd_rel));
        },
        .dynamic => |d| {
            const dir_path = archiveLazyPath(b, resolved.archives.dir, cwd_rel);
            module.addLibraryPath(dir_path);
            module.addRPath(dir_path);
            for (d.all()) |lib_path| {
                module.addObjectFile(archiveLazyPath(b, lib_path, cwd_rel));
            }
        },
    }
    for (resolved.frameworks) |framework| module.linkFramework(framework, .{});
    for (resolved.system_libs) |library| module.linkSystemLibrary(library, .{});
}

/// The C++ standard library a product that links V8 holds (the protocol's
/// `CxxLibrary`): Chromium's libc++ (std::__Cr), which the archive is built
/// against and brings - libcxx/flags.txt's defines and -nostdinc++, its three
/// include directories, and `libc++_chromium.a` (static) or Chromium's shared
/// libc++ (dynamic). v8_wrapper.cpp compiles with exactly these
/// (`wrapperFlags`, `addSourceTo`); any other C++ the product compiles does
/// too - kit/curl's BoringSSL, as Chromium compiles BoringSSL against this
/// libc++ in Chrome (build/config/c++/BUILD.gn, use_custom_libcxx). With it
/// the system libraries the archive's link names (system-libs.txt,
/// `Resolved.system_libs`): on Linux `gcc_s`, whose unwinder (_Unwind_*)
/// Chromium's libc++abi calls, and `pthread`; an artifact that links the
/// runtime without V8 (a network test) needs them as much as V8 does. macOS
/// names only a framework, which is V8's own.
pub fn cxxLibrary(b: *std.Build, resolved: *const Resolved) ?engine_build.CxxLibrary {
    const cwd_rel = resolved.archives.cwd_relative;
    const include = resolved.archives.chromium.libcxx_include;
    const include_dirs = b.allocator.alloc(std.Build.LazyPath, include.len) catch @panic("OOM");
    for (include, include_dirs) |dir, *path| path.* = archiveLazyPath(b, dir, cwd_rel);
    const runtime = switch (resolved.archives.link_inputs) {
        .static => |s| s.libcxx,
        .dynamic => |d| d.libcxx,
    };
    const link_objects = b.allocator.dupe(std.Build.LazyPath, &.{archiveLazyPath(b, runtime, cwd_rel)}) catch @panic("OOM");
    return .{ .flags = resolved.libcxx_flags, .include_dirs = include_dirs, .link_objects = link_objects, .system_libraries = resolved.system_libs };
}

/// The adapter's V8-facing generator of Crane's heap snapshot, relative to
/// the build root.
const snapshot_generator_source = "src/runtime/engines/v8/snapshot_generator.zig";

/// V8's startup data: Crane's heap snapshot, `crane_snapshot.bin`, which
/// every program that runs V8 restores its isolates from (snapshot_loader.zig)
/// - written by this build's snapshot generator (snapshot_generator.zig, an
/// executable of its own) and built into every product (`request.products`,
/// GitHub #211: the CLI, the console, the WPT runners, gc_bench, libcrane.a),
/// so a copied or moved binary starts with it; and the same blob for the
/// tests, by path. Steps `snapshot-generator` (the generator run by hand: --
/// passes its output path) and `snapshot` (the products' blob installed to
/// the install prefix's bin/, for a host that passes a file explicitly).
pub fn addStartupData(b: *std.Build, options: Options, request: engine_build.StartupRequest) ?*std.Build.Step {
    // The generator's mode is fixed - Debug, whatever -Doptimize says
    // (build/snapshot_generator_mode.zig): the blob it writes is a function
    // of the source, not of the optimizer, and every artifact restores it
    // whatever its own mode. Built with -Doptimize, a release build paid a
    // second optimized compile of Crane before its snapshot could run.
    // -Dsnapshot-generator-optimize builds another for a diagnosis.
    const snapshot_generator_optimize = snapshot_generator_mode.snapshotGeneratorMode(options.snapshot_generator_optimize);

    // Snapshot Generator tool for creating V8 heap snapshots with WebIDL
    // interfaces. Build-time tool: this one runs on the HOST - the manual
    // step's and the tests' (tests/v8 runs here). Built for `target`, a
    // build for an aarch64-ios target would produce a phone binary and then
    // try to run it here (the same fix landed for codegen, the IDL scanner
    // and the three cldr tools).
    const snapshot_gen_exe = snapshotGenerator(b, b.graph.host, snapshot_generator_optimize, request);

    // The generator every run here uses (queue 243): the products' one -
    // `snapshot_gen_exe` itself in a native build, the target's under Rosetta
    // 2 or qemu-user in a cross build of this machine's OS (`productGenerator`
    // below) - and the host's only for a target of another OS, which runs
    // nothing here. A generator built for the host still links the engine as
    // the TARGET's executables link it (`request.link`: -Dv8-dir's archives,
    // the kit's libraries built for -Dtarget), so in a cross build it cannot
    // link at all ("invalid cpu architecture: x86_64" for every archive, the
    // macos-x86_64 nightly of 2026-12-05); and a cross build's tests run the
    // target's code, which restores the target's snapshot, never the host's.
    // Since GitHub #105 every Run step that names an engine-linked artifact
    // declares the tests' blob (build.zig declareStartupInputs) - the release
    // binary's dsymutil among them - so a cross release build reaches the
    // tests' generator too.
    const product_gen_exe = productGenerator(b, snapshot_gen_exe, snapshot_generator_optimize, request);
    const runs_gen_exe = product_gen_exe orelse snapshot_gen_exe;

    // Add run step for Snapshot Generator (manual use)
    const run_snapshot_gen = engine_build.startupRun(b, runs_gen_exe, request);
    run_snapshot_gen.addPassthruArgs();

    const snapshot_gen_step = b.step("snapshot-generator", "Run snapshot generator (use -- to pass output path)");
    snapshot_gen_step.dependOn(&run_snapshot_gen.step);

    // The generator writes into the cache (an output file argument, so the
    // run is cached on the generator's hash). Every product embeds that file
    // (`request.products.embed`: an anonymous import of the browser module's
    // startup data, which waits for this run), and the `snapshot` step's
    // install copies it to the install prefix's bin/ - zig-out/bin/
    // crane_snapshot.bin - making that directory. The generator was handed
    // "zig-out/bin/crane_snapshot.bin" to write itself, and a fresh checkout
    // has no zig-out/bin: the snapshot step failed with FileNotFound there
    // (server1's first native run, 2026-11-07); crane-remote.sh's `mkdir -p
    // zig-out/bin` hid it on the pool's hosts.
    //
    // The embedded blob is the PRODUCTS' - the programs built for the
    // build's target - and a snapshot is a function of the V8 build that
    // writes it and of its architecture: it comes from a generator built for
    // the target its modules are built for, linking the target's archives
    // (-Dv8-dir), run here (`productGenerator`): natively, or for another
    // architecture of this machine's OS under Rosetta 2 (an x86_64 macOS
    // generator on Apple silicon) or qemu-user (an aarch64 Linux one on
    // x86_64, which the build runner adds at make time with `-fqemu
    // --libc-runtimes <dir>` - without them the step fails, naming -fqemu,
    // rather than a binary shipping without its startup data). Until lane
    // rel2 a cross build installed none: the linux-arm64 and macos-x86_64
    // nightlies of 2026-11-27 shipped without crane_snapshot.bin. A target
    // of another OS (an iOS phone) runs nothing here: its products carry no
    // startup data, say so (`request.products.none`), and start V8 without
    // one (build/product_startup.zig).
    const gen_snapshot = engine_build.startupRun(b, runs_gen_exe, request);
    expectQuietSuccess(gen_snapshot);
    const product_blob = gen_snapshot.addOutputFileArg("crane_snapshot.bin");
    const install_snapshot = b.addInstallBinFile(product_blob, "crane_snapshot.bin");

    // Create a build step for manual snapshot generation
    const snapshot_step = b.step("snapshot", "Generate V8 heap snapshot with WebIDL interfaces");
    snapshot_step.dependOn(&install_snapshot.step);

    // The tests' snapshot: the same generator, into the cache (an output
    // file argument, so the run is cached on the generator's hash), passed
    // to tests/v8 by path (`request.test_options`, which tests/v8 imports as
    // `facts.startup.test_import`).
    const gen_test_snapshot = engine_build.startupRun(b, runs_gen_exe, request);
    expectQuietSuccess(gen_test_snapshot);
    // Under -Dsanitize-thread the generator shares instrumented modules with
    // the tests: it runs with their suppressions (`request.prepare_run`, and
    // TSAN_OPTIONS through `startupRun`).
    if (request.prepare_run) |prepare_run| {
        prepare_run(b, gen_test_snapshot);
        prepare_run(b, gen_snapshot);
        prepare_run(b, run_snapshot_gen);
    }
    const test_blob = gen_test_snapshot.addOutputFileArg("crane_snapshot.bin");
    request.test_options.addOptionPath("path", test_blob);
    // What every program that runs the engine may read when it starts - the
    // tests' copy (tests/v8 by path, and every test build's Browsers by
    // default: browser process.zig) and the products' installed one: the
    // root build makes them inputs of each Run step of such a program, so a
    // changed snapshot runs it again (GitHub #105).
    request.inputs.append(b.allocator, test_blob) catch @panic("OOM");
    // A target of another OS gets no startup data (see above).
    if (product_gen_exe == null) {
        const target = productTarget(request) orelse b.graph.host;
        request.products.none(product_startup.noneReason(b.allocator, target.result.os.tag, b.graph.host.result.os.tag) catch @panic("OOM"));
        return null;
    }
    request.products.embed(product_blob);
    request.inputs.append(b.allocator, product_blob) catch @panic("OOM");
    return &install_snapshot.step;
}

/// The snapshot generator, built for `target`, linking the engine as the
/// test executables do (it shares their modules).
fn snapshotGenerator(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, request: engine_build.StartupRequest) *std.Build.Step.Compile {
    const exe = b.addExecutable(.{
        .name = "snapshot_generator",
        .root_module = b.createModule(.{
            // Snapshots are V8's by nature (engine.capabilities.restores_snapshots),
            // so the generator lives inside the V8 adapter.
            .root_source_file = b.path(snapshot_generator_source),
            .target = target,
            .optimize = optimize,
            .imports = engine_build.importsByName(b, &.{ "runtime", facts.module_name, "interfaces", "namespaces" }, request.modules, "the V8 snapshot generator's module (engine_build.zig addStartupData)"),
        }),
    });
    // The engine, linked as the test executables link it.
    request.link.into(b, exe.root_module);
    // A ReleaseSafe generator (-Dsnapshot-generator-optimize) over the
    // Debug-built C libraries links the full UBSan runtime they call into.
    if (snapshot_generator_mode.sanitizeC(optimize)) |sanitizer| exe.root_module.sanitize_c = sanitizer;
    return exe;
}

/// The generator that writes the products' startup data: built for the
/// target the products' modules are built for (the build's -Dtarget) when
/// this machine runs that OS - `host_exe` itself when that target is the
/// host's own - and null for a target of another OS, which nothing here
/// can run.
fn productGenerator(b: *std.Build, host_exe: *std.Build.Step.Compile, optimize: std.builtin.OptimizeMode, request: engine_build.StartupRequest) ?*std.Build.Step.Compile {
    const target = productTarget(request) orelse return host_exe;
    return switch (product_startup.productGenerator(target.query.isNative(), target.result.os.tag, b.graph.host.result.os.tag)) {
        .host => host_exe,
        .target => snapshotGenerator(b, target, optimize, request),
        .none => null,
    };
}

/// The target the products' modules are built for (the build's -Dtarget),
/// when the modules name one.
fn productTarget(request: engine_build.StartupRequest) ?std.Build.ResolvedTarget {
    return if (request.modules.len > 0) request.modules[0].module.resolved_target else null;
}

/// A build-time run of the snapshot generator succeeds only by exiting 0
/// with nothing on stderr. Zig 0.17's build runner prints a Run step's
/// stderr, and after it a "failed command:" line, even when the step passes
/// - so the generator's progress lines on stderr made every passing build
/// print what reads as a failure (tmp/plans/maj5-evidence/snapshot-flake.txt).
/// A passing generator keeps its log off stderr, and a failing one writes the
/// whole log there (snapshot_generator_log.zig), which this check then shows
/// as the step's failure.
fn expectQuietSuccess(run: *std.Build.Step.Run) void {
    run.expectStdErrEqual("");
    run.expectExitCode(0);
}

/// The adapter's own tests: tests/v8, the one directory whose tests import
/// the adapter's module itself (`tests` in `facts`).
///
/// tests-v8 ran as one index-order process until lane v8order1 (2026-11-01)
/// made its tests hermetic (tests/v8/test_process.zig; the order findings it
/// fixed: docs/testing/tests-v8-order-findings-2026-11-01.tsv). Its
/// process-state checks fail a test that leaves state behind, as every
/// suite's do: the findings that kept them report-only (lane tstate1) are
/// classified and fixed, each with its commit, in
/// docs/testing/test-state-findings-2026-11-02.tsv (lanes engown1, fixes1,
/// v8state1). Beside the busy Browser (-Dmany-browsers) it fails like any run
/// (lane tsanfix1); the tests that need their process to themselves run
/// alone, each with its reason (`alone`). Its test start makes the
/// standalone runtime for the process (test_process.start).
///
/// The platform start tests run once more with the engine started late
/// (`late_start`): V8 then starts on a later thread beside threads that
/// already exist, and its platform must give it no thread-isolated allocator
/// - the fallback of every host that skips
/// engine.initializeBeforeThreadCreation, which would otherwise fault on
/// x86-64 Linux (lane linux1; the integrator's ruling, 2026-11-08).
const tests: engine_build.Tests = .{
    .dir = "tests/v8",
    .spec = "v8",
    // What its test root imports, in the order the root build.zig added them
    // while it wired the directory by hand (the order is part of the compile).
    .imports = &.{
        "clock",
        "host",
        "runtime",
        // The adapter's own module (`facts.module_name`).
        "v8",
        "webidl",
        "engine",
        // The generated interfaces, for a test host that makes platform
        // objects - a Window for a realm (page_realm_operations_test.zig).
        // Never the impls: only the generated layer imports them
        // (src/webidl/AGENTS.md "The impls boundary"; build.zig
        // checkImplsBoundary).
        "interfaces",
        // DOM's hooks, for a test that fires a trusted event
        // (dom.fire_event), and the Streams helpers (dom.streams_js) - the
        // one module already in this graph through the interfaces, not a
        // second binding of it.
        "dom",
        // URLPattern's construction and matching, whose regexps run in the
        // engine (urlpattern_*_test.zig), and URL for its corpus.
        "urlpattern",
        "url",
        // This build's snapshot, which the snapshot tests restore.
        "test_snapshot",
    },
    .suite = .{ .batch = 1, .alone = &alone, .standalone_runtime = .process_start },
    .late_start = "*platform_start_once_test.*",
};

/// tests/v8's tests that need their process to themselves under the
/// many-Browsers variant (`SuiteConfig.alone`; lane tsanfix1).
const alone = snapshot_first ++ snapshot_stamps ++ [_]engine_build.DeclaredTest{
    // The subject is a count the whole process shares.
    .{ .name = "diagnostic_live_counters_test.test.live_agents counts an agent from createAgent to destroyAgent", .reason = "the subject is engine.live_agents, the process's count of live agents, which the busy Browser's agent is in" },
    .{ .name = "worker_thread_state_test.test.worker threads that end leave no per-thread containers mapped", .reason = "the subject is the process's mapped memory over 32 worker threads, which the busy Browser's allocations grow" },
    .{ .name = "agents_concurrent_engine_state_test.test.two fresh agents on two threads: for-await, Intl, JSON modules and ObservableArray 200 times at once", .reason = "TEMPORARY: it compares the process's live weak callback records over its two agents' rounds; per isolate, each round's for await makes a stream, and wrapper_cache.isStreamsGraphObject holds a streams object's wrapper strongly until its realm ends (lane leakcheck1's finding; the streams wrapper lifetime lane) - converted once that is settled" },
    .{ .name = "test_process_test.test.a test's agent takes its realms down with it, their context handles too", .reason = "the subject is the process's live Global<Context> count after the agent's end - its isolate is gone, so nothing per isolate is left to read - which the busy Browser's realms move" },
} ++ ledger_tests ++ process_count_subjects;

/// object_global_ledger_test: the subject of each is the adapter's
/// process-wide live_object_globals ledger itself.
const ledger_reason = "the subject is the adapter's process-wide live_object_globals ledger, which every Browser of the process moves (V8's per-isolate global handle bytes are its cross-check, not its subject)";
const ledger_tests = [_]engine_build.DeclaredTest{
    .{ .name = "object_global_ledger_test.test.v8_Object_New is counted when made and when released by v8_Object_Dispose", .reason = ledger_reason },
    .{ .name = "object_global_ledger_test.test.v8_Object_New released as a Value (the binding's release) leaves the ledger where it started", .reason = ledger_reason },
    .{ .name = "object_global_ledger_test.test.the other object constructors are counted the same way", .reason = ledger_reason },
    .{ .name = "object_global_ledger_test.test.a counted entry point released through a generic dispose leaves nothing counted", .reason = ledger_reason },
    .{ .name = "object_global_ledger_test.test.a binding call that makes and releases objects leaves the ledger where it started", .reason = ledger_reason },
};

/// The many-Browsers variant's reason for a test that offers the engine a
/// snapshot (lane snapstamp1).
const snapshot_stamps_reason = "offers the engine a snapshot, which registers the process's external reference table again (external_references.registerAllExternalReferences) while the busy Browser's isolate reads it";

/// Tests that offer the engine this build's snapshot under other stamps.
const snapshot_stamps = [_]engine_build.DeclaredTest{
    .{ .name = "snapstamp1_tables_test.test.this build's own blob carries this build's tables, and is taken", .reason = snapshot_stamps_reason },
    .{ .name = "snapstamp1_tables_test.test.a blob made from a constructs table with one entry more is refused, naming the constructs table", .reason = snapshot_stamps_reason },
    .{ .name = "snapstamp1_tables_test.test.a blob whose snapshot templates are in another order is refused, naming them", .reason = snapshot_stamps_reason },
    .{ .name = "snapstamp1_tables_test.test.a blob made against as many callbacks in another layout is refused, naming the layout", .reason = snapshot_stamps_reason },
};

/// The many-Browsers variant's reason for a test that restores agents from
/// Crane's snapshot.
const snapshot_first_reason = "restores agents from Crane's snapshot, so it must make its process's first isolate: V8 keeps one read-only heap per process, made by the first live isolate (v8_wrapper.cpp g_read_only_heap), and beside the busy Browser's snapshotless isolate the restore is refused";

/// Tests that restore agents from Crane's snapshot (each skips, saying so,
/// when it does not make its process's first isolate).
const snapshot_first = [_]engine_build.DeclaredTest{
    .{ .name = "agents_concurrent_engine_state_test.test.two agents restored from the snapshot, on two threads: for-await, Intl, ShadowRealm, JSON modules and ObservableArray 200 times at once", .reason = snapshot_first_reason },
    .{ .name = "bf1_engine_task_initialization_test.test.snapshot initialization runner wakes a later sink and closes safely", .reason = snapshot_first_reason },
    .{ .name = "cpp_heap_test.test.an agent restored from the snapshot has a C++ heap", .reason = snapshot_first_reason },
    .{ .name = "new_global_snapshot_test.test.snapshot agent: parseJsonInNewGlobal parses in a new global, not the page's", .reason = snapshot_first_reason },
    .{ .name = "new_global_snapshot_test.test.snapshot agent: parseJsonInNewGlobal, again and again, each in a global of its own", .reason = snapshot_first_reason },
    .{ .name = "new_global_snapshot_test.test.snapshot agent: v8_Context_New and v8_Context_NewWithMicrotaskQueue make a plain global", .reason = snapshot_first_reason },
    .{ .name = "pattern_attribute_snapshot_test.test.snapshot agent: a pattern matches the whole value, compiled standalone with the v flag", .reason = snapshot_first_reason },
    .{ .name = "pattern_attribute_snapshot_test.test.snapshot agent: what the page did to RegExp does not matter", .reason = snapshot_first_reason },
    .{ .name = "pattern_attribute_snapshot_test.test.snapshot agent: the page's legacy RegExp statics do not see the value", .reason = snapshot_first_reason },
    .{ .name = "snapshot_blob_in_place_test.test.agents restored from the snapshot read the engine's blob in place, and all end before it does", .reason = snapshot_first_reason },
    .{ .name = "tsanfix1_read_only_heap_test.test.an agent asked for the snapshot while a snapshotless isolate is the process's first is made without it, and works", .reason = snapshot_first_reason },
    .{ .name = "tsanfix1_read_only_heap_test.test.a snapshotless agent made while a snapshot agent is the process's first: each is what it asked for", .reason = snapshot_first_reason },
    .{ .name = "tsanfix1_read_only_heap_test.test.a dedicated worker's agent started while a snapshot window agent lives: both work, the window restored", .reason = snapshot_first_reason },
    .{ .name = "tsanfix1_read_only_heap_test.test.a snapshot window agent made while a worker's agent is the process's first is made without the snapshot, and works", .reason = snapshot_first_reason },
    .{ .name = "wh_wasm_address_descriptor_test.test.snapshot realm: a Window realm restored from Crane's snapshot takes address i64", .reason = snapshot_first_reason },
    .{ .name = "wj1_wasm_constructor_test.test.snapshot Window worklet and ShadowRealm use their own wasm adapter intrinsics", .reason = snapshot_first_reason },
    .{ .name = "xw1_exposure_snapshot_test.test.xw1 snapshot Window keeps its scope while workers install their own exposed members", .reason = snapshot_first_reason },
    .{ .name = "icu1_native_intl_snapshot_test.test.snapshot agent: a Window realm restored from the snapshot has V8's own Intl", .reason = snapshot_first_reason },
    .{ .name = "icu1_native_intl_snapshot_test.test.snapshot agent: a pattern attribute takes a Unicode property escape", .reason = snapshot_first_reason },
};

/// context_counter_test: the subject of each is the balance of the adapter's
/// process-wide live_context_globals count itself. The file's other tests
/// read their own isolate's global handle bytes (lane testfix2).
const context_count_reason = "the subject is the adapter's process-wide live_context_globals count - every Global<Context> made is counted and every dispose uncounts it - which the busy Browser's realms move too (V8's per-isolate global handle bytes see a leaked context, not a miscounted one)";

/// Tests whose subject is that a binding path makes NO Global for its
/// receiver: a handle made and disposed leaves the isolate's global handle
/// bytes as they were, so only the adapter's process-wide creation count per
/// entry point (object_globals_from.*) sees one (lane testfix2).
const receiver_creation_reason = "the subject is that the path makes no Global for its receiver - a handle made and disposed leaves the isolate's global handle bytes as they were, so only the adapter's process-wide creation count object_globals_from.* sees it, which the busy Browser's bindings move too";

/// weak_callback_ownership_test: the subject of each is the adapter's
/// process-wide ledger of live weak callback records itself - "returns to
/// baseline" is the assertion, and a record freed late or never is invisible
/// to the isolate's global handle bytes once its handle is reset (lane
/// testfix2, with the integrator's ruling).
const weak_record_reason = "the process-wide weak-record ledger is the subject: v8_Debug_LiveWeakCallbackData returning to its baseline is the assertion, and the busy Browser's wrappers arm and free records too";

/// cpp_heap_test: the subject is cppgc's process-wide registry of live C++
/// heaps, the one measure of an agent's end freeing its heap (lane wr2).
const cpp_heap_registry_reason = "the subject is cppgc's process-wide registry of live C++ heaps - an agent's end must give its count back - which the busy Browser's agents move too";

/// The tests of lane tsanfix1's whole-file entries (2026-11-02) whose
/// subject is a count the whole process shares; their files' other tests
/// read their own isolate's global handle bytes (lane testfix2).
const process_count_subjects = [_]engine_build.DeclaredTest{
    .{ .name = "cpp_heap_test.test.an agent's end frees its C++ heap: cppgc's heap registry is back where it was", .reason = cpp_heap_registry_reason },
    .{ .name = "context_counter_test.test.binding getter and method calls leave live_context_globals unchanged", .reason = context_count_reason },
    .{ .name = "context_counter_test.test.a context made with a global constructor and disposed leaves live_context_globals unchanged", .reason = context_count_reason },
    .{ .name = "indexed_property_semantics_test.test.an indexed read and an `in` check make no handle for the list", .reason = receiver_creation_reason },
    .{ .name = "indexed_property_semantics_test.test.an attribute read makes no handle for its receiver and leaves none", .reason = receiver_creation_reason },
    .{ .name = "weak_callback_ownership_test.test.disarming a handle frees the record V8 hands back", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.disposing an armed handle ends the arm - the record cannot outlive the Global", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.re-arming the same handle replaces the record rather than stacking one", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.a handle that was never armed is unaffected by disarm and dispose", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.v8_Value_ToWeakGlobal arms the handle it returns, not a null one", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.disposing an isolate leaves another isolate's detached records alone", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.a finalizer runs in V8's second pass, after its first-pass unlink, and its record goes with it", .reason = weak_record_reason },
    .{ .name = "weak_callback_ownership_test.test.disposing a handle before its second pass cancels the finalizer and frees its record", .reason = weak_record_reason },
};

/// What the neutral build asks about this adapter.
pub const facts: engine_build.Facts = .{
    .words = &.{"v8"},
    .build_tests = &.{ "src/runtime/engines/v8/build/archives.zig", "src/runtime/engines/v8/build/snapshot_generator_mode.zig", "src/runtime/engines/v8/build/product_startup.zig", "src/runtime/engines/v8/snapshot_generator_log.zig" },
    .tests = tests,
    .startup = .{ .test_import = "test_snapshot" },
    // src/runtime/engines/v8/debug.zig: -Ddebug=true -Ddebug-scope=v8.
    .debug_scope = "v8",
    // What `resolve` reads at configure time under -Dv8-dir=<dir>: the
    // static layout's three files at the archive's root
    // (build/archives.zig `selectResolved`, `.static`; `engineBuildId`'s
    // SHA256SUMS beside them is optional). check-configure-cache configures
    // with them missing, then there (GitHub #79).
    .configure_reads = .{
        .directory_option = "v8-dir",
        .files = &.{ "libcxx/flags.txt", "system-libs.txt", "icu/flags.txt" },
    },
    // The adapter's Zig module. Its root re-exports protocol.zig, so in a V8
    // build the facade's `engine_impl` IS this module: the protocol functions
    // live beside the adapter files they call, and a file of another module
    // cannot import those by relative path.
    .module_root = "src/runtime/engines/v8/root.zig",
    .module_name = "v8",
    // What the module imports, in the order the root build.zig added them
    // while it wired this module by hand. The order is part of every compile
    // that takes the module: a new import goes at the end, or where its cost
    // is known.
    .imports = &.{
        // interface_bindings consults build_options.interface_allowlist.
        "build_options",
        "clock",
        "process",
        "infra",
        "host",
        "runtime",
        "debug_options",
        // The protocol's facade: the adapter's own files call it as
        // everything else does.
        "engine",
        // This adapter's own build options (`apply`): this module alone
        // imports them.
        "adapter_options",
        // For automatic constructor inheritance setup.
        "interfaces",
        // For async iterator options parsing.
        "dictionaries",
        // For error types (Exception).
        "webidl",
        // For HeadersInit conversion.
        "typedefs",
        // The adapter registers the namespaces a snapshot lacks when it
        // creates a Window realm.
        "namespaces",
        // For document initialization.
        "dom",
        // The event loop and the streams' promise helper, for async
        // operations (streams, promises).
        "event_loop",
        "streams_async_promise",
        // The platform protocol: V8's start reads the platform's preferred
        // languages for ICU's default locale (snapshot_loader.zig).
        "platform",
        // For ES module loading from HTTP URLs.
        "fetch",
        // Checks that name their own site (src/base/invariant.zig, queue 273).
        "invariant",
    },
    .engineless = false,
};
