const std = @import("std");
/// The WPT runner's optimize modes (root, Crane's modules, C libraries),
/// std-only and pinned by `zig build test`.
const runner_build_mode = @import("tests/wpt_runner/build_mode.zig");
/// Which tests/<dir>/ directories hold tests no suite runs, std-only and
/// pinned by `zig build test` (`checkEveryTestDirectoryIsASuite`).
const test_suites = @import("tools/test_suites.zig");

/// THE BUILD SIDE OF THE ENGINE PROTOCOL (docs/engine-protocol.md, 7b): an engine adapter's build options, its
/// sources and its link inputs are declared by the adapter, in its own build file, never here (the user,
/// 2026-11-12: "the valid flags should be in the js engine protocol"). The protocol's build file lists the adapters
/// and asks the chosen one; this file names no adapter, no adapter's option and nothing an adapter links.
const engine_build = @import("src/runtime/engine_build_protocol.zig");
/// THE BUILD SIDE OF THE PLATFORM PROTOCOL (docs/platform-protocol.md 10): the list of platform adapters
/// and the protocol's own options, and what each adapter declares in its own build file - the systems it
/// answers for, the extra kit parts it builds in and the system libraries they link. This file names no
/// platform.
const platform_build = @import("src/platform/platform_build_protocol.zig");
/// The kit's build side, reached through the platform protocol's.
const kit_build = platform_build.kit;

/// The Zig that builds Crane, std-only and pinned by `zig build test`.
const zig_toolchain = @import("tools/zig_toolchain.zig");
const configure_absence = @import("tools/configure_absence.zig");
const thread_local_size_scope = @import("tools/thread_local_size_scope.zig");
const crane_channel = @import("tools/crane_channel.zig");

/// Crane's version: build.zig.zon's `.version`, the one place it is written
/// (docs/releasing.md, "Versions"). Everything Crane states as its version
/// derives from it - the CLI's and the console's `--version` and banner
/// (-Dcrane-version's default), the user agent's product token and client
/// hints, CDP's Browser.getVersion, the MCP server's serverInfo, WebDriver's
/// browserVersion and libcrane's `crane_version()` (build_options
/// `crane_version`) - so a release bumps one line and nothing else.
const package_version: []const u8 = @import("build.zig.zon").version;

// Crane builds with a Zig from the 0.17.x branch pinned at 77c319a0f00a
// (0.17.1-dev+77c319a0f0) until 0.17.1 ships, and refuses every other Zig by
// name: anything older than 0.17 (0.16 was retired on 2026-11-21) and 0.17.0
// itself (ziglang/zig#37061, #37142) - tools/zig_toolchain.zig `refusal`.
// build.zig.zon's minimum_zig_version is not enforced.
comptime {
    const builtin = @import("builtin");
    if (zig_toolchain.refusal(builtin.zig_version)) |why| @compileError("Zig " ++ builtin.zig_version_string ++ ": " ++ why);
}

/// The name of the generated test root `addTestFilesFromDir` writes into each
/// test directory (gitignored).
const test_root_name = ".all_tests.zig";

/// Which test executables `addTestFilesFromDir` builds.
const TestSelection = struct {
    /// -Dtest-file: only this file, as its own executable.
    file: ?[]const u8 = null,
    /// How every test executable is run: tools/test_launcher (see
    /// `TestLaunch` and `addSuiteRun`). Set where the launcher is built,
    /// before the first test executable.
    launch: *const TestLaunch = undefined,
    /// Every tests/<dir>/ build.zig makes a suite: `addTestFilesFromDir`
    /// records its directory, and a directory wired by hand is recorded
    /// beside its wiring (`recordSuiteDir`), whether or not -Dspec selects
    /// it. `checkEveryTestDirectoryIsASuite` reads it.
    suite_dirs: *std.ArrayList([]const u8) = undefined,
    /// What the configure reads of the checkout (`ConfigureInputs`): each
    /// directory `addTestFilesFromDir` walks, and the root it writes.
    inputs: *ConfigureInputs = undefined,
    /// How every test executable that links the engine links it.
    engine_link: engine_build.Link,
    /// -Dtest-binaries=engine: the directories `test` runs that link the
    /// engine join ONE executable (`OneBinary`) instead of one each. Null:
    /// one executable per directory.
    one: ?*OneBinary = null,
    /// `check-test-file` (queue 43, lane tools3): each directory's
    /// configuration compiled and linked around an empty test file, as
    /// -Dtest-file builds a file alone (`addAloneCheck`).
    alone_check: ?*std.Build.Step = null,
};

/// How `zig build test` groups its tests into executables (-Dtest-binaries;
/// lanes onebin1 and onebin2, which measured three layouts on chat2, -j2,
/// fresh caches - tests/AGENTS.md "Test binaries"; the user chose the
/// hybrid, 2026-11-03).
const TestBinaries = enum {
    /// One executable per tests/<dir>/ (`addTestFilesFromDir`): the default,
    /// because a change to one test file rebuilds only its directory's
    /// executable (245 s against 775 s for `engine`).
    dirs,
    /// ONE executable for the tests/<dir>/ suites `test` runs that link the
    /// engine and whose imports agree (`OneBinary`): each of their
    /// executables is a full analysis of the engine and a link of it, so one
    /// executable does that work once (cold 1,560 s against 2,176 s for
    /// `dirs`). The rest keep their cheap executables. For cold full gates
    /// (main's gate, final checks). A third layout, every directory in one
    /// (`one`), lost to this one on every row and was removed (lane onebin2).
    /// (Until batch E4 of the build migration the value bore the engine's
    /// own name; the directories that join are the engine's, whichever
    /// engine the build binds.)
    engine,
};

/// -Dtest-binaries=engine: the tests/<dir>/ suites `test` runs that link the engine,
/// compiled as ONE executable rooted at tests/.all_tests.zig (gitignored, generated like a
/// directory's), which imports each member's `<dir>/.all_tests.zig`. Test
/// names start with the member's directory under tests/ ("html.<file>.test.
/// <name>"), so each member's suite_configs row still applies, keyed by that
/// prefix: the launcher batches each member as its own executable was
/// (`--group`), and its slow, alone and tsan_skip names carry the prefix.
///
/// What joins: a directory whose imports agree with the others' (each name
/// to the module most members give it) and whose row needs nothing the one
/// executable cannot give per member - a process count of its own (`jobs`),
/// index order, a state-check or variant mode other than `.fail` - and that
/// imports no module whose root file another member's module imports as a
/// file (tests/codegen: `codegen`, which src/webidl/root.zig imports as
/// codegen/root.zig). Any other keeps an executable of its own, as before
/// (tests/runtime: its `runtime` and `engine` are the engine-less tier's).
/// src/ module roots cannot join:
/// Zig collects test blocks from the root module only, and each such root is
/// the module itself (or a clone of one other modules import).
const OneBinary = struct {
    /// The step whose directories join (`test`): one added to another step
    /// (test-browser, test-eventsource) keeps its own executable.
    step: *std.Build.Step,
    /// How the executables it makes link the engine.
    engine_link: engine_build.Link,
    members: std.ArrayList(Member) = .empty,

    const Member = struct {
        dir_path: []const u8,
        /// Its suite's name and suite_configs row ("tests-html").
        name: []const u8,
        /// Its test files, relative to `dir_path` (for test-verify).
        files: []const []const u8,
        imports: []const std.Build.Module.Import,
        /// Its tests run the engine: its executable links it
        /// (`addTestFilesFromDir`'s `runs_engine`).
        runs_engine: bool,
        target: std.Build.ResolvedTarget,
    };
};

/// A member suite of a one-binary executable, as the launcher runs it
/// (`addSuiteRunWith`): its tests' name prefix, its suite_configs row, and
/// whether its own executable linked the engine (`plain`: it did not, so the
/// many-Browsers variant never runs a busy Browser beside it).
const SuiteGroup = struct { prefix: []const u8, config: SuiteConfig, plain: bool };

/// What the configure reads of the checkout, each path made an input of
/// Zig 0.17's configure cache once (std.Build `dependOnDirectoryContents`,
/// `dependOnFileContents`). Zig caches this file's configuration and
/// configures again only when a tracked input changes, so a read the cache
/// does not know of leaves a stale configuration - a new tests/<dir>/ test
/// file that no executable compiles. A read is tracked, never answered by
/// poisoning the cache, which would make every `zig build` configure afresh
/// (`check-configure-cache` holds that; lane cfg1).
///
/// A directory dependency is its entries' names and kinds, not recursive: a
/// walk tracks every directory it lists. A missing path cannot be a
/// dependency (Zig fails the build on it), so its absence is tracked as the
/// listing of its nearest existing ancestor, which its arrival changes.
/// Paths are relative to the build root, which the reads go through too.
const ConfigureInputs = struct {
    tracked: std.StringHashMapUnmanaged(void) = .empty,

    /// The configure listed the entries of the directory `path`.
    fn directory(inputs: *ConfigureInputs, b: *std.Build, path: []const u8) void {
        if (inputs.isNew(b, path)) b.dependOnDirectoryContents(b.path(path));
    }

    /// The configure read the contents of the file `path` (or wrote them:
    /// a generated root is tracked too, so a deleted or edited one is
    /// written again).
    fn file(inputs: *ConfigureInputs, b: *std.Build, path: []const u8) void {
        if (inputs.isNew(b, path)) b.dependOnFileContents(b.path(path));
    }

    /// The configure found nothing at `path`: what its arrival changes
    /// (tools/configure_absence.zig) - the nearest existing directory's
    /// entries, and where the way passes a symbolic link whose target is
    /// missing, the link's directory by its metadata and the directory on
    /// the target's way (GitHub #79).
    fn absent(inputs: *ConfigureInputs, b: *std.Build, path: []const u8) void {
        var watches: std.ArrayList(configure_absence.Watch) = .empty;
        configure_absence.watches(b.allocator, b.graph.io, b.root.root_dir.handle, path, &watches) catch @panic("OOM");
        for (watches.items) |w| {
            const lazy: std.Build.LazyPath = if (std.fs.path.isAbsolute(w.dir)) .{ .cwd_relative = w.dir } else b.path(w.dir);
            switch (w.kind) {
                .contents => if (inputs.isNew(b, w.dir)) b.dependOnDirectoryContents(lazy),
                .metadata => if (inputs.isNew(b, b.fmt("{s} (metadata)", .{w.dir}))) b.dependOnDirectoryMetadata(lazy),
            }
        }
    }

    fn isNew(inputs: *ConfigureInputs, b: *std.Build, path: []const u8) bool {
        const entry = inputs.tracked.getOrPut(b.allocator, path) catch @panic("OOM");
        return !entry.found_existing;
    }
};

/// Record `dir`, a tests/<dir>/ whose tests a hand-made root runs, as a
/// suite (`TestSelection.suite_dirs`).
fn recordSuiteDir(b: *std.Build, select: TestSelection, dir: []const u8) void {
    select.suite_dirs.append(b.allocator, dir) catch @panic("OOM");
}

/// Fail the configuration when a tests/<dir>/ holds `*_test.zig` files and no
/// suite runs them: build.zig compiles a directory's tests only when it names
/// the directory, so a directory it does not name is silently never compiled
/// (tests/infra, from 633a1e91df4 to lane flakes2). And when a `*_test.zig`
/// sits directly in tests/, where no suite looks (lane testfix2). Run when
/// the whole tree is configured - no -Dspec, no -Dtest-file - since a
/// selection skips suites.
///
/// What the scan may read - tests/ and every directory below it but the WPT
/// checkout's (test_suites.scannedDirs) - is an input of the configure cache
/// (`ConfigureInputs`): a test directory or file added anywhere there
/// configures again, and fails here when no suite takes it (lane cfg1).
fn checkEveryTestDirectoryIsASuite(b: *std.Build, suite_dirs: []const []const u8, inputs: *ConfigureInputs) void {
    const io = b.graph.io;
    var tests_dir = b.root.root_dir.handle.openDir(io, "tests", .{ .iterate = true }) catch |err|
        std.debug.panic("build.zig: cannot open tests/ to check its suites: {s}", .{@errorName(err)});
    defer tests_dir.close(io);
    const scanned = test_suites.scannedDirs(b.allocator, io, tests_dir, "tests") catch |err|
        std.debug.panic("build.zig: cannot list the directories under tests/: {s}", .{@errorName(err)});
    for (scanned) |dir| inputs.directory(b, dir);
    const with_tests = test_suites.dirsWithTests(b.allocator, io, tests_dir, "tests") catch |err|
        std.debug.panic("build.zig: cannot scan tests/ for test files: {s}", .{@errorName(err)});
    const missing = test_suites.missing(b.allocator, with_tests, suite_dirs) catch @panic("OOM");
    // A test file directly in tests/ is in no directory, so no suite collects
    // it (lane testfix2: sixteen sat there, compiled by nothing).
    const top_level = test_suites.topLevelTestFiles(b.allocator, io, tests_dir, "tests") catch |err|
        std.debug.panic("build.zig: cannot scan tests/ for top-level test files: {s}", .{@errorName(err)});
    if (missing.len == 0 and top_level.len == 0) return;
    for (missing) |dir| std.debug.print("build.zig: {s}/ holds *_test.zig files that no suite runs\n", .{dir});
    for (top_level) |file| std.debug.print("build.zig: {s} is directly in tests/, where no suite collects it\n", .{file});
    if (top_level.len != 0) std.debug.panic(
        "build.zig: {d} test file{s} directly in tests/ never compiled (listed above): move each into the tests/<dir>/ of its suite",
        .{ top_level.len, if (top_level.len == 1) "" else "s" },
    );
    std.debug.panic(
        "build.zig: {d} tests/ director{s} with test files never compiled (listed above): make each a suite with addTestFilesFromDir, or record its hand-made root with recordSuiteDir",
        .{ missing.len, if (missing.len == 1) "y" else "ies" },
    );
}

/// Every test executable runs through tools/test_launcher, in its server
/// mode: the build runner speaks the Zig test-runner protocol to the
/// launcher as it would to the executable, and the launcher runs the
/// executable's tests as seeded batches in parallel child processes, with a
/// per-test timeout, and re-runs every failure alone to classify it (FAIL,
/// ORDER-DEPENDENT, FLAKY - none a pass). tmp/plans/test-launcher-design.md.
const TestLaunch = struct {
    /// `zig build test-launch`: the test executables alone, without the
    /// lints and checks `test` also runs.
    step: *std.Build.Step,
    /// `zig build check-tests`: every test executable compiled, none run
    /// (addSuiteRunWith adds each; lane cdpr, the integrator 2026-11-21
    /// 10:05 PM ET: a test file no step builds hides its compile breaks).
    check_tests: *std.Build.Step,
    launcher: *std.Build.Step.Compile,
    /// The launcher's own tests run by the build runner directly: they test
    /// the launcher, so they cannot run through it. The one exception
    /// `checkEveryTestRunsThroughTheLauncher` allows.
    own_tests: *std.Build.Step.Compile,
    /// -Dlaunch-batch: overrides every suite's batch size (`suite_configs`).
    batch: ?u32,
    /// -Dlaunch-jobs: test processes at once, for the whole build.
    jobs: ?u32,
    /// -Dlaunch-seed: "digest" (the default: a seed derived from the
    /// executable's bytes, printed, so an unchanged suite keeps its plan and
    /// the cache skips it), "random" (a fresh seed every run; the step is
    /// then never cached), or a value.
    seed: []const u8,
    /// -Dlaunch-timeout: per-test seconds; a slow test gets 4x. Default 300:
    /// Crane's tests run in Debug, and under a full build's load (compiles
    /// beside a test process per core) tests took up to 3x their time alone -
    /// at 60 s, tests that take 20-28 s alone timed out (lane tlaunch2). It
    /// is there to catch hangs; the build runner had no timeout at all.
    timeout: u32,
    /// -Dlaunch-shuffle: true shuffles every suite (an explicit check, such
    /// as the whole-suite runs with several seeds - even a suite whose
    /// `suite_configs` row keeps index order), false runs every suite in index
    /// order; unset, each suite's row decides.
    shuffle: ?bool,
    /// -Dsanitize-thread: every test executable `addSuiteRun` runs is built
    /// with ThreadSanitizer - Crane's own modules only
    /// (`instrumentForThreadSanitizer`) - and run with TSAN_OPTIONS that make
    /// a race a crash blamed on its test (tools/test_launcher, child.zig).
    sanitize_thread: bool,
    /// -Dmany-browsers: the many-Browsers variant - every test runs beside a
    /// second, busy Browser on another thread of its process
    /// (tests/test_runner/neighbour.zig), so state two instances share shows
    /// up as a failure, or under -Dsanitize-thread as a race.
    many_browsers: bool,
    /// -Dtest-log-level: the test executables' log level (`useCraneTestRunner`).
    log_level: ?std.log.Level,
    /// The build's engine: asked whether a test executable links it
    /// (`useCraneTestRunner`).
    engine: *const engine_build.Engine,
    /// The browser module, which the many-Browsers variant adds to every
    /// test executable that links the engine and lacks it (`addTestRoot`).
    browser_module: ?*std.Build.Module = null,
    /// Every test executable `addSuiteRun` runs, for the instrumentation
    /// pass at the end of `build` (`instrumentForThreadSanitizer`).
    test_exes: *std.ArrayList(*std.Build.Step.Compile),
    /// The suite run of each of `test_exes`, at the same index: the
    /// thread-local block check of an executable hangs off its own suite's
    /// run, so it is made exactly when that suite is - by whichever step,
    /// -Dspec and -Dtest-file selecting it with the suite.
    test_runs: *std.ArrayList(*std.Build.Step.Run),
    /// `zig build test-verify`: the changed test files and their step
    /// (`TestVerify`).
    verify: *TestVerify,
    /// What the configure reads of the checkout (`ConfigureInputs`), shared
    /// with `TestSelection`: runtime input directory walks record each listed
    /// directory here so Zig's configure cache stays valid (`check-configure-cache`).
    inputs: *ConfigureInputs,
    /// -Dtest-filter=PATTERN, repeatable: run-time test selection. Each is
    /// passed to every suite's launcher as `--filter=` (a test runs when any
    /// pattern matches its whole name, `*` any run of characters;
    /// tools/test_launcher/filter.zig). It changes no compile: every test
    /// executable is the one the build's cache already holds, and a suite
    /// that has no matching test runs nothing and passes.
    filters: []const []const u8 = &.{},
};

/// `zig build test-verify` (the approved test plan, section 6: Gecko's
/// test-verify, Chromium's 20x, WebKit's 10x): every test of each named
/// tests/<dir>/**/*_test.zig file, run by the launcher's verify mode from
/// the file's directory executable - 10 times in one process and 5 times
/// each alone; under -Dsanitize-thread, once - and any run that is not a
/// pass fails the step. A named src/**/*.zig file's inline tests are
/// verified from every src/ module root's executable whose root's directory
/// holds the file (`addSrcTestVerify`; lane core1). The files: -Dverify-files=<a,b,...> (repository-
/// relative), or -Dverify-base=<git ref> for the *_test.zig files under
/// tests/ that `git diff <ref>...HEAD` adds or changes - where there is a
/// git checkout (a pool mirror has none: compute the list in the checkout
/// and pass -Dverify-files).
const TestVerify = struct {
    step: *std.Build.Step,
    files: []const []const u8 = &.{},
    /// Which `files` a directory's executable took (the rest fail the step).
    matched: []bool = &.{},
    /// Whether the files were asked for at all (-Dverify-files or
    /// -Dverify-base); without them the step fails, saying how to ask.
    asked: bool = false,
    /// The test executables rooted in tools/ or tests/wpt_runner/ that
    /// `addSuiteRun` runs - a tool's or a runner module's tests live in the
    /// module - for `finishTestVerify` to verify the files there
    /// (`verifyHostTargets`; lane gatefix2).
    hosts: std.ArrayList(VerifyHost) = .empty,
};

/// A test executable whose root is in tools/ or tests/wpt_runner/ (`TestVerify.hosts`).
const VerifyHost = struct {
    exe: *std.Build.Step.Compile,
    /// Its suite's name (`addSuiteRun`).
    name: []const u8,
    /// Its root source file, repository-relative.
    root: []const u8,
};

/// Whether test-verify finds `path`'s executable among `TestVerify.hosts`:
/// a tool's file (tools/**) or the WPT runner's (tests/wpt_runner/).
fn isVerifyHostPath(path: []const u8) bool {
    return std.mem.endsWith(u8, path, ".zig") and (std.mem.startsWith(u8, path, "tools/") or std.mem.startsWith(u8, path, "tests/wpt_runner/"));
}

/// The launcher's settings per suite and the types of a row
/// (tools/test_suites.zig, where an engine adapter's build file declares its
/// own test directory's row too: src/runtime/engine_build_protocol.zig
/// `Tests`).
const SuiteConfig = test_suites.SuiteConfig;
const StandaloneRuntime = test_suites.StandaloneRuntime;
const DeclaredTest = test_suites.DeclaredTest;
const VariantMode = test_suites.VariantMode;
const StateChecks = test_suites.StateChecks;

/// The per-suite table, by the name `addSuiteRun` is given. A suite not
/// listed gets `SuiteConfig{}`.
const suite_configs = [_]struct { name: []const u8, config: SuiteConfig }{
    // Suites that start the engine or a Browser: a process per test. (The
    // engine adapter's own test directory: its row is its build file's,
    // `facts.tests`.)
    .{ .name = "tests-dom", .config = .{ .batch = 1, .slow = &dom_slow } },
    // Both test variants fail (lane tsanfix1 fixed lane tsan1's findings,
    // docs/testing/test-variant-findings-2026-11-02.tsv).
    .{ .name = "tests-html", .config = .{ .batch = 1, .slow = &html_slow, .tsan_skip = &html_tsan_skip } },
    .{ .name = "tests-service_worker", .config = .{ .batch = 1 } },
    // The WebDriver remote end's commands: every test starts a Browser.
    .{ .name = "tests-webdriver", .config = .{ .batch = 1 } },
    .{ .name = "tests-websocket", .config = .{ .batch = 1 } },
    .{ .name = "src-browser", .config = .{ .batch = 1 } },
    .{ .name = "tests-browser", .config = .{ .batch = 1 } },
    // The browser console (tools/repl.zig): every test starts a Browser
    // (lane console1).
    .{ .name = "tests-repl", .config = .{ .batch = 1 } },
    // The shipped crane CLI (tools/crane.zig) and crash handler: starts a
    // Browser and spawns crash-handler subprocesses.
    .{ .name = "tests-cli", .config = .{ .batch = 1 } },
    .{ .name = "lib-exports", .config = .{ .batch = 1 } },
    // libcrane's C API from C (tests/c_abi, GitHub #521): every test starts
    // Browsers through the library.
    .{ .name = "tests-c_abi", .config = .{ .batch = 1 } },
    .{ .name = "tests-codegen", .config = .{ .slow = &codegen_slow } },
};

// Slow tests: over 45 s alone on chat.local in Debug (lane tlaunch2,
// 2026-11-01, four at once); under a full build's load they took up to 3x.
const codegen_slow = [_][]const u8{
    // 82.7 s: every committed interface and mixin module.
    "ce_reactions_emission_test.test.every committed interface and mixin module's table matches its brackets",
};
/// tests-html's tests whose subject is real time (`SuiteConfig.tsan_skip`;
/// lane tsanfix1, with the integrator's ruling).
const html_tsan_skip = [_]DeclaredTest{
    .{ .name = "detplat1_virtual_time_test.test.virtual clock: a timer-heavy page runs far faster than real time (measured)", .reason = "the subject is real time: it measures how much faster than real time a virtual clock runs a timer-heavy page, and ThreadSanitizer's slowdown is that measurement" },
};

const html_slow = [_][]const u8{
    // 74.6, 78.9 and 50.4 s: 300,000 live ranges; two Browsers churning.
    "rangeuaf_live_range_walk_test.test.removing a node after 300,000 ranges were made in it moves every live range it holds",
    "rangeuaf_live_range_walk_test.test.splitting text after 300,000 ranges were made in it moves every live range it holds",
    "rangeuaf_live_range_walk_test.test.two Browsers on two threads churn live ranges and walk their own lists at once",
    // 77.2 s: 1,000 dropped lists, two collections each.
    "nodeholds_cost_test.test.1,000 dropped querySelectorAll lists that rescued their trees retain nothing past two collections",
    // 77.0 s.
    "rc9_document_tasks_test.test.documents dropped inside one script stay bounded by the queue's high water, not by their number",
    // Lane flk4 item 8, 2026-11-23: chat2 gate (loaded) / alone on chat2 / server1 gate. Their work is
    // the claim - a script's names collected, 2,500 delete-joins - and std.testing.allocator is a small share
    // of it (`sample`: 15%, and the kept-edge test is on the churn allocator already).
    // 128 s / 55 s / 18.5 s.
    "nd2_name_lifetime_test.test.names made by script and collected leave the Browser's name table where it started",
    // 293 s / 25 s / 75 s.
    "mem1_kept_edge_teardown_test.test.a delete-join loop past the undo bound keeps no element.style object past its element",
    // Lane flakes7, GitHub #93, 2026-12-02: 6,000 delete-joins (3,000 in one callback, 3,000 spread) are its
    // claim. Alone on chat.local 52.6-53.1 s, all of it CPU on the test's thread (52.9 s user of 53.1 s);
    // gates: chat2 207.8 s and 234.7 s and one 300 s timeout (load ~10 on 8 cores), chat.local 65-193 s,
    // server1 70-102 s. `sample`: 92% under execCommand('delete'); ~25% Debug-only self-checks
    // (Instance.stateByScan's oracle 18%, the style cache's selfCheck 5.5%); 48% the editing spec's move
    // preserving ranges, a walk over every live Range per move, which grows with the dead Ranges awaiting a
    // collection (100 joins: 461 ms beside ~700 live ranges, 1,409 ms beside 2,000-4,300). Blink walks
    // every Range on each removal too, and keeps a dead one until a GC clears it (Document `ranges_`, a
    // HeapHashSet<WeakMember<Range>>, document.h:2923-2924; Document::NodeChildrenWillBeRemoved
    // document.cc:6534; Range::NodeWillBeRemoved range.cc:1448-1494; chromium 9f156fabb40). No wait: on
    // server1, 49.4 s alone; on one CPU beside 3 busy loops 209.6 s, beside 7 busy loops 420.3 s (300 s:
    // the timeout), its CPU 52 s each time - wall time is its CPU share.
    "perf1_garbage_weight_test.test.3,000 delete-joins in one timer callback peak within 2.5x of the same joins spread over callbacks of 100",
};

// tests-dom's slow tests (lane flk4 item 8, 2026-11-23): chat2 gate (loaded) / alone on chat2 /
// server1 gate. A crash-safety depth (3,000 levels) and a million-name lifetime claim are their subject,
// so their sizes stay; a loaded gate stretches them toward the 300 s timeout.
const dom_slow = [_][]const u8{
    // 281 s / 26 s / 42 s.
    "crash1_range_depth_test.test.cloneContents: a start and an end 3,000 levels deep clone as two chains, the tree untouched",
    // 161 s and 160 s / - / 17 s and 18 s.
    "crash1_range_depth_test.test.extractContents: a start 3,000 levels below the common ancestor comes out as one clone chain",
    "crash1_range_depth_test.test.extractContents: an end 3,000 levels below the common ancestor comes out as one clone chain",
    // 118 s / 12 s / 28 s (already on the churn allocator).
    "nd2_element_name_test.test.a million createElement('x-' + i), each dropped, leave the Browser's name table and memory where they started",
};

/// The row of the suite `name`: the engine adapter's own test directory's
/// is its build file's (`facts.tests`), every other `suite_configs`'.
fn suiteConfig(engine: *const engine_build.Engine, name: []const u8) SuiteConfig {
    if (engine.facts.tests) |tests| if (test_suites.isSuiteOf(name, tests.dir)) return tests.suite;
    for (suite_configs) |entry| if (std.mem.eql(u8, entry.name, name)) return entry.config;
    return .{};
}

/// Runs the test executable `test_exe` - the ONE way build.zig runs a test
/// executable. `name` names the suite: its result file
/// tmp/test-launch/<name>.jsonl (the next run's timings, for the
/// longest-first claim order), its row in `suite_configs` (`config_name`,
/// when that differs: a -Dtest-file executable takes its directory's), and
/// its step, "test <name>". The step is a `zig_test` Run of the launcher, so
/// it caches like a test executable's own run (unless -Dlaunch-seed=random).
/// The caller adds it to its own step; `test-launch` gets the ones `test`
/// reaches.
fn addSuiteRun(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, config_name: ?[]const u8) *std.Build.Step.Run {
    return addSuiteRunWith(b, launch, test_exe, name, config_name, &.{});
}

/// `addSuiteRun` for an executable that holds several suites (`OneBinary`):
/// each of `groups` keeps its own row of suite_configs, keyed by its tests'
/// name prefix (`addGroupArgs`).
fn addSuiteRunWith(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, config_name: ?[]const u8, groups: []const SuiteGroup) *std.Build.Step.Run {
    // `check-tests` compiles what the launcher would run.
    launch.check_tests.dependOn(&test_exe.step);
    const config = suiteConfig(launch.engine, config_name orelse name);
    // Whether this executable can run the many-Browsers variant's busy
    // Browser: -Dmany-browsers, and it links the engine and the browser module. The
    // others run as usual under -Dmany-browsers, and say nothing about it.
    const many_browsers = useCraneTestRunner(b, test_exe, launch.engine, name, config.state_checks, config.standalone_runtime, groups, launch.many_browsers, launch.log_level);
    const run = b.addRunArtifact(launch.launcher);
    run.setName(b.fmt("test {s}", .{name}));
    // The build runner speaks the test-runner protocol to the launcher.
    run.stdio = .zig_test;
    run.addArtifactArg(test_exe);
    run.addArg(b.fmt("--name={s}", .{name}));
    run.addArg(b.fmt("--batch={d}", .{launch.batch orelse config.batch}));
    if (config.jobs orelse launch.jobs) |jobs| run.addArg(b.fmt("--jobs={d}", .{jobs}));
    run.addArg(b.fmt("--launch-seed={s}", .{launch.seed}));
    run.addArg(b.fmt("--timeout={d}", .{launch.timeout}));
    if (!(launch.shuffle orelse config.shuffle)) run.addArg("--no-shuffle");
    for (config.slow) |slow| run.addArg(b.fmt("--slow={s}", .{slow}));
    if (launch.sanitize_thread) {
        run.addArg("--sanitize-thread");
        run.addPrefixedFileArg("--tsan-suppressions=", b.path("tools/test_launcher/tsan_suppressions.txt"));
        for (config.tsan_skip) |skip| {
            run.addArg(b.fmt("--tsan-skip={s}", .{skip.name}));
            run.addArg(b.fmt("--tsan-skip-reason={s}", .{skip.reason}));
        }
        // Line numbers in a race report: what the test executable's OS
        // side packages beside it (platform_build.afterTestBuild).
        platform_build.afterTestBuild(b, test_exe, run, name);
    }
    if (many_browsers) {
        run.addArg("--many-browsers");
        for (config.alone) |alone| {
            run.addArg(b.fmt("--alone={s}", .{alone.name}));
            run.addArg(b.fmt("--alone-reason={s}", .{alone.reason}));
        }
    }
    addGroupArgs(b, run, launch, groups, many_browsers, true);
    // A variant's TEMPORARY report-only row: every verdict printed and
    // recorded, the step passes (`VariantMode`).
    if ((many_browsers and config.many_browsers == .report) or (launch.sanitize_thread and config.sanitize_thread == .report)) run.addArg("--report-only");
    launch.test_exes.append(b.allocator, test_exe) catch @panic("OOM");
    launch.test_runs.append(b.allocator, run) catch @panic("OOM");
    // test-verify of a src/ file's inline tests, from the executable rooted
    // in its module (addSrcTestVerify); of a tool's or a runner module's,
    // from the executable `finishTestVerify` picks among these.
    if (groups.len == 0) if (test_exe.root_module.root_source_file) |root| switch (root) {
        .src_path => |p| if (p.owner == b) {
            if (std.mem.startsWith(u8, p.sub_path, "src/")) {
                addSrcTestVerify(b, launch, test_exe, name, std.fs.path.dirname(p.sub_path).?);
            } else if (isVerifyHostPath(p.sub_path)) {
                launch.verify.hosts.append(b.allocator, .{ .exe = test_exe, .name = name, .root = p.sub_path }) catch @panic("OOM");
            }
        },
        else => {},
    };
    // -Dtest-filter: run-time selection, so the executable stays the cached
    // one.
    for (launch.filters) |pattern| run.addArg(b.fmt("--filter={s}", .{pattern}));
    // Relative to the repository root, where tests open their fixtures. A
    // variant's results, and a filtered run's, beside the suite's own, never
    // over them: tmp/test-launch/<name>[.tsan][.many-browsers][.filtered].jsonl
    // (the timings stay the plain full run's).
    const variant = b.fmt("{s}{s}{s}", .{
        if (launch.sanitize_thread) ".tsan" else "",
        if (many_browsers) ".many-browsers" else "",
        if (launch.filters.len != 0) ".filtered" else "",
    });
    run.addArg(b.fmt("--out=tmp/test-launch/{s}{s}.jsonl", .{ name, variant }));
    run.addArg(b.fmt("--timings=tmp/test-launch/{s}.jsonl", .{name}));
    run.setCwd(b.path("."));
    addSuiteRuntimeInputs(b, run, launch, config_name orelse name, groups);
    // A fresh seed every run must run every time.
    if (std.mem.eql(u8, launch.seed, "random")) run.has_side_effects = true;
    return run;
}

/// Whether `name` (or any joined member in `groups`, under -Dtest-binaries=engine)
/// is the suite for `dir_path` (e.g. "tests/devtools").
fn suiteIncludesDir(name: []const u8, groups: []const SuiteGroup, dir_path: []const u8) bool {
    if (test_suites.isSuiteOf(name, dir_path)) return true;
    for (groups) |g| if (test_suites.isMemberOf(g.prefix, dir_path)) return true;
    return false;
}

/// Declare every checked-in file under `dir_path` as a Run-step input so an
/// edit to a fixture, spec or generated file invalidates the suite's cached
/// test pass, while tracking every listed directory in `ConfigureInputs` so
/// `check-configure-cache` stays green and an added/removed file reconfigures.
fn addRunInputTree(b: *std.Build, run: *std.Build.Step.Run, inputs: *ConfigureInputs, dir_path: []const u8) void {
    const allocator = b.allocator;
    const io = b.graph.io;
    var dir = b.root.root_dir.handle.openDir(io, dir_path, .{ .iterate = true }) catch |err| switch (err) {
        error.FileNotFound => {
            inputs.absent(b, dir_path);
            return;
        },
        else => std.debug.panic("build.zig: cannot open runtime input directory {s}: {s}", .{ dir_path, @errorName(err) }),
    };
    defer dir.close(io);

    inputs.directory(b, dir_path);
    var files: std.ArrayList([]const u8) = .empty;
    var walker = dir.walk(allocator) catch @panic("OOM");
    defer walker.deinit();
    while (walker.next(io) catch |err| std.debug.panic("build.zig: cannot walk {s}: {s}", .{ dir_path, @errorName(err) })) |entry| {
        const rel = b.fmt("{s}/{s}", .{ dir_path, entry.path });
        switch (entry.kind) {
            .directory => inputs.directory(b, rel),
            .file => {
                const base = std.fs.path.basename(entry.path);
                if (std.mem.startsWith(u8, base, ".") or std.mem.endsWith(u8, base, ".tmp")) continue;
                files.append(allocator, rel) catch @panic("OOM");
            },
            else => {},
        }
    }
    std.mem.sort([]const u8, files.items, {}, struct {
        fn lessThan(_: void, a: []const u8, c: []const u8) bool {
            return std.mem.lessThan(u8, a, c);
        }
    }.lessThan);
    for (files.items) |file| run.addFileInput(b.path(file));
}

/// Checked-in repository files and trees that a test suite opens at run time
/// (`readFileAlloc` / `openFile` / `openDir`), so changing any of them re-runs
/// the suite instead of answering from Zig's cached Run step (lane a11y1 found
/// the gap on tests/wpt_0_1_worklist.txt; lane hygiene1 audited every suite).
/// Upstream submodule fixtures under tests/wpt/ are intentionally omitted:
/// worktrees leave that submodule uninitialized, and tests reading it skip
/// when absent.
fn addSuiteRuntimeInputs(b: *std.Build, run: *std.Build.Step.Run, launch: *const TestLaunch, suite_name: []const u8, groups: []const SuiteGroup) void {
    // tests/wpt_runner harness modules: config.zig reads the worklist,
    // build_compare.zig reads the build-differences table.
    if (std.mem.startsWith(u8, suite_name, "wpt_runner-")) {
        run.addFileInput(b.path("tests/wpt_0_1_worklist.txt"));
        run.addFileInput(b.path("tools/wpt_build_differences.txt"));
        run.addFileInput(b.path("tools/wpt_handle_leaks_baseline.txt"));
        run.addFileInput(b.path("tools/wpt_handle_unsettled.txt"));
        run.addFileInput(b.path("specs/w3c/webdriver2.md"));
    }
    // src/webdriver/keys.zig pins its keyboard tables against the cached
    // WebDriver spec (moved there from tests/wpt_runner/webdriver_keys.zig).
    if (std.mem.eql(u8, suite_name, "src-webdriver")) {
        run.addFileInput(b.path("specs/w3c/webdriver2.md"));
    }
    // Recorded Chrome traces in tests/devtools/fixtures/ and heap snapshots in tools/mcp_diff/fixtures/.
    if (suiteIncludesDir(suite_name, groups, "tests/devtools")) {
        addRunInputTree(b, run, launch.inputs, "tests/devtools/fixtures");
        addRunInputTree(b, run, launch.inputs, "tools/mcp_diff/fixtures");
    }
    // PEM trust-store fixtures in tests/fetch/fixtures/trust_store/ (the
    // content_coding fixtures are @embedFile'd and already tracked by compile).
    if (suiteIncludesDir(suite_name, groups, "tests/fetch")) {
        addRunInputTree(b, run, launch.inputs, "tests/fetch/fixtures/trust_store");
    }
    // BMP image fixtures read by fx1_image_mime_support_test and protocol_conformance_test.
    if (suiteIncludesDir(suite_name, groups, "tests/platform") or std.mem.startsWith(u8, suite_name, "platform_protocol_")) {
        addRunInputTree(b, run, launch.inputs, "tests/platform/fixtures");
    }
    // Codegen tests read tests/codegen/fixtures/, specs/idl/, specs/supplementary/,
    // and the generated WebIDL interfaces, mixins and callbacks.
    if (suiteIncludesDir(suite_name, groups, "tests/codegen")) {
        addRunInputTree(b, run, launch.inputs, "tests/codegen/fixtures");
        addRunInputTree(b, run, launch.inputs, "specs/idl");
        addRunInputTree(b, run, launch.inputs, "specs/supplementary");
        addRunInputTree(b, run, launch.inputs, "src/webidl/interfaces");
        addRunInputTree(b, run, launch.inputs, "src/webidl/mixins");
        addRunInputTree(b, run, launch.inputs, "src/webidl/callbacks");
        addRunInputTree(b, run, launch.inputs, "src/webidl/dictionaries");
    }
    // tests/infra includes repo-wide source checks (test_allocators_test scans
    // src/ and tests/; adapter script-compile check scans the engine adapter):
    // run every time, as the repo-wide lints do, rather than caching across edits.
    if (suiteIncludesDir(suite_name, groups, "tests/infra")) {
        run.has_side_effects = true;
    }
    // Engine adapter's test directory: test_process_test walks every source
    // file in the directory, including files not yet imported by a test root.
    if (launch.engine.facts.tests) |tests| {
        if (suiteIncludesDir(suite_name, groups, tests.dir)) {
            addRunInputTree(b, run, launch.inputs, tests.dir);
        }
    }
}

/// tools/src_test_reach.zig: the src/ test blocks no test step runs (lane
/// core1, 2026-11-24). `zig test` collects the tests of its root module's
/// files only, and only from a file something analyzes: html_core's 320 inline
/// tests ran nowhere (docs/lessons/testing-a-test-block-in-a-module-no-step-
/// roots-never-runs.md). Which files are analyzed is the executables' to say,
/// not the imports': every executable `addSuiteRun` was given whose root is
/// in src/ lists its tests (`test_launcher <exe> --list`, cached with the
/// executable), and the tool fails on any src/ file whose blocks none lists,
/// but for tools/src_test_reach_baseline.txt's. Part of `test` where it makes
/// every suite (`full`, no -Dtest-file); `check-src-tests` runs it alone, and
/// `check-src-tests -- --update` lowers the baseline. `not_built`: src/
/// directories this configuration compiles nothing of.
fn addSrcTestReach(b: *std.Build, launch: *const TestLaunch, test_step: *std.Build.Step, full: bool, whole: bool, not_built: []const []const u8) void {
    const module = b.createModule(.{
        .root_source_file = b.path("tools/src_test_reach.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const own_tests = addSuiteRun(b, launch, b.addTest(.{ .root_module = module }), "tools-src_test_reach", null);
    test_step.dependOn(&own_tests.step);
    b.step("test-src-test-reach", "Run tools/src_test_reach.zig's own tests").dependOn(&own_tests.step);

    const check_step = b.step("check-src-tests", "Fail on a src/ test block no test step runs (tools/src_test_reach.zig; -- --update lowers its baseline)");
    if (!(full and whole)) {
        check_step.dependOn(&b.addFail("check-src-tests: needs every suite - no -Dspec (or -Dspec=all) and no -Dtest-file").step);
        return;
    }
    const exe = b.addExecutable(.{ .name = "src_test_reach", .root_module = module });
    // The check `test` runs (never with --update), and the named step's,
    // which takes `-- --update` or `-- --list`.
    const check = b.addRunArtifact(exe);
    check.setName("check src/ test blocks run");
    const by_hand = b.addRunArtifact(exe);
    for ([_]*std.Build.Step.Run{ check, by_hand }) |run| {
        // It reads src/ and the baseline, which the build graph does not track.
        run.has_side_effects = true;
        run.setCwd(b.path("."));
        for (not_built) |dir| run.addArg(b.fmt("--not-built={s}", .{dir}));
    }
    var listed: std.ArrayList(*std.Build.Step.Compile) = .empty;
    for (launch.test_exes.items) |test_exe| {
        const root = test_exe.root_module.root_source_file orelse continue;
        const sub_path = switch (root) {
            .src_path => |p| if (p.owner == b) p.sub_path else continue,
            else => continue,
        };
        if (!std.mem.startsWith(u8, sub_path, "src/")) continue;
        // One listing per executable.
        if (std.mem.indexOfScalar(*std.Build.Step.Compile, listed.items, test_exe) != null) continue;
        listed.append(b.allocator, test_exe) catch @panic("OOM");
        const list = b.addRunArtifact(launch.launcher);
        list.setName(b.fmt("list the tests of {s} ({s})", .{ test_exe.name, sub_path }));
        list.addArtifactArg(test_exe);
        list.addArg("--list");
        const names = list.captureStdOut(.{});
        const arg = b.fmt("--suite={s}=", .{std.fs.path.dirname(sub_path).?});
        check.addPrefixedFileArg(arg, names);
        by_hand.addPrefixedFileArg(arg, names);
    }
    by_hand.addPassthruArgs();
    check_step.dependOn(&by_hand.step);
    test_step.dependOn(&check.step);
}

/// The launcher arguments of the member suites of a one-binary executable
/// (`SuiteGroup`): each one's batch size (`--group`; -Dlaunch-batch
/// overrides every one, so batch 0 is still each suite in one process), its
/// slow, alone and tsan_skip names with its prefix, and `--plain` for one
/// whose own executable linked no engine. `batches`: false for test-verify,
/// which runs its own shapes.
fn addGroupArgs(b: *std.Build, run: *std.Build.Step.Run, launch: *const TestLaunch, groups: []const SuiteGroup, many_browsers: bool, batches: bool) void {
    for (groups) |g| {
        if (batches) run.addArg(b.fmt("--group={s}={d}", .{ g.prefix, launch.batch orelse g.config.batch }));
        for (g.config.slow) |slow| run.addArg(b.fmt("--slow={s}{s}", .{ g.prefix, slow }));
        if (launch.sanitize_thread) for (g.config.tsan_skip) |skip| {
            run.addArg(b.fmt("--tsan-skip={s}{s}", .{ g.prefix, skip.name }));
            run.addArg(b.fmt("--tsan-skip-reason={s}", .{skip.reason}));
        };
        if (many_browsers) {
            if (g.plain) run.addArg(b.fmt("--plain={s}", .{g.prefix}));
            for (g.config.alone) |alone| {
                run.addArg(b.fmt("--alone={s}{s}", .{ g.prefix, alone.name }));
                run.addArg(b.fmt("--alone-reason={s}", .{alone.reason}));
            }
        }
    }
}

/// Builds `test_exe` with the Crane test runner (tests/test_runner/): Zig's
/// server-mode runner, which the launcher and the build runner speak to as
/// before, with a process-state check around every test - a digest of the
/// process's state before and after it, and a test that leaves a change
/// fails by the field's name (the approved test plan,
/// tmp/plans/test-launcher-design.md sections 2 and 3).
///
/// The runner reads only what the executable links: its directory is copied
/// beside a generated `suite.zig` that names the root module's own imports
/// it may read - every import whose root is a `src/<dir>/root.zig`, keyed by
/// that directory - and the engine only where the root module links it.
/// Zig gives a custom test runner a copy of the root module's imports, so
/// the runner's `@import("dom")` is the executable's own dom. And
/// tools/global_state_baseline.txt, lint-global-state's inventory, from which
/// the runner makes its table of global variables.
///
/// `many_browsers` (-Dmany-browsers): the runner may run the busy Browser of
/// the many-Browsers variant (tests/test_runner/neighbour.zig) - `browser`,
/// where the executable imports the browser module and links the engine. Returns
/// whether it can. `standalone`: who makes the standalone runtime
/// (`StandaloneRuntime`), which decides how the runner compares it.
/// `members`: the member suites of a joined executable (`OneBinary`,
/// -Dtest-binaries=engine), each with its own row: the runner judges a test by
/// its member's StandaloneRuntime, found by the test's name prefix (lane
/// onebin3: the engine adapter's own suite's .process_start had no
/// per-member path, so its tests read as leavers in the joined "tests"
/// executable). Empty for an
/// executable of one suite, which keeps `standalone` for every test.
///
/// What it says of the engine and of the busy Browser (`suite_engine_line`,
/// `suite_browser_line`) is what the build did - it linked the engine into
/// the executable, it gave it the browser module - whatever the flags, and
/// `check-suite-facts` holds it to that.
///
/// `log_level` (-Dtest-log-level): the runner's `std_options.log_level`, the
/// level below which every `std.log` call is compiled out, and the level it
/// prints at while a test runs (`testing.log_level`). Unset, a test
/// executable compiles its logs at .info - no `log.debug` site is analysed,
/// though a Debug build's default would compile all of them (lane
/// compiletime1) - and prints at .warn, as it always has. A test may lower
/// `testing.log_level` to .info and read info logs; to read debug logs, build
/// with -Dtest-log-level=debug, which compiles and prints them. The WPT
/// runner, the library and the tools keep their own levels.
/// suite.zig's line for a test executable that links the engine, and its line
/// for one that can run the many-Browsers variant's busy Browser
/// (`useCraneTestRunner` writes them; `check-suite-facts` counts them in the
/// build's configurations).
const suite_engine_line = "pub const engine: ?type = @import(\"engine\");";
const suite_browser_line = "pub const browser: ?type = @import(\"browser\");";
/// suite.zig's line for a test executable that imports the platform: the
/// runner makes the platform's part of the process start before any thread,
/// as every host's main does (platform.initializeBeforeThreadCreation).
const suite_platform_line = "pub const platform: ?type = @import(\"platform\");";

/// suite.zig's reference to the engine adapter's module, in an executable
/// that links the engine (`useCraneTestRunner`, queue 43), and the import it
/// names.
const suite_adapter_import = "engine_adapter";
const suite_adapter_line = "// The engine adapter's root, whose comptime block names its exports.\ncomptime {\n    _ = @import(\"" ++ suite_adapter_import ++ "\");\n}\n";

/// The module `root` imports as `name`, or the first that one of its imports
/// - and theirs - imports as `name`; null when none does.
fn findImportByName(gpa: std.mem.Allocator, root: *std.Build.Module, name: []const u8) ?*std.Build.Module {
    if (root.import_table.get(name)) |m| return m;
    var seen: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
    defer seen.deinit(gpa);
    var stack: std.ArrayList(*std.Build.Module) = .empty;
    defer stack.deinit(gpa);
    stack.appendSlice(gpa, root.import_table.values()) catch @panic("OOM");
    while (stack.pop()) |m| {
        if ((seen.getOrPut(gpa, m) catch @panic("OOM")).found_existing) continue;
        if (m.import_table.get(name)) |found| return found;
        stack.appendSlice(gpa, m.import_table.values()) catch @panic("OOM");
    }
    return null;
}

/// The module among `root`'s imports, and theirs, whose root file is
/// `sub_path` (relative to the build root); null when none is.
fn findModuleByRoot(gpa: std.mem.Allocator, root: *std.Build.Module, sub_path: []const u8) ?*std.Build.Module {
    var seen: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
    defer seen.deinit(gpa);
    var stack: std.ArrayList(*std.Build.Module) = .empty;
    defer stack.deinit(gpa);
    stack.appendSlice(gpa, root.import_table.values()) catch @panic("OOM");
    while (stack.pop()) |m| {
        if ((seen.getOrPut(gpa, m) catch @panic("OOM")).found_existing) continue;
        if (m.root_source_file) |source| if (source == .src_path and std.mem.eql(u8, source.src_path.sub_path, sub_path)) return m;
        stack.appendSlice(gpa, m.import_table.values()) catch @panic("OOM");
    }
    return null;
}

/// One configure of this build root with `flags` and this build's engine -
/// nothing is built: the file the path of its binary configuration is printed
/// into. `display`: the flags as a check's report names them.
const FlaggedConfiguration = struct {
    display: []const u8,
    path_file: std.Build.LazyPath,

    fn of(b: *std.Build, engine: *const engine_build.Engine, flags: []const []const u8) FlaggedConfiguration {
        const display = std.mem.join(b.allocator, " ", flags) catch @panic("OOM");
        const configure = b.addSystemCommand(&.{ b.graph.zig_exe, "build", "--print-configuration-path", b.fmt("-Dengine={t}", .{engine.name}) });
        configure.setName(b.fmt("configure this build with {s}", .{if (flags.len == 0) "no flag" else display}));
        configure.addArgs(flags);
        // The parent's local cache; the global one travels in the
        // environment (the build command takes no --global-cache-dir).
        configure.addArg("--cache-dir");
        configure.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
        configure.setCwd(b.path("."));
        // The sub-configure decides; this step always asks it.
        configure.has_side_effects = true;
        return .{ .display = display, .path_file = configure.captureStdOut(.{}) };
    }
};

/// A check that `needle`, a text this file writes into a generated file, is
/// in each of `configurations` equally often, and in each at least once
/// (tools/configurations_agree.zig, built as `tool`): the fact it stands for
/// - `what`, for the report - does not depend on the flags that tell the
/// configurations apart.
fn addConfigurationsAgree(b: *std.Build, tool: *std.Build.Step.Compile, what: []const u8, needle: []const u8, configurations: []const FlaggedConfiguration) *std.Build.Step.Run {
    const check = b.addRunArtifact(tool);
    check.setName(b.fmt("configurations agree: {s}", .{what}));
    check.addArg(b.fmt("--what={s}", .{what}));
    check.addArg(b.fmt("--needle={s}", .{needle}));
    for (configurations) |configuration| {
        check.addArg(b.fmt("--name={s}", .{configuration.display}));
        check.addFileArg(configuration.path_file);
    }
    check.setCwd(b.path("."));
    // The configurations are read through the paths the captures hold, which
    // the build graph does not track.
    check.has_side_effects = true;
    return check;
}

/// Fail `check` for each Run step `top` reaches that carries an environment
/// map of its own. `Run.setEnvironmentVariable` (and `getEnvMap`) copies the
/// WHOLE configure-time environment into the configuration, and Zig 0.17's
/// configure cache does not key on the environment: a cached configuration
/// hands every later build the environment of the build that configured it
/// (`CRANE_TEST_STATE=report` on a later run would not reach that step). A
/// variable a program needs is passed as its argument instead - the test
/// launcher's `--child-env=NAME=VALUE` sets it in the processes it starts
/// (lane cfg1).
fn checkNoEnvironmentCopies(b: *std.Build, check: *std.Build.Step) void {
    var seen: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    var stack: std.ArrayList(*std.Build.Step) = .empty;
    for (b.top_level_steps.values()) |top| stack.append(b.allocator, &top.step) catch @panic("OOM");
    while (stack.pop()) |step| {
        if ((seen.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        if (step.cast(std.Build.Step.Run)) |run| if (run.environ_map != null) check.dependOn(&b.addFail(b.fmt(
            "the Run step '{s}' carries the configure-time environment (Run.setEnvironmentVariable copies all of it, and a cached configuration replays it): pass the variable as an argument instead (the test launcher's --child-env=NAME=VALUE)",
            .{step.name},
        )).step);
        for (step.dependencies.items) |dependency| stack.append(b.allocator, dependency) catch @panic("OOM");
    }
}

/// Fail `check` for each compile one of whose modules is built for a target
/// other than the compile's own (GitHub #458). Zig builds every module of a
/// compilation in one program, and the self-hosted x86_64 backend keeps the
/// stack aligned for the code it emits: a module built for a baseline CPU
/// keeps its frames 16-byte aligned, and a caller of std built for the
/// native CPU then reaches an AVX store to a 32-byte stack slot on a 16-byte
/// boundary - a General protection fault (the codegen tool, a host program,
/// imported the build target's modules: under -Dcpu=baseline its check
/// crashed in std.mem.containsAtLeastScalar). A program built for the host
/// imports modules built for the host. Walks what the top-level steps reach;
/// a module that names no target takes its compile's.
fn checkOneTargetPerCompile(b: *std.Build, check: *std.Build.Step) void {
    var seen: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    var stack: std.ArrayList(*std.Build.Step) = .empty;
    for (b.top_level_steps.values()) |top| stack.append(b.allocator, &top.step) catch @panic("OOM");
    while (stack.pop()) |step| {
        if ((seen.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        if (step.cast(std.Build.Step.Compile)) |compile| if (compile.root_module.resolved_target) |own| {
            var modules: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
            var pending: std.ArrayList(*std.Build.Module) = .empty;
            pending.appendSlice(b.allocator, compile.root_module.import_table.values()) catch @panic("OOM");
            while (pending.pop()) |module| {
                if ((modules.getOrPut(b.allocator, module) catch @panic("OOM")).found_existing) continue;
                if (module.resolved_target) |theirs| if (!sameTarget(b, own, theirs)) check.dependOn(&b.addFail(b.fmt(
                    "'{s}' is built for {s} but imports {s}, built for {s}: one program builds every module for its own target (GitHub #458; a host program imports modules built for b.graph.host)",
                    .{ compile.name, targetName(b, own), moduleRootName(b, module), targetName(b, theirs) },
                )).step);
                pending.appendSlice(b.allocator, module.import_table.values()) catch @panic("OOM");
            }
        };
        for (step.dependencies.items) |dependency| stack.append(b.allocator, dependency) catch @panic("OOM");
    }
}

/// `module` as a program built for the host imports it (GitHub #458): the
/// module itself when it is built for the host already or names no target
/// (then it takes its importer's), else a copy built for the host whose
/// imports are copied the same way - one copy per module (`copies`, which a
/// cycle of imports reaches again). Only a module of Zig code is copied - it
/// may link the C library, which each compile takes for its own target; one
/// that compiles C or links anything else belongs to its target, and the
/// configuration fails, naming it.
fn forHost(b: *std.Build, copies: *std.AutoHashMapUnmanaged(*std.Build.Module, *std.Build.Module), module: *std.Build.Module) *std.Build.Module {
    const target = module.resolved_target orelse return module;
    if (sameTarget(b, target, b.graph.host)) return module;
    if (copies.get(module)) |copy| return copy;
    if (module.link_objects.items.len != 0 or module.include_dirs.items.len != 0 or module.c_macros.items.len != 0 or
        module.lib_paths.items.len != 0 or module.frameworks.count() != 0 or module.link_libcpp == true)
        std.debug.panic("build.zig forHost: {s} compiles or links more than Zig code, so a host program cannot import a copy of it (GitHub #458)", .{moduleRootName(b, module)});
    const copy = b.createModule(.{
        .root_source_file = module.root_source_file,
        .target = b.graph.host,
        .optimize = module.optimize,
        .link_libc = module.link_libc,
        .single_threaded = module.single_threaded,
        .strip = module.strip,
        .unwind_tables = module.unwind_tables,
        .dwarf_format = module.dwarf_format,
        .code_model = module.code_model,
        .stack_protector = module.stack_protector,
        .stack_check = module.stack_check,
        .sanitize_c = module.sanitize_c,
        .sanitize_thread = module.sanitize_thread,
        .fuzz = module.fuzz,
        .valgrind = module.valgrind,
        .pic = module.pic,
        .red_zone = module.red_zone,
        .omit_frame_pointer = module.omit_frame_pointer,
        .error_tracing = module.error_tracing,
        .no_builtin = module.no_builtin,
    });
    copies.put(b.allocator, module, copy) catch @panic("OOM");
    var imports = module.import_table.iterator();
    while (imports.next()) |entry| copy.addImport(entry.key_ptr.*, forHost(b, copies, entry.value_ptr.*));
    return copy;
}

/// Whether two resolved targets build the same machine code: the same
/// triple (architecture, operating system and its versions, ABI), CPU model
/// and CPU features.
fn sameTarget(b: *std.Build, x: std.Build.ResolvedTarget, y: std.Build.ResolvedTarget) bool {
    return std.mem.eql(u8, targetName(b, x), targetName(b, y)) and x.result.cpu.features.eql(y.result.cpu.features);
}

/// A target as a report names it: Zig's triple and the CPU model.
fn targetName(b: *std.Build, target: std.Build.ResolvedTarget) []const u8 {
    return b.fmt("{s} ({s})", .{ target.result.zigTriple(b.allocator) catch @panic("OOM"), target.result.cpu.model.name });
}

/// Whether `run` runs an executable the engine was linked into - its
/// producer (`addRunArtifact`) or an artifact on its command line (the test
/// launcher runs a test executable that way) - by the build's own record of
/// its links (`Engine.isLinkedInto`).
fn runsEngine(run: *std.Build.Step.Run, engine: *const engine_build.Engine) bool {
    if (run.producer) |exe| if (engine.isLinkedInto(exe.root_module)) return true;
    for (run.argv.items) |arg| switch (arg) {
        .artifact => |a| if (engine.isLinkedInto(a.artifact.root_module)) return true,
        else => {},
    };
    return false;
}

/// Whether `a` and `b` name the same file a step generates.
fn sameGeneratedPath(a: std.Build.LazyPath, b: std.Build.LazyPath) bool {
    if (a != .generated or b != .generated) return false;
    return a.generated.index == b.generated.index and a.generated.up == b.generated.up and
        std.mem.eql(u8, a.generated.sub_path, b.generated.sub_path);
}

/// The Run steps every top-level step reaches that run an executable the
/// engine was linked into and read its startup data `inputs` when it starts:
/// all of them but the steps that MAKE that data (the snapshot generator's
/// runs, and whatever those depend on) - which would otherwise depend on
/// their own output.
fn startupDataReaders(b: *std.Build, engine: *const engine_build.Engine, inputs: []const std.Build.LazyPath) std.ArrayList(*std.Build.Step.Run) {
    var makers: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    var stack: std.ArrayList(*std.Build.Step) = .empty;
    for (inputs) |input| if (input == .generated) {
        stack.append(b.allocator, b.graph.generated_files.items[@backingInt(input.generated.index)]) catch @panic("OOM");
    };
    while (stack.pop()) |step| {
        if ((makers.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        stack.appendSlice(b.allocator, step.dependencies.items) catch @panic("OOM");
    }
    var readers: std.ArrayList(*std.Build.Step.Run) = .empty;
    var seen: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    for (b.top_level_steps.values()) |top| stack.append(b.allocator, &top.step) catch @panic("OOM");
    while (stack.pop()) |step| {
        if ((seen.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        if (step.cast(std.Build.Step.Run)) |run| {
            if (!makers.contains(step) and runsEngine(run, engine)) readers.append(b.allocator, run) catch @panic("OOM");
        }
        stack.appendSlice(b.allocator, step.dependencies.items) catch @panic("OOM");
    }
    return readers;
}

/// Whether `run` declares `input` among its file inputs.
fn declaresInput(run: *const std.Build.Step.Run, input: std.Build.LazyPath) bool {
    for (run.file_inputs.items) |declared| if (sameGeneratedPath(declared, input)) return true;
    return false;
}

/// Make each file of the engine's startup data (`inputs`, the adapter's
/// `StartupRequest.inputs`) an input of every Run step that runs an
/// executable the engine was linked into (`startupDataReaders`): the test
/// launcher's run of a test executable, the WPT runner's, gc_bench's, the
/// console's. Zig runs a step again when a declared input changes, so a
/// changed snapshot - another tree's tables, another engine build - reruns
/// every step that read the old one, instead of replaying its cached result
/// (GitHub #105). Called once every step exists, at the end of `build`.
fn declareStartupInputs(b: *std.Build, engine: *const engine_build.Engine, inputs: []const std.Build.LazyPath) void {
    for (startupDataReaders(b, engine, inputs).items) |run| {
        for (inputs) |input| if (!declaresInput(run, input)) run.addFileInput(input);
    }
}

/// Fail `check` naming every Run step that runs an executable the engine
/// was linked into and does not declare each file of the engine's startup
/// data (`inputs`, the adapter's `StartupRequest.inputs`) as an input: Zig
/// caches a Run step on its executable and its declared inputs, so such a
/// step replays a result made with ANOTHER snapshot when only the snapshot
/// changed - a test executable's run is cached on the executable's bytes
/// (the launcher's "digest" seed). GitHub #105; the step
/// check-startup-inputs, part of `test`.
fn checkStartupInputs(b: *std.Build, engine: *const engine_build.Engine, inputs: []const std.Build.LazyPath, check: *std.Build.Step) void {
    var missing: std.ArrayList(u8) = .empty;
    var count: usize = 0;
    for (startupDataReaders(b, engine, inputs).items) |run| {
        for (inputs) |input| if (!declaresInput(run, input)) {
            count += 1;
            missing.print(b.allocator, "\n  {s}", .{run.step.name}) catch @panic("OOM");
            break;
        };
    }
    if (count > 0) check.dependOn(&b.addFail(b.fmt(
        "{d} Run step(s) run an executable the engine was linked into without declaring the engine's startup data as an input, so a changed snapshot would replay their cached results (GitHub #105; build.zig declareStartupInputs):{s}",
        .{ count, missing.items },
    )).step);
}

/// Fail `check` naming every Compile step reachable from the steps `roots`
/// - through its dependencies and through the artifacts it links - that
/// links a Compile artifact built for another CPU architecture or OS (lane
/// infra1, queue 244, [ruling infra1-2]). A program built for the build
/// machine but linked with the target's libraries cannot link in a cross
/// build: GitHub #105 (merge 64576a980) made a release step's Run declare
/// the tests' startup data, which pulled in a startup-data generator built
/// for the build machine and linked like the target's programs, and the
/// nightly's cross build failed with 2,731 errors for three days before
/// anyone saw it, because only the nightly cross-builds. Configured with a
/// release target's flags (tools/release/targets.zig `checkArgs`), the step
/// fails at 64576a980 and passes at its parent, at configure time:
/// the step compiles and links nothing. tools/merge_gate.zig
/// requires it for each release target when a lane changes a release build's
/// graph. A configuration the roots reach no program from proves nothing,
/// and fails too.
/// The release library as one archive (GitHub #116): a Run of
/// tools/release/bundle_archive.zig (built for this machine) given `lib`'s
/// own archive, then every static library artifact and archive file its
/// module graph links (each artifact's own graph too), and the system
/// libraries and frameworks the graphs name. Answers the merged archive and
/// the link line file, and the system libraries and frameworks the line
/// names, known here: a program the build links against the archive (the C
/// API's own tests, tests/c_abi, GitHub #521) links what an embedder's
/// `$(cat crane-link.txt)` does.
fn libraryBundle(b: *std.Build, lib: *std.Build.Step.Compile) struct { archive: std.Build.LazyPath, link_line: std.Build.LazyPath, libs: []const []const u8, frameworks: []const []const u8 } {
    const tool = b.addExecutable(.{
        .name = "bundle_archive",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/release/bundle_archive.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    const run = b.addRunArtifact(tool);
    run.addArg(b.fmt("--zig={s}", .{b.graph.zig_exe}));
    const archive = run.addPrefixedOutputFileArg("--out=", "libcrane.a");
    const link_line = run.addPrefixedOutputFileArg("--link-line=", "crane-link.txt");
    // The library's own target, as Zig's triple: the tool decides what its C
    // library needs on the link line (GitHub #225); this file decides nothing.
    const lib_target = lib.rootModuleTarget();
    run.addArg(b.fmt("--target={s}", .{lib_target.zigTriple(b.allocator) catch @panic("OOM")}));
    run.addArtifactArg(lib);

    var compiles: std.ArrayList(*std.Build.Step.Compile) = .empty;
    var seen_compiles: std.AutoHashMapUnmanaged(*std.Build.Step.Compile, void) = .empty;
    var seen_modules: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
    var seen_names: std.StringHashMapUnmanaged(void) = .empty;
    var libs: std.ArrayList([]const u8) = .empty;
    var frameworks: std.ArrayList([]const u8) = .empty;
    compiles.append(b.allocator, lib) catch @panic("OOM");
    seen_compiles.put(b.allocator, lib, {}) catch @panic("OOM");
    var next_compile: usize = 0;
    while (next_compile < compiles.items.len) : (next_compile += 1) {
        var modules: std.ArrayList(*std.Build.Module) = .empty;
        modules.append(b.allocator, compiles.items[next_compile].root_module) catch @panic("OOM");
        var next: usize = 0;
        while (next < modules.items.len) : (next += 1) {
            const module = modules.items[next];
            if ((seen_modules.getOrPut(b.allocator, module) catch @panic("OOM")).found_existing) continue;
            for (module.import_table.values()) |imported| modules.append(b.allocator, imported) catch @panic("OOM");
            for (module.link_objects.items) |object| switch (object) {
                .other_step => |linked| {
                    if (linked.kind != .lib or linked.linkage != .static) continue;
                    if ((seen_compiles.getOrPut(b.allocator, linked) catch @panic("OOM")).found_existing) continue;
                    compiles.append(b.allocator, linked) catch @panic("OOM");
                    run.addArtifactArg(linked);
                },
                .static_path => |path| run.addFileArg(path),
                .system_lib => |system| {
                    const key = b.fmt("l:{s}", .{system.name});
                    if ((seen_names.getOrPut(b.allocator, key) catch @panic("OOM")).found_existing) continue;
                    run.addArg(b.fmt("--lib={s}", .{system.name}));
                    libs.append(b.allocator, system.name) catch @panic("OOM");
                },
                else => {},
            };
            for (module.frameworks.keys()) |framework| {
                const key = b.fmt("f:{s}", .{framework});
                if ((seen_names.getOrPut(b.allocator, key) catch @panic("OOM")).found_existing) continue;
                run.addArg(b.fmt("--framework={s}", .{framework}));
                frameworks.append(b.allocator, framework) catch @panic("OOM");
            }
        }
    }
    return .{ .archive = archive, .link_line = link_line, .libs = libs.items, .frameworks = frameworks.items };
}

/// `module` linked against a bundled libcrane (`libraryBundle`) as an
/// embedder links the release's: the archive, the system libraries and
/// frameworks its crane-link.txt names, libc, and crane.h on the include
/// path (GitHub #521).
fn linkLikeAnEmbedder(b: *std.Build, module: *std.Build.Module, target: std.Build.ResolvedTarget, bundle: anytype) void {
    module.link_libc = true;
    if (platform_build.prepareC(target)) |prepare| prepare.module(module);
    module.addIncludePath(b.path("include"));
    module.addObjectFile(bundle.archive);
    for (bundle.libs) |name| module.linkSystemLibrary(name, .{});
    for (bundle.frameworks) |name| module.linkFramework(name, .{});
}

fn checkCrossLinks(b: *std.Build, check: *std.Build.Step, roots: []const []const u8) void {
    var problems: std.ArrayList(u8) = .empty;
    var count: usize = 0;
    var programs: usize = 0;
    var absent: std.ArrayList(u8) = .empty;
    var stack: std.ArrayList(*std.Build.Step) = .empty;
    var seen: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    for (roots) |name| {
        if (b.top_level_steps.get(name)) |top| {
            stack.append(b.allocator, &top.step) catch @panic("OOM");
        } else absent.print(b.allocator, " {s}", .{name}) catch @panic("OOM");
    }
    while (stack.pop()) |step| {
        if ((seen.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        stack.appendSlice(b.allocator, step.dependencies.items) catch @panic("OOM");
        const compile = step.cast(std.Build.Step.Compile) orelse continue;
        programs += 1;
        const target = compile.rootModuleTarget();
        // The compilation's modules, read without Module.getGraph, which
        // caches its answer on the root module.
        var modules: std.ArrayList(*std.Build.Module) = .empty;
        var known: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
        modules.append(b.allocator, compile.root_module) catch @panic("OOM");
        known.put(b.allocator, compile.root_module, {}) catch @panic("OOM");
        var next: usize = 0;
        while (next < modules.items.len) : (next += 1) {
            const module = modules.items[next];
            for (module.import_table.values()) |imported| {
                if ((known.getOrPut(b.allocator, imported) catch @panic("OOM")).found_existing) continue;
                modules.append(b.allocator, imported) catch @panic("OOM");
            }
            for (module.link_objects.items) |object| switch (object) {
                .other_step => |linked| {
                    stack.append(b.allocator, &linked.step) catch @panic("OOM");
                    const other = linked.rootModuleTarget();
                    // An equality of the two targets' systems, never a branch
                    // on one: read from the graph, as lint-build asks.
                    const own_system = target.os;
                    const linked_system = other.os;
                    if (other.cpu.arch == target.cpu.arch and linked_system.tag == own_system.tag) continue;
                    count += 1;
                    problems.print(b.allocator, "\n  {s} ({t}-{t}) links {s} ({t}-{t})", .{ compile.name, target.cpu.arch, own_system.tag, linked.name, other.cpu.arch, linked_system.tag }) catch @panic("OOM");
                },
                else => {},
            };
        }
    }
    if (absent.items.len > 0 or programs == 0) {
        check.dependOn(&b.addFail(b.fmt("check-cross-links: the release steps reach no program in this configuration{s}{s}{s}, so it would prove nothing - is the engine unavailable for -Dtarget?", .{ if (absent.items.len > 0) " (absent:" else "", absent.items, if (absent.items.len > 0) ")" else "" })).step);
    } else if (count > 0) check.dependOn(&b.addFail(b.fmt(
        "check-cross-links: {d} link(s) of an artifact built for another target in the release steps' graph: a program links only artifacts of its own CPU architecture and OS, and a cross build cannot link the rest (lane infra1, queue 244):{s}",
        .{ count, problems.items },
    )).step);
}

fn useCraneTestRunner(b: *std.Build, test_exe: *std.Build.Step.Compile, engine: *const engine_build.Engine, name: []const u8, checks: StateChecks, standalone: StandaloneRuntime, members: []const SuiteGroup, many_browsers: bool, log_level: ?std.log.Level) bool {
    const root = test_exe.root_module;
    const wf = b.addWriteFiles();
    _ = wf.addCopyDirectory(b.path("tests/test_runner"), "", .{ .include_extensions = &.{".zig"} });
    _ = wf.addCopyFile(b.path("tools/global_state_baseline.txt"), "global_state_baseline.txt");

    var suite: std.Io.Writer.Allocating = .init(b.allocator);
    const w = &suite.writer;
    w.print(
        \\//! Generated by build.zig (useCraneTestRunner) for the test executable
        \\//! '{s}': what the Crane test runner may read. Do not edit.
        \\
        \\pub const name = "{s}";
        \\pub const Mode = enum {{ off, report, fail }};
        \\pub const mode: Mode = .{t};
        \\/// -Dtest-log-level, or null: the runner's log levels (runner.zig).
        \\pub const log_level_option: ?@import("std").log.Level = {s};
        \\/// Who makes the standalone runtime (tools/test_suites.zig StandaloneRuntime).
        \\pub const StandaloneRuntime = enum {{ per_test, process_start }};
        \\pub const standalone_runtime: StandaloneRuntime = .{t};
        \\/// A joined executable's member suites (build.zig -Dtest-binaries=engine):
        \\/// a test whose name starts with a member's prefix is judged by that
        \\/// member's own StandaloneRuntime - the longest prefix wins. Empty for an
        \\/// executable of one suite.
        \\pub const Member = struct {{ prefix: []const u8, standalone_runtime: StandaloneRuntime }};
        \\pub const members: []const Member = &.{{
        \\
    , .{ name, name, checks, if (log_level) |level| b.fmt(".{t}", .{level}) else "null", standalone }) catch @panic("OOM");
    for (members) |m| w.print("    .{{ .prefix = \"{s}\", .standalone_runtime = .{t} }},\n", .{ m.prefix, m.config.standalone_runtime }) catch @panic("OOM");
    w.writeAll(
        \\};
        \\
        \\/// The root module's imports rooted at src/<dir>/root.zig, by directory.
        \\pub const roots = .{
        \\
    ) catch @panic("OOM");
    // Every import rooted at a src/<dir>/root.zig - but, besides `dom` and
    // `runtime` (the counters' own, which import no other module's root as
    // a file), none whose directory holds another's: its root may import the
    // other's root as a file (src/webidl/root.zig imports codegen/root.zig,
    // the `codegen` module's root), and once the runner's import makes it
    // reachable that file would be in two modules - which the compile refuses
    // even where the tests themselves never imported the outer module.
    var dirs: std.ArrayList(struct { name: []const u8, dir: []const u8 }) = .empty;
    for (root.import_table.keys(), root.import_table.values()) |import_name, module| {
        const source = module.root_source_file orelse continue;
        if (source != .src_path) continue;
        const sub_path = source.src_path.sub_path;
        if (!std.mem.startsWith(u8, sub_path, "src/") or !std.mem.eql(u8, std.fs.path.basename(sub_path), "root.zig")) continue;
        dirs.append(b.allocator, .{ .name = import_name, .dir = b.fmt("{s}/", .{std.fs.path.dirname(sub_path).?}) }) catch @panic("OOM");
    }
    var has_dom = false;
    var has_runtime = false;
    outer: for (dirs.items) |entry| {
        const counters = (std.mem.eql(u8, entry.name, "dom") and std.mem.eql(u8, entry.dir, "src/dom/")) or
            (std.mem.eql(u8, entry.name, "runtime") and std.mem.eql(u8, entry.dir, "src/runtime/"));
        if (!counters) for (dirs.items) |other| {
            if (other.dir.len > entry.dir.len and std.mem.startsWith(u8, other.dir, entry.dir)) continue :outer;
        };
        w.print("    .{{ \"{s}\", @import(\"{s}\") }},\n", .{ entry.dir, entry.name }) catch @panic("OOM");
        if (std.mem.eql(u8, entry.name, "dom") and std.mem.eql(u8, entry.dir, "src/dom/")) has_dom = true;
        if (std.mem.eql(u8, entry.name, "runtime") and std.mem.eql(u8, entry.dir, "src/runtime/")) has_runtime = true;
    }
    w.writeAll("};\n\n") catch @panic("OOM");
    w.print("pub const dom: ?type = {s};\n", .{if (has_dom) "@import(\"dom\")" else "null"}) catch @panic("OOM");
    w.print("pub const runtime: ?type = {s};\n", .{if (has_runtime) "@import(\"runtime\")" else "null"}) catch @panic("OOM");
    const has_engine = root.import_table.get("engine") != null and engine.isLinkedInto(root);
    w.print("/// The engine, where the executable links it.\n{s}\n", .{if (has_engine) suite_engine_line else "pub const engine: ?type = null;"}) catch @panic("OOM");
    // The platform the executable's graph already holds - the root's own
    // import, or one of its imports' (an engine test's root imports the
    // engine, whose runtime imports the platform) - so the runner makes its
    // process start before any thread in every executable that has one
    // (platform.initializeBeforeThreadCreation, lane retain1). Never a second
    // copy: the module the graph holds is the one imported. After the roots
    // above, so the runner's state checks read nothing new.
    const platform_module = findImportByName(b.allocator, root, "platform");
    if (platform_module) |m| if (root.import_table.get("platform") == null) root.addImport("platform", m);
    w.print("/// The platform, where the executable's graph holds it.\n{s}\n", .{if (platform_module != null) suite_platform_line else "pub const platform: ?type = null;"}) catch @panic("OOM");
    const has_browser = many_browsers and root.import_table.get("browser") != null and engine.isLinkedInto(root);
    w.print("/// The browser module, for the many-Browsers variant's busy Browser\n/// (-Dmany-browsers, where the executable links the engine).\n{s}\n", .{if (has_browser) suite_browser_line else "pub const browser: ?type = null;"}) catch @panic("OOM");
    // The engine adapter's own `export fn`s (queue 43, lane tools3): an
    // executable that links the engine links the adapter's C++ side, which
    // calls them, and Zig compiles them only when something reaches the
    // adapter's root (its comptime block names them). A directory's
    // executable reached it through one of its files - tests/cli through
    // crane_cli_test.zig - and a file built alone (-Dtest-file) need not:
    // `-Dtest-file=tests/cli/mcp_flags_test.zig` failed to link. The runner
    // reaches it in every executable that links the engine, through the
    // module the executable's graph already holds (never a second copy).
    // After the roots above, so the runner's state checks read nothing new.
    if (engine.isLinkedInto(root)) if (findModuleByRoot(b.allocator, root, engine.facts.module_root)) |adapter| {
        root.addImport(suite_adapter_import, adapter);
        w.writeAll(suite_adapter_line) catch @panic("OOM");
    };
    _ = wf.add("suite.zig", suite.written());

    const runner = wf.getDirectory().path(b, "runner.zig");
    test_exe.test_runner = .{ .path = runner.dupe(b.graph), .mode = .server };
    runner.addStepDependencies(&test_exe.step);
    return has_browser;
}

/// Fails the configuration if any step runs a test executable other than
/// through `addSuiteRun`: a test the build runner runs directly gets no
/// timeout, no seeded order and no failure classification, and nothing
/// would say so. Then makes `test-launch` the launcher runs `test` reaches.
fn checkEveryTestRunsThroughTheLauncher(b: *std.Build, launch: *const TestLaunch, test_step: *std.Build.Step) void {
    var seen: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    var stack: std.ArrayList(*std.Build.Step) = .empty;
    for (b.top_level_steps.values()) |tls| stack.append(b.allocator, &tls.step) catch @panic("OOM");
    while (stack.pop()) |step| {
        if ((seen.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        if (step.cast(std.Build.Step.Run)) |run| if (run.producer) |producer| {
            if (producer.kind.isTest() and producer != launch.own_tests) std.debug.panic(
                "build.zig: step '{s}' runs test executable '{s}' directly; run it with addSuiteRun (tools/test_launcher)",
                .{ step.name, producer.name },
            );
        };
        for (step.dependencies.items) |dep| stack.append(b.allocator, dep) catch @panic("OOM");
    }

    seen.clearRetainingCapacity();
    stack.append(b.allocator, test_step) catch @panic("OOM");
    while (stack.pop()) |step| {
        if ((seen.getOrPut(b.allocator, step) catch @panic("OOM")).found_existing) continue;
        if (step.cast(std.Build.Step.Run)) |run| if (run.producer == launch.launcher) {
            launch.step.dependOn(step);
            continue;
        };
        for (step.dependencies.items) |dep| stack.append(b.allocator, dep) catch @panic("OOM");
    }
}

/// The impls' shared helpers, each a module of its own beside the impls
/// (src/webidl/impls/<name>.zig): an impl imports one by name, and it imports
/// what every impl imports - never an impl. They are the boundary rule 3's
/// debt (src/webidl/AGENTS.md: a shared helper belongs in src/dom, src/html
/// or its subsystem); a new one is not added here.
const impl_helper_names = [_][]const u8{ "cookie_values", "fetch_body", "history_documents", "navigation_entries", "node_filter" };

/// The impls, as src/webidl/impls/root.zig names them: one
/// `pub const <Name> = @import("<Name>");` line each. Read at configure time,
/// with the file a dependency of the configure cache (dependOnFileContents):
/// an edited root configures again, and nothing poisons the cache.
fn implModuleNames(b: *std.Build) []const []const u8 {
    const root = "src/webidl/impls/root.zig";
    b.dependOnFileContents(b.path(root));
    const text = b.root.root_dir.handle.readFileAlloc(b.graph.io, root, b.allocator, .limited(1 << 20)) catch |err|
        std.debug.panic("build.zig: cannot read {s}, the list of the impls: {s}", .{ root, @errorName(err) });
    var names: std.ArrayList([]const u8) = .empty;
    var lines = std.mem.splitScalar(u8, text, '\n');
    var number: usize = 0;
    while (lines.next()) |line| {
        number += 1;
        if (line.len == 0 or std.mem.startsWith(u8, line, "//")) continue;
        const prefix = "pub const ";
        const eq = std.mem.indexOf(u8, line, " = @import(\"") orelse "".len;
        const name = if (std.mem.startsWith(u8, line, prefix) and eq > prefix.len) line[prefix.len..eq] else "";
        if (name.len == 0 or !std.mem.eql(u8, line[eq..], b.fmt(" = @import(\"{s}\");", .{name})))
            std.debug.panic("build.zig: {s}:{d}: each line names one impl, `pub const <Name> = @import(\"<Name>\");`: {s}", .{ root, number, line });
        names.append(b.allocator, name) catch @panic("OOM");
    }
    return names.items;
}

/// One module per impl (src/webidl/AGENTS.md "The impls boundary"; design
/// 5.3 4b, lane impls9): the impl at src/webidl/impls/<Name>.zig is the root
/// of a module of its own, which imports what every impl imports - `impls`'
/// imports so far, moved off it - and the shared helpers, and no impl. The
/// impls module's root then imports only the impls, by name. So an impl
/// reaching another is a compile error: by name, no other impl is in its
/// imports; by path, the other's file already belongs to its own module.
/// Same cost in the program: Zig compiles every module of an artifact into
/// one unit either way.
fn addImplModules(b: *std.Build, impls: *std.Build.Module, target: std.Build.ResolvedTarget, names: []const []const u8) void {
    const arena = b.graph.arena;
    const shared = impls.import_table;
    var helpers: [impl_helper_names.len]*std.Build.Module = undefined;
    for (impl_helper_names, &helpers) |name, *helper| {
        helper.* = b.createModule(.{ .root_source_file = b.path(b.fmt("src/webidl/impls/{s}.zig", .{name})), .target = target });
        helper.*.import_table = shared.clone(arena) catch @panic("OOM");
    }
    // A helper may use another (navigation_entries uses history_documents).
    for (helpers) |helper| {
        for (impl_helper_names, helpers) |name, other| if (other != helper) helper.addImport(name, other);
    }
    var table: std.array_hash_map.String(*std.Build.Module) = .empty;
    for (names) |name| {
        const module = b.createModule(.{ .root_source_file = b.path(b.fmt("src/webidl/impls/{s}.zig", .{name})), .target = target });
        module.import_table = shared.clone(arena) catch @panic("OOM");
        for (impl_helper_names, helpers) |helper_name, helper| module.addImport(helper_name, helper);
        table.put(arena, b.graph.dupeString(name), module) catch @panic("OOM");
    }
    impls.import_table = table;
}

/// The roots of the generated layer (src/webidl/AGENTS.md, "The impls
/// boundary"): the only modules that may import an impl. Every interface,
/// namespace and mixin delegates to its own impl from here.
const generated_layer_roots = [_][]const u8{
    "src/webidl/interfaces/root.zig",
    "src/webidl/namespaces/root.zig",
    "src/webidl/mixins/root.zig",
};
const impls_dir_prefix = "src/webidl/impls/";
const impls_root_path = "src/webidl/impls/root.zig";

/// The source path of a module's root, as the boundary check names it.
fn moduleRootName(b: *std.Build, module: *const std.Build.Module) []const u8 {
    const root = module.root_source_file orelse return "(no root source file)";
    return switch (root) {
        .src_path => |p| p.sub_path,
        .generated => |g| b.fmt("(a generated file) {s}", .{g.sub_path}),
        else => "(a root outside the build root)",
    };
}

/// What a module is to the impls boundary, by its root.
const ImplsRole = enum {
    /// Rooted outside src/webidl/impls/ (the generated layer is told apart
    /// by `isGeneratedLayerModule`).
    outside,
    /// src/webidl/impls/root.zig: the module that imports every impl.
    impls_root,
    /// One impl (`addImplModules`) - or any other module rooted at a file
    /// of src/webidl/impls/ that is not a listed helper.
    impl,
    /// A shared helper of the impls (`impl_helper_names`).
    helper,
};

fn implsRole(module: *const std.Build.Module) ImplsRole {
    const root = module.root_source_file orelse return .outside;
    const sub_path = switch (root) {
        .src_path => |p| p.sub_path,
        else => return .outside,
    };
    if (!std.mem.startsWith(u8, sub_path, impls_dir_prefix)) return .outside;
    if (std.mem.eql(u8, sub_path, impls_root_path)) return .impls_root;
    const file = sub_path[impls_dir_prefix.len..];
    for (impl_helper_names) |helper| {
        if (file.len == helper.len + ".zig".len and std.mem.startsWith(u8, file, helper) and std.mem.endsWith(u8, file, ".zig")) return .helper;
    }
    return .impl;
}

/// Whether `importer` may import `imported` under the impls boundary: the
/// impls module only from the generated layer, an impl only from the impls
/// module, a helper only from an impl or a helper.
fn implsImportAllowed(importer: *const std.Build.Module, imported: *const std.Build.Module) bool {
    return switch (implsRole(imported)) {
        .outside => true,
        .impls_root => isGeneratedLayerModule(importer),
        .impl => implsRole(importer) == .impls_root,
        .helper => switch (implsRole(importer)) {
            .impl, .helper => true,
            .outside, .impls_root => false,
        },
    };
}

fn isGeneratedLayerModule(module: *const std.Build.Module) bool {
    const root = module.root_source_file orelse return false;
    return switch (root) {
        .src_path => |p| for (generated_layer_roots) |allowed| {
            if (std.mem.eql(u8, p.sub_path, allowed)) break true;
        } else false,
        else => false,
    };
}

/// The impls boundary, held by the module graph (src/webidl/AGENTS.md, "The
/// impls boundary"; lane impls9): the impls module is imported by the
/// generated layer only, each impl's module by the impls module only, and a
/// helper's by the impls and helpers only (`implsImportAllowed`). Walks every
/// compile a top-level step reaches and every module its root imports -
/// every graph, every test suite, every tool - and makes `step` fail, naming
/// each import that breaks it, under whatever name. Known here, once every
/// step exists. The compiler then rejects the rest: `@import("impls")`
/// anywhere else, or `@import("<Impl>")` in an impl ("no module named ...
/// available within module ..."); and a file cannot import an impl's file by
/// path - it lies outside the importer's module path, or it already belongs
/// to the impl's own module. Returns a module of the impl `sample` (the
/// first found) for the negative test's impl cases. Reads no file and runs
/// nothing: the configure cache is untouched.
fn checkImplsBoundary(b: *std.Build, step: *std.Build.Step, sample: []const u8) ?*std.Build.Module {
    const gpa = b.allocator;
    var seen: std.AutoHashMapUnmanaged(*std.Build.Step, void) = .empty;
    var stack: std.ArrayList(*std.Build.Step) = .empty;
    var modules: std.AutoArrayHashMapUnmanaged(*std.Build.Module, void) = .empty;
    for (b.top_level_steps.values()) |tls| stack.append(gpa, &tls.step) catch @panic("OOM");
    while (stack.pop()) |s| {
        if ((seen.getOrPut(gpa, s) catch @panic("OOM")).found_existing) continue;
        if (s.cast(std.Build.Step.Compile)) |compile| modules.put(gpa, compile.root_module, {}) catch @panic("OOM");
        for (s.dependencies.items) |dep| stack.append(gpa, dep) catch @panic("OOM");
    }
    // One line per importer, imported module and name: the graphs hold many
    // copies of one module (one per platform and runner mode).
    var lines: std.StringArrayHashMapUnmanaged(void) = .empty;
    var found: ?*std.Build.Module = null;
    const sample_path = b.fmt("{s}{s}.zig", .{ impls_dir_prefix, sample });
    var next: usize = 0;
    while (next < modules.count()) : (next += 1) {
        const module = modules.keys()[next];
        if (found == null and std.mem.eql(u8, moduleRootName(b, module), sample_path)) found = module;
        for (module.import_table.keys(), module.import_table.values()) |name, imported| {
            modules.put(gpa, imported, {}) catch @panic("OOM");
            if (implsImportAllowed(module, imported)) continue;
            lines.put(gpa, b.fmt("  {s} imports {s} as \"{s}\"", .{ moduleRootName(b, module), moduleRootName(b, imported), name }), {}) catch @panic("OOM");
        }
    }
    if (lines.count() == 0) return found;
    const sorted = lines.keys();
    std.mem.sort([]const u8, sorted, {}, struct {
        fn lessThan(_: void, l: []const u8, r: []const u8) bool {
            return std.mem.lessThan(u8, l, r);
        }
    }.lessThan);
    step.dependOn(&b.addFail(b.fmt(
        "the impls boundary (src/webidl/AGENTS.md): {d} import(s) it forbids - only the interfaces, namespaces and mixins modules import the impls module, only the impls module imports an impl, only an impl or a helper imports a helper:\n{s}",
        .{ sorted.len, std.mem.join(gpa, "\n", sorted) catch @panic("OOM") },
    )).step);
    return found;
}

/// One case of the impls boundary's negative test: a one-line file compiled
/// in a module whose import table is a COPY of `like`'s - a real module of
/// the graph, one that could be tempted to reach an impl - which passes only
/// when the compiler rejects the line with `expected` (`expect_errors`). The
/// error is found while the line is analysed: nothing is emitted or linked.
fn addImplsBoundaryCase(b: *std.Build, step: *std.Build.Step, target: std.Build.ResolvedTarget, case: []const u8, like: *std.Build.Module, line: []const u8, expected: []const u8) void {
    const files = b.addWriteFiles();
    const root = files.add(b.fmt("impls_boundary_{s}.zig", .{case}), b.fmt(
        \\//! The impls boundary's negative test (build.zig addImplsBoundaryCase):
        \\//! a file of a module that imports what {s}'s module imports.
        \\comptime {{
        \\    _ = {s};
        \\}}
        \\
    , .{ case, line }));
    const module = b.createModule(.{ .root_source_file = root, .target = target, .optimize = .Debug });
    module.import_table = like.import_table.clone(b.graph.arena) catch @panic("OOM");
    const object = b.addObject(.{ .name = b.fmt("impls-boundary-{s}", .{case}), .root_module = module });
    object.expect_errors = .{ .contains = expected };
    step.dependOn(&object.step);
}

/// The `test-verify` step and its files: -Dverify-files, else
/// -Dverify-base's git diff - asked at make time (build_probe verify-base),
/// which then builds `test-verify -Dverify-files=<the diff's files>` with
/// this build's -D options: which test executables test-verify builds
/// depends on the list, and a configure that ran git would poison Zig's
/// configure cache (`check-configure-cache`).
fn testVerifySelection(b: *std.Build, build_probe: *std.Build.Step.Compile) *TestVerify {
    const v = b.allocator.create(TestVerify) catch @panic("OOM");
    v.* = .{ .step = b.step("test-verify", "Verify new and changed tests: each test of the files -Dverify-files=<a,b> (or -Dverify-base=<ref>: git diff <ref>...HEAD) 10 times in one process and 5 times alone; with -Dsanitize-thread, once") };
    const files_option = b.option([]const u8, "verify-files", "test-verify: comma-separated tests/<dir>/**/*_test.zig files, or src/**/*.zig files with inline tests (repository-relative)");
    const base = b.option([]const u8, "verify-base", "test-verify: the git ref whose diff (<ref>...HEAD) names the changed test files, where there is a git checkout");
    var files: std.ArrayList([]const u8) = .empty;
    if (files_option) |list| {
        v.asked = true;
        var it = std.mem.tokenizeAny(u8, list, ", \n");
        while (it.next()) |file| files.append(b.allocator, file) catch @panic("OOM");
    } else if (base) |ref| {
        v.asked = true;
        const run = b.addRunArtifact(build_probe);
        run.setName(b.fmt("test-verify the test files git diff {s}...HEAD names", .{ref}));
        run.addArgs(&.{ "verify-base", b.fmt("--ref={s}", .{ref}), b.fmt("--zig={s}", .{b.graph.zig_exe}), "--" });
        // This build's -D options, but the two that name the files.
        for (b.user_input_options.keys(), b.user_input_options.values()) |name, value| {
            if (std.mem.eql(u8, name, "verify-base") or std.mem.eql(u8, name, "verify-files")) continue;
            switch (value) {
                .flag => run.addArg(b.fmt("-D{s}", .{name})),
                .scalar => |text| run.addArg(b.fmt("-D{s}={s}", .{ name, text })),
                .list => |list| for (list.items) |text| run.addArg(b.fmt("-D{s}={s}", .{ name, text })),
                // The command line makes none of these.
                .map, .lazy_path, .lazy_path_list => std.debug.panic("build.zig: -D{s}: an option the command line cannot give", .{name}),
            }
        }
        // The parent's local cache, as this file's other sub-builds (the
        // global one travels as ZIG_GLOBAL_CACHE_DIR in the environment).
        run.addArgs(&.{ "-j2", "--cache-dir" });
        run.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
        run.setCwd(b.path("."));
        // A verification is a run, never a cache hit.
        run.has_side_effects = true;
        run.stdio = .inherit;
        v.step.dependOn(&run.step);
    }
    v.files = files.items;
    v.matched = b.allocator.alloc(bool, files.items.len) catch @panic("OOM");
    @memset(v.matched, false);
    return v;
}

/// Adds the verify run of `test_exe`, the executable of the test directory
/// `dir_path` made of `files` (relative to it), for the verify files in it.
/// Test names start with the file's path in the directory, '/' as '.', no
/// `.zig`: "navigation.nav2h_indexes_test.test.<name>".
fn addTestVerify(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, dir_path: []const u8, files: []const []const u8) void {
    addTestVerifyIn(b, launch, test_exe, name, dir_path, files, .{ .prefix = "", .config = suiteConfig(launch.engine, name), .plain = false });
}

/// `addTestVerify` for one member suite of a one-binary executable
/// (`OneBinary`): its tests' names start with `group.prefix`, and its row of
/// suite_configs is `group.config`.
fn addTestVerifyIn(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, dir_path: []const u8, files: []const []const u8, group: SuiteGroup) void {
    const v = launch.verify;
    var prefixes: std.ArrayList([]const u8) = .empty;
    for (v.files, v.matched) |file, *matched| {
        if (!std.mem.startsWith(u8, file, dir_path) or file.len <= dir_path.len + 1 or file[dir_path.len] != '/') continue;
        const rel = file[dir_path.len + 1 ..];
        for (files) |f| {
            if (!std.mem.eql(u8, f, rel)) continue;
            matched.* = true;
            const stem = rel[0 .. rel.len - ".zig".len];
            const dotted = b.allocator.dupe(u8, stem) catch @panic("OOM");
            std.mem.replaceScalar(u8, dotted, '/', '.');
            prefixes.append(b.allocator, b.fmt("{s}{s}.test.", .{ group.prefix, dotted })) catch @panic("OOM");
        }
    }
    if (prefixes.items.len == 0) return;
    const run = b.addRunArtifact(launch.launcher);
    run.setName(b.fmt("test-verify {s}", .{name}));
    run.addArtifactArg(test_exe);
    run.addArg(b.fmt("--name={s}", .{name}));
    for (prefixes.items) |prefix| run.addArg(b.fmt("--verify={s}", .{prefix}));
    if (launch.sanitize_thread) {
        // "Once under -Dsanitize-thread": the instrumented build is the
        // slow one, and a race needs no repetition to be seen.
        run.addArgs(&.{ "--verify-batched=1", "--verify-alone=0", "--sanitize-thread" });
        run.addPrefixedFileArg("--tsan-suppressions=", b.path("tools/test_launcher/tsan_suppressions.txt"));
    }
    if (launch.many_browsers) run.addArg("--many-browsers");
    // The row's names (tsan_skip, alone, slow), with the member's prefix.
    addGroupArgs(b, run, launch, &.{group}, launch.many_browsers, false);
    if (launch.jobs) |jobs| run.addArg(b.fmt("--jobs={d}", .{jobs}));
    run.addArg(b.fmt("--timeout={d}", .{launch.timeout}));
    run.addArg(b.fmt("--out=tmp/test-launch/{s}.verify{s}.jsonl", .{ name, if (launch.sanitize_thread) ".tsan" else "" }));
    run.setCwd(b.path("."));
    // A verification is a run, never a cache hit.
    run.has_side_effects = true;
    run.stdio = .inherit;
    v.step.dependOn(&run.step);
}

/// `addTestVerify` for an executable rooted in src/ (lane core1): every
/// verify file under its root's directory, `dir_path`, by its test names'
/// prefix there ("parser.tokenizer.test."). A file there may be another
/// module's - src/html holds html_core's root.zig and html's full.zig - so a
/// prefix this executable has no test of is not a failure
/// (`--verify-may-miss`): the module that owns the file verifies it, and
/// tools/src_test_reach.zig holds that one runs every src/ test.
fn addSrcTestVerify(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, dir_path: []const u8) void {
    const v = launch.verify;
    var prefixes: std.ArrayList([]const u8) = .empty;
    for (v.files, v.matched) |file, *matched| {
        if (!std.mem.endsWith(u8, file, ".zig")) continue;
        if (!std.mem.startsWith(u8, file, dir_path) or file.len <= dir_path.len + 1 or file[dir_path.len] != '/') continue;
        matched.* = true;
        const rel = file[dir_path.len + 1 .. file.len - ".zig".len];
        const dotted = b.allocator.dupe(u8, rel) catch @panic("OOM");
        std.mem.replaceScalar(u8, dotted, '/', '.');
        prefixes.append(b.allocator, b.fmt("{s}.test.", .{dotted})) catch @panic("OOM");
    }
    if (prefixes.items.len == 0) return;
    const run = b.addRunArtifact(launch.launcher);
    run.setName(b.fmt("test-verify {s}", .{name}));
    run.addArtifactArg(test_exe);
    run.addArg(b.fmt("--name={s}", .{name}));
    for (prefixes.items) |prefix| run.addArg(b.fmt("--verify={s}", .{prefix}));
    run.addArg("--verify-may-miss");
    if (launch.sanitize_thread) {
        run.addArgs(&.{ "--verify-batched=1", "--verify-alone=0", "--sanitize-thread" });
        run.addPrefixedFileArg("--tsan-suppressions=", b.path("tools/test_launcher/tsan_suppressions.txt"));
    }
    if (launch.many_browsers) run.addArg("--many-browsers");
    addGroupArgs(b, run, launch, &.{.{ .prefix = "", .config = suiteConfig(launch.engine, name), .plain = false }}, launch.many_browsers, false);
    if (launch.jobs) |jobs| run.addArg(b.fmt("--jobs={d}", .{jobs}));
    run.addArg(b.fmt("--timeout={d}", .{launch.timeout}));
    run.addArg(b.fmt("--out=tmp/test-launch/{s}.verify{s}.jsonl", .{ name, if (launch.sanitize_thread) ".tsan" else "" }));
    run.setCwd(b.path("."));
    // A verification is a run, never a cache hit.
    run.has_side_effects = true;
    run.stdio = .inherit;
    v.step.dependOn(&run.step);
}

/// Where test-verify verifies a tool's or a runner module's file
/// (`verifyHostTargets`): one executable and the name prefix of the file's
/// tests there.
const VerifyTarget = struct { host: VerifyHost, prefix: []const u8 };

/// The executable, among `hosts`, that verifies `file` (tools/** or
/// tests/wpt_runner/, whose tests live in the module - lane gatefix2):
/// 1. the executables rooted at the file itself: its tests are
///    "<stem>.test.<name>" there (tools/merge_gate.zig: merge_gate.test.);
/// 2. else the one executable rooted in the deepest directory above the
///    file that holds any: the file's path from that directory, dotted
///    (tools/perf_bench/cost.zig in tools-perf_bench: cost.test.).
/// Either is strict: a root that does not reach the file has no test of
/// its prefix, and the launcher fails the step. A directory with several
/// roots, none of them the file, cannot say which of them holds its tests:
/// the answer is null and `why` says to root a suite at the file - so no
/// file is ever verified by a run that may find nothing of it (the
/// `--verify-may-miss` of a src/ module root).
fn verifyHostTargets(b: *std.Build, hosts: []const VerifyHost, file: []const u8, why: *[]const u8) ?[]const VerifyTarget {
    var out: std.ArrayList(VerifyTarget) = .empty;
    for (hosts) |h| if (std.mem.eql(u8, h.root, file)) {
        out.append(b.allocator, .{ .host = h, .prefix = b.fmt("{s}.test.", .{std.fs.path.stem(file)}) }) catch @panic("OOM");
    };
    if (out.items.len > 0) return out.items;
    // The launcher cannot verify itself ([ruling gatefix2-3]): its own tests
    // run outside launch.test_exes (`own_tests`, run directly), so no host
    // holds them and ThreadSanitizer never instruments them.
    if (std.mem.startsWith(u8, file, "tools/test_launcher/")) {
        why.* = b.fmt("{s}: the launcher cannot verify itself - its own tests (own_tests) run outside launch.test_exes and ThreadSanitizer; they still run in zig build test (test-launcher), and merge_gate exempts the file", .{file});
        return null;
    }
    // The top of the search: tools/ for a tool, tests/wpt_runner/ for the runner's.
    const top = if (std.mem.startsWith(u8, file, "tools/")) "tools" else "tests/wpt_runner";
    var dir = std.fs.path.dirname(file) orelse top;
    while (true) {
        var in_dir: std.ArrayList(VerifyHost) = .empty;
        for (hosts) |h| if (std.mem.eql(u8, std.fs.path.dirname(h.root) orelse "", dir)) in_dir.append(b.allocator, h) catch @panic("OOM");
        if (in_dir.items.len == 1) {
            const rel = file[dir.len + 1 .. file.len - ".zig".len];
            const dotted = b.allocator.dupe(u8, rel) catch @panic("OOM");
            std.mem.replaceScalar(u8, dotted, '/', '.');
            out.append(b.allocator, .{ .host = in_dir.items[0], .prefix = b.fmt("{s}.test.", .{dotted}) }) catch @panic("OOM");
            return out.items;
        }
        if (in_dir.items.len > 1) {
            why.* = b.fmt("{s} is no suite's root, and {s}/ holds the roots of {d} suites, so none of them can be said to hold its tests: root a suite at it (addSuiteRun of a module rooted at {s}, as tools-stdout_stream is)", .{ file, dir, in_dir.items.len, file });
            return null;
        }
        if (std.mem.eql(u8, dir, top)) break;
        dir = std.fs.path.dirname(dir) orelse break;
    }
    why.* = b.fmt("{s}: no suite this build makes is rooted in its directory or above it, up to {s}/ (select every suite: no -Dspec, or -Dspec=all)", .{ file, top });
    return null;
}

/// A verify run of `test_exe` (suite `name`) for the tests named by
/// `prefixes`: 10 times in one process and 5 alone, or once under
/// -Dsanitize-thread; strict - a prefix with no test fails it.
fn addVerifyRun(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, prefixes: []const []const u8) void {
    const run = b.addRunArtifact(launch.launcher);
    run.setName(b.fmt("test-verify {s}", .{name}));
    run.addArtifactArg(test_exe);
    run.addArg(b.fmt("--name={s}", .{name}));
    for (prefixes) |prefix| run.addArg(b.fmt("--verify={s}", .{prefix}));
    if (launch.sanitize_thread) {
        run.addArgs(&.{ "--verify-batched=1", "--verify-alone=0", "--sanitize-thread" });
        run.addPrefixedFileArg("--tsan-suppressions=", b.path("tools/test_launcher/tsan_suppressions.txt"));
    }
    if (launch.many_browsers) run.addArg("--many-browsers");
    addGroupArgs(b, run, launch, &.{.{ .prefix = "", .config = suiteConfig(launch.engine, name), .plain = false }}, launch.many_browsers, false);
    if (launch.jobs) |jobs| run.addArg(b.fmt("--jobs={d}", .{jobs}));
    run.addArg(b.fmt("--timeout={d}", .{launch.timeout}));
    run.addArg(b.fmt("--out=tmp/test-launch/{s}.verify{s}.jsonl", .{ name, if (launch.sanitize_thread) ".tsan" else "" }));
    run.setCwd(b.path("."));
    // A verification is a run, never a cache hit.
    run.has_side_effects = true;
    run.stdio = .inherit;
    launch.verify.step.dependOn(&run.step);
}

/// The files of tools/ and tests/wpt_runner/ are verified from the
/// executable `verifyHostTargets` names, one run per executable for all of
/// its files; then the verify files nothing took fail the step, by name.
fn finishTestVerify(b: *std.Build, launch: *const TestLaunch) void {
    const v = launch.verify;
    if (!v.asked) {
        v.step.dependOn(&b.addFail("test-verify: name the test files: -Dverify-files=tests/<dir>/<file>_test.zig,... (or -Dverify-base=main where there is a git checkout)").step);
        return;
    }
    if (v.files.len == 0) return; // nothing changed: nothing to verify
    const Plan = struct { host: VerifyHost, prefixes: std.ArrayList([]const u8) };
    var plans: std.ArrayList(Plan) = .empty;
    for (v.files, v.matched) |file, *matched| {
        if (matched.* or !isVerifyHostPath(file)) continue;
        var why: []const u8 = "";
        const targets = verifyHostTargets(b, v.hosts.items, file, &why) orelse {
            v.step.dependOn(&b.addFail(b.fmt("test-verify: {s}", .{why})).step);
            matched.* = true; // said above, not again below
            continue;
        };
        matched.* = true;
        for (targets) |t| {
            const plan = for (plans.items) |*p| {
                if (p.host.exe == t.host.exe and std.mem.eql(u8, p.host.name, t.host.name)) break p;
            } else blk: {
                plans.append(b.allocator, .{ .host = t.host, .prefixes = .empty }) catch @panic("OOM");
                break :blk &plans.items[plans.items.len - 1];
            };
            plan.prefixes.append(b.allocator, t.prefix) catch @panic("OOM");
        }
    }
    for (plans.items) |p| addVerifyRun(b, launch, p.host.exe, p.host.name, p.prefixes.items);
    for (v.files, v.matched) |file, matched| {
        if (!matched) v.step.dependOn(&b.addFail(b.fmt("test-verify: {s} is no test file of a suite this build makes (a tests/<dir>/**/*_test.zig file, a src/**/*.zig file under a src/ module root's directory, or a tools/** or tests/wpt_runner/*.zig file a suite's executable holds; select every suite: no -Dspec, or -Dspec=all)", .{file})).step);
    }
}

/// -Dsanitize-thread: ThreadSanitizer on every module of every test
/// executable `addSuiteRun` runs that is Crane's own - made by this build,
/// so not a dependency package's (the kit's C libraries' packages: their
/// option sets reject the option, and they stay uninstrumented, as do the C
/// libraries the kit builds as separate artifacts, which are not modules of
/// the graph) - and never the engine's
/// prebuilt archives. The C++ of a Crane module is instrumented
/// with it - except the engine adapter's own, where the adapter compiles it
/// apart (an artifact says it is thread-sanitized when it links the engine:
/// engine_build.LinkRequest). Run at the end of `build`, when every import is
/// in place. A module the tests share with another
/// artifact of the same build is instrumented there too.
///
/// What the uninstrumented code does is invisible to TSAN except through
/// the calls it intercepts (pthread, malloc): a race inside the engine is
/// not seen, and the engine's own synchronization, done in uninstrumented
/// code, can make a report of its internal handoffs a false positive (why
/// for the engine an adapter links: the adapter's build file, at its
/// `link`). Such a report is suppressed only when proven, by the engine's
/// own frames (tools/test_launcher/tsan_suppressions.txt), never by
/// dropping the interceptors' accesses (`ignore_interceptors_accesses`):
/// that also drops a Zig free or memcpy racing a Zig read, the class verify
/// mode exists for. The launcher names the file in every
/// test child's TSAN_OPTIONS; the snapshot generator, which links the same
/// instrumented modules, gets it from `useTsanSuppressions`.
const tsan_suppressions_path = "tools/test_launcher/tsan_suppressions.txt";

/// A run of an instrumented program outside the launcher (the snapshot
/// generator) reads the suppressions too: TSAN_OPTIONS
/// (`tsan_suppressions_environment`, which the engine adapter's startupRun
/// sets through `env`) names the file relative to the build root, which
/// becomes the run's working directory (the runtime opens a relative path
/// from there), and the file is an input of the run, so a changed file runs
/// it again.
fn useTsanSuppressions(b: *std.Build, run: *std.Build.Step.Run) void {
    run.setCwd(b.path("."));
    run.addFileInput(b.path(tsan_suppressions_path));
}

/// The variable `useTsanSuppressions`' runs get, through the adapter's
/// `startupRun` (`env`), never Run.setEnvironmentVariable
/// (checkNoEnvironmentCopies).
const tsan_suppressions_environment = [_][2][]const u8{.{ "TSAN_OPTIONS", "suppressions=" ++ tsan_suppressions_path }};

fn instrumentForThreadSanitizer(b: *std.Build, launch: *const TestLaunch) void {
    var seen: std.AutoHashMapUnmanaged(*std.Build.Module, void) = .empty;
    var stack: std.ArrayList(*std.Build.Module) = .empty;
    for (launch.test_exes.items) |exe| stack.append(b.allocator, exe.root_module) catch @panic("OOM");
    while (stack.pop()) |module| {
        if ((seen.getOrPut(b.allocator, module) catch @panic("OOM")).found_existing) continue;
        if (module.owner != b) continue;
        module.sanitize_thread = true;
        for (module.import_table.values()) |imported| stack.append(b.allocator, imported) catch @panic("OOM");
    }
}

/// Add the `*_test.zig` files under `dir_path` (recursively) to `step`, as ONE
/// test executable per directory.
///
/// One executable per directory, not per file: every test executable is a
/// separate root-module compile that re-analyses everything its imports reach,
/// and most of them reach the whole engine through `impls` - the engine
/// adapter's own test directory alone had 53 executables, each a full
/// analysis and a full engine link. So the
/// directory's files are imported by one generated root, `<dir>/.all_tests.zig`,
/// written here when its file list changes: a module's root file must sit in
/// the directory its imports are resolved under, so it cannot live in the
/// cache, and generating it means a new test file joins its directory's
/// executable with no list to keep. The launcher (addSuiteRun) decides at
/// run time how the binary's tests share processes - a process per test, per
/// batch of 10, or the whole suite in one (`suite_configs`, -Dlaunch-batch) -
/// so a test must not assume it is the first, or the only one, to start the
/// engine.
///
/// `runs_engine`: the directory's tests run the engine, so its executable
/// links it (the build's engine, `select.engine_link`).
///
/// `select.file`, a path such as `tests/dom/foo_test.zig` (-Dtest-file), builds
/// that one file as its own executable and skips every directory that does
/// not hold it - the quick red/green loop for a single test file.
///
/// Per-file executables (-Dtest-isolation=file, 1,592 of them, about four
/// times the CPU) are retired: `-Dlaunch-batch=1` runs every test in a process
/// of its own from these binaries (2026-11-01, lane tlaunch2).
fn addTestFilesFromDir(
    builder: *std.Build,
    step: *std.Build.Step,
    dir_path: []const u8,
    target: std.Build.ResolvedTarget,
    modules: []const std.Build.Module.Import,
    runs_engine: bool,
    select: TestSelection,
) !void {
    _ = try addTestFilesFromDirCompile(builder, step, dir_path, target, modules, runs_engine, select);
}

/// `addTestFilesFromDir`, answering the directory's test executable (null
/// when it has none of its own: no test files, or -Dtest-binaries=engine
/// joined it) - what a compile-only step (check-storage-tests) builds.
fn addTestFilesFromDirCompile(
    builder: *std.Build,
    step: *std.Build.Step,
    dir_path: []const u8,
    target: std.Build.ResolvedTarget,
    modules: []const std.Build.Module.Import,
    runs_engine: bool,
    select: TestSelection,
) !?*std.Build.Step.Compile {
    const allocator = builder.allocator;
    const io = builder.graph.io;
    recordSuiteDir(builder, select, dir_path);

    if (select.file) |file| {
        if (!std.mem.startsWith(u8, file, dir_path) or file.len <= dir_path.len or file[dir_path.len] != '/') return null;
        var dir_name: std.ArrayList(u8) = .empty;
        for (dir_path) |c| try dir_name.append(allocator, if (c == '/') '-' else c);
        return addTestRoot(builder, step, file, builder.fmt("{s}", .{std.fs.path.stem(file)}), dir_name.items, target, modules, runs_engine, select.launch, select.engine_link);
    }

    var dir = builder.root.root_dir.handle.openDir(io, dir_path, .{ .iterate = true }) catch |err| {
        // Directory might not exist yet, skip silently - until it does.
        if (err == error.FileNotFound) {
            select.inputs.absent(builder, dir_path);
            return null;
        }
        return err;
    };
    defer dir.close(io);

    // Every directory the walk lists is an input of the configuration: a test
    // file added anywhere below `dir_path` changes the root written here.
    select.inputs.directory(builder, dir_path);
    var files: std.ArrayList([]const u8) = .empty;
    var walker = try dir.walk(allocator);
    defer walker.deinit();
    while (try walker.next(io)) |entry| {
        if (entry.kind == .directory) select.inputs.directory(builder, builder.fmt("{s}/{s}", .{ dir_path, entry.path }));
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.path, "_test.zig")) continue;
        try files.append(allocator, try allocator.dupe(u8, entry.path));
    }
    if (files.items.len == 0) return null;
    std.mem.sort([]const u8, files.items, {}, struct {
        fn lessThan(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.lessThan);
    if (select.alone_check) |check| {
        var dir_name: std.ArrayList(u8) = .empty;
        for (dir_path) |c| try dir_name.append(allocator, if (c == '/') '-' else c);
        addAloneCheck(builder, check, dir_name.items, target, modules, runs_engine, select.launch, select.engine_link);
    }

    var root: std.Io.Writer.Allocating = .init(allocator);
    try root.writer.writeAll(
        \\//! Generated by build.zig (addTestFilesFromDir): this directory's test
        \\//! files, compiled as one test executable. Gitignored and rewritten
        \\//! when the file list changes - do not edit.
        \\
        \\test {
        \\
    );
    for (files.items) |file| try root.writer.print("    _ = @import(\"{s}\");\n", .{file});
    try root.writer.writeAll("}\n");
    const contents = root.written();

    const root_path = builder.fmt("{s}/{s}", .{ dir_path, test_root_name });
    const current = dir.readFileAlloc(io, test_root_name, allocator, .limited(1 << 20)) catch "";
    if (!std.mem.eql(u8, current, contents)) {
        // Through a temporary and a rename, so a build reading the root
        // concurrently never sees half of it.
        const tmp_name = builder.fmt("{s}.{d}.tmp", .{ test_root_name, std.Thread.getCurrentId() });
        try dir.writeFile(io, .{ .sub_path = tmp_name, .data = contents });
        try dir.rename(tmp_name, dir, test_root_name, io);
    }
    select.inputs.file(builder, root_path);

    var name: std.ArrayList(u8) = .empty;
    for (dir_path) |c| try name.append(allocator, if (c == '/') '-' else c);
    // -Dtest-binaries=engine: a directory `test` runs joins the one executable
    // (`finishOneBinary` decides whether it can, at the end of the build).
    if (select.one) |one| if (step == one.step) {
        try one.members.append(allocator, .{
            .dir_path = dir_path,
            .name = name.items,
            .files = files.items,
            .imports = try allocator.dupe(std.Build.Module.Import, modules),
            .runs_engine = runs_engine,
            .target = target,
        });
        return null;
    };
    const test_exe = addTestRoot(builder, step, root_path, name.items, null, target, modules, runs_engine, select.launch, select.engine_link);
    addTestVerify(builder, select.launch, test_exe, name.items, dir_path, files.items);
    return test_exe;
}

/// -Dtest-binaries=engine, at the end of the build: the members that link the engine,
/// whose imports agree and whose rows allow it (`OneBinary`) become ONE
/// executable, "tests", rooted at tests/.all_tests.zig; every other member
/// gets its own executable, as with -Dtest-binaries=dirs.
fn finishOneBinary(b: *std.Build, launch: *const TestLaunch, one: *OneBinary, inputs: *ConfigureInputs) !void {
    const allocator = b.allocator;
    const members = one.members.items;
    if (members.len == 0) return;
    // Each import name's module: the one most members give it
    // (tools/test_suites.zig importTable), keyed by the module's address.
    const keyed = try allocator.alloc([]const test_suites.Import, members.len);
    for (members, keyed) |m, *k| {
        const list = try allocator.alloc(test_suites.Import, m.imports.len);
        for (m.imports, list) |imp, *e| e.* = .{ .name = imp.name, .key = @intFromPtr(imp.module) };
        k.* = list;
    }
    const table = try test_suites.importTable(allocator, keyed);

    // A module whose root file another table module's root imports as a file
    // (test_suites.importsAsFile: src/webidl/root.zig's `codegen/root.zig`,
    // the `codegen` module's root) cannot share a compile with it once
    // anything reaches that declaration - "file exists in modules", measured
    // on the first one-binary build. The members that import such a module
    // keep their own executables.
    var claimed: std.AutoHashMapUnmanaged(usize, void) = .empty;
    {
        // Each root file read here is an input of the configure cache
        // (`ConfigureInputs`): an edit that adds or drops such an import
        // configures again.
        var roots: std.ArrayList(struct { key: usize, path: []const u8 }) = .empty;
        for (members) |m| for (m.imports) |imp| {
            const source = imp.module.root_source_file orelse continue;
            if (source != .src_path or source.src_path.owner != b) continue;
            const key = @intFromPtr(imp.module);
            for (roots.items) |r| {
                if (r.key == key) break;
            } else try roots.append(allocator, .{ .key = key, .path = source.src_path.sub_path });
        };
        for (roots.items) |outer| {
            var text: ?[]const u8 = null;
            for (roots.items) |inner| {
                const rel = test_suites.pathFrom(outer.path, inner.path) orelse continue;
                if (text == null) text = if (b.root.root_dir.handle.readFileAlloc(b.graph.io, outer.path, allocator, .limited(16 << 20))) |read| read: {
                    inputs.file(b, outer.path);
                    break :read read;
                } else |_| missing: {
                    inputs.absent(b, outer.path);
                    break :missing "";
                };
                if (test_suites.importsAsFile(text.?, rel)) try claimed.put(allocator, inner.key, {});
            }
        }
    }

    var joined: std.ArrayList(OneBinary.Member) = .empty;
    var joined_dirs: std.ArrayList([]const u8) = .empty;
    for (members, keyed) |m, imports| {
        const config = suiteConfig(launch.engine, m.name);
        var fits = m.runs_engine and config.jobs == null and config.shuffle and config.state_checks == .fail and
            config.many_browsers == .fail and config.sanitize_thread == .fail and
            platform_build.sameSystem(m.target.result, members[0].target.result);
        for (imports) |imp| {
            if (claimed.contains(imp.key)) fits = false;
        }
        if (fits and test_suites.agrees(&table, imports)) {
            try joined.append(allocator, m);
            try joined_dirs.append(allocator, m.dir_path);
            continue;
        }
        const root_path = b.fmt("{s}/{s}", .{ m.dir_path, test_root_name });
        const exe = addTestRoot(b, one.step, root_path, m.name, null, m.target, m.imports, m.runs_engine, launch, one.engine_link);
        addTestVerify(b, launch, exe, m.name, m.dir_path, m.files);
    }
    if (joined.items.len == 0) return;

    // tests/.all_tests.zig: each member's own root, which imports its files.
    // Written as a directory's root is: through a temporary and a rename,
    // only when it changes.
    const contents = try test_suites.oneBinaryRoot(allocator, joined_dirs.items, test_root_name);
    const io = b.graph.io;
    var tests_dir = try b.root.root_dir.handle.openDir(io, "tests", .{});
    defer tests_dir.close(io);
    const current = tests_dir.readFileAlloc(io, test_root_name, allocator, .limited(1 << 20)) catch "";
    if (!std.mem.eql(u8, current, contents)) {
        const tmp_name = b.fmt("{s}.{d}.tmp", .{ test_root_name, std.Thread.getCurrentId() });
        try tests_dir.writeFile(io, .{ .sub_path = tmp_name, .data = contents });
        try tests_dir.rename(tmp_name, tests_dir, test_root_name, io);
    }
    inputs.file(b, b.fmt("tests/{s}", .{test_root_name}));

    var groups: std.ArrayList(SuiteGroup) = .empty;
    var runs_engine = false;
    for (joined.items) |m| {
        runs_engine = runs_engine or m.runs_engine;
        try groups.append(allocator, .{ .prefix = try test_suites.memberPrefix(allocator, m.dir_path), .config = suiteConfig(launch.engine, m.name), .plain = !m.runs_engine });
    }
    // The table's names a joined member imports, with their modules.
    var imports: std.ArrayList(std.Build.Module.Import) = .empty;
    for (joined.items) |m| for (m.imports) |imp| {
        for (imports.items) |have| {
            if (std.mem.eql(u8, have.name, imp.name)) break;
        } else try imports.append(allocator, imp);
    };
    const exe = addTestRootWith(b, one.step, b.fmt("tests/{s}", .{test_root_name}), "tests", null, joined.items[0].target, imports.items, runs_engine, launch, one.engine_link, groups.items);
    for (joined.items, groups.items) |m, g| addTestVerifyIn(b, launch, exe, m.name, m.dir_path, m.files, g);
}

fn addTestRoot(
    builder: *std.Build,
    step: *std.Build.Step,
    root_path: []const u8,
    name: []const u8,
    config_name: ?[]const u8,
    target: std.Build.ResolvedTarget,
    modules: []const std.Build.Module.Import,
    runs_engine: bool,
    launch: *const TestLaunch,
    engine_link: engine_build.Link,
) *std.Build.Step.Compile {
    return addTestRootWith(builder, step, root_path, name, config_name, target, modules, runs_engine, launch, engine_link, &.{});
}

/// `addTestRoot` for an executable that holds several suites' tests
/// (`OneBinary`, `addSuiteRunWith`).
fn addTestRootWith(
    builder: *std.Build,
    step: *std.Build.Step,
    root_path: []const u8,
    name: []const u8,
    config_name: ?[]const u8,
    target: std.Build.ResolvedTarget,
    modules: []const std.Build.Module.Import,
    runs_engine: bool,
    launch: *const TestLaunch,
    engine_link: engine_build.Link,
    groups: []const SuiteGroup,
) *std.Build.Step.Compile {
    const test_exe = makeTestExe(builder, builder.path(root_path), name, target, modules, runs_engine, launch, engine_link);
    step.dependOn(&addSuiteRunWith(builder, launch, test_exe, name, config_name, groups).step);
    // A -Dtest-file executable is named after its file and takes its
    // directory's row (`config_name`).
    if (runs_engine and holdsEngineTests(launch.engine, config_name orelse name, groups)) {
        if (addEngineLateRun(builder, launch, test_exe, name, groups)) |late| step.dependOn(&late.step);
    }
    return test_exe;
}

/// `check-test-file` (queue 43, lane tools3): the directory `dir_name`'s
/// configuration - its modules, its engine link, the Crane test runner -
/// compiled and LINKED around an empty test file, as `-Dtest-file` builds one
/// file alone: the least any test file of the directory can reference.
fn addAloneCheck(
    builder: *std.Build,
    check: *std.Build.Step,
    dir_name: []const u8,
    target: std.Build.ResolvedTarget,
    modules: []const std.Build.Module.Import,
    runs_engine: bool,
    launch: *const TestLaunch,
    engine_link: engine_build.Link,
) void {
    const empty = builder.addWriteFiles().add("empty_test.zig",
        \\//! Generated by build.zig (addAloneCheck): a test file that references
        \\//! nothing, compiled in a test directory's configuration.
        \\test "the directory's configuration links around a file that references nothing" {}
        \\
    );
    const name = builder.fmt("{s}-alone", .{dir_name});
    const exe = makeTestExe(builder, empty, name, target, modules, runs_engine, launch, engine_link);
    const config = suiteConfig(launch.engine, dir_name);
    _ = useCraneTestRunner(builder, exe, launch.engine, name, config.state_checks, config.standalone_runtime, &.{}, false, launch.log_level);
    linkCheck(exe);
    check.dependOn(&exe.step);
}

/// A link check's executable (`addAloneCheck`, and tests/cli/mcp_flags_test.zig
/// alone): LINKED - a compile whose binary nothing asks for runs with
/// -fno-emit-bin and never reaches the linker - and never run, so built
/// without debug information (GitHub #445). Stripping changes no symbol the
/// link resolves, so a check fails exactly where it failed before; what it
/// drops is what nobody reads: a gate's 16 link checks wrote 2.9 GB on the
/// pool's build host (each 196 MB, 140 MB stripped), every gate after a src/
/// change.
fn linkCheck(exe: *std.Build.Step.Compile) void {
    exe.root_module.strip = true;
    _ = exe.getEmittedBin();
}

/// A test executable rooted at `root`, with `modules`, the shared fixtures'
/// modules and - for a directory that runs the engine - the engine linked,
/// the busy Browser's module and the engine's counters' import: what a
/// directory's executable, a -Dtest-file executable and `check-test-file`'s
/// share. The caller wires the Crane test runner (`addSuiteRunWith`, or
/// `useCraneTestRunner` alone).
fn makeTestExe(
    builder: *std.Build,
    root: std.Build.LazyPath,
    name: []const u8,
    target: std.Build.ResolvedTarget,
    modules: []const std.Build.Module.Import,
    runs_engine: bool,
    launch: *const TestLaunch,
    engine_link: engine_build.Link,
) *std.Build.Step.Compile {
    const test_exe = builder.addTest(.{
        .name = name,
        .root_module = builder.createModule(.{
            .root_source_file = root,
            .target = target,
            .imports = modules,
        }),
    });

    // tests/support: fixtures every test directory shares - each its own
    // module, since a test root cannot import a file outside its directory.
    // loopback_listener: an accept loop a fixture stops without closing the
    // listener under it (lane fixes1).
    test_exe.root_module.addImport("loopback_listener", builder.createModule(.{
        .root_source_file = builder.path("tests/support/loopback_listener.zig"),
        .target = target,
    }));
    // instruction_count: the instructions code retires, over perf_bench's own
    // readers (tools/perf_bench/counters.zig) - a test's work claim is a
    // count, never a time (lane count1).
    test_exe.root_module.addImport("instruction_count", builder.createModule(.{
        .root_source_file = builder.path("tests/support/instruction_count.zig"),
        .target = target,
        .imports = &.{.{ .name = "perf_counters", .module = builder.createModule(.{
            .root_source_file = builder.path("tools/perf_bench/counters.zig"),
            .target = target,
        }) }},
    }));
    // give_up: the wall clock's two jobs left in a test, a give-up limit of
    // 30 s or more and a lower bound (lint-test-clocks counts every other
    // read).
    test_exe.root_module.addImport("give_up", builder.createModule(.{
        .root_source_file = builder.path("tests/support/give_up.zig"),
        .target = target,
    }));

    // Link the engine if requested (for the tests that run it)
    if (runs_engine) engine_link.into(builder, test_exe.root_module);

    // The many-Browsers variant's busy Browser needs the browser module: a
    // suite that links the engine without it (tests/dom, the engine
    // adapter's own) gets the testing graph's, the one its own modules
    // belong to.
    if (runs_engine and launch.many_browsers and test_exe.root_module.import_table.get("browser") == null) {
        if (launch.browser_module) |browser_mod| test_exe.root_module.addImport("browser", browser_mod);
    }

    // The engine, for the Crane test runner's live counters (agents, Global
    // handles): the executable's own, the one its runtime is bound to - this
    // root is the executable's alone, so the import reaches nothing else.
    if (runs_engine and test_exe.root_module.import_table.get("engine") == null) {
        if (test_exe.root_module.import_table.get("runtime")) |runtime_mod| {
            if (runtime_mod.import_table.get("engine")) |engine_mod| test_exe.root_module.addImport("engine", engine_mod);
        }
    }
    return test_exe;
}

/// Whether the executable `name` (with `groups`, a joined one's members)
/// holds the engine adapter's own tests (`facts.tests`).
fn holdsEngineTests(engine: *const engine_build.Engine, name: []const u8, groups: []const SuiteGroup) bool {
    const tests = engine.facts.tests orelse return false;
    if (test_suites.isSuiteOf(name, tests.dir)) return true;
    for (groups) |g| if (test_suites.isMemberOf(g.prefix, tests.dir)) return true;
    return false;
}

/// The engine adapter's tests that it names for a late start
/// (`Tests.late_start`, a test-name filter) run once more, each in a process
/// whose start skipped engine.initializeBeforeThreadCreation
/// (CRANE_TEST_ENGINE_EARLY=0, which the Crane test runner reads): there the
/// engine starts on a later thread beside threads that already exist - the
/// start of every host that skips the call (the integrator's ruling,
/// 2026-11-08; the adapter's build file says what its tests check).
/// The same executable, so nothing more is compiled; only the plain run has
/// it (a variant or a -Dtest-filter run selects its own tests).
fn addEngineLateRun(b: *std.Build, launch: *const TestLaunch, test_exe: *std.Build.Step.Compile, name: []const u8, groups: []const SuiteGroup) ?*std.Build.Step.Run {
    if (launch.sanitize_thread or launch.many_browsers or launch.filters.len != 0) return null;
    const late_start = (launch.engine.facts.tests orelse return null).late_start orelse return null;
    const run = b.addRunArtifact(launch.launcher);
    run.setName(b.fmt("test {s} (engine started late)", .{name}));
    run.stdio = .zig_test;
    run.addArtifactArg(test_exe);
    run.addArg(b.fmt("--name={s}-engine-late", .{name}));
    // A process per test: each race needs a process where nothing has
    // started the engine yet.
    run.addArg("--batch=1");
    run.addArg(b.fmt("--launch-seed={s}", .{launch.seed}));
    run.addArg(b.fmt("--timeout={d}", .{launch.timeout}));
    addGroupArgs(b, run, launch, groups, false, false);
    // The filter must take the joined executable's member prefix too (the
    // adapter's starts with `*`): the launcher strips a group's prefix only
    // for a group it is told of, and this run passes no batches (a bare
    // file pattern ran nothing in the joined "tests" on server1,
    // 2026-11-08).
    run.addArg(b.fmt("--filter={s}", .{late_start}));
    // Its results beside the suite's own, never over them; the order is the
    // plain run's (as a filtered run's is).
    run.addArg(b.fmt("--out=tmp/test-launch/{s}.engine-late.jsonl", .{name}));
    run.addArg(b.fmt("--timings=tmp/test-launch/{s}.jsonl", .{name}));
    run.setCwd(b.path("."));
    // Through the launcher (--child-env), never the Run step's environment:
    // Zig 0.17 copies the whole configure-time environment into a Run step
    // that sets one variable, and a cached configuration would hand later
    // builds that stale environment.
    run.addArg("--child-env=CRANE_TEST_ENGINE_EARLY=0");
    if (std.mem.eql(u8, launch.seed, "random")) run.has_side_effects = true;
    return run;
}

/// An executable that is compiled and never linked - nothing asks for its
/// binary, so Zig analyses all the Zig it reaches (-fno-emit-bin) and still
/// compiles the engine adapter's own sources, but links nothing: no archive
/// of the engine, no system library is read. For a check (check-target,
/// crane-check), never installed.
fn addCompileCheck(
    b: *std.Build,
    name: []const u8,
    root_path: []const u8,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.OptimizeMode,
    imports: []const std.Build.Module.Import,
    engine: *const engine_build.Engine,
) *std.Build.Step.Compile {
    const check = b.addExecutable(.{
        .name = name,
        .root_module = b.createModule(.{
            .root_source_file = b.path(root_path),
            .target = target,
            .optimize = optimize,
            .imports = imports,
        }),
    });
    engine.link(b, check.root_module, .{ .link = false });
    platform_build.addStandIns(b, check.root_module, target);
    return check;
}

/// What check-target builds of a test executable bound to -Dtarget (the
/// platform contract's tests): the executable itself, linked - unless the
/// target has no sysroot here (platform_build.needsStandIns). Then the executable cannot
/// link: its graph names system libraries (a kit part's, through the
/// platform's build declaration, since lane life1) that only the target's
/// own sysroot has, and the stand-ins may never reach a link
/// (platform_build.addStandIns). So check-target compiles a twin instead, as it
/// compiles crane and wpt_runner: the same root source, target, mode and
/// imports in a root module of its own, with the stand-ins, linking
/// nothing. build() holds each twin, kept in `compile_only`, to "nobody asks
/// for its binary".
fn targetCheckOf(b: *std.Build, exe: *std.Build.Step.Compile, compile_only: *std.ArrayList(*std.Build.Step.Compile)) *std.Build.Step {
    const root = exe.root_module;
    const target = root.resolved_target.?;
    if (!platform_build.needsStandIns(target)) return &exe.step;
    const module = b.createModule(.{
        .root_source_file = root.root_source_file,
        .target = target,
        .optimize = root.optimize,
        .link_libc = root.link_libc,
    });
    for (root.import_table.keys(), root.import_table.values()) |name, dep| module.addImport(name, dep);
    platform_build.addStandIns(b, module, target);
    const twin = b.addTest(.{ .name = b.fmt("{s}_compile_only", .{exe.name}), .root_module = module });
    compile_only.append(b.allocator, twin) catch @panic("OOM");
    return &twin.step;
}

/// A `zig test` artifact for an existing module's own test tree, with the
/// engine linked.
///
/// `b.addTest(.{ .root_module = mod })` does **not** give the test its own
/// module: the Compile's `root_module` *is* `mod`, shared with every artifact
/// that imports it. Linking the engine there would add the adapter's sources
/// and the engine's archives to `crane`, `wpt_runner`, `crane_lib` and
/// the rest - each of which already adds them - and the link would fail on
/// duplicate symbols.
///
/// So clone: same root source file, same import table, its own link objects.
/// Call this only after the module's last `addImport`, or the clone's import
/// table comes out short.
fn addModuleTestWithEngine(
    builder: *std.Build,
    mod: *std.Build.Module,
    target: std.Build.ResolvedTarget,
    engine_link: engine_build.Link,
) *std.Build.Step.Compile {
    const test_mod = builder.createModule(.{
        .root_source_file = mod.root_source_file,
        .target = target,
    });
    for (mod.import_table.keys(), mod.import_table.values()) |name, dep| {
        test_mod.addImport(name, dep);
    }
    engine_link.into(builder, test_mod);
    return builder.addTest(.{ .root_module = test_mod });
}

/// The engine protocol (src/runtime/engine_protocol.zig) bound to the
/// adapter at `adapter_root`, over `runtime`: a facade and adapter pair of
/// their own, for a test compile whose graph holds no other binding - one
/// file belongs to one module per compile, so two bindings of the facade
/// cannot meet in one.
/// A runtime module for a compile with no engine in it, bound to the engine
/// protocol over `adapter_root`: runtime_mod's imports except the facade,
/// and the facade the adapter makes (which imports this runtime).
fn runtimeTier(
    builder: *std.Build,
    target: std.Build.ResolvedTarget,
    runtime_mod: *std.Build.Module,
    adapter_root: std.Build.LazyPath,
) struct { runtime: *std.Build.Module, engine: *std.Build.Module } {
    const tier = builder.createModule(.{
        .root_source_file = runtime_mod.root_source_file,
        .target = target,
    });
    for (runtime_mod.import_table.keys(), runtime_mod.import_table.values()) |import_name, dep| {
        if (std.mem.eql(u8, import_name, "engine")) continue;
        tier.addImport(import_name, dep);
    }
    const facade = engineProtocolBinding(builder, target, tier, adapter_root);
    tier.addImport("engine", facade);
    return .{ .runtime = tier, .engine = facade };
}

fn engineProtocolBinding(
    builder: *std.Build,
    target: std.Build.ResolvedTarget,
    runtime: *std.Build.Module,
    adapter_root: std.Build.LazyPath,
) *std.Build.Module {
    const facade = builder.createModule(.{ .root_source_file = builder.path("src/runtime/engine_protocol.zig"), .target = target });
    facade.addImport("runtime", runtime);
    const adapter = builder.createModule(.{ .root_source_file = adapter_root, .target = target });
    adapter.addImport("engine", facade);
    facade.addImport("engine_impl", adapter);
    return facade;
}

/// The platform a module graph is built for: a listed adapter or a third
/// party's (platform_build.Platform).
const Platform = platform_build.Platform;

/// `list` with `capability` added when it is not there already.
fn withCapability(b: *std.Build, list: []const []const u8, capability: []const u8) []const []const u8 {
    for (list) |name| {
        if (std.mem.eql(u8, name, capability)) return list;
    }
    const result = b.allocator.alloc([]const u8, list.len + 1) catch @panic("OOM");
    @memcpy(result[0..list.len], list);
    result[list.len] = capability;
    return result;
}

/// What every module graph shares, decided once in build().
const ModuleConfig = struct {
    /// What the graph's browser module imports as "startup_data" (browser
    /// process.zig): the tests' copy of the engine's startup data for the
    /// test graph - an options module whose `path` is it - and the products'
    /// copy, built into each program, for a products' graph
    /// (engine_build.ProductStartup; GitHub #211).
    startup_data: *std.Build.Module,
    optimize: std.builtin.OptimizeMode,
    build_options: *std.Build.Step.Options,
    /// `build_options` as ONE module, which every module that imports it
    /// shares: Zig refuses a compilation that reaches one file through two
    /// modules ("file exists in modules 'build_options0' and
    /// 'build_options'"), and each `addOptions` call makes a new module.
    build_options_module: *std.Build.Module,
    debug_options: *std.Build.Step.Options,
    /// The dom module's own options (refcount_audit).
    dom_options: *std.Build.Step.Options,
    /// The runtime module's own options (heap_alloc_log).
    runtime_options: *std.Build.Step.Options,
    /// The engine adapter's own options, from its build file (the engine's `adapterOptions`).
    engine_adapter_options: *std.Build.Step.Options,
    /// The build's engine: its adapter's module (root file, name, imports) is
    /// its build file's (`facts`).
    engine: *const engine_build.Engine,
    /// The kit's options (kit_build.declareOptions).
    kit_options: kit_build.Options,
    /// -Dcdp: the `devtools` module's root (src/devtools/root.zig, or
    /// src/devtools/unavailable.zig when off).
    cdp: bool,
    /// The C libraries the kit built for this graph (kit_build.libraries):
    /// the shared graph's, or a runner graph's own.
    libraries: kit_build.Libraries,
    /// -Dplatform-without, -Dplatform-static and -Dplatform-module.
    platform_without: []const []const u8,
    platform_static: []const []const u8,
    platform_module: ?[]const u8,
    /// Tables computed once by build steps and embedded (`addGeneratedTables`).
    tables: GeneratedTables,
    /// The impls, one module each (`implModuleNames`, `addImplModules`).
    impl_names: []const []const u8,
};

/// Tables a build step computes once and Zig caches, which modules embed with
/// `@embedFile` of an anonymous import (lane compiletime1, 2026-11-04). Each
/// was computed at compile time in every binary that reached it - about 9 s of
/// single-threaded Sema per test binary (lane onebin2's time report). Their
/// tools' tests run in `zig build test`; the tables' identity with what the
/// compile-time code made is pinned by tests/encoding/
/// reverse_index_table_test.zig and tests/url/psl_table_test.zig.
const GeneratedTables = struct {
    /// src/encoding/reverse_index.zig's five tables, by
    /// `reverse_index_table_names` (tools/encoding/reverse_index_table.zig).
    reverse_index: [reverse_index_table_names.len]std.Build.LazyPath,
    /// src/url/public_suffix.zig's rule table (tools/url/psl_table.zig).
    psl: std.Build.LazyPath,
    /// The tools' root modules, whose tests `zig build test` runs.
    reverse_index_tool: *std.Build.Module,
    psl_tool: *std.Build.Module,
};

/// The reverse indexes, in the order tools/encoding/reverse_index_table.zig
/// takes its output paths; each forward index is the tool's module
/// `<name>_index`, and each table the encoding module's import
/// `reverse_index_<name>`.
const reverse_index_table_names = [_][]const u8{ "jis0208", "jis0212", "big5", "gb18030", "euc_kr" };
const reverse_index_forward_indexes = [_][]const u8{
    "src/encoding/japanese/jis0208_index.zig",
    "src/encoding/japanese/jis0212_index.zig",
    "src/encoding/chinese/big5_index.zig",
    "src/encoding/chinese/gb18030_index.zig",
    "src/encoding/korean/euc_kr_index.zig",
};

/// The generated tables' tools, run once per build (`GeneratedTables`).
fn addGeneratedTables(b: *std.Build) GeneratedTables {
    const reverse_index_module = b.createModule(.{
        .root_source_file = b.path("tools/encoding/reverse_index_table.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    for (reverse_index_table_names, reverse_index_forward_indexes) |name, path| {
        reverse_index_module.addAnonymousImport(b.fmt("{s}_index", .{name}), .{ .root_source_file = b.path(path) });
    }
    const reverse_index_run = b.addRunArtifact(b.addExecutable(.{ .name = "reverse_index_table", .root_module = reverse_index_module }));
    var reverse_index: [reverse_index_table_names.len]std.Build.LazyPath = undefined;
    for (reverse_index_table_names, &reverse_index) |name, *table| table.* = reverse_index_run.addOutputFileArg(b.fmt("{s}.bin", .{name}));

    const psl_module = b.createModule(.{
        .root_source_file = b.path("tools/url/psl_table.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const psl_run = b.addRunArtifact(b.addExecutable(.{ .name = "psl_table", .root_module = psl_module }));
    psl_run.addFileArg(b.path("src/url/public_suffix_data.zig"));
    const psl = psl_run.addOutputFileArg("psl_table.bin");

    return .{ .reverse_index = reverse_index, .psl = psl, .reverse_index_tool = reverse_index_module, .psl_tool = psl_module };
}

/// A module of a graph: registered by name when the graph is public, private
/// otherwise (one name cannot be registered twice).
fn graphModule(b: *std.Build, public: bool, name: []const u8, options: std.Build.Module.CreateOptions) *std.Build.Module {
    return if (public) b.addModule(name, options) else b.createModule(options);
}

/// Give every module reachable from `roots` through imports the import
/// `name` of `module` (queue 273: every Crane module imports `invariant`).
/// Only modules rooted at a file of this build under src/ - never an
/// options module, a translate-c output, a dependency's module or `module`
/// itself - and only those not already importing it, as the engine
/// adapter's module does from its build file's list. The import goes at the
/// end of each module's list.
fn importInEveryModule(b: *std.Build, roots: []const *std.Build.Module, name: []const u8, module: *std.Build.Module) void {
    const arena = b.graph.arena;
    var seen: std.array_hash_map.Auto(*std.Build.Module, void) = .empty;
    var stack: std.ArrayList(*std.Build.Module) = .empty;
    stack.appendSlice(arena, roots) catch @panic("OOM");
    while (stack.pop()) |m| {
        if (m == module) continue;
        const entry = seen.getOrPut(arena, m) catch @panic("OOM");
        if (entry.found_existing) continue;
        stack.appendSlice(arena, m.import_table.values()) catch @panic("OOM");
        const root = m.root_source_file orelse continue;
        const in_src = switch (root) {
            .src_path => |p| p.owner == b and std.mem.startsWith(u8, p.sub_path, "src/"),
            else => false,
        };
        if (!in_src) continue;
        if (m.import_table.get(name)) |existing| {
            // A module of two graphs would import two copies of one file
            // in a compile that reaches both.
            if (existing != module) std.debug.panic("importInEveryModule: {s} already imports another \"{s}\" (a module shared between two graphs?)", .{ moduleRootName(b, m), name });
            continue;
        }
        m.addImport(name, module);
    }
}

/// tools/browser_cli.zig - the command line, first window, Browser
/// configuration and stdio MCP server the crane CLI and the console share -
/// as a module of one graph. One per graph: a test executable that joins
/// both front ends' tests (-Dtest-binaries=engine joins tests/cli and
/// tests/repl) must see the file in one module, not in each front end's.
/// It sets up the crash log for both (lane cli2), so it takes the front
/// end's own crash_handler module: one file is one module per compile.
/// tools/crane_channel.zig (std only): the release channel's names, for the
/// CLI, the release tool and their tests.
fn craneChannelModule(b: *std.Build, target: std.Build.ResolvedTarget, optimize: ?std.builtin.OptimizeMode) *std.Build.Module {
    return b.createModule(.{
        .root_source_file = b.path("tools/crane_channel.zig"),
        .target = target,
        .optimize = optimize,
    });
}

fn browserCliModule(b: *std.Build, target: std.Build.ResolvedTarget, optimize: ?std.builtin.OptimizeMode, browser: *std.Build.Module, devtools: *std.Build.Module, platform: *std.Build.Module, crash_handler: *std.Build.Module) *std.Build.Module {
    return b.createModule(.{
        .root_source_file = b.path("tools/browser_cli.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "browser", .module = browser },
            .{ .name = "devtools", .module = devtools },
            .{ .name = "platform", .module = platform },
            .{ .name = "crash_handler", .module = crash_handler },
            // Opt-in crash reports (lane cli3), reached through browser_cli
            // (`browser_cli.crash_report`), so one module of it per compile.
            .{ .name = "crash_report", .module = crashReportModule(b, target, optimize, platform, crash_handler) },
        },
    });
}

/// tools/crash_report.zig: the opt-in crash reports (GitHub #129) - the
/// setting, the allowlist, Sentry's envelope and the send - over the
/// platform and the front end's crash handler.
fn crashReportModule(b: *std.Build, target: std.Build.ResolvedTarget, optimize: ?std.builtin.OptimizeMode, platform: *std.Build.Module, crash_handler: *std.Build.Module) *std.Build.Module {
    return b.createModule(.{
        .root_source_file = b.path("tools/crash_report.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "platform", .module = platform },
            .{ .name = "crash_handler", .module = crash_handler },
        },
    });
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The build's JavaScript engine: -Dengine, and with it every option the
    // chosen adapter declares in its own build file - no other adapter's
    // exists in this build (src/runtime/engine_build_protocol.zig). An engine
    // that cannot be built for this target or with these options still
    // configures: each step that needs it fails with the adapter's reason.
    const engine = engine_build.choose(b, target);

    // What the configure would ask the machine - a program's answer - is
    // asked at make time by this tool (tools/build_probe.zig), so that the
    // configuration never depends on it and Zig's configure cache holds
    // (`check-configure-cache`). Build-time tool: runs on the host.
    const build_probe_module = b.createModule(.{
        .root_source_file = b.path("tools/build_probe.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const build_probe = b.addExecutable(.{ .name = "build_probe", .root_module = build_probe_module });

    // The adapter that answers for the target's operating system - whichever
    // platform a graph binds - declares its own options here, in this place
    // of the option order, and reads what it needs of the machine once
    // (platform_build.chooseOs; for a target whose SDK Zig does not find, the
    // SDK root, asked at make time).
    const os_side = platform_build.chooseOs(b, target, build_probe);

    // -Dsanitize-thread, read before any artifact links the engine: an
    // artifact with instrumented modules says so when it links it
    // (engine_build.LinkRequest.thread_sanitized).
    const sanitize_thread_option = b.option(bool, "sanitize-thread", "Build every test executable with ThreadSanitizer (Crane's own modules; not the C libraries, the engine's prebuilt archives or the engine adapter's own C++) and run it so a race crashes its test (TSAN_OPTIONS=halt_on_error=1)") orelse false;
    // How the test executables and the snapshot generator link the engine:
    // the same engine as the products, linked as into a thread-sanitized
    // artifact under -Dsanitize-thread, and as one of many artifacts of one
    // configuration, whose engine sources are compiled once (GitHub #445).
    // Never the production artifacts' way (wpt_runner, repl, gc_bench:
    // checkLinkedC holds every C library they link to their modes).
    const tests_engine_link: engine_build.Link = .{ .engine = &engine, .request = .{ .thread_sanitized = sanitize_thread_option, .one_of_many = true } };

    // ========================================================================
    // BUILD OPTIONS
    // ========================================================================

    const spec_filter = b.option(
        []const u8,
        "spec",
        "Run tests for a specific spec (infra, webidl, dom, encoding, url, console, streams, mimesniff, wpt_runner, or 'all')",
    );
    var test_selection: TestSelection = .{
        .file = b.option(
            []const u8,
            "test-file",
            "Build and run only this tests/**/*_test.zig file, as its own executable (with -Dspec=<its directory's spec>)",
        ),
        .engine_link = tests_engine_link,
    };

    // WHATWG TestUtils Standard - Build-time gating
    // Per spec: "must not be enabled in the default shipping configuration of user agents"
    // See: https://testutils.spec.whatwg.org/
    // Default is true for development builds; production builds should use -Denable-test-utils=false
    const enable_test_utils = b.option(
        bool,
        "enable-test-utils",
        "Enable TestUtils namespace (WHATWG TestUtils Standard). " ++
            "Disable with -Denable-test-utils=false for production builds.",
    ) orelse true;

    // The kit's options: which network library and whether it speaks HTTP/2
    // (kit_build.declareOptions), declared here, in this place of the order.
    const kit_options = kit_build.declareOptions(b);
    const system_library = kit_options.system_library;
    const enable_http2 = kit_options.http2;

    // The Chrome DevTools Protocol remote end (src/devtools; CDP part 1,
    // tmp/plans/cdp-part1-design.md). The user, 2026-11-21: "We also need
    // CDP to be a compile flag so it is either compiled into the code or
    // not". Off, the `devtools` module's root is src/devtools/unavailable.zig
    // (nothing else of src/devtools is reachable), `build_options.cdp` is
    // false for the code outside it that exists only for CDP, and the
    // platform's devtools_transport capability is compiled out
    // (`platform_without`, below): the console's --remote-debugging-port and
    // WebDriver's se:cdp answer "built without CDP support".
    const enable_cdp = b.option(
        bool,
        "cdp",
        "The Chrome DevTools Protocol remote end: the console's --remote-debugging-port, WebDriver's se:cdp, the devtools_transport platform capability (default on)",
    ) orelse true;

    // -Dcrane-version: the version the CLI's and the console's `--version`,
    // banner and crash reports print. A release's is build.zig.zon's (the
    // default; the release tool refuses a tag that names another); a
    // nightly's is its date (tools/release/targets.zig `versionOf`), its
    // binary's name saying the channel. What Crane states to pages and
    // clients - the user agent, CDP, MCP, WebDriver, libcrane - is always
    // build.zig.zon's (`package_version`, build_options.crane_version).
    const crane_version = b.option(
        []const u8,
        "crane-version",
        "Crane version string embedded in the crane CLI and crash reports (default: build.zig.zon's .version, " ++ package_version ++ ")",
    ) orelse package_version;
    // -Dcrane-git-sha: the commit, as the release tool passes it (the full
    // SHA): the version line and the crash report abbreviate it, CDP's
    // Browser.getVersion revision states it whole ("@<sha>", as Chrome's
    // names its Chromium commit).
    const crane_git_sha = b.option(
        []const u8,
        "crane-git-sha",
        "Git commit SHA embedded in the crane CLI, crash reports and CDP's Browser.getVersion revision (default: unknown)",
    ) orelse "unknown";
    // -Dchannel: the release channel the crane CLI is built for
    // (tools/crane_channel.zig). A nightly is `crane-nightly` - its binary,
    // its dSYM, its share/ directory and its profile directory named apart
    // from a release's, so the two install side by side (Chrome Canary's
    // model). The nightly's tool passes it (tools/release/targets.zig).
    const channel = b.option(
        crane_channel.Channel,
        "channel",
        "Release channel of the crane CLI: release (bin/crane) or nightly (bin/crane-nightly, installed beside a release) (default: release)",
    ) orelse .release;
    const crane_cli_options = b.addOptions();
    crane_cli_options.addOption([]const u8, "version", crane_version);
    // build.zig.zon's version, which a release's `version` equals.
    crane_cli_options.addOption([]const u8, "package_version", package_version);
    crane_cli_options.addOption([]const u8, "git_sha", crane_git_sha);
    crane_cli_options.addOption([]const u8, "channel", @tagName(channel));
    // -Dcrash-report-dsn: where the opt-in crash reports go (GitHub #129), a
    // Sentry DSN. The published builds pass it (tools/release/targets.zig);
    // it is never in the tree. Empty, the default: the build never sends,
    // and `crane crash-reports status` says so.
    const crash_report_dsn = b.option(
        []const u8,
        "crash-report-dsn",
        "Sentry DSN the opt-in crash reports are sent to (default: none - the build never sends)",
    ) orelse "";
    crane_cli_options.addOption([]const u8, "crash_report_dsn", crash_report_dsn);
    const crane_cli_options_mod = crane_cli_options.createModule();

    // ========================================================================
    // DEBUG OPTIONS
    // ========================================================================

    // Debug output - compile-time flag to enable debug.print statements
    // When false (default), all debug output is completely eliminated from the binary
    const debug_enabled = b.option(
        bool,
        "debug",
        "Enable debug output (use -Ddebug=true to enable)",
    ) orelse false;

    // Debug scope filter - only show debug output for specific scopes
    // Example: -Ddebug-scope=webidl,dom will only show webidl and dom debug
    // output. The engine adapter's own scope, first in the list, is its build
    // file's (`facts.debug_scope`).
    const debug_scope = b.option(
        []const u8,
        "debug-scope",
        b.fmt("Filter debug output by scope (comma-separated: {s}webidl,dom,css,html,url,encoding,streams,fetch,runtime,gc,wpt,general)", .{if (engine.facts.debug_scope) |scope| b.fmt("{s},", .{scope}) else ""}),
    ) orelse "";

    // ========================================================================
    // BUILD OPTIONS MODULE
    // ========================================================================

    const build_options = b.addOptions();
    build_options.addOption(bool, "enable_test_utils", enable_test_utils);
    // Crane's version (build.zig.zon) and commit (-Dcrane-git-sha), for what
    // Crane states to pages and clients: the user agent (fetch), CDP and MCP
    // (devtools), WebDriver's browserVersion and libcrane's crane_version().
    build_options.addOption([]const u8, "crane_version", package_version);
    build_options.addOption([]const u8, "crane_git_sha", crane_git_sha);
    // The one module of it every importer shares (ModuleConfig
    // `build_options_module`); options added below are in it too (the file
    // is written when the build runs).
    const build_options_module = build_options.createModule();
    // -Dcdp: code outside src/devtools that exists only for CDP compiles out
    // behind it (the engine adapter's inspector bridge, among others).
    build_options.addOption(bool, "cdp", enable_cdp);
    // The refcount zombie audit's hooks (dom.refcount_audit: the checks on
    // the hottest node paths, instance_bridge.getNodeBase and Node's state)
    // compile in only when asked, so a normal build pays nothing for them;
    // unit tests always have them (builtin.is_test). The audit sweep's runner
    // is built with -Drefcount-audit=true (refcount8, H-RC8-BUILD-AUDIT).
    // Its own options module, as fetch's network options are: build_options
    // is imported by the engine adapter's module already.
    const refcount_audit = b.option(bool, "refcount-audit", "Compile in the refcount zombie audit (run it with CRANE_REFCOUNT_AUDIT=1); unit tests always have it") orelse false;
    const dom_options = b.addOptions();
    dom_options.addOption(bool, "refcount_audit", refcount_audit);

    // The runtime module's own options (heap_alloc_log), kept separate from
    // debug_options so runtime_mod and webidl_mod never create two modules for
    // the same generated options.zig.
    const heap_alloc_log = b.option(
        bool,
        "heap-alloc-log",
        "Compile in Browser heap allocation/free observer callouts (for profiling/tooling builds; always compiled in Debug)",
    ) orelse false;
    const runtime_options = b.addOptions();
    runtime_options.addOption(bool, "heap_alloc_log", heap_alloc_log);

    // Debug options module (separate from build_options for cleaner imports)
    const debug_options = b.addOptions();
    debug_options.addOption(bool, "debug_enabled", debug_enabled);
    debug_options.addOption([]const u8, "debug_scope", debug_scope);

    // Engine configuration options (for conditional compilation)
    // Phase 8 (DCE): an optional allow-list of WebIDL interfaces to expose.
    //
    // Empty (the default) means "every interface", i.e. exactly today's behaviour.
    // A non-empty comma-separated list restricts the binding and external-reference
    // loops to those names plus their ancestors - `interfaceAllowed` walks
    // `Meta.ParentInterface` upwards, so listing HTMLDivElement also admits
    // HTMLElement, Element, Node and EventTarget. Without that a gated build would
    // expose a constructor whose prototype chain is missing every link above it. The loops that consult this are the only thing
    // forcing all 1,263 interfaces to be analysed - `pub const X = @import(..)` in
    // interfaces/root.zig does NOT, because Zig only analyses referenced decls.
    const interface_allowlist = b.option(
        []const u8,
        "interfaces",
        "Comma-separated WebIDL interfaces to expose (default: all). Shrinks mobile binaries.",
    ) orelse "";
    build_options.addOption([]const u8, "interface_allowlist", interface_allowlist);

    // The adapter's own options module, which the engine adapter's module
    // alone imports: every engine value is there (since batch E5 of
    // tmp/plans/build-protocol-design.md the shared build_options carries
    // none).
    const engine_adapter_options = engine.adapterOptions(b);

    // Validate spec filter.
    //
    // One name per `std.mem.eql(u8, spec_filter.?, "...")` branch below, and one
    // branch per name. Keep the two in step: a name here with no branch silently
    // runs nothing, and a branch with no name here is unreachable because this
    // check exits first.
    //
    // The "Valid specs:" message is derived from this array rather than spelled
    // out a second time. Three copies of one list is what let it rot: the array
    // named 25 of the 28 specs, the message 24, and no two agreed.
    //
    // And the engine adapter's own test directory's spec, which its build file
    // names with the directory (`facts.tests`): valid in a build of that engine.
    const engine_spec: ?[]const u8 = if (engine.facts.tests) |engine_tests| engine_tests.spec else null;
    const valid_specs = [_][]const u8{
        "all",
        "process",
        "infra",
        "webidl",
        "dom",
        "selector",
        "encoding",
        "url",
        "urlpattern",
        "console",
        "streams",
        "mimesniff",
        "compression",
        "quirks",
        "css",
        "storage",
        "cookiestore",
        "runtime",
        "codegen",
        "file",
        "fs",
        "fetch",
        "trusted_types",
        "csp",
        "permissions",
        "html",
        "service_worker",
        "intl",
        "platform",
        "websocket",
        "browser",
        "devtools",
        "xhr",
        "xml",
        "wpt_runner",
        "hr_time",
        "webdriver",
        "release",
    };
    if (spec_filter) |spec| {
        var is_valid = engine_spec != null and std.mem.eql(u8, spec, engine_spec.?);
        for (valid_specs) |valid_spec| {
            if (std.mem.eql(u8, spec, valid_spec)) {
                is_valid = true;
                break;
            }
        }
        if (!is_valid) {
            std.debug.print("Error: Invalid spec '{s}'\n", .{spec});
            std.debug.print("Valid specs:", .{});
            for (valid_specs, 0..) |valid_spec, i| {
                std.debug.print("{s} {s}", .{ if (i == 0) "" else ",", valid_spec });
            }
            if (engine_spec) |engine_tests_spec| std.debug.print(", {s}", .{engine_tests_spec});
            std.debug.print("\n", .{});
            std.process.exit(1);
        }
    }

    // ========================================================================
    // MODULE GRAPHS - one per platform this invocation builds for
    // ========================================================================

    // The shared graph's C libraries, in -Doptimize's mode at Zig's default C
    // sanitizer: the target platform's graph and the testing graph link the
    // same artifacts. A runner graph whose C libraries differ in mode or
    // sanitizer builds its own (runnerGraph); none is ever written to by
    // another graph (checkLinkedC, at the end of build()).
    //
    // The platform protocol's own options - -Dplatform-without,
    // -Dplatform-module, -Dplatform, -Dplatform-static - and the platform
    // they choose, declared by its build side (docs/platform-protocol.md
    // 1.1): the names each takes are the protocol's lists.
    const chosen_platform = platform_build.choose(b, target);
    // -Dcdp=false compiles the remote end's transport out of the platform too.
    const platform_without = if (enable_cdp) chosen_platform.without else withCapability(b, chosen_platform.without, "devtools_transport");
    // The shared graph's C libraries (kit_build.libraries), with the step
    // that installs the kit's image codecs for any target.
    const libraries = kit_build.libraries(b, target, optimize, null, platform_build.prepareC(target), .{
        .options = kit_options,
        .without = platform_without,
        .image_codecs_step = true,
        .cxx = kitCxxLibrary(b, &engine),
    });
    // What the kit asks of a system network library at make time
    // (kit_build.systemLibraryCheck); the end of build() adds it to every
    // top-level step.
    const system_library_check = kit_build.systemLibraryCheck(b, kit_options, build_probe);

    // The library, the CLI and the other products use the target's platform,
    // whose graph registers its modules by name for dependent packages; the
    // test tiers use the tests' (platform_build.tests_platform), in a private
    // graph - the same one when the target's platform is the tests' own; a
    // WPT runner, the one its build names (runnerGraph). docs/platform-
    // protocol.md 1.1.
    const target_platform: Platform = chosen_platform.platform;

    // The engine's startup data for its own tests (its build file's
    // `facts.startup`): THIS build's, made by the adapter where it makes the
    // rest of its startup data (below, `addStartupData`) and passed by path,
    // so the tests depend on it. Never a file found from the current
    // directory: a stale one there made three snapshot tests fail and, where
    // there was none, all of them skip (feature queue, 2026-11-01). The test
    // graph's browser module takes the same path as its default
    // ("startup_data": browser process.zig), so every test harness's Browser
    // starts from the snapshot of the build graph it was built in - never a
    // working directory's, which on 2026-12-03 was another tree's in a shared
    // pool mirror (GitHub #105). The products' graphs take the products'
    // copy, built into each program (`engine_startup_products`, GitHub #211):
    // a copied or moved binary starts with it.
    const engine_startup_tests = engine.startupTestOptions(b);
    const engine_startup_test_module: ?*std.Build.Module = if (engine_startup_tests) |startup_tests| startup_tests.createModule() else null;
    const no_startup_data = b.addOptions().createModule();
    const tests_startup_data = engine_startup_test_module orelse no_startup_data;
    // The startup data every product carries: one module for every products
    // graph, which the engine adapter fills where it makes the rest of its
    // startup data (`addStartupData`, below) - the file its generator wrote
    // for the build's target, or why there is none.
    const engine_startup_products = engine.startupProducts(b);

    const module_config: ModuleConfig = .{
        .startup_data = if (target_platform == platform_build.tests_platform) tests_startup_data else engine_startup_products.module,
        .optimize = optimize,
        .build_options = build_options,
        .build_options_module = build_options_module,
        .dom_options = dom_options,
        .runtime_options = runtime_options,
        .engine_adapter_options = engine_adapter_options,
        .debug_options = debug_options,
        .engine = &engine,
        .kit_options = kit_options,
        .cdp = enable_cdp,
        .libraries = libraries,
        .platform_without = platform_without,
        .platform_static = chosen_platform.static,
        .platform_module = chosen_platform.module_path,
        .tables = addGeneratedTables(b),
        .impl_names = implModuleNames(b),
    };
    const crane_graph = addCraneModules(b, target, target_platform, module_config, true);
    const testing_graph = if (target_platform == platform_build.tests_platform) crane_graph else testing: {
        var testing_config = module_config;
        testing_config.startup_data = tests_startup_data;
        break :testing addCraneModules(b, target, platform_build.tests_platform, testing_config, false);
    };

    // The WPT runner's two builds (tests/wpt_runner/build_mode.zig
    // `RunnerBuild`; the user, 2026-11-09: "I want our WPT to only ever run
    // Crane with the exact same configuration and memory setup that Crane
    // would have running in a production environment. We should never
    // special case something" - and "ok then we should architect ours like
    // the way browsers do it"). wpt.fyi scores the browsers' SHIPPING builds;
    // their own CI also runs WPT on debug and sanitizer builds, which never
    // feed a score. So:
    // - `wpt_runner` (`zig build wpt-runner`) is the PRODUCTION run: Crane
    //   exactly as its own browser, the release console, is built - every
    //   part in the release mode, the C code at that mode's own sanitizer,
    //   libc's malloc, and the console's platform graph (the target's own
    //   adapter, never the testing platform's compiled-in test
    //   capabilities). It shares the release console's graph, so the two
    //   cannot drift (build_mode.zig pins the configuration). Generation
    //   sweeps, the progress site, lane A/B pass counts and every timing.
    // - `wpt_runner_bug_finding` (`zig build wpt-runner-bug-finding`) is the
    //   BUG-FINDING run: the same platform graph, with detection added -
    //   Crane's modules keep -Doptimize's `builtin.mode` (Debug: the refcount
    //   ledger, the isolate cleanup validation), the C code at the full
    //   sanitizer, the leak- and double-free-detecting allocator with
    //   poison-on-free. Never published, never timed. `-Dwpt-runner-optimize`
    //   sets its root's mode (Debug for a diagnosis).
    // `-Dwpt-runner-release` / `-Dwpt-runner-release-fast` choose the release
    // console's mode - ReleaseSafe, the headline, or the ReleaseFast column
    // (the user, 2026-11-04 and 11-05) - and production follows it. The two
    // name different builds: both at once is refused.
    const runner_release_safe = b.option(
        bool,
        "wpt-runner-release",
        "Crane's release build in ReleaseSafe - the console, the production WPT runner (always) and gc_bench: every part ReleaseSafe, the C code at ReleaseSafe's default sanitizer, libc's malloc",
    ) orelse false;
    const runner_release_fast = b.option(
        bool,
        "wpt-runner-release-fast",
        "-Dwpt-runner-release with only the mode changed: the console, the production WPT runner and gc_bench ReleaseFast throughout, no C sanitizer - for timing beside the ReleaseSafe release build",
    ) orelse false;
    const runner_release = runner_build_mode.releaseOption(runner_release_safe, runner_release_fast) catch {
        std.debug.print("Error: -Dwpt-runner-release and -Dwpt-runner-release-fast name two release builds; pass one\n", .{});
        std.process.exit(1);
    };
    const runner_optimize_option = b.option(
        std.builtin.OptimizeMode,
        "wpt-runner-optimize",
        "Optimize mode of the bug-finding WPT runner's root and of gc_bench (default: ReleaseSafe, or -Doptimize when given; Debug for a diagnosis). The production runner is always the release console's",
    );
    const optimize_given = b.user_input_options.contains("optimize") or b.graph.release_mode != .off;
    const production_build = runner_build_mode.runnerBuild(.production, runner_release, runner_optimize_option, optimize, optimize_given);
    const bug_finding_build = runner_build_mode.runnerBuild(.bug_finding, runner_release, runner_optimize_option, optimize, optimize_given);
    // gc_bench keeps the runner rule it was built with: the bug-finding
    // root's mode, or the release build under -Dwpt-runner-release.
    const gc_bench_modes = if (runner_release) |release| runner_build_mode.releaseRunner(release) else bug_finding_build.modes;
    // The production graph: a private graph of the console's platform in the
    // release modes (docs/lessons/workflow-a-second-graph-of-the-target-
    // platform-must-be-private.md), over C libraries built at the root's
    // sanitizer - a .trap root links no full UBSan runtime, so C built with
    // .full would not link (docs/lessons/workflow-a-release-root-over-debug-
    // c-libraries-must-link-the-full-sanitizer-runtime.md). The release
    // console links this same graph (repl_graph below).
    const production_graph = runnerGraph(b, target, production_build, .{
        .module_config = module_config,
        .target_platform = target_platform,
        .shared = crane_graph,
        .tests = testing_graph,
    });
    // The bug-finding graph: the same platform; the shared graph itself when
    // its modes are -Doptimize's throughout (`-Doptimize=Debug`), else a
    // private one with its own C libraries in its root's mode.
    const bug_finding_graph = runnerGraph(b, target, bug_finding_build, .{
        .module_config = module_config,
        .target_platform = target_platform,
        .shared = crane_graph,
        .tests = testing_graph,
    });
    // The mode and C sanitizer of each graph's C libraries: the shared
    // graph's are -Doptimize's at Zig's default; a runner graph's are its
    // modes' (the kit's system-library option builds every runner on the
    // shared graph, runnerGraph). What each binary bundles of the UBSan runtime follows
    // from them (addWptRunner, gc_bench), and checkLinkedC holds every build
    // to them at the end of build().
    const shared_c: CModes = .{ .optimize = optimize, .sanitize_c = null };
    const production_c: CModes = if (system_library) shared_c else .libraries(production_build.modes);
    const bug_finding_c: CModes = if (system_library) shared_c else .libraries(bug_finding_build.modes);
    const crane_specs_mod = crane_graph.crane_specs;
    const clock_mod = crane_graph.clock;
    const host_mod = crane_graph.host;
    const memory_mod = crane_graph.memory;
    const infra_mod = crane_graph.infra;
    const webidl_mod = crane_graph.webidl;
    const storage_mod = crane_graph.storage;
    const runtime_mod = crane_graph.runtime;
    const engine_impl_mod = crane_graph.engine_impl;
    const codegen_mod = crane_graph.codegen;
    const callbacks_mod = crane_graph.callbacks;
    const dictionaries_mod = crane_graph.dictionaries;
    const enums_mod = crane_graph.enums;
    const namespaces_mod = crane_graph.namespaces;
    const typedefs_mod = crane_graph.typedefs;
    const interfaces_mod = crane_graph.interfaces;
    const engine_mod = crane_graph.engine;
    const dom_mod = crane_graph.dom;
    const mixins_mod = crane_graph.mixins;
    const encoding_mod = crane_graph.encoding;
    const url_mod = crane_graph.url;
    const console_mod = crane_graph.console;
    const streams_mod = crane_graph.streams;
    const mimesniff_mod = crane_graph.mimesniff;
    const csp_mod = crane_graph.csp;
    const fetch_mod = crane_graph.fetch;
    const trusted_types_mod = crane_graph.trusted_types;
    const hr_time_mod = crane_graph.hr_time;
    const websocket_mod = crane_graph.websocket;
    const platform_mod = crane_graph.platform;
    const html_core_mod = crane_graph.html_core;
    const html_mod = crane_graph.html;
    const permissions_mod = crane_graph.permissions;
    const browser_mod = crane_graph.browser;
    const webdriver_mod = crane_graph.webdriver;
    const intl_mod = crane_graph.intl;

    // ========================================================================
    // TESTS - GENERIC SPEC FILTERING
    // ========================================================================

    const test_step = b.step("test", "Run WHATWG spec tests (use -Dspec=<name> to filter)");
    // The storage engines' test executables, compiled and not run (lane
    // prof1, the integrator 2026-11-21 9:03 PM ET: a compile break in a test
    // hides where no step builds it): src/storage, tests/storage,
    // src/cookiestore, src/platform, tests/platform and tests/browser.
    const check_storage_tests = b.step("check-storage-tests", "Compile the storage, cookie, platform and browser test executables (nothing runs)");

    // tools/test_launcher runs EVERY test executable (addSuiteRun): seeded
    // batches of child processes over the Zig test runner's protocol, a
    // per-test timeout, and every failure re-run alone and classified
    // (tmp/plans/test-architecture-recommendation.md, step 3).
    // `test-launch` runs the test executables alone, without the lints and
    // checks `test` adds; -Dspec and -Dtest-file select them for both.
    const launch: *const TestLaunch = launch: {
        const many_browsers = b.option(bool, "many-browsers", "The many-Browsers variant: every test runs beside a second, busy Browser on another thread of its process (suites that link the engine)") orelse false;
        const test_log_level = b.option(std.log.Level, "test-log-level", "The test executables' log level: compiled and printed while a test runs (default: compiled at info, printed at warn; debug for a local diagnosis)");
        // The CRANE_POISON_FREES switch the launcher reads for libc's
        // scribbling in every test child (child.zig, `malloc_scribble`), as
        // the Crane test runner reads it (lane poison2): std only.
        const launcher_poisoning = b.createModule(.{
            .root_source_file = b.path("tests/test_runner/poisoning.zig"),
            .target = b.graph.host,
            .optimize = .Debug,
        });
        const launcher_module = b.createModule(.{
            .root_source_file = b.path("tools/test_launcher/main.zig"),
            // Build-time tool: runs on the host, as codegen does.
            .target = b.graph.host,
            .optimize = .Debug,
            .imports = &.{.{ .name = "poisoning", .module = launcher_poisoning }},
        });
        const launcher = b.addExecutable(.{ .name = "test_launcher", .root_module = launcher_module });
        const launch_step = b.step("test-launch", "Run the selected test executables through tools/test_launcher, without test's lints and checks (-Dspec=<dir> -Dlaunch-batch=B -Dlaunch-seed=S|random)");

        // The launcher's own tests (the scheduler, the seeded plan, the
        // classification, the server and the protocol, against fakes and a
        // fixture executable): part of `test`, and `test-launcher` alone.
        // They are the one test executable the build runner runs directly:
        // a launcher cannot vouch for itself.
        const launcher_fixture = b.addTest(.{
            .name = "test_launcher_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tools/test_launcher/fixture_test.zig"),
                .target = b.graph.host,
                .optimize = .Debug,
            }),
        });
        const launcher_fixture_options = b.addOptions();
        launcher_fixture_options.addOptionPath("path", launcher_fixture.getEmittedBin());
        // The Crane test runner's state check, failing, over tests that each
        // leave one kind of state behind (tests/test_runner_fixture/): run as
        // real processes by child.zig's tests, which read each test's
        // verdict and the field its output names.
        const state_fixture = b.addTest(.{
            .name = "test_state_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/test_runner_fixture/state_fixture.zig"),
                .target = target,
                .imports = &.{
                    .{ .name = "runtime", .module = testing_graph.runtime },
                    .{ .name = "dom", .module = testing_graph.dom },
                },
            }),
        });
        _ = useCraneTestRunner(b, state_fixture, &engine, "test_state_fixture", .fail, .per_test, &.{}, false, test_log_level);
        launcher_fixture_options.addOptionPath("state_path", state_fixture.getEmittedBin());
        // A joined executable as -Dtest-binaries=engine makes one (tests/
        // test_runner_fixture/joined_fixture.zig): two members, "start."
        // (.process_start, as the engine adapter's own suite) and "held."
        // (the default .per_test),
        // each judged by its own row (lane onebin3).
        const joined_fixture = b.addTest(.{
            .name = "test_joined_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/test_runner_fixture/joined_fixture.zig"),
                .target = target,
                .imports = &.{
                    .{ .name = "runtime", .module = testing_graph.runtime },
                    .{ .name = "dom", .module = testing_graph.dom },
                },
            }),
        });
        _ = useCraneTestRunner(b, joined_fixture, &engine, "test_joined_fixture", .fail, .per_test, &.{
            .{ .prefix = "start.", .config = .{ .standalone_runtime = .process_start }, .plain = false },
            .{ .prefix = "held.", .config = .{}, .plain = false },
        }, false, test_log_level);
        launcher_fixture_options.addOptionPath("joined_path", joined_fixture.getEmittedBin());
        // Reads after a free, through std.testing.allocator and through a
        // test's own allocator (tests/test_runner_fixture/poison_fixture.zig):
        // child.zig's tests check that each fails by its name - it reads the
        // poison, or faults on it - and that CRANE_POISON_FREES=0 lets it
        // read the old bytes and pass (lane poison2).
        const poison_fixture = b.addTest(.{
            .name = "test_poison_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/test_runner_fixture/poison_fixture.zig"),
                .target = target,
                // std.heap.c_allocator: libc's malloc, which the launcher's
                // MallocScribble poisons.
                .link_libc = true,
            }),
        });
        _ = useCraneTestRunner(b, poison_fixture, &engine, "test_poison_fixture", .fail, .per_test, &.{}, false, test_log_level);
        launcher_fixture_options.addOptionPath("poison_path", poison_fixture.getEmittedBin());
        // A test that races, built with ThreadSanitizer: child.zig's tests
        // check that the launcher's TSAN_OPTIONS make the race a crash of
        // its process, blamed on that test (-Dsanitize-thread's contract).
        const tsan_fixture = b.addTest(.{
            .name = "test_launcher_tsan_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tools/test_launcher/tsan_fixture_test.zig"),
                .target = b.graph.host,
                .optimize = .Debug,
                .sanitize_thread = true,
            }),
        });
        launcher_fixture_options.addOptionPath("tsan_path", tsan_fixture.getEmittedBin());
        // -Dmany-browsers: a test that assumes it is the only Browser of its
        // process, and one that assumes nothing - child.zig's tests check that
        // the variant's busy Browser runs beside them and works cleanly. It
        // links the engine, so it is built only in that build. It imports the engine
        // as every test executable that links it does (`addTestRootWith`),
        // so the Crane test runner treats it as one: the engine's process
        // start before its first test, the engine's counters in its state
        // check - and child.zig can ask of it what it asks of them (that a
        // run which only lists its tests starts no engine).
        if (many_browsers) {
            const many_fixture = b.addTest(.{
                .name = "test_many_browsers_fixture",
                .root_module = b.createModule(.{
                    .root_source_file = b.path("tests/test_runner_fixture/many_browsers_fixture.zig"),
                    .target = target,
                    .imports = &.{
                        .{ .name = "runtime", .module = testing_graph.runtime },
                        .{ .name = "browser", .module = testing_graph.browser },
                        .{ .name = "engine", .module = testing_graph.engine },
                    },
                }),
            });
            tests_engine_link.into(b, many_fixture.root_module);
            _ = useCraneTestRunner(b, many_fixture, &engine, "test_many_browsers_fixture", .fail, .per_test, &.{}, true, test_log_level);
            launcher_fixture_options.addOptionPath("many_browsers_path", many_fixture.getEmittedBin());
            // Under -Dsanitize-thread the fixture shares the tests'
            // instrumented modules: child.zig's tests run it as the launcher
            // runs any test child of that build - with its TSAN_OPTIONS, the
            // suppression file among them.
            launcher_fixture_options.addOption(bool, "many_browsers_sanitized", sanitize_thread_option);
            launcher_fixture_options.addOptionPath("tsan_suppressions_path", b.path(tsan_suppressions_path));
        }
        const launcher_test_module = b.createModule(.{
            .root_source_file = b.path("tools/test_launcher/main.zig"),
            .target = b.graph.host,
            .optimize = .Debug,
            .imports = &.{
                .{ .name = "launcher_fixture", .module = launcher_fixture_options.createModule() },
                .{ .name = "poisoning", .module = launcher_poisoning },
            },
        });
        const own_tests = b.addTest(.{ .name = "test_launcher", .root_module = launcher_test_module });
        const launcher_tests = b.addRunArtifact(own_tests);
        test_step.dependOn(&launcher_tests.step);
        b.step("test-launcher", "Run tools/test_launcher's own tests").dependOn(&launcher_tests.step);

        // Every test executable compiled, none run: tests/ directories and
        // src's in-file test roots alike (addSuiteRunWith), and the
        // launcher's own tests.
        const check_tests_step = b.step("check-tests", "Compile every test executable - the tests/ directories and src's in-file test roots - without running them");
        // queue 43 (lane tools3, [ruling tools3-3]): tests/cli/mcp_flags_test.zig
        // alone (wired with tests/cli) and every directory's configuration
        // around an empty test file, each built and linked as -Dtest-file
        // builds one file.
        test_selection.alone_check = b.step("check-test-file", "Link tests/cli/mcp_flags_test.zig alone and each tests/<dir>/ configuration around an empty test file, as -Dtest-file builds one file (queue 43; part of test and check-tests)");
        // Part of every test run: about a minute of links on server1, and at
        // the fix's mutation it failed tests-cli-alone, tests-browser-alone
        // and mcp_flags_test-alone ([ruling tools3-3]).
        test_step.dependOn(test_selection.alone_check.?);
        check_tests_step.dependOn(test_selection.alone_check.?);
        check_tests_step.dependOn(&own_tests.step);
        const l = b.allocator.create(TestLaunch) catch @panic("OOM");
        l.* = .{
            .step = launch_step,
            .check_tests = check_tests_step,
            .launcher = launcher,
            .own_tests = own_tests,
            .batch = b.option(u32, "launch-batch", "Tests per child process for every suite, overriding build.zig's suite_configs (1 = a process per test; 0 = the whole suite in one process)"),
            .jobs = b.option(u32, "launch-jobs", "Test processes at once for the whole build (default: the CPU count)"),
            .seed = b.option([]const u8, "launch-seed", "The launcher's seed: digest (default: from each test executable's bytes, printed; unchanged suites stay cached), random (fresh every run, never cached), or a value") orelse "digest",
            .timeout = b.option(u32, "launch-timeout", "Per-test timeout in seconds (default 300; tests build.zig lists as slow get 4x)") orelse 300,
            .shuffle = b.option(bool, "launch-shuffle", "true: shuffle every suite's order and batches from the seed; false: index order everywhere (default: each suite's suite_configs row, mostly shuffled)"),
            .sanitize_thread = sanitize_thread_option,
            .many_browsers = many_browsers,
            .log_level = test_log_level,
            .engine = &engine,
            .browser_module = testing_graph.browser,
            .test_exes = test_exes: {
                const list = b.allocator.create(std.ArrayList(*std.Build.Step.Compile)) catch @panic("OOM");
                list.* = .empty;
                break :test_exes list;
            },
            .test_runs = test_runs: {
                const list = b.allocator.create(std.ArrayList(*std.Build.Step.Run)) catch @panic("OOM");
                list.* = .empty;
                break :test_runs list;
            },
            .verify = testVerifySelection(b, build_probe),
            .inputs = inputs: {
                const tracked = b.allocator.create(ConfigureInputs) catch @panic("OOM");
                tracked.* = .{};
                break :inputs tracked;
            },
            .filters = b.option([]const []const u8, "test-filter", "Run only the tests this pattern matches (repeatable: any of them): the whole test name, `*` any run of characters - names start with the file's stem, so 'mutation_test*' is a file and '*removes*' any name holding 'removes'. Selected at run time: nothing recompiles, and a suite with no match runs nothing") orelse &.{},
        };
        break :launch l;
    };
    test_selection.launch = launch;
    test_selection.inputs = launch.inputs;
    const test_binaries = b.option(TestBinaries, "test-binaries", "How `test` compiles tests/<dir>/: dirs (an executable each, the default: a test-file change rebuilds one directory) or engine (ONE executable for the directories that link the engine: for cold full gates)") orelse .dirs;
    if (test_binaries == .engine and test_selection.file == null) {
        const one = b.allocator.create(OneBinary) catch @panic("OOM");
        one.* = .{ .step = test_step, .engine_link = tests_engine_link };
        test_selection.one = one;
    }
    test_selection.suite_dirs = suite_dirs: {
        const list = b.allocator.create(std.ArrayList([]const u8)) catch @panic("OOM");
        list.* = .empty;
        break :suite_dirs list;
    };

    // The Crane test runner's many-Browsers neighbour (tests/test_runner/
    // neighbour.zig): its thread and handshake, std only, tested with a fake
    // work function. Run through the launcher like any suite; part of
    // `test` and of `test-launcher`.
    {
        const neighbour_tests = b.addTest(.{
            .name = "test_runner-neighbour",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/test_runner/neighbour.zig"),
                .target = target,
                .optimize = optimize,
            }),
        });
        const run_neighbour_tests = addSuiteRun(b, launch, neighbour_tests, "test_runner-neighbour", null);
        if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) test_step.dependOn(&run_neighbour_tests.step);
        b.top_level_steps.get("test-launcher").?.step.dependOn(&run_neighbour_tests.step);
    }

    // Poison on free (tests/test_runner/poisoning.zig, lane poison2): the
    // Poisoning front, the DebugAllocator a test makes for itself, and the
    // CRANE_POISON_FREES switch - std only, under the Crane test runner it
    // serves (its `poison_frees` decides). Part of `test` and of
    // `test-launcher`.
    {
        const poisoning_tests = b.addTest(.{
            .name = "test_runner-poisoning",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/test_runner/poisoning.zig"),
                .target = target,
                .optimize = optimize,
            }),
        });
        const run_poisoning_tests = addSuiteRun(b, launch, poisoning_tests, "test_runner-poisoning", null);
        // -Dverify-files=tests/test_runner/poisoning.zig: its tests live in
        // the module, as the WPT runner's harness modules' do.
        addTestVerify(b, launch, poisoning_tests, "test_runner-poisoning", "tests/test_runner", &.{"poisoning.zig"});
        if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) test_step.dependOn(&run_poisoning_tests.step);
        b.top_level_steps.get("test-launcher").?.step.dependOn(&run_poisoning_tests.step);
    }

    // What -Dtarget can build without running anything there: the artifacts
    // that link no engine are built (the image codecs, the platform
    // conformance tests); those that link the engine (crane, wpt_runner) are
    // compiled without a binary, which analyses all their Zig and compiles
    // the engine adapter's C++, and never links - the engine's prebuilt
    // archives exist for the build machine's target only. A platform
    // adapter's cross-target check runs it for its targets
    // (platform_build.cross_checks); `crane-check` is the host's crane compile.
    const check_target_step = b.step("check-target", "Build what -Dtarget can build (codecs, platform tests); compile crane and wpt_runner without linking");
    // The platform tests check-target compiles without linking, for a target
    // with no sysroot here (targetCheckOf).
    var target_compile_only: std.ArrayList(*std.Build.Step.Compile) = .empty;
    if (libraries.image_codecs) |codecs| check_target_step.dependOn(&codecs.step);

    // tests/eventsource/: a directory suite (addTestFilesFromDir), its own
    // step's and `test`'s. Built for the target, as the testing graph it
    // imports is: a host root over target modules mixes two targets in one
    // compile, and for a cross target std.c is the host system's under
    // kit/posix's branch for the target (pthread_setname_np: expected 1
    // argument(s), found 2).
    const eventsource_test_step = b.step("test-eventsource", "Run server-sent event parser and connection tests");
    const eventsource_test_imports = [_]std.Build.Module.Import{
        .{ .name = "eventsource", .module = testing_graph.eventsource },
        .{ .name = "infra", .module = testing_graph.infra },
        .{ .name = "fetch", .module = testing_graph.fetch },
    };
    addTestFilesFromDir(b, eventsource_test_step, "tests/eventsource", target, &eventsource_test_imports, false, test_selection) catch |err| {
        std.debug.print("Warning: Failed to add eventsource test files: {}\n", .{err});
    };
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "eventsource")) {
        test_step.dependOn(eventsource_test_step);
    }

    const webcrypto_tests = b.addTest(.{ .root_module = testing_graph.webcrypto });
    const run_webcrypto_tests = addSuiteRun(b, launch, webcrypto_tests, "src-webcrypto", null);
    const webcrypto_test_step = b.step("test-webcrypto", "Run Web Cryptography API primitive tests");
    webcrypto_test_step.dependOn(&run_webcrypto_tests.step);
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) {
        test_step.dependOn(&run_webcrypto_tests.step);
    }

    // Web Authentication's authenticator model, virtual authenticators and
    // their WebDriver automation (src/credentials; lane webauthn1).
    const credentials_tests = b.addTest(.{ .root_module = testing_graph.credentials });
    const run_credentials_tests = addSuiteRun(b, launch, credentials_tests, "src-credentials", null);
    const credentials_test_step = b.step("test-credentials", "Run Web Authentication authenticator model and automation tests");
    credentials_test_step.dependOn(&run_credentials_tests.step);
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) {
        test_step.dependOn(&run_credentials_tests.step);
    }

    // The kit's linked-versions test (kit_build.versions_test): what the
    // binary links, asked of the linked code. Not under the kit's system
    // library option: there is no library artifact of the kit's to ask.
    const versions_test = kit_build.versions_test;
    recordSuiteDir(b, test_selection, versions_test.dir);
    if (versions_test.module(b, target, platform_build.prepareC(target), libraries, testing_graph.fetch)) |deps_test_mod| {
        const deps_test_exe = b.addTest(.{ .root_module = deps_test_mod });
        const run_deps_tests = addSuiteRun(b, launch, deps_test_exe, versions_test.suite, null);
        // test-verify -Dverify-files=tests/linked_libraries/versions_test.zig.
        addTestVerify(b, launch, deps_test_exe, versions_test.suite, versions_test.dir, &.{"versions_test.zig"});
        b.step(versions_test.step_name, versions_test.step_description).dependOn(&run_deps_tests.step);
        if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) {
            test_step.dependOn(&run_deps_tests.step);
        }
    }

    const test_all = spec_filter == null or std.mem.eql(u8, spec_filter.?, "all");
    const test_infra = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "infra"));
    const test_release = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "release"));

    // tests/release/: the release tooling's own tests (tools/release/), std
    // only - what a release binary may load (linkage.zig).
    if (test_release) {
        // One module per compilation: a file may belong to one module only.
        const release_channel = craneChannelModule(b, target, optimize);
        const release_imports = [_]std.Build.Module.Import{
            .{ .name = "release_linkage", .module = b.createModule(.{ .root_source_file = b.path("tools/release/linkage.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_retention", .module = b.createModule(.{ .root_source_file = b.path("tools/release/retention.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_targets", .module = b.createModule(.{ .root_source_file = b.path("tools/release/targets.zig"), .target = target, .optimize = optimize, .imports = &.{.{ .name = "crane_channel", .module = release_channel }} }) },
            .{ .name = "release_package", .module = b.createModule(.{ .root_source_file = b.path("tools/release/package.zig"), .target = target, .optimize = optimize, .imports = &.{.{ .name = "crane_channel", .module = release_channel }} }) },
            .{ .name = "release_smoke", .module = b.createModule(.{ .root_source_file = b.path("tools/release/smoke.zig"), .target = target, .optimize = optimize, .link_libc = true }) },
            .{ .name = "release_workflows", .module = b.createModule(.{ .root_source_file = b.path("tools/release/workflows.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_pool_slot", .module = b.createModule(.{ .root_source_file = b.path("tools/release/pool_slot.zig"), .target = target, .optimize = optimize, .link_libc = true }) },
            .{ .name = "release_remote", .module = b.createModule(.{ .root_source_file = b.path("tools/release/remote.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_nightly_hold", .module = b.createModule(.{ .root_source_file = b.path("tools/release/nightly_hold.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_phases", .module = b.createModule(.{ .root_source_file = b.path("tools/release/phases.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_bundle_archive", .module = b.createModule(.{ .root_source_file = b.path("tools/release/bundle_archive.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_sentry", .module = b.createModule(.{ .root_source_file = b.path("tools/release/sentry.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_notes", .module = b.createModule(.{ .root_source_file = b.path("tools/release/notes.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_changes", .module = b.createModule(.{ .root_source_file = b.path("tools/release/changes.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_scan", .module = b.createModule(.{ .root_source_file = b.path("tools/release/scan.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_panic_sites", .module = b.createModule(.{ .root_source_file = b.path("tools/release/panic_sites.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "release_signing", .module = b.createModule(.{ .root_source_file = b.path("tools/release/signing.zig"), .target = target, .optimize = optimize, .imports = &.{.{ .name = "crane_channel", .module = release_channel }} }) },
            .{ .name = "release_notices", .module = b.createModule(.{ .root_source_file = b.path("tools/release/notices.zig"), .target = target, .optimize = optimize }) },
            .{ .name = "crane_channel", .module = release_channel },
            // The one-line installer at the repository's root (`install`),
            // which tests/release/install_test.zig runs: a path option, so
            // a change to the script re-runs the tests. And the notices every
            // release asset ships, held to build.zig.zon's packages and to
            // the JavaScript engine's license manifest (its build script's
            // `licenses` step; GitHub #493) by tests/release/notices_test.zig.
            .{ .name = "release_fixtures", .module = release_fixtures: {
                const options = b.addOptions();
                options.addOptionPath("install_script", b.path("install"));
                options.addOptionPath("notices", b.path("THIRD_PARTY_NOTICES.md"));
                options.addOptionPath("zon", b.path("build.zig.zon"));
                options.addOptionPath("nightly_unit", b.path("tools/release/systemd/crane-nightly.service"));
                options.addOptionPath("entitlements", b.path("tools/release/crane.entitlements"));
                options.addOptionPath("engine_licenses", b.path("tools/release/engine_licenses.txt"));
                break :release_fixtures options.createModule();
            } },
        };
        addTestFilesFromDir(b, test_step, "tests/release", target, &release_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add release test files: {}\n", .{err});
        };
    }
    const test_process = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "process"));
    const test_webidl = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "webidl"));
    const test_dom = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "dom"));
    const test_selector = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "selector"));
    const test_encoding = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "encoding"));
    const test_url = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "url"));
    const test_urlpattern = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "urlpattern"));
    const test_console = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "console"));
    const test_streams = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "streams"));
    const test_compression = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "compression"));
    const test_mimesniff = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "mimesniff"));
    const test_quirks = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "quirks"));
    const test_css = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "css"));
    const test_xml = test_all or (spec_filter != null and std.mem.eql(u8, spec_filter.?, "xml"));

    if (test_process) {
        // src/process: the start-up phase and Hook(T) (moved from src/dom by
        // lane hookfreeze2; their tests ran in src-dom until then).
        const process_tests = b.addTest(.{ .root_module = testing_graph.process });
        const run_process_tests = addSuiteRun(b, launch, process_tests, "src-process", null);
        test_step.dependOn(&run_process_tests.step);
    }

    if (test_infra) {
        const infra_tests = b.addTest(.{ .root_module = testing_graph.infra });
        const run_infra_tests = addSuiteRun(b, launch, infra_tests, "src-infra", null);
        test_step.dependOn(&run_infra_tests.step);

        // tests/infra/: never compiled until lane flakes2 (2026-11-02) - no
        // suite named the directory (checkEveryTestDirectoryIsASuite).
        // invariant_sites_test.zig (queue 273) runs its fixture built
        // ReleaseSafe, where LLVM merges std.debug.assert's panic calls, and
        // ReleaseFast, where invariant.assert must be std.debug.assert's code.
        const invariant_fixtures = b.addOptions();
        for ([_]std.builtin.OptimizeMode{ .safe, .fast }) |mode| {
            const fixture = b.addExecutable(.{
                .name = b.fmt("invariant_sites_fixture_{s}", .{@tagName(mode)}),
                .root_module = b.createModule(.{
                    .root_source_file = b.path("tests/infra/invariant_sites_fixture.zig"),
                    .target = target,
                    .optimize = mode,
                    .strip = false,
                    .imports = &.{.{ .name = "invariant", .module = b.createModule(.{
                        .root_source_file = b.path("src/base/invariant.zig"),
                        .target = target,
                        .optimize = mode,
                    }) }},
                }),
            });
            invariant_fixtures.addOptionPath(if (mode == .safe) "release_safe" else "release_fast", fixture.getEmittedBin());
        }
        const infra_imports = [_]std.Build.Module.Import{
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "invariant", .module = testing_graph.invariant },
            .{ .name = "invariant_fixtures", .module = invariant_fixtures.createModule() },
        };
        addTestFilesFromDir(b, test_step, "tests/infra", target, &infra_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add infra test files: {}\n", .{err});
        };
    }

    if (test_webidl) {
        const webidl_tests = b.addTest(.{ .root_module = testing_graph.webidl });
        const run_webidl_tests = addSuiteRun(b, launch, webidl_tests, "src-webidl", null);
        test_step.dependOn(&run_webidl_tests.step);

        // Add dedicated test files from tests/webidl/
        const webidl_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "streams", .module = testing_graph.streams },
            .{ .name = "console", .module = testing_graph.console },
        };
        addTestFilesFromDir(b, test_step, "tests/webidl", target, &webidl_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add webidl test files: {}\n", .{err});
        };
    }

    if (test_dom) {
        const dom_tests = b.addTest(.{ .root_module = testing_graph.dom });
        const run_dom_tests = addSuiteRun(b, launch, dom_tests, "src-dom", null);
        test_step.dependOn(&run_dom_tests.step);

        // Add dedicated test files from tests/dom/
        const dom_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "selector", .module = testing_graph.selector },
            .{ .name = "runtime", .module = testing_graph.runtime },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "enums", .module = testing_graph.enums },
            // tests/dom/hr_time_coarsen_exactness_test.zig: the coarsening grid's exact arithmetic.
            .{ .name = "hr_time", .module = testing_graph.hr_time },
        };
        // runs_engine = true: tests/dom/mutation_test.zig calls dom.mutation.insert
        // and .adopt, and src/dom/mutation.zig reaches the NodeList, Range and
        // NodeIterator interfaces and interfaces.NodeList.vtable - i.e. the engine
        // adapter's FFI layer, which also drags in libuv's event loop. With
        // `false` this was the only one of 262 build steps that failed to link,
        // with 246 undefined symbols (236 of the adapter's C++ + 10 _uv_*).
        addTestFilesFromDir(b, test_step, "tests/dom", target, &dom_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add dom test files: {}\n", .{err});
        };
    }

    if (test_selector) {
        const selector_tests = b.addTest(.{ .root_module = testing_graph.selector });
        const run_selector_tests = addSuiteRun(b, launch, selector_tests, "src-selector", null);
        test_step.dependOn(&run_selector_tests.step);

        // Add dedicated test files from tests/selector/
        const selector_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "selector", .module = testing_graph.selector },
        };
        addTestFilesFromDir(b, test_step, "tests/selector", target, &selector_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add selector test files: {}\n", .{err});
        };
    }

    if (test_encoding) {
        const encoding_tests = b.addTest(.{ .root_module = testing_graph.encoding });
        const run_encoding_tests = addSuiteRun(b, launch, encoding_tests, "src-encoding", null);
        test_step.dependOn(&run_encoding_tests.step);

        // Add dedicated test files from tests/encoding/
        const encoding_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "encoding", .module = testing_graph.encoding },
        };
        addTestFilesFromDir(b, test_step, "tests/encoding", target, &encoding_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add encoding test files: {}\n", .{err});
        };
    }

    if (test_url) {
        const url_tests = b.addTest(.{ .root_module = testing_graph.url });
        const run_url_tests = addSuiteRun(b, launch, url_tests, "src-url", null);
        test_step.dependOn(&run_url_tests.step);

        // Add dedicated test files from tests/url/
        const url_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "encoding", .module = testing_graph.encoding },
            .{ .name = "url", .module = testing_graph.url },
        };
        addTestFilesFromDir(b, test_step, "tests/url", target, &url_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add url test files: {}\n", .{err});
        };
    }

    if (test_urlpattern) {
        const urlpattern_tests = b.addTest(.{ .root_module = testing_graph.urlpattern });
        const run_urlpattern_tests = addSuiteRun(b, launch, urlpattern_tests, "src-urlpattern", null);
        test_step.dependOn(&run_urlpattern_tests.step);

        // Add dedicated test files from tests/urlpattern/
        const urlpattern_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "urlpattern", .module = testing_graph.urlpattern },
            .{ .name = "url", .module = testing_graph.url },
        };
        addTestFilesFromDir(b, test_step, "tests/urlpattern", target, &urlpattern_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add urlpattern test files: {}\n", .{err});
        };
    }

    if (test_console) {
        const console_tests = b.addTest(.{ .root_module = testing_graph.console });
        const run_console_tests = addSuiteRun(b, launch, console_tests, "src-console", null);
        test_step.dependOn(&run_console_tests.step);

        // Add dedicated test files from tests/console/
        const console_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "console", .module = testing_graph.console },
        };
        addTestFilesFromDir(b, test_step, "tests/console", target, &console_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add console test files: {}\n", .{err});
        };
    }

    // src/hr_time's own tests (lane core1, 2026-11-24): no step rooted the
    // module, so its test blocks never ran - a dependency's tests are never
    // collected (docs/lessons/testing-a-test-block-in-a-module-no-step-roots-
    // never-runs.md). A leaf over clock, process and host: a small compile.
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "hr_time")) {
        const hr_time_tests = b.addTest(.{ .root_module = testing_graph.hr_time });
        test_step.dependOn(&addSuiteRun(b, launch, hr_time_tests, "src-hr_time", null).step);
    }

    if (test_streams) {
        // Note: Module tests for streams are skipped because they use refAllDecls on
        // engine-dependent code (interfaces/impls). The dedicated test files in tests/streams/
        // cover the functionality without linking the engine.
        // To run full streams tests with the engine, use the REPL or integration tests.

        // Add dedicated test files from tests/streams/
        const streams_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "streams", .module = testing_graph.streams },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "dictionaries", .module = testing_graph.dictionaries },
            .{ .name = "streams_common", .module = testing_graph.streams_common },
            .{ .name = "streams_queue", .module = testing_graph.streams_queue },
            .{ .name = "streams_async_promise", .module = testing_graph.streams_async_promise },
            .{ .name = "streams_read_request", .module = testing_graph.streams_read_request },
            .{ .name = "streams_write_request", .module = testing_graph.streams_write_request },
            .{ .name = "streams_read_into_request", .module = testing_graph.streams_read_into_request },
            .{ .name = "streams_pull_into_descriptor", .module = testing_graph.streams_pull_into_descriptor },
            .{ .name = "streams_event_loop", .module = testing_graph.streams_event_loop },
            .{ .name = "streams_test_event_loop", .module = testing_graph.streams_test_event_loop },
        };
        addTestFilesFromDir(b, test_step, "tests/streams", target, &streams_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add streams test files: {}\n", .{err});
        };
    }

    if (test_compression) {
        const compression_tests = b.addTest(.{ .root_module = testing_graph.compression });
        test_step.dependOn(&addSuiteRun(b, launch, compression_tests, "src-compression", null).step);
        const imports = [_]std.Build.Module.Import{
            .{ .name = "compression", .module = testing_graph.compression },
        };
        addTestFilesFromDir(b, test_step, "tests/compression", target, &imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add compression test files: {}\n", .{err});
        };
    }

    if (test_mimesniff) {
        const mimesniff_tests = b.addTest(.{ .root_module = testing_graph.mimesniff });
        const run_mimesniff_tests = addSuiteRun(b, launch, mimesniff_tests, "src-mimesniff", null);
        test_step.dependOn(&run_mimesniff_tests.step);

        // Add dedicated test files from tests/mimesniff/
        const mimesniff_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "mimesniff", .module = testing_graph.mimesniff },
        };
        addTestFilesFromDir(b, test_step, "tests/mimesniff", target, &mimesniff_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add mimesniff test files: {}\n", .{err});
        };
    }

    if (test_xml) {
        const xml_tests = b.addTest(.{ .root_module = testing_graph.xml });
        const run_xml_tests = addSuiteRun(b, launch, xml_tests, "src-xml", null);
        test_step.dependOn(&run_xml_tests.step);

        // Add dedicated test files from tests/xml/
        const xml_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "xml", .module = testing_graph.xml },
        };
        addTestFilesFromDir(b, test_step, "tests/xml", target, &xml_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add xml test files: {}\n", .{err});
        };
    }

    if (test_quirks) {
        const quirks_tests = b.addTest(.{ .root_module = testing_graph.quirks });
        const run_quirks_tests = addSuiteRun(b, launch, quirks_tests, "src-quirks", null);
        test_step.dependOn(&run_quirks_tests.step);

        // Add dedicated test files from tests/quirks/
        const quirks_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "quirks", .module = testing_graph.quirks },
        };
        addTestFilesFromDir(b, test_step, "tests/quirks", target, &quirks_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add quirks test files: {}\n", .{err});
        };
    }

    if (test_css) {
        const css_tests = b.addTest(.{ .root_module = testing_graph.css });
        const run_css_tests = addSuiteRun(b, launch, css_tests, "src-css", null);
        test_step.dependOn(&run_css_tests.step);

        // Add dedicated test files from tests/css/
        const css_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "css", .module = testing_graph.css },
            .{ .name = "quirks", .module = testing_graph.quirks },
        };
        addTestFilesFromDir(b, test_step, "tests/css", target, &css_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add css test files: {}\n", .{err});
        };
    }

    // HTML tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "html")) {
        // NOT engine-linked, and it cannot be - see below. `testing_graph.html`
        // imports `runtime`, `impls`, `interfaces` and the engine adapter's
        // module, so this target links today only for as long as Zig's lazy
        // analysis never walks from a test block in `src/html/` into an extern
        // of the adapter's C++. The day one does, this goes red with ~238
        // undefined symbols of it. `tests/dom/` hit exactly that
        // wall with 246 and was fixed by passing `runs_engine = true` for the files
        // under `tests/dom/`; the module-root target still is not linked, so
        // `testing_graph.dom`, `testing_graph.intl` and `testing_graph.platform` all carry the same latency.
        //
        // Neither way of linking it works from build.zig alone. Both measured:
        //
        //   Clone the module - same root source file, same import table, its
        //   own link objects - so the linkage stays local to the test:
        //     src/webidl/impls/HTMLIFrameElement.zig:1:1: error: file exists in
        //     modules 'root' and 'html'
        //   because the impls module's `addImport("html", testing_graph.html)` makes
        //   `testing_graph.html` a transitive dependency of itself. The clone is rooted
        //   at `src/html/full.zig` and so is `testing_graph.html`, and both end up in the
        //   one compilation: `-Mroot=src/html/full.zig ... -Mhtml=src/html/full.zig`.
        //
        //   `engine.link(b, testing_graph.html, .{})` - link it in place:
        //     844 `error: duplicate symbol definition:` (_crane_callback_*,
        //     CallbackManager::instance_, ...)
        //   because `testing_graph.html` is a dependency of `wpt_runner`, `crane_lib`,
        //   `crane` and `crane_exe`, each of which already compiles
        //   the engine adapter's C++ into itself. A module's link objects belong to every
        //   artifact downstream of it.
        //
        // A generated root that does `_ = @import("html")` does not help either:
        // `zig test` collects test blocks from the root module only, never from
        // an imported module (verified - a dep module's tests do not run).
        //
        // The fix is a source change, so it is not made here. Either:
        //   1. break the cycle - have `src/webidl/impls/**` reach HTML through
        //      `html_core` (as it already does for DOMParser, innerHTML and
        //      Window) instead of `html`, which leaves `testing_graph.html` a leaf that
        //      can be cloned; or
        //   2. keep every engine-reaching HTML test under `tests/html/`, which IS
        //      engine-linked below, and treat `src/html/**` test blocks as
        //      pure-Zig-only. That is the convention `tests/dom/` follows.
        const html_tests = b.addTest(.{ .root_module = testing_graph.html });
        const run_html_tests = addSuiteRun(b, launch, html_tests, "src-html", null);
        test_step.dependOn(&run_html_tests.step);

        // html_core's own tests (src/html/root.zig; lane core1, 2026-11-24).
        // src-html roots full.zig, which imports html_core as a module, and a
        // dependency's tests are never collected: its 320 test blocks ran
        // nowhere (docs/lessons/testing-a-test-block-in-a-module-no-step-
        // roots-never-runs.md). The 37 a triage kept run here. The module is
        // its own executable's root, as `testing_graph.html` is src-html's, and
        // not engine-linked, for the same reason (above).
        const html_core_tests = b.addTest(.{ .root_module = testing_graph.html_core });
        test_step.dependOn(&addSuiteRun(b, launch, html_core_tests, "src-html_core", null).step);

        // Add dedicated test files from tests/html/
        const html_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "html", .module = testing_graph.html },
            .{ .name = "html_core", .module = testing_graph.html_core },
            .{ .name = "infra", .module = testing_graph.infra },
            .{ .name = "runtime", .module = testing_graph.runtime },
            .{ .name = "platform", .module = testing_graph.platform },
            // The engine protocol html already reaches, for tests whose host
            // makes an agent and a realm (the worker-thread tests).
            .{ .name = "engine", .module = testing_graph.engine },
            // For tests that make platform objects with no Browser: the hooks
            // (interfaces.process_hooks.startHooksForTest).
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            // Media owner-hook tests reach only the public DOM seam.
            .{ .name = "dom", .module = testing_graph.dom },
            // Document abort tests measure transports through a browser host.
            .{ .name = "browser", .module = testing_graph.browser },
            .{ .name = "fetch", .module = testing_graph.fetch },
            // The Browser's stores, which instances tests reach through two
            // Browsers' scopes (tests/html/instances_isolation_test.zig).
            .{ .name = "file", .module = testing_graph.file },
            .{ .name = "cookiestore", .module = testing_graph.cookiestore },
            .{ .name = "permissions", .module = testing_graph.permissions },
            .{ .name = "xhr", .module = testing_graph.xhr },
        };
        addTestFilesFromDir(b, test_step, "tests/html", target, &html_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add html test files: {}\n", .{err});
        };
    }

    // Service Workers: the service_worker module's tests (a dependency of
    // itself through impls, as html is, so its src/ test blocks do not run -
    // its tests live in tests/service_worker, engine-linked like tests/html).
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "service_worker")) {
        const service_worker_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "service_worker", .module = testing_graph.service_worker },
            .{ .name = "html", .module = testing_graph.html },
            .{ .name = "html_core", .module = testing_graph.html_core },
            .{ .name = "runtime", .module = testing_graph.runtime },
            .{ .name = "engine", .module = testing_graph.engine },
            .{ .name = "platform", .module = testing_graph.platform },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "fetch", .module = testing_graph.fetch },
            .{ .name = "browser", .module = testing_graph.browser },
        };
        addTestFilesFromDir(b, test_step, "tests/service_worker", target, &service_worker_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add service_worker test files: {}\n", .{err});
        };
    }

    // Browser tests (the single-isolate browser that WPT drives)
    //
    // `src/browser/` had no test root in this file at all - `testing_graph.browser` was
    // only ever a dependency of `wpt_runner`, `crane_exe` and friends - so its
    // test blocks compiled as part of those binaries and were never run. That
    // is 13 of them, 9 added to `navigation.zig` on 2026-09-21 alone, and
    // `src/browser/root.zig` even has the `test { _ = @import(...); }` block
    // that pulls the other three files in. It was wired to nothing.
    //
    // Engine-linked, and it has to be: `Browser.init` starts the engine, and
    // `testing_graph.browser` imports the engine adapter's module, `runtime`
    // and `impls`. Unlike `testing_graph.html`
    // above, nothing imports `testing_graph.browser`, so it is not a dependency of itself
    // and `addModuleTestWithEngine` can clone it without two modules claiming
    // `src/browser/root.zig`.
    //
    // tests/browser/ is a directory suite of its own, run by the separate
    // `test-browser` step (below), not by `test`.
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "browser")) {
        const browser_tests = addModuleTestWithEngine(b, testing_graph.browser, target, tests_engine_link);
        const run_browser_tests = addSuiteRun(b, launch, browser_tests, "src-browser", null);
        test_step.dependOn(&run_browser_tests.step);
    }

    // src/webdriver's own tests (lane core1, 2026-11-24): no step rooted the
    // module. Nothing imports it but the crane executable, and its tests are
    // pure Zig, so it is its own executable's root, not engine-linked.
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "webdriver")) {
        const webdriver_tests = b.addTest(.{ .root_module = testing_graph.webdriver });
        test_step.dependOn(&addSuiteRun(b, launch, webdriver_tests, "src-webdriver", null).step);

        // tests/webdriver/: the remote end's commands (src/webdriver/
        // remote_end.zig) run against a Browser on the test's own thread, as
        // an in-process local end drives it (lane vendor1, GH #283).
        // Engine-linked: each test starts a Browser.
        const webdriver_test_imports = [_]std.Build.Module.Import{
            .{ .name = "webdriver", .module = testing_graph.webdriver },
            .{ .name = "browser", .module = testing_graph.browser },
            .{ .name = "runtime", .module = testing_graph.runtime },
            .{ .name = "engine", .module = testing_graph.engine },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "html", .module = testing_graph.html },
        };
        addTestFilesFromDir(b, test_step, "tests/webdriver", target, &webdriver_test_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add webdriver test files: {}\n", .{err});
        };
    }

    // The Chrome DevTools Protocol remote end (src/devtools; -Dcdp): its unit
    // tests, and tests/devtools/ - a Zig CDP client against Crane over
    // loopback and the pipe (handshake, framing, routing, targets, the
    // Host/Origin checks, Input/Network/Fetch). Engine-linked: the page
    // sessions run in Browsers. With -Dcdp=false the directory is recorded
    // and nothing of it compiles: there is no remote end to test.
    // `check-devtools` compiles the unit tests without running them.
    if (enable_cdp) {
        const devtools_tests = addModuleTestWithEngine(b, testing_graph.devtools, target, tests_engine_link);
        const check_devtools = b.step("check-devtools", "Compile src/devtools, its unit tests and tests/devtools (nothing runs)");
        check_devtools.dependOn(&devtools_tests.step);
        // tests/devtools in one compile (tests/devtools/compile_check.zig):
        // the client tests compile without the suite running.
        const devtools_client_check = b.addTest(.{ .root_module = b.createModule(.{
            .root_source_file = b.path("tests/devtools/compile_check.zig"),
            .target = target,
            .imports = &.{
                .{ .name = "devtools", .module = testing_graph.devtools },
                .{ .name = "browser", .module = testing_graph.browser },
                .{ .name = "engine", .module = testing_graph.engine },
                .{ .name = "platform", .module = testing_graph.platform },
            },
        }) });
        // tests/support's loopback_listener, as addTestRootWith gives every
        // test root (the replay tests' loopback site).
        devtools_client_check.root_module.addImport("loopback_listener", b.createModule(.{
            .root_source_file = b.path("tests/support/loopback_listener.zig"),
            .target = target,
        }));
        tests_engine_link.into(b, devtools_client_check.root_module);
        // The Crane test runner, as the suite's own executable has: the
        // tests' allocators are its `poisoning.DebugAllocator`
        // (@import("root").poisoning; tests/AGENTS.md), which std's default
        // runner does not declare. Compiled only - never run here.
        _ = useCraneTestRunner(b, devtools_client_check, launch.engine, "devtools_compile_check", .fail, .per_test, &.{}, false, launch.log_level);
        check_devtools.dependOn(&devtools_client_check.step);
        if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "devtools")) {
            test_step.dependOn(&addSuiteRun(b, launch, devtools_tests, "src-devtools", null).step);
            const devtools_imports = [_]std.Build.Module.Import{
                .{ .name = "devtools", .module = testing_graph.devtools },
                .{ .name = "browser", .module = testing_graph.browser },
                .{ .name = "engine", .module = testing_graph.engine },
                .{ .name = "platform", .module = testing_graph.platform },
                // The Browser's WebAuthn ceremonies, which lane webauthn1's
                // tests count (webauthn1_ceremony_test.zig).
                .{ .name = "credentials", .module = testing_graph.credentials },
                // Crane's version (build.zig.zon), which Browser.getVersion's
                // product names.
                .{ .name = "build_options", .module = build_options_module },
            };
            addTestFilesFromDir(b, test_step, "tests/devtools", target, &devtools_imports, true, test_selection) catch |err| {
                std.debug.print("Warning: Failed to add devtools test files: {}\n", .{err});
            };
        }
    } else recordSuiteDir(b, test_selection, "tests/devtools");

    // File API tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "file")) {
        const file_tests = b.addTest(.{ .root_module = testing_graph.file });
        const run_file_tests = addSuiteRun(b, launch, file_tests, "src-file", null);
        test_step.dependOn(&run_file_tests.step);

        // Add dedicated test files from tests/file/ when they exist
        const file_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "file", .module = testing_graph.file },
        };
        addTestFilesFromDir(b, test_step, "tests/file", target, &file_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add file test files: {}\n", .{err});
        };
    }

    // Fetch API tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "fetch")) {
        const fetch_tests = b.addTest(.{ .root_module = testing_graph.fetch });
        const run_fetch_tests = addSuiteRun(b, launch, fetch_tests, "src-fetch", null);
        test_step.dependOn(&run_fetch_tests.step);
        // The HTTP cache's profile store tests (fetch/cache/persistence.zig)
        // compile with the storage tests (approved 9:52 PM ET, lane prof2).
        check_storage_tests.dependOn(&fetch_tests.step);

        // Referrer Policy is a module of its own, so the fetch test binary,
        // though it imports it, never runs its test blocks.
        const referrer_policy_tests = b.addTest(.{ .root_module = testing_graph.referrer_policy });
        test_step.dependOn(&addSuiteRun(b, launch, referrer_policy_tests, "src-referrer_policy", null).step);

        // Add dedicated test files from tests/fetch/ when they exist
        const fetch_imports = [_]std.Build.Module.Import{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "fetch", .module = testing_graph.fetch },
            // The kit's network share, options and trust store, as fetch reaches them.
            .{ .name = kit_build.network_share_import, .module = testing_graph.fetch.import_table.get(kit_build.network_share_import).? },
            // What the platform was built with: its HTTP/2 parts' tests run
            // only where it has HTTP/2 (`http2`), as the platform's code does.
            .{ .name = "platform_options", .module = testing_graph.platform_options },
        };
        addTestFilesFromDir(b, test_step, "tests/fetch", target, &fetch_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add fetch test files: {}\n", .{err});
        };
    }

    // XMLHttpRequest tests (WHATWG XHR Standard)
    //
    // These were opt-in behind `-Dspec=xhr` and left out of `all` while
    // `src/xhr/` carried 30 compile errors across 8 files - a module that
    // nothing had ever compiled, because the impls module imports `xhr` but Zig
    // analyses only what is REFERENCED, and `call_send` never called into it.
    //
    // All 30 are fixed, so this runs with `all` like every other spec. Keep it
    // that way: a gated test block is a test block that rots.
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "xhr")) {
        const xhr_tests = b.addTest(.{ .root_module = testing_graph.xhr });
        const run_xhr_tests = addSuiteRun(b, launch, xhr_tests, "src-xhr", null);
        test_step.dependOn(&run_xhr_tests.step);

        // `testing_graph.xhr` already carries `fetch`, which is where the network
        // library's linkage comes from, so the test root needs nothing beyond `xhr` itself. No
        // engine link: nothing under `src/xhr/` reaches an extern of the engine
        // adapter's C++, which is now
        // structural rather than incidental - the module has no `runtime`
        // import at all.
        const xhr_imports = [_]std.Build.Module.Import{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "xhr", .module = testing_graph.xhr },
            // A response-shaped test fixture needs `InternalResponse` and
            // `Body`: a state carrying received bytes but no response is one
            // the algorithms cannot reach, and the text response algorithm
            // reads "" out of it.
            .{ .name = "fetch", .module = testing_graph.fetch },
        };
        addTestFilesFromDir(b, test_step, "tests/xhr", target, &xhr_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add xhr test files: {}\n", .{err});
        };
    }

    // WebSocket tests (WHATWG WebSockets API)
    //
    // These were opt-in behind `-Dspec=websocket` and left out of `all` while the
    // module carried 14 compile errors. `tests/websocket/` had no entry here at
    // all, so neither its tests nor the ones inside `src/websocket/` were ever
    // compiled - and nothing in the build referenced
    // `src/websocket/{events,send_buffer}.zig`, so those two files sat out the
    // Zig 0.16 ArrayList migration in plain sight while `zig build` stayed green.
    //
    // All 14 are fixed, so this runs with `all` like every other spec. Keep it
    // that way: a gated test block is a test block that rots.
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "websocket")) {
        const websocket_tests = b.addTest(.{ .root_module = testing_graph.websocket });
        const run_websocket_tests = addSuiteRun(b, launch, websocket_tests, "src-websocket", null);
        test_step.dependOn(&run_websocket_tests.step);

        // Add dedicated test files from tests/websocket/
        // `testing_graph.websocket` already carries its own `fetch` import, which is where
        // the network library's linkage comes from, so the test root needs nothing else.
        const websocket_imports = [_]std.Build.Module.Import{
            .{ .name = "websocket", .module = testing_graph.websocket },
            // A Browser's network context, which a connection is made with
            // (tests/websocket/websocket_proxy_test.zig).
            .{ .name = "fetch", .module = testing_graph.fetch },
            .{ .name = "browser", .module = testing_graph.browser },
            .{ .name = "engine", .module = testing_graph.engine },
        };
        addTestFilesFromDir(b, test_step, "tests/websocket", target, &websocket_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add websocket test files: {}\n", .{err});
        };
    }

    // File System Access API tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "fs")) {
        const fs_tests = b.addTest(.{ .root_module = testing_graph.fs });
        const run_fs_tests = addSuiteRun(b, launch, fs_tests, "src-fs", null);
        test_step.dependOn(&run_fs_tests.step);

        // Add dedicated test files from tests/fs/ when they exist
        const fs_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "fs", .module = testing_graph.fs },
        };
        addTestFilesFromDir(b, test_step, "tests/fs", target, &fs_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add fs test files: {}\n", .{err});
        };
    }

    // Trusted Types tests (W3C Trusted Types)
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "trusted_types")) {
        const trusted_types_tests = b.addTest(.{ .root_module = testing_graph.trusted_types });
        const run_trusted_types_tests = addSuiteRun(b, launch, trusted_types_tests, "src-trusted_types", null);
        test_step.dependOn(&run_trusted_types_tests.step);

        // Add dedicated test files from tests/trusted_types/ when they exist
        const trusted_types_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "trusted_types", .module = testing_graph.trusted_types },
        };
        addTestFilesFromDir(b, test_step, "tests/trusted_types", target, &trusted_types_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add trusted_types test files: {}\n", .{err});
        };
    }

    // CSP tests (W3C Content Security Policy Level 3)
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "csp")) {
        const csp_tests = b.addTest(.{ .root_module = testing_graph.csp });
        const run_csp_tests = addSuiteRun(b, launch, csp_tests, "src-csp", null);
        test_step.dependOn(&run_csp_tests.step);

        // Add dedicated test files from tests/csp/ when they exist
        const csp_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "csp", .module = testing_graph.csp },
        };
        addTestFilesFromDir(b, test_step, "tests/csp", target, &csp_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add csp test files: {}\n", .{err});
        };
    }

    // Permissions tests (W3C Permissions API)
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "permissions")) {
        const permissions_tests = b.addTest(.{ .root_module = testing_graph.permissions });
        const run_permissions_tests = addSuiteRun(b, launch, permissions_tests, "src-permissions", null);
        test_step.dependOn(&run_permissions_tests.step);

        // Add dedicated test files from tests/permissions/ when they exist
        const permissions_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "permissions", .module = testing_graph.permissions },
        };
        addTestFilesFromDir(b, test_step, "tests/permissions", target, &permissions_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add permissions test files: {}\n", .{err});
        };
    }

    // Storage tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "storage")) {
        const storage_tests = b.addTest(.{ .root_module = testing_graph.storage });
        const run_storage_tests = addSuiteRun(b, launch, storage_tests, "src-storage", null);
        test_step.dependOn(&run_storage_tests.step);
        check_storage_tests.dependOn(&storage_tests.step);

        // Add dedicated test files from tests/storage/
        const storage_imports = [_]std.Build.Module.Import{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "storage", .module = testing_graph.storage },
            // infra.tombstones: the slot counts of storage's long-lived maps.
            .{ .name = "infra", .module = testing_graph.infra },
        };
        if (addTestFilesFromDirCompile(b, test_step, "tests/storage", target, &storage_imports, false, test_selection) catch |err| blk: {
            std.debug.print("Warning: Failed to add storage test files: {}\n", .{err});
            break :blk null;
        }) |exe| check_storage_tests.dependOn(&exe.step);
    }

    // CookieStore tests (WHATWG Cookie Store API)
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "cookiestore")) {
        const cookiestore_tests = b.addTest(.{ .root_module = testing_graph.cookiestore });
        check_storage_tests.dependOn(&cookiestore_tests.step);
        const run_cookiestore_tests = addSuiteRun(b, launch, cookiestore_tests, "src-cookiestore", null);
        test_step.dependOn(&run_cookiestore_tests.step);

        // Add dedicated test files from tests/cookiestore/
        const cookiestore_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "cookiestore", .module = testing_graph.cookiestore },
            .{ .name = "public_suffix", .module = testing_graph.cookiestore.import_table.get("public_suffix").? },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "runtime", .module = testing_graph.runtime },
        };
        addTestFilesFromDir(b, test_step, "tests/cookiestore", target, &cookiestore_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add cookiestore test files: {}\n", .{err});
        };
    }

    // Runtime tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "runtime")) {
        // The runtime tier's tests link no engine, and bind the engine
        // protocol to an adapter with none behind it.
        //
        // A second binding of the facade cannot share a compile with the
        // production one: Zig checks that a file belongs to one module over
        // the whole import graph, analysed or not ("file exists in modules
        // 'engine' and 'engine0'"). testing_graph.runtime reaches the engine
        // adapter's binding through the adapter's module (runtime -> adapter
        // -> impls -> engine), so these tests use runtime without it - the
        // runtime tier as the engine boundary leaves it. (runtime itself no
        // longer imports the adapter's module: its last use, realm.zig's
        // populateIntrinsics, moved into the adapter's createWindowRealm.)
        //
        // The runtime imports "engine" too, so a tier is a copy of testing_graph.runtime
        // bound to its own facade: every import of testing_graph.runtime except the
        // adapter's module and engine, plus the facade the tier's adapter makes. A copy
        // that kept testing_graph.runtime's engine would reach the adapter-bound facade a second way,
        // and the facade's file cannot be in two modules of one compile.
        const test_adapter_tier = runtimeTier(b, target, testing_graph.runtime, b.path("tests/runtime/protocol_test_adapter.zig"));
        const runtime_tier_mod = test_adapter_tier.runtime;
        // src/runtime's own tests (lane core1, 2026-11-24): tests/runtime
        // imports the runtime as a module, and Zig never collects a
        // dependency's tests, so none of its test blocks had run. The runtime
        // tier - the runtime bound to the protocol's test adapter, with no
        // engine behind it - is their executable's root; the tests a triage
        // kept are engine-free.
        test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = runtime_tier_mod }), "src-runtime", null).step);
        const test_adapter_engine_mod = test_adapter_tier.engine;
        // Every tests/runtime file sees the protocol bound to the runtime
        // tier's test adapter. And each other adapter with no engine behind
        // it - a listed adapter's protocol root that nothing else compiles
        // while that adapter is not buildable (the engine build protocol's
        // `engineless`) - gets the protocol's tests in a compile of its own,
        // with a runtime tier of its own: compiling the facade against an
        // adapter is what checks it against the protocol.
        for (engine_build.engineless) |adapter| {
            const adapter_tier = runtimeTier(b, target, testing_graph.runtime, b.path(adapter.module_root));
            const conformance = b.addTest(.{
                .name = b.fmt("engine_protocol_{s}", .{adapter.name}),
                .root_module = b.createModule(.{
                    .root_source_file = b.path("tests/runtime/engine_protocol_test.zig"),
                    .target = target,
                    .imports = &.{
                        .{ .name = "runtime", .module = adapter_tier.runtime },
                        .{ .name = "engine", .module = adapter_tier.engine },
                    },
                }),
            });
            test_step.dependOn(&addSuiteRun(b, launch, conformance, conformance.name, null).step);
        }
        const runtime_imports = [_]std.Build.Module.Import{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "runtime", .module = runtime_tier_mod },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "engine", .module = test_adapter_engine_mod },
        };
        addTestFilesFromDir(b, test_step, "tests/runtime", target, &runtime_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add runtime test files: {}\n", .{err});
        };
    }

    // The engine adapter's own tests (its build file's `facts.tests`): the one
    // directory whose tests need the adapter's module itself. The test blocks
    // inside the adapter's sources run in src-<adapter>, below (they ran
    // nowhere until lane core1, 2026-11-24). Another listed adapter's test
    // directory is recorded as a suite (a build of that engine runs it), and
    // nothing of it is built here.
    for (engine_build.test_dirs) |dir| {
        const own = if (engine.facts.tests) |engine_tests| std.mem.eql(u8, engine_tests.dir, dir) else false;
        if (!own) recordSuiteDir(b, test_selection, dir);
    }
    if (engine.facts.tests) |engine_tests| if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, engine_tests.spec)) {
        // The adapter's inline tests: its module is its own executable's root,
        // as `testing_graph.html` is src-html's - the adapter is a dependency
        // of itself (adapter -> impls -> engine -> adapter), so it cannot be
        // cloned - and not engine-linked: its root's test block names only the
        // files whose tests a triage kept, each pure Zig, so analysis never
        // reaches an engine extern (lane core1).
        const adapter_inline_tests = b.addTest(.{ .root_module = testing_graph.engine_impl });
        test_step.dependOn(&addSuiteRun(b, launch, adapter_inline_tests, b.fmt("src-{s}", .{engine.facts.module_name}), null).step);

        // What the adapter's tests may import, by name (`Tests.imports`
        // takes them in its own order, which is part of their compile): the
        // testing graph's modules, the adapter's own module and this build's
        // startup data for tests (`engine_startup_tests`).
        var offered_to_engine_tests: std.ArrayList(std.Build.Module.Import) = .empty;
        offered_to_engine_tests.appendSlice(b.allocator, &.{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "runtime", .module = testing_graph.runtime },
            .{ .name = engine.facts.module_name, .module = testing_graph.engine_impl },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "engine", .module = testing_graph.engine },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "urlpattern", .module = testing_graph.urlpattern },
            .{ .name = "url", .module = testing_graph.url },
        }) catch @panic("OOM");
        if (engine.facts.startup) |startup| offered_to_engine_tests.append(b.allocator, .{ .name = startup.test_import, .module = engine_startup_test_module.? }) catch @panic("OOM");
        const engine_test_imports = engine_build.importsByName(b, engine_tests.imports, offered_to_engine_tests.items, "the engine adapter's tests (its build file's facts.tests.imports)");
        addTestFilesFromDir(b, test_step, engine_tests.dir, target, engine_test_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add the engine adapter's test files ({s}): {}\n", .{ engine_tests.dir, err });
        };
    };

    // Codegen tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "codegen")) {
        const codegen_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "codegen", .module = testing_graph.codegen },
            .{ .name = "webidl", .module = testing_graph.webidl },
            .{ .name = "infra", .module = testing_graph.infra },
        };
        addTestFilesFromDir(b, test_step, "tests/codegen", target, &codegen_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add codegen test files: {}\n", .{err});
        };
    }

    // Intl tests (ECMA-402 Internationalization APIs)
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "intl")) {
        const intl_tests = b.addTest(.{ .root_module = testing_graph.intl });
        const run_intl_tests = addSuiteRun(b, launch, intl_tests, "src-intl", null);
        test_step.dependOn(&run_intl_tests.step);

        // Add dedicated test files from tests/intl/
        const intl_imports = [_]std.Build.Module.Import{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "intl", .module = testing_graph.intl },
        };
        addTestFilesFromDir(b, test_step, "tests/intl", target, &intl_imports, false, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add intl test files: {}\n", .{err});
        };
    }

    // Platform tests
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "platform")) {
        const platform_tests = b.addTest(.{ .root_module = testing_graph.platform });
        check_storage_tests.dependOn(&platform_tests.step);
        const run_platform_tests = addSuiteRun(b, launch, platform_tests, "src-platform", null);
        // The bound adapter's own tests and host.zig's (lane core1): each a
        // module of its own, which no step rooted (the facade's executable
        // never collects a dependency's tests).
        test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = testing_graph.platform_adapter }), "src-platform_adapter", null).step);
        test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = testing_graph.host }), "src-host", null).step);
        test_step.dependOn(&run_platform_tests.step);

        const platform_imports = [_]std.Build.Module.Import{
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "platform", .module = testing_graph.platform },
            .{ .name = "platform_options", .module = testing_graph.platform_options },
            // dp1_local_datetime_test.zig checks against localtime_r through the
            // <time.h> module kit/posix imports (kit_build.cImport: one per graph).
            .{ .name = "c_time", .module = testing_graph.c_time },
            // tls1_stack_overflow_test.zig runs the stack-overflow fixture
            // (tests/platform/stack_overflow_fixture.zig): a program set up
            // as Crane's roots are - no signal stack from std, the platform's
            // own alternate stack (kit/posix/signal_stack.zig, compiled in as
            // it is) - in the two modes whose builds report a stack overflow:
            // ReleaseSafe (the release console, the production runner) and
            // Debug (the bug-finding runner's Crane modules).
            .{ .name = "stack_overflow_fixtures", .module = stack_overflow_fixtures: {
                const options = b.addOptions();
                for ([_]std.builtin.OptimizeMode{ .ReleaseSafe, .Debug }) |mode| {
                    const fixture = b.addExecutable(.{
                        .name = b.fmt("stack_overflow_fixture_{t}", .{mode}),
                        .root_module = b.createModule(.{
                            .root_source_file = b.path("tests/platform/stack_overflow_fixture.zig"),
                            .target = target,
                            .optimize = mode,
                            .link_libc = true,
                            .imports = &.{.{ .name = "signal_stack", .module = b.createModule(.{
                                .root_source_file = b.path("src/platform/kit/posix/signal_stack.zig"),
                                .target = target,
                                .optimize = mode,
                                .link_libc = true,
                            }) }},
                        }),
                    });
                    options.addOptionPath(if (mode == .debug) "debug" else "release_safe", fixture.getEmittedBin());
                }
                break :stack_overflow_fixtures options.createModule();
            } },
        };
        if (addTestFilesFromDirCompile(b, test_step, "tests/platform", target, &platform_imports, false, test_selection) catch |err| blk: {
            std.debug.print("Warning: Failed to add platform test files: {}\n", .{err});
            break :blk null;
        }) |exe| check_storage_tests.dependOn(&exe.step);

        // TRANSITIONAL: the old platform code step 0 keeps, compiled until each
        // recipes step that replaces it retires it (tests/platform/
        // retained_old_platform.zig). Its own executable: the old root shares
        // files with the facade, so it cannot join a compile that has `platform`.
        // (Its network adapter and the narrow fetch graph it needed went with
        // recipes step 15's VTables, GitHub #519.)
        const old_platform = b.createModule(.{
            .root_source_file = b.path("src/platform/root.zig"),
            .target = target,
            .imports = &.{
                .{ .name = "clock", .module = testing_graph.clock },
                .{ .name = "host", .module = testing_graph.host },
            },
        });
        // Its files import `invariant` as the graph's do (#180): the testing
        // graph's, which its clock and host already import.
        importInEveryModule(b, &.{old_platform}, "invariant", testing_graph.invariant);
        const retained_old_platform = b.addTest(.{
            .name = "retained_old_platform",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/platform/retained_old_platform.zig"),
                .target = target,
                .imports = &.{.{ .name = "platform_legacy", .module = old_platform }},
            }),
        });
        test_step.dependOn(&addSuiteRun(b, launch, retained_old_platform, "retained_old_platform", null).step);

        // The contract against every built-in platform but the tests' own
        // (the directory's executable above binds it), and with capabilities
        // compiled out: tests/platform/protocol_conformance_test.zig, each its
        // own small executable - the facade, one platform, the kit, nothing
        // of the engine. The bindings are the protocol's
        // (platform_build.conformance).
        for (platform_build.conformance) |binding| {
            const bound = platform_build.binding(b, target, .{
                .platform = binding.platform,
                .libraries = libraries,
                .without = binding.without,
                .http2 = enable_http2 and !system_library,
                .clock = testing_graph.clock,
                .host = testing_graph.host,
                .memory = testing_graph.memory,
                .mimesniff = testing_graph.mimesniff,
            });
            // Every module of this binding imports `invariant`, as the
            // graph's do (queue 273): the testing graph's own, which its
            // clock, host and mimesniff already import.
            importInEveryModule(b, &.{bound.facade}, "invariant", testing_graph.invariant);
            for (bound.kit_tested) |part| importInEveryModule(b, &.{part.module}, "invariant", testing_graph.invariant);
            const conformance = b.addTest(.{
                .name = b.fmt("platform_protocol_{s}", .{binding.name}),
                .root_module = b.createModule(.{
                    .root_source_file = b.path("tests/platform/protocol_conformance_test.zig"),
                    .target = target,
                    .imports = &.{
                        .{ .name = "platform", .module = bound.facade },
                        .{ .name = "platform_options", .module = bound.options },
                    },
                }),
            });
            const run_conformance = addSuiteRun(b, launch, conformance, conformance.name, null);
            // The file tests write under tmp/, relative to the repo root.
            run_conformance.setCwd(b.path("."));
            test_step.dependOn(&run_conformance.step);
            // A built-in platform's own font operations (decision 20):
            // tests/platform/font_adapters.zig, bound to each.
            if (binding.fonts_and_media) {
                const font_adapters = b.addTest(.{
                    .name = b.fmt("platform_fonts_{s}", .{binding.name}),
                    .root_module = b.createModule(.{
                        .root_source_file = b.path("tests/platform/font_adapters.zig"),
                        .target = target,
                        .imports = &.{.{ .name = "platform", .module = bound.facade }},
                    }),
                });
                const run_font_adapters = addSuiteRun(b, launch, font_adapters, font_adapters.name, null);
                // WPT's fonts, relative to the repo root.
                run_font_adapters.setCwd(b.path("."));
                test_step.dependOn(&run_font_adapters.step);
                check_target_step.dependOn(targetCheckOf(b, font_adapters, &target_compile_only));
                // And its media decoding (lane wptcfg, D4): the directory's
                // tests/platform/media_decoding_test.zig, bound to each - the
                // built-in platforms share kit/media_decoding.
                const media_decoding = b.addTest(.{
                    .name = b.fmt("platform_media_{s}", .{binding.name}),
                    .root_module = b.createModule(.{
                        .root_source_file = b.path("tests/platform/media_decoding_test.zig"),
                        .target = target,
                        .imports = &.{.{ .name = "platform", .module = bound.facade }},
                    }),
                });
                test_step.dependOn(&addSuiteRun(b, launch, media_decoding, media_decoding.name, null).step);
                check_target_step.dependOn(targetCheckOf(b, media_decoding, &target_compile_only));
            }
            // The kit parts with test blocks of their own, once (they do
            // not depend on the platform they are bound with).
            if (binding.kit_tests) {
                for (bound.kit_tested) |part| {
                    const name = b.fmt("kit_{s}", .{part.name});
                    const kit_tests = b.addTest(.{ .name = name, .root_module = part.module });
                    test_step.dependOn(&addSuiteRun(b, launch, kit_tests, name, null).step);
                }
            }
            // Built, not run: the target need not be this machine (and
            // compiled only when it has no sysroot here: targetCheckOf).
            check_target_step.dependOn(targetCheckOf(b, conformance, &target_compile_only));
        }
    }

    // The benchmarks that were a `bench` step of their own while they timed
    // their work - a wall-clock threshold in `zig build test` went red on
    // machine load, not on a defect - count it in retired instructions now
    // (tests/support/instruction_count.zig; lane count1, [ruling count1-2]):
    // tests/html/context_creation_bench_test.zig and
    // tests/intl/intl_benchmark_test.zig run in `zig build test`, in suites
    // that were built anyway.

    // ========================================================================
    // BROWSER TEST - Standalone browser initialization test
    // ========================================================================

    // tests/browser/: a directory suite like any (a new file there joins it),
    // run by its own step rather than by `test` - one more root compile of
    // the whole engine, linked. Its directory is recorded whatever
    // -Dspec selects (addTestFilesFromDir), so the configure check counts it.
    const test_browser_step = b.step("test-browser", "Run browser initialization tests (tests/browser/)");
    const browser_test_imports = [_]std.Build.Module.Import{
        .{ .name = "browser", .module = testing_graph.browser },
        // The Browser's storage sequence and its platform state's stores,
        // which the storage sequence tests hold (tests/browser/
        // prof2_storage_sequence_test.zig).
        .{ .name = "storage", .module = testing_graph.storage },
        .{ .name = "platform", .module = testing_graph.platform },
        .{ .name = "devtools", .module = testing_graph.devtools },
    };
    if (addTestFilesFromDirCompile(b, test_browser_step, "tests/browser", target, &browser_test_imports, true, test_selection) catch |err| blk: {
        std.debug.print("Warning: Failed to add browser test files: {}\n", .{err});
        break :blk null;
    }) |exe| check_storage_tests.dependOn(&exe.step);

    // ========================================================================
    // THE C LIBRARY'S ROOT, src/lib_exports.zig, for its own tests
    // ========================================================================

    // Create lib_exports module with all necessary imports
    const lib_exports_mod = b.createModule(.{
        .root_source_file = b.path("src/lib_exports.zig"),
        .target = target,
        .optimize = optimize,
    });

    // Add all the imports that lib_exports.zig needs
    // crane_version(): Crane's version (build_options.crane_version).
    lib_exports_mod.addImport("build_options", build_options_module);
    lib_exports_mod.addImport("runtime", runtime_mod);
    lib_exports_mod.addImport("webidl", webidl_mod);
    lib_exports_mod.addImport("infra", infra_mod);
    lib_exports_mod.addImport("engine", engine_mod);
    lib_exports_mod.addImport("interfaces", interfaces_mod);
    lib_exports_mod.addImport("namespaces", namespaces_mod);
    lib_exports_mod.addImport("dictionaries", dictionaries_mod);
    lib_exports_mod.addImport("typedefs", typedefs_mod);
    lib_exports_mod.addImport("enums", enums_mod);
    lib_exports_mod.addImport("callbacks", callbacks_mod);
    lib_exports_mod.addImport("mixins", mixins_mod);
    lib_exports_mod.addImport("browser", browser_mod);
    lib_exports_mod.addImport("devtools", crane_graph.devtools);
    lib_exports_mod.addImport("dom", dom_mod);
    lib_exports_mod.addImport("encoding", encoding_mod);
    lib_exports_mod.addImport("url", url_mod);
    lib_exports_mod.addImport("console", console_mod);
    lib_exports_mod.addImport("streams", streams_mod);
    lib_exports_mod.addImport("mimesniff", mimesniff_mod);
    lib_exports_mod.addImport("fetch", fetch_mod);
    lib_exports_mod.addImport("html_core", html_core_mod);
    lib_exports_mod.addImport("html", html_mod);
    lib_exports_mod.addImport("storage", storage_mod);
    lib_exports_mod.addImport("trusted_types", trusted_types_mod);
    lib_exports_mod.addImport("csp", csp_mod);
    lib_exports_mod.addImport("hr_time", hr_time_mod);
    lib_exports_mod.addImport("websocket", websocket_mod);
    lib_exports_mod.addImport("permissions", permissions_mod);
    lib_exports_mod.addImport("intl", intl_mod);
    lib_exports_mod.addImport("platform", platform_mod);

    // libcrane.a (`crane-lib`, below) is this file's library, on a module of
    // its own; until GitHub #519 this module was also built as
    // libwhatwg_full.a (`lib-full`), which libcrane covers.

    // The C ABI's own tests - a browser made under std.testing.allocator,
    // the process started from the built-in snapshot - run with the browser
    // tests. On a module of their own, with the tests' engine link
    // (addModuleTestWithEngine), never a product's module: a product's
    // carries the PRODUCT link - the engine adapter's C++ compiled in the
    // module (libwhatwg_full's was this one, until GitHub #519) - and under
    // -Dsanitize-thread the instrumentation pass (instrumentForThreadSanitizer,
    // over every suite's executable) instrumented it, so the adapter's C++
    // compiled in an instrumented compilation, where Zig puts its own libc++'s -D_LIBCPP_*
    // macros beside the engine's libc++'s: "'_LIBCPP_HARDENING_MODE' macro
    // redefined" and 23 more errors (lane flk4, 2026-11-22). The tests' link
    // compiles it apart in a sanitizer build, as every other test
    // executable's does.
    const lib_exports_test = addModuleTestWithEngine(b, lib_exports_mod, target, tests_engine_link);
    // GitHub #492: the C ABI's version call from C - compiled against the
    // shipped header (include/crane.h), linked against the library's export.
    lib_exports_test.root_module.addCSourceFile(.{ .file = b.path("tests/c_abi/crane_version.c") });
    lib_exports_test.root_module.addIncludePath(b.path("include"));
    // In the library's own mode, as it was tested on the library's module.
    lib_exports_test.root_module.optimize = lib_exports_mod.optimize;
    test_browser_step.dependOn(&addSuiteRun(b, launch, lib_exports_test, "lib-exports", null).step);

    // ========================================================================
    // CRANE BROWSER (Self-contained browser, the engine linked in)
    // ========================================================================
    //
    // Build: zig build browser
    // Output: zig-out/bin/crane (executable) + zig-out/lib/libcrane.a (library)

    // Create crane module
    const crane_mod = b.createModule(.{
        .root_source_file = b.path("src/lib_exports.zig"),
        .target = target,
        .optimize = optimize,
    });

    // Add all module imports
    // crane_version(): Crane's version (build_options.crane_version).
    crane_mod.addImport("build_options", build_options_module);
    crane_mod.addImport("runtime", runtime_mod);
    crane_mod.addImport("webidl", webidl_mod);
    crane_mod.addImport("infra", infra_mod);
    // lib_exports.zig reaches the engine through the protocol, as
    // lib_exports_mod does; it had the adapter's module and no "engine", so it
    // did not compile.
    crane_mod.addImport("engine", engine_mod);
    crane_mod.addImport("interfaces", interfaces_mod);
    crane_mod.addImport("namespaces", namespaces_mod);
    crane_mod.addImport("dictionaries", dictionaries_mod);
    crane_mod.addImport("typedefs", typedefs_mod);
    crane_mod.addImport("enums", enums_mod);
    crane_mod.addImport("callbacks", callbacks_mod);
    crane_mod.addImport("mixins", mixins_mod);
    crane_mod.addImport("browser", browser_mod);
    crane_mod.addImport("devtools", crane_graph.devtools);
    crane_mod.addImport("dom", dom_mod);
    crane_mod.addImport("encoding", encoding_mod);
    crane_mod.addImport("url", url_mod);
    crane_mod.addImport("console", console_mod);
    crane_mod.addImport("streams", streams_mod);
    crane_mod.addImport("mimesniff", mimesniff_mod);
    crane_mod.addImport("fetch", fetch_mod);
    crane_mod.addImport("html_core", html_core_mod);
    crane_mod.addImport("html", html_mod);
    crane_mod.addImport("storage", storage_mod);
    crane_mod.addImport("trusted_types", trusted_types_mod);
    crane_mod.addImport("csp", csp_mod);
    crane_mod.addImport("hr_time", hr_time_mod);
    crane_mod.addImport("websocket", websocket_mod);
    crane_mod.addImport("permissions", permissions_mod);
    crane_mod.addImport("intl", intl_mod);
    crane_mod.addImport("platform", platform_mod);

    // ---- Crane Static Library (libcrane.a) ----
    const crane_lib = b.addLibrary(.{
        .linkage = .static,
        .name = "crane",
        .root_module = crane_mod,
    });

    if (platform_build.prepareC(target)) |prepare| prepare.module(crane_lib.root_module);

    // The engine: its adapter's sources, its archives and their C++ runtime.
    engine.link(b, crane_lib.root_module, .{});

    // What a finished program or library links on the target's OS.
    platform_build.linkArtifact(crane_lib.root_module, target);

    // Expose include/crane.h alongside libcrane.a for both `zig build crane-lib`
    // and downstream Zig packages linking `crane.artifact("crane")`.
    crane_lib.installHeader(b.path("include/crane.h"), "crane.h");
    b.installArtifact(crane_lib);

    // Translated C-ABI header module (`dep.module("crane-c")`) for downstream Zig
    // consumers linking `dep.artifact("crane")` (`libcrane.a`): translates
    // `include/crane.h` and attaches the engine and target platform link inputs
    // (Zig does not propagate prebuilt archive `addObjectFile` entries across a
    // static library `linkLibrary` boundary).
    const crane_h_translate = b.addTranslateC(.{
        .root_source_file = b.path("include/crane.h"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    if (platform_build.prepareC(target)) |prepare| prepare.translate(crane_h_translate);
    const crane_c_mod = b.addModule("crane-c", .{
        .root_source_file = crane_h_translate.getOutput(),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    if (platform_build.prepareC(target)) |prepare| prepare.module(crane_c_mod);
    engine.link(b, crane_c_mod, .{});
    platform_build.linkArtifact(crane_c_mod, target);

    const crane_lib_step = b.step("crane-lib", "Build Crane C-ABI static library (zig-out/lib/libcrane.a + zig-out/include/crane.h)");
    const install_crane_lib_only = b.addInstallArtifact(crane_lib, .{});
    crane_lib_step.dependOn(&install_crane_lib_only.step);

    // ---- Crane Release Static Library (crane-lib-release) ----
    // Uses production_graph (ReleaseSafe throughout, static external libraries,
    // CDP on by default) with unstripped symbols (strip = false).
    const crane_release_mod = b.createModule(.{
        .root_source_file = b.path("src/lib_exports.zig"),
        .target = target,
        .optimize = production_build.modes.root,
        .strip = false,
    });
    if (production_build.modes.sanitize_c) |sanitizer| crane_release_mod.sanitize_c = sanitizer;
    // crane_version(): Crane's version (build_options.crane_version).
    crane_release_mod.addImport("build_options", build_options_module);
    crane_release_mod.addImport("runtime", production_graph.runtime);
    crane_release_mod.addImport("webidl", production_graph.webidl);
    crane_release_mod.addImport("infra", production_graph.infra);
    crane_release_mod.addImport("engine", production_graph.engine);
    crane_release_mod.addImport("interfaces", production_graph.interfaces);
    crane_release_mod.addImport("namespaces", production_graph.namespaces);
    crane_release_mod.addImport("dictionaries", production_graph.dictionaries);
    crane_release_mod.addImport("typedefs", production_graph.typedefs);
    crane_release_mod.addImport("enums", production_graph.enums);
    crane_release_mod.addImport("callbacks", production_graph.callbacks);
    crane_release_mod.addImport("mixins", production_graph.mixins);
    crane_release_mod.addImport("browser", production_graph.browser);
    crane_release_mod.addImport("devtools", production_graph.devtools);
    crane_release_mod.addImport("dom", production_graph.dom);
    crane_release_mod.addImport("encoding", production_graph.encoding);
    crane_release_mod.addImport("url", production_graph.url);
    crane_release_mod.addImport("console", production_graph.console);
    crane_release_mod.addImport("streams", production_graph.streams);
    crane_release_mod.addImport("mimesniff", production_graph.mimesniff);
    crane_release_mod.addImport("fetch", production_graph.fetch);
    crane_release_mod.addImport("html_core", production_graph.html_core);
    crane_release_mod.addImport("html", production_graph.html);
    crane_release_mod.addImport("storage", production_graph.storage);
    crane_release_mod.addImport("trusted_types", production_graph.trusted_types);
    crane_release_mod.addImport("csp", production_graph.csp);
    crane_release_mod.addImport("hr_time", production_graph.hr_time);
    crane_release_mod.addImport("websocket", production_graph.websocket);
    crane_release_mod.addImport("permissions", production_graph.permissions);
    crane_release_mod.addImport("intl", production_graph.intl);
    crane_release_mod.addImport("platform", production_graph.platform);

    const crane_lib_release = b.addLibrary(.{
        .linkage = .static,
        .name = "crane",
        .root_module = crane_release_mod,
    });
    if (platform_build.prepareC(target)) |prepare| prepare.module(crane_lib_release.root_module);
    engine.link(b, crane_lib_release.root_module, .{});
    platform_build.linkArtifact(crane_lib_release.root_module, target);
    // A C program linking it with any toolchain needs the runtimes Zig's own
    // linker would add (compiler-rt; the UBSan runtime when the C code is
    // checked fully, as the release CLI bundles it).
    crane_lib_release.bundle_compiler_rt = true;
    if (production_c.compilesFull()) crane_lib_release.bundle_ubsan_rt = true;

    // GitHub #116: the release library ships as ONE archive - Crane's
    // objects and every archive its build graph links (the engine's and its
    // C++ runtime, the kit's C libraries) - plus lib/crane-link.txt, the
    // system libraries and frameworks a program links beside it
    // (tools/release/bundle_archive.zig). A Zig static library records its
    // link inputs but does not absorb them: the nightly's libcrane.a left
    // the engine and the C libraries undefined.
    const crane_lib_release_step = b.step("crane-lib-release", "Build ReleaseSafe unstripped Crane C-ABI static library, self-contained (zig-out/lib/libcrane.a + zig-out/lib/crane-link.txt + zig-out/include/crane.h)");
    const lib_bundle = libraryBundle(b, crane_lib_release);
    crane_lib_release_step.dependOn(&b.addInstallFileWithDir(lib_bundle.archive, .lib, "libcrane.a").step);
    crane_lib_release_step.dependOn(&b.addInstallFileWithDir(lib_bundle.link_line, .lib, "crane-link.txt").step);
    crane_lib_release_step.dependOn(&b.addInstallFileWithDir(b.path("include/crane.h"), .header, "crane.h").step);

    // ---- Crane Public High-Level Zig Module (dep.module("crane")) ----
    // Exported for downstream Zig packages (`exe.root_module.addImport("crane", dep.module("crane"))`).
    // Carries the engine and target platform link inputs so consumers link cleanly
    // without duplicating adapter wiring.
    const crane_api_mod = b.addModule("crane", .{
        .root_source_file = b.path("src/crane.zig"),
        .target = target,
        .optimize = optimize,
    });
    crane_api_mod.addImport("browser", browser_mod);
    crane_api_mod.addImport("devtools", crane_graph.devtools);
    crane_api_mod.addImport("engine", engine_mod);
    crane_api_mod.addImport("platform", platform_mod);
    if (platform_build.prepareC(target)) |prepare| prepare.module(crane_api_mod);
    engine.link(b, crane_api_mod, .{});
    platform_build.linkArtifact(crane_api_mod, target);

    // Unit tests for src/crane.zig run with test-browser (and satisfy check-src-tests).
    // Uses its own module over testing_graph so tests_engine_link applies cleanly
    // (including -Dsanitize-thread) without conflicting with crane_api_mod's product link.
    const crane_api_test_mod = b.createModule(.{
        .root_source_file = b.path("src/crane.zig"),
        .target = target,
        .optimize = optimize,
    });
    crane_api_test_mod.addImport("browser", testing_graph.browser);
    crane_api_test_mod.addImport("devtools", testing_graph.devtools);
    crane_api_test_mod.addImport("engine", testing_graph.engine);
    crane_api_test_mod.addImport("platform", testing_graph.platform);
    const crane_api_test = addModuleTestWithEngine(b, crane_api_test_mod, target, tests_engine_link);
    const run_crane_api_test = addSuiteRun(b, launch, crane_api_test, "crane-api", "lib-exports");
    test_browser_step.dependOn(&run_crane_api_test.step);
    b.step("test-crane-api", "Run src/crane.zig public Zig API unit tests").dependOn(&run_crane_api_test.step);

    // ---- libcrane's C API, tested from C (GitHub #521) ----
    // include/crane.h as the C front end reads it (translate-c, for this
    // machine): what the header declares, by name, for the ABI view.
    const crane_h_host = b.addTranslateC(.{
        .root_source_file = b.path("include/crane.h"),
        .target = b.graph.host,
        .optimize = .Debug,
        .link_libc = true,
    });
    if (platform_build.prepareC(b.graph.host)) |prepare| prepare.translate(crane_h_host);
    const crane_h_host_mod = b.createModule(.{
        .root_source_file = crane_h_host.getOutput(),
        .target = b.graph.host,
        .optimize = .Debug,
        .link_libc = true,
    });
    // tools/c_abi_view.zig writes the C compiler's view of the header - every
    // struct's size, alignment and field offsets and sizes, every type's size,
    // every constant's value - as a C file generated from those names.
    // Built without debug information: classifying the header's names
    // names its functions at compile time, which a debug build records -
    // and then links against - though nothing calls them.
    const c_abi_view_tool = b.addExecutable(.{ .name = "c_abi_view", .root_module = b.createModule(.{
        .root_source_file = b.path("tools/c_abi_view.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
        .strip = true,
        .imports = &.{.{ .name = "crane_h", .module = crane_h_host_mod }},
    }) });
    const c_abi_view_run = b.addRunArtifact(c_abi_view_tool);
    const c_abi_view = c_abi_view_run.addOutputFileArg("crane_abi_view.c");
    const c_abi_view_names = c_abi_view_run.addOutputFileArg("crane_abi_names.zig");
    // Its test compiles that file with the C compiler, against crane.h, and
    // compares each number with src/browser/capi_types.zig, the Zig side's
    // declarations - which import nothing, so no engine is compiled for it.
    const c_abi_view_test_mod = b.createModule(.{
        .root_source_file = b.path("tools/c_abi_view.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
        .link_libc = true,
        .imports = &.{
            .{ .name = "crane_h", .module = crane_h_host_mod },
            .{ .name = "crane_abi_names", .module = b.createModule(.{ .root_source_file = c_abi_view_names, .target = b.graph.host, .optimize = .Debug }) },
            .{ .name = "capi_types", .module = b.createModule(.{
                .root_source_file = b.path("src/browser/capi_types.zig"),
                .target = b.graph.host,
                .optimize = .Debug,
            }) },
        },
    });
    if (platform_build.prepareC(b.graph.host)) |prepare| prepare.module(c_abi_view_test_mod);
    c_abi_view_test_mod.addIncludePath(b.path("include"));
    c_abi_view_test_mod.addCSourceFile(.{ .file = c_abi_view, .flags = &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-Wno-missing-field-initializers" } });
    const c_abi_view_tests_run = addSuiteRun(b, launch, b.addTest(.{ .root_module = c_abi_view_test_mod }), "tools-c_abi_view", null);
    test_step.dependOn(&c_abi_view_tests_run.step);
    b.step("test-c-abi-view", "Run tools/c_abi_view.zig's own tests: include/crane.h against the Zig declarations").dependOn(&c_abi_view_tests_run.step);

    // tests/c_abi/: C programs that use crane.h as an embedder does, linked
    // as an embedder links: the Debug libcrane bundled into one archive by
    // the release's own tool (libraryBundle), and the system libraries and
    // frameworks its crane-link.txt names. The executable imports no Crane
    // module - the library is its only Crane - so the Crane test runner has
    // no process state of Crane's to check; the launcher batches and seeds
    // its tests like any suite's. In test-browser, with the C ABI's other
    // tests (lib-exports).
    // The library: the build's own libcrane (crane-lib), bundled. Under
    // -Dsanitize-thread a product's engine link cannot compile - its C++
    // would compile inside the instrumented compilation, the lib-exports
    // suite's note above - so the suite links libcrane made from the same
    // root and modules with the tests' engine link, which compiles it apart.
    const c_api_lib = if (!sanitize_thread_option) crane_lib else sanitized: {
        const mod = b.createModule(.{ .root_source_file = b.path("src/lib_exports.zig"), .target = target, .optimize = optimize });
        for (crane_mod.import_table.keys(), crane_mod.import_table.values()) |name, dep| mod.addImport(name, dep);
        if (platform_build.prepareC(target)) |prepare| prepare.module(mod);
        tests_engine_link.into(b, mod);
        platform_build.linkArtifact(mod, target);
        break :sanitized b.addLibrary(.{ .linkage = .static, .name = "crane", .root_module = mod });
    };
    const crane_lib_bundle = libraryBundle(b, c_api_lib);
    // The suite's C files (its *_test.zig files each declare the cases of
    // one, so a file left out here fails the link). tests/c_abi/
    // crane_version.c is lib-exports'.
    const c_api_test_sources = [_][]const u8{
        "c_api_support.c",
        "c_api_browser.c",
        "c_api_tabs.c",
        "c_api_events.c",
        "c_api_dialogs.c",
        "c_api_mcp.c",
        "c_api_errors.c",
    };
    // An embedder program that asks for a Browser before it started the
    // process (tests/c_abi/c_api_unstarted.c): the suite's own process is
    // always started by then, so errors_test.zig runs this one.
    const c_api_unstarted = b.addExecutable(.{ .name = "c_api_unstarted", .root_module = b.createModule(.{
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    }) });
    linkLikeAnEmbedder(b, c_api_unstarted.root_module, target, crane_lib_bundle);
    // A sanitized library needs the sanitizer's runtime, which Zig links
    // into a program built with it.
    if (sanitize_thread_option) c_api_unstarted.root_module.sanitize_thread = true;
    c_api_unstarted.root_module.addCSourceFile(.{ .file = b.path("tests/c_abi/c_api_unstarted.c"), .flags = &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-Wno-missing-field-initializers" } });
    const c_api_programs = b.addOptions();
    c_api_programs.addOptionPath("unstarted", c_api_unstarted.getEmittedBin());
    const c_api_test_imports = [_]std.Build.Module.Import{
        // crane_version()'s answer is build.zig.zon's version.
        .{ .name = "build_options", .module = build_options_module },
    };
    const test_c_abi_step = b.step("test-c-abi", "Run libcrane's C API tests from C (tests/c_abi/), linked against the bundled archive");
    test_browser_step.dependOn(test_c_abi_step);
    if (addTestFilesFromDirCompile(b, test_c_abi_step, "tests/c_abi", target, &c_api_test_imports, false, test_selection) catch |err| blk: {
        std.debug.print("Warning: Failed to add the C API tests: {}\n", .{err});
        break :blk null;
    }) |c_abi_tests| {
        const m = c_abi_tests.root_module;
        linkLikeAnEmbedder(b, m, target, crane_lib_bundle);
        // Added here, not with the directory's imports: check-test-file (in
        // `test`) links an empty file with those, and this one would build
        // the library for it.
        m.addImport("c_api_programs", c_api_programs.createModule());
        // Plain C11; c_api.h asks the C library for POSIX beside it.
        m.addCSourceFiles(.{ .root = b.path("tests/c_abi"), .files = &c_api_test_sources, .flags = &.{ "-std=c11", "-Wall", "-Wextra", "-Werror", "-Wno-missing-field-initializers" } });
    }

    // ---- Crane WebDriver Executable (crane-webdriver) ----
    // WebDriver browser for wptrunner integration
    const crane_webdriver_exe = b.addExecutable(.{
        .name = "crane-webdriver",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/webdriver/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    // Add all imports to crane-webdriver executable
    const crane_webdriver_imports = [_]std.Build.Module.Import{
        .{ .name = "runtime", .module = runtime_mod },
        .{ .name = "interfaces", .module = interfaces_mod },
        .{ .name = "namespaces", .module = namespaces_mod },
        .{ .name = "browser", .module = browser_mod },
        .{ .name = "fetch", .module = fetch_mod },
        .{ .name = "webdriver", .module = webdriver_mod },
        // main adopts std.start's Io as the process Io (src/platform/host.zig).
        .{ .name = "host", .module = host_mod },
        // main's first step: engine.initializeBeforeThreadCreation.
        .{ .name = "engine", .module = engine_mod },
        // main attaches the main thread's alternate signal stack
        // (platform.attachSignalStack: std_options sets std's own off).
        .{ .name = "platform", .module = platform_mod },
    };
    for (crane_webdriver_imports) |import| crane_webdriver_exe.root_module.addImport(import.name, import.module);

    // The engine: its adapter's sources, its archives and their C++ runtime.
    engine.link(b, crane_webdriver_exe.root_module, .{});

    platform_build.linkArtifact(crane_webdriver_exe.root_module, target);

    // Build step
    const browser_step = b.step("browser", "Build Crane browser (self-contained: the engine linked in)");

    const install_crane_lib = b.addInstallArtifact(crane_lib, .{});
    const install_crane_webdriver = b.addInstallArtifact(crane_webdriver_exe, .{});

    browser_step.dependOn(&install_crane_lib.step);

    const crane_webdriver_step = b.step("crane-webdriver", "Build Crane WebDriver browser (zig-out/bin/crane-webdriver)");
    crane_webdriver_step.dependOn(&install_crane_webdriver.step);

    // The shipped programs without a binary: crane-webdriver (src/webdriver)
    // here and the crane CLI (tools/crane.zig, `crane_cli_check` below), with
    // the target platform's graph analysed and the engine adapter's C++
    // compiled, nothing linked. Nothing else compiles them for the build
    // machine - every test binds `testing` - which is how src/webdriver sat
    // out the Zig 0.16 migration.
    const crane_check = addCompileCheck(b, "crane_check", "src/webdriver/main.zig", target, optimize, &crane_webdriver_imports, &engine);
    const crane_check_step = b.step("crane-check", "Compile the crane CLI (tools/crane.zig) and crane-webdriver (src/webdriver) for the target, with its platform's graph, without linking");
    crane_check_step.dependOn(&crane_check.step);
    check_target_step.dependOn(&crane_check.step);
    // Part of the whole test run (the integrator, 2026-10-23: about 78 s and
    // 2.3 GB beside a 46-minute test), one more root under its -j.
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) {
        test_step.dependOn(&crane_check.step);
    }

    // The cross-target checks the platform adapters offer (each its facts'
    // `checks`: platform_build.cross_checks): a top-level step per check, one
    // `zig build` of this root per target, one after the other (a module
    // graph is built per target, and this invocation's is the host's). -j2
    // inside each: two root compiles at a time, as AGENTS.md asks of every
    // local build.
    for (platform_build.cross_checks) |check| {
        const check_step = b.step(check.step, check.description);
        var previous: ?*std.Build.Step = null;
        for (check.targets) |triple| {
            const sub_build = b.addSystemCommand(&.{ b.graph.zig_exe, "build", check.sub_step, b.fmt("-Dtarget={s}", .{triple}) });
            sub_build.addArgs(check.args);
            sub_build.addArg("-j2");
            // What this build's OS side forwards to a sub-build (its own options).
            if (check.forward_options) for (os_side.forwarded) |arg| sub_build.addArg(arg);
            // The parent's local cache; the global one travels as ZIG_GLOBAL_CACHE_DIR
            // in the environment (Zig 0.17's `zig build` takes no --global-cache-dir).
            sub_build.addArg("--cache-dir");
            sub_build.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
            sub_build.setCwd(b.path("."));
            // The sub-build decides what is up to date; this step always asks it.
            sub_build.has_side_effects = true;
            if (previous) |step| sub_build.step.dependOn(step);
            previous = &sub_build.step;
            check_step.dependOn(&sub_build.step);
        }
    }

    // -Dcdp=false: the build without the Chrome DevTools Protocol remote end
    // still compiles - the console and the WebDriver server answer "built
    // without CDP support" (src/devtools/unavailable.zig). A sub-build of its
    // own, as the cross-target checks above; nothing runs. The integrator's
    // flag-off check.
    {
        const sub_build = b.addSystemCommand(&.{ b.graph.zig_exe, "build", "crane-check", "repl-exe", "-Dcdp=false", "-j2" });
        sub_build.addArg("--cache-dir");
        sub_build.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
        sub_build.setCwd(b.path("."));
        sub_build.has_side_effects = true;
        b.step("check-cdp-off", "Compile crane (src/webdriver) and the console with -Dcdp=false (nothing runs)").dependOn(&sub_build.step);
    }

    // ========================================================================
    // WEBIDL TOOLS
    // ========================================================================

    // The WebIDL tools run on the HOST, so they import the graph's modules
    // built for the host (`forHost`, GitHub #458): built for `target` they
    // made one program of two CPUs, and under -Dcpu=baseline the codegen
    // check crashed (check-one-target holds it).
    var host_copies: std.AutoHashMapUnmanaged(*std.Build.Module, *std.Build.Module) = .empty;

    // Codegen tool
    const codegen_exe = b.addExecutable(.{
        .name = "codegen",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/codegen_main.zig"),
            // Build-time tool: must run on the HOST. Using `target` cross-compiled it,
            // so a cross-target build tried to build the code generator for
            // the target and then run it here.
            .target = b.graph.host,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "codegen", .module = forHost(b, &host_copies, codegen_mod) },
                .{ .name = "webidl", .module = forHost(b, &host_copies, webidl_mod) },
                .{ .name = "infra", .module = forHost(b, &host_copies, infra_mod) },
            },
        }),
    });
    b.installArtifact(codegen_exe);

    // Add run step for codegen (don't depend on full install to avoid build errors in other tools)
    const run_codegen = b.addRunArtifact(codegen_exe);
    run_codegen.addPassthruArgs();

    const codegen_step = b.step("codegen", "Run WebIDL code generator (use -- to pass args)");
    codegen_step.dependOn(&run_codegen.step);

    // The codegen drift check: regenerate the whole tree from scratch, from
    // specs/idl and specs/supplementary in one invocation, into a temporary
    // directory, and compare it byte for byte with the committed generated
    // directories under src/webidl/. A hand-edited generated file, an IDL or
    // codegen change committed without its regeneration, or a stale generated
    // file all fail it. `zig build test` runs it.
    const codegen_check = b.addRunArtifact(codegen_exe);
    // It reads specs/ and src/webidl/, which the build graph does not track.
    codegen_check.has_side_effects = true;
    codegen_check.setCwd(b.path("."));
    codegen_check.addArgs(&.{ "--check", "--dest-root", "src/webidl", "--scratch" });
    codegen_check.addDirectoryArg(b.tmpPath().path(b, "tree"));
    const codegen_check_step = b.step("codegen-check", "Fail if the committed generated WebIDL tree differs from a from-scratch regeneration");
    codegen_check_step.dependOn(&codegen_check.step);
    // ~45 s on chat (a full regeneration and a byte compare of ~2,900 files).
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "codegen")) {
        test_step.dependOn(&codegen_check.step);
    }

    // The Chrome DevTools Protocol types (src/devtools/protocol/), generated
    // from the pinned definitions in specs/devtools-protocol/ by
    // tools/devtools_protocol_gen.zig: `codegen` writes them beside the
    // WebIDL tree, `codegen-check` compares the committed tree with a
    // regeneration. A host tool, as codegen is.
    const devtools_gen_module = b.createModule(.{
        .root_source_file = b.path("tools/devtools_protocol_gen.zig"),
        .target = b.graph.host,
        .optimize = optimize,
    });
    const devtools_gen_exe = b.addExecutable(.{
        .name = "devtools_protocol_gen",
        .root_module = devtools_gen_module,
    });
    const run_devtools_gen = b.addRunArtifact(devtools_gen_exe);
    // It reads specs/devtools-protocol/ and writes src/devtools/protocol/,
    // which the build graph does not track.
    run_devtools_gen.has_side_effects = true;
    run_devtools_gen.setCwd(b.path("."));
    run_devtools_gen.addArgs(&.{ "--dest", "src/devtools/protocol" });
    codegen_step.dependOn(&run_devtools_gen.step);
    const devtools_gen_check = b.addRunArtifact(devtools_gen_exe);
    devtools_gen_check.has_side_effects = true;
    devtools_gen_check.setCwd(b.path("."));
    devtools_gen_check.addArgs(&.{ "--dest", "src/devtools/protocol", "--check" });
    codegen_check_step.dependOn(&devtools_gen_check.step);
    b.step("devtools-protocol", "Regenerate src/devtools/protocol/ from specs/devtools-protocol/ (zig build codegen also does)").dependOn(&run_devtools_gen.step);
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "codegen")) {
        test_step.dependOn(&devtools_gen_check.step);
        const devtools_gen_tests = b.addTest(.{ .root_module = devtools_gen_module });
        test_step.dependOn(&addSuiteRun(b, launch, devtools_gen_tests, "tools-devtools_protocol_gen", null).step);
    }

    // IDL scanner tool
    const idl_scanner_exe = b.addExecutable(.{
        .name = "idl-scanner",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/idl_scanner_main.zig"),
            // Build-time tool: must run on the HOST. Using `target` cross-compiled it,
            // so a cross-target build tried to build the code generator for
            // the target and then run it here.
            .target = b.graph.host,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "codegen", .module = forHost(b, &host_copies, codegen_mod) },
                .{ .name = "webidl", .module = forHost(b, &host_copies, webidl_mod) },
            },
        }),
    });
    b.installArtifact(idl_scanner_exe);

    // Add run step for idl-scanner
    const run_idl_scanner = b.addRunArtifact(idl_scanner_exe);
    run_idl_scanner.step.dependOn(b.getInstallStep());
    run_idl_scanner.addPassthruArgs();

    const idl_scanner_step = b.step("idl-scanner", "Run IDL scanner tool (use -- to pass args)");
    idl_scanner_step.dependOn(&run_idl_scanner.step);

    // Interfaces tool
    const interfaces_exe = b.addExecutable(.{
        .name = "interfaces",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/interfaces_main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "interfaces", .module = interfaces_mod },
                .{ .name = "runtime", .module = runtime_mod },
            },
        }),
    });
    b.installArtifact(interfaces_exe);

    // Add run step for interfaces tool
    const run_interfaces_tool = b.addRunArtifact(interfaces_exe);
    run_interfaces_tool.step.dependOn(b.getInstallStep());
    run_interfaces_tool.addPassthruArgs();

    const interfaces_tool_step = b.step("interfaces-tool", "Run interfaces tool (use -- to pass args)");
    interfaces_tool_step.dependOn(&run_interfaces_tool.step);

    // ========================================================================
    // THE ENGINE'S STARTUP DATA (must be defined before REPL and WPT runner)
    // ========================================================================

    // What a program that runs the engine starts from - the adapter's
    // programs and steps make it (its build file's `addStartupData`) and
    // build it into every product (`engine_startup_products`), so no program
    // below waits for an install of it or reads a file beside itself - and
    // this build's copy for its tests. The install is the `snapshot` step's
    // (a file a host may pass explicitly); null when the engine has none.
    // Its programs share the test executables' modules, so they
    // link the engine as the tests do, and under -Dsanitize-thread run with
    // the tests' suppressions (useTsanSuppressions). `engine_startup_inputs`
    // collects every file of it a program reads when it starts, which each
    // Run step of such a program declares as an input (`declareStartupInputs`,
    // at the end of this function; GitHub #105).
    var engine_startup_inputs: std.ArrayList(std.Build.LazyPath) = .empty;
    _ = if (engine_startup_tests) |startup_tests| engine.addStartupData(b, .{
        .modules = &.{
            .{ .name = "runtime", .module = runtime_mod },
            .{ .name = engine.facts.module_name, .module = engine_impl_mod },
            .{ .name = "interfaces", .module = interfaces_mod },
            .{ .name = "namespaces", .module = namespaces_mod },
        },
        .link = tests_engine_link,
        .test_options = startup_tests,
        .products = engine_startup_products,
        .inputs = &engine_startup_inputs,
        .prepare_run = if (sanitize_thread_option) &useTsanSuppressions else null,
        .run_environment = if (sanitize_thread_option) &tsan_suppressions_environment else &.{},
    }) else null;

    // ========================================================================
    // SHIPPED CRANE CLI (tools/crane.zig)
    // ========================================================================
    //
    // `zig build crane`: builds zig-out/bin/crane (and its engine startup data
    // beside it) using the shared graph at -Doptimize.
    // `zig build crane-release`: builds zig-out/bin/crane over the production
    // graph in ReleaseSafe with strip=false so crash reports keep symbolized
    // stack traces, static external libraries, and CDP+MCP enabled.
    const crash_handler_mod = b.createModule(.{
        .root_source_file = b.path("tools/crash_handler.zig"),
        .target = target,
        .optimize = optimize,
    });
    const crane_cli_imports = [_]std.Build.Module.Import{
        .{ .name = "engine", .module = crane_graph.engine },
        .{ .name = "browser", .module = crane_graph.browser },
        .{ .name = "console", .module = crane_graph.console },
        .{ .name = "platform", .module = crane_graph.platform },
        .{ .name = "devtools", .module = crane_graph.devtools },
        .{ .name = "crash_handler", .module = crash_handler_mod },
        .{ .name = "crane_options", .module = crane_cli_options_mod },
        .{ .name = "crane_channel", .module = craneChannelModule(b, target, optimize) },
        .{ .name = "browser_cli", .module = browserCliModule(b, target, optimize, crane_graph.browser, crane_graph.devtools, crane_graph.platform, crash_handler_mod) },
    };
    const crane_exe = b.addExecutable(.{
        .name = channel.binaryName(),
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/crane.zig"),
            .target = target,
            .optimize = optimize,
            .strip = false,
            .imports = &crane_cli_imports,
        }),
    });
    if (shared_c.compilesFull()) crane_exe.bundle_ubsan_rt = true;
    engine.link(b, crane_exe.root_module, .{});
    platform_build.linkArtifact(crane_exe.root_module, target);

    // The engine's startup data is inside it: the browser module's, written
    // by the engine adapter's generator for this target (its
    // `addStartupData`: built for the target and run here, natively or under
    // the OS's emulator); none for a target this machine's OS cannot run,
    // which starts its engine without it and says why.
    const install_crane_exe = b.addInstallArtifact(crane_exe, .{});
    // Its debug information beside it, as its OS keeps it, so the crash
    // banner's trace names source lines on a machine that did not build it.
    platform_build.installDebugInfo(b, crane_exe, install_crane_exe);
    browser_step.dependOn(&install_crane_exe.step);

    const crane_step = b.step("crane", "Build Crane headless browser CLI (zig-out/bin/crane)");
    crane_step.dependOn(&install_crane_exe.step);

    const crane_cli_check = addCompileCheck(b, "crane_cli_check", "tools/crane.zig", target, optimize, &crane_cli_imports, &engine);
    crane_check_step.dependOn(&crane_cli_check.step);
    check_target_step.dependOn(&crane_cli_check.step);
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) {
        test_step.dependOn(&crane_cli_check.step);
    }

    // The release crane's modes are the production graph's (build_mode.zig
    // `runnerBuild(.production, ...)`): ReleaseSafe throughout, the C code at
    // ReleaseSafe's .trap, libc's malloc - and its root follows them, so
    // `-Dwpt-runner-release-fast` builds the ReleaseFast column whole (the
    // performance suite's crane_fast) and the modes file below names what was
    // built (lane norepl1: the release crane is what the merge smoke proves
    // and what the performance suite times, [ruling norepl1-1]).
    const crane_release_modes = production_build.modes;
    const crash_handler_release_mod = b.createModule(.{
        .root_source_file = b.path("tools/crash_handler.zig"),
        .target = target,
        .optimize = crane_release_modes.root,
    });
    const crane_release_exe = b.addExecutable(.{
        .name = channel.binaryName(),
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/crane.zig"),
            .target = target,
            .optimize = crane_release_modes.root,
            .strip = false,
            .imports = &.{
                .{ .name = "engine", .module = production_graph.engine },
                .{ .name = "browser", .module = production_graph.browser },
                .{ .name = "console", .module = production_graph.console },
                .{ .name = "platform", .module = production_graph.platform },
                .{ .name = "devtools", .module = production_graph.devtools },
                .{ .name = "crash_handler", .module = crash_handler_release_mod },
                .{ .name = "crane_options", .module = crane_cli_options_mod },
                .{ .name = "crane_channel", .module = craneChannelModule(b, target, crane_release_modes.root) },
                .{ .name = "browser_cli", .module = browserCliModule(b, target, crane_release_modes.root, production_graph.browser, production_graph.devtools, production_graph.platform, crash_handler_release_mod) },
            },
        }),
    });
    if (crane_release_modes.sanitize_c) |sanitizer| crane_release_exe.root_module.sanitize_c = sanitizer;
    if (production_c.compilesFull()) crane_release_exe.bundle_ubsan_rt = true;
    engine.link(b, crane_release_exe.root_module, .{});
    platform_build.linkArtifact(crane_release_exe.root_module, target);

    const install_crane_release = b.addInstallArtifact(crane_release_exe, .{});
    platform_build.installDebugInfo(b, crane_release_exe, install_crane_release);
    // The release crane names its build beside itself, zig-out/bin/
    // <binary>.modes (build_mode.zig `writeModesFile`): its modes and the CPU
    // its code is for (-Dcpu, or the build host's when none is given), in a
    // pin's own key=value lines. The console store keeps it with the binary
    // and checks it (ReleaseSafe, apple_m1) before a store smoke runs, and the
    // performance suite's pins record the build's identity from it. The
    // user, 2026-11-06: published Crane numbers use a FIXED CPU target,
    // -Dcpu=apple_m1 (docs/performance.md). The release packages list their
    // files by name (tools/release/package.zig), so it never ships.
    {
        var modes_text: std.Io.Writer.Allocating = .init(b.allocator);
        runner_build_mode.writeModesFile(&modes_text.writer, crane_release_modes, target.result.cpu, runner_build_mode.cpuIsNative(target.query)) catch @panic("OOM");
        const modes_name = b.fmt("{s}.modes", .{channel.binaryName()});
        const modes_file = b.addWriteFiles().add(modes_name, modes_text.written());
        install_crane_release.step.dependOn(&b.addInstallBinFile(modes_file, modes_name).step);
    }

    const crane_release_step = b.step("crane-release", "Build Crane release CLI (ReleaseSafe, debug symbols preserved, static libs, CDP+MCP enabled; zig-out/bin/crane and crane.modes)");
    crane_release_step.dependOn(&install_crane_release.step);

    // What the release binary loads at run time, read from the file itself
    // (tools/release/linkage.zig): the system's C library and frameworks
    // only - the user, 2026-11-26: "all external libs statically compiled
    // into crane" - and, when the target names a glibc version (the
    // -Dtarget triple's `<abi>.<version>`), no GLIBC_x.y above it, so the
    // binary starts on every system with that glibc or newer.
    const release_linkage_exe = b.addExecutable(.{
        .name = "release_linkage",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/release/linkage.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
        }),
    });
    const check_release_linkage = b.addRunArtifact(release_linkage_exe);
    check_release_linkage.addArtifactArg(crane_release_exe);
    if (target.query.glibc_version) |floor| check_release_linkage.addArg(b.fmt("--max-glibc={d}.{d}", .{ floor.major, floor.minor }));
    // A target that names its oldest OS version (the triple's
    // `<os>.<version>`): a binary that records the OS version it needs may
    // need no newer one (the tool reads it where the object format has it).
    switch (target.query.os_version_min orelse .none) {
        .semver => |floor| check_release_linkage.addArg(b.fmt("--max-os-version={d}.{d}", .{ floor.major, floor.minor })),
        else => {},
    }
    const check_release_linkage_step = b.step("check-release-linkage", "Fail when the release crane loads a library that is not the system's, or needs a glibc above -Dtarget's (tools/release/linkage.zig)");
    check_release_linkage_step.dependOn(&check_release_linkage.step);

    // The nightly's own tool (tools/release/main.zig, `crane_release`), for
    // this machine: the systemd unit builds it from the checkout it releases
    // (tools/release/systemd/), and the nightly builds it on its other build host
    // from the same commit. std and libc only.
    const release_tool_channel = craneChannelModule(b, b.graph.host, .ReleaseSafe);
    const release_tool = b.addExecutable(.{
        .name = "crane_release",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/release/main.zig"),
            .target = b.graph.host,
            .optimize = .ReleaseSafe,
            .link_libc = true,
            .imports = &.{
                .{ .name = "release_linkage", .module = b.createModule(.{ .root_source_file = b.path("tools/release/linkage.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_package", .module = b.createModule(.{ .root_source_file = b.path("tools/release/package.zig"), .target = b.graph.host, .optimize = .ReleaseSafe, .imports = &.{.{ .name = "crane_channel", .module = release_tool_channel }} }) },
                .{ .name = "release_pool_slot", .module = b.createModule(.{ .root_source_file = b.path("tools/release/pool_slot.zig"), .target = b.graph.host, .optimize = .ReleaseSafe, .link_libc = true }) },
                .{ .name = "release_workflows", .module = b.createModule(.{ .root_source_file = b.path("tools/release/workflows.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_remote", .module = b.createModule(.{ .root_source_file = b.path("tools/release/remote.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_nightly_hold", .module = b.createModule(.{ .root_source_file = b.path("tools/release/nightly_hold.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_phases", .module = b.createModule(.{ .root_source_file = b.path("tools/release/phases.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_sentry", .module = b.createModule(.{ .root_source_file = b.path("tools/release/sentry.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_notes", .module = b.createModule(.{ .root_source_file = b.path("tools/release/notes.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_changes", .module = b.createModule(.{ .root_source_file = b.path("tools/release/changes.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_scan", .module = b.createModule(.{ .root_source_file = b.path("tools/release/scan.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_panic_sites", .module = b.createModule(.{ .root_source_file = b.path("tools/release/panic_sites.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_signing", .module = b.createModule(.{ .root_source_file = b.path("tools/release/signing.zig"), .target = b.graph.host, .optimize = .ReleaseSafe, .imports = &.{.{ .name = "crane_channel", .module = release_tool_channel }} }) },
                .{ .name = "release_retention", .module = b.createModule(.{ .root_source_file = b.path("tools/release/retention.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
                .{ .name = "release_smoke", .module = b.createModule(.{ .root_source_file = b.path("tools/release/smoke.zig"), .target = b.graph.host, .optimize = .ReleaseSafe, .link_libc = true }) },
                .{ .name = "release_targets", .module = b.createModule(.{ .root_source_file = b.path("tools/release/targets.zig"), .target = b.graph.host, .optimize = .ReleaseSafe, .imports = &.{.{ .name = "crane_channel", .module = release_tool_channel }} }) },
                .{ .name = "crane_channel", .module = release_tool_channel },
                .{ .name = "window_common", .module = b.createModule(.{ .root_source_file = b.path("tools/window_common.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
            },
        }),
    });
    b.step("release-tool", "Build the nightly's tool, crane_release (tools/release/main.zig), for this machine").dependOn(&b.addInstallArtifact(release_tool, .{}).step);
    // `zig build test` compiles it: a tool no gate builds rots unseen.
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "release")) test_step.dependOn(&release_tool.step);

    // The self-hosted CI runner's security rule (tools/release/workflows.zig):
    // a workflow on it starts only from a push to main or by hand, never from
    // a pull request - the repository is public and the runner is server1.
    const lint_workflows_exe = b.addExecutable(.{
        .name = "lint_workflows",
        .root_module = b.createModule(.{ .root_source_file = b.path("tools/release/workflows.zig"), .target = b.graph.host, .optimize = .Debug }),
    });
    const lint_workflows = b.addRunArtifact(lint_workflows_exe);
    // It reads .github/workflows/, which the build graph does not track.
    lint_workflows.has_side_effects = true;
    lint_workflows.setCwd(b.path("."));
    b.step("lint-workflows", "Fail when a workflow on the self-hosted runner can start from a pull request (tools/release/workflows.zig)").dependOn(&lint_workflows.step);
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "release")) test_step.dependOn(&lint_workflows.step);

    // ========================================================================
    // REPL TOOL
    // ========================================================================

    // The browser console (tools/repl.zig): a Browser on a page, and the
    // console that evaluates in it - REPL-mode evaluation through the engine
    // (engine.evaluateReplScript), the Browser's event loop running while an
    // evaluation waits (Browser.spinEventLoopUntil), results printed by the
    // Console Standard's printer (src/console/printer.zig). Its imports are
    // the ones the console uses, and nothing else.
    // The console is a user-facing tool: ReleaseSafe unless asked otherwise,
    // the WPT runner's rule (tests/wpt_runner/build_mode.zig runnerModes,
    // pinned by its tests) - `-Drepl-optimize=Debug` (or an explicit
    // `-Doptimize=Debug`) builds the Debug console a diagnosis wants. Its
    // root decides the LLVM pipeline of all of its Zig; Crane's modules keep
    // -Doptimize's `builtin.mode`. A Debug console was slow to the point of
    // lag: std's Debug allocator captures a stack trace per allocation and
    // free (tools/repl.zig, main, chooses its own allocator too).
    // `-Dwpt-runner-release` makes it Crane's release build, the one the
    // performance suite times beside the browsers (tools/perf_bench,
    // docs/performance.md): release_runner's modes exactly (build_mode.zig
    // consoleModes) over the production graph - the very graph the
    // production WPT runner links (`production_graph` above), so what WPT
    // scores and times is what the console runs (the user, 2026-11-09).
    const repl_modes = runner_build_mode.consoleModes(
        runner_release,
        b.option(std.builtin.OptimizeMode, "repl-optimize", "Optimize mode of the browser console (default: ReleaseSafe, or -Doptimize when given; Debug for a diagnosis)"),
        optimize,
        optimize_given,
    );
    const repl_graph = if (runner_release != null) production_graph else crane_graph;
    // What that graph's C libraries are built with (the kit's system-library
    // option builds the production graph as the shared one, runnerGraph).
    const repl_c: CModes = if (runner_release != null and !system_library) .libraries(repl_modes) else shared_c;
    const repl_optimize = repl_modes.root;
    // The crash handler the CLI has (tools/crash_handler.zig: the banner and
    // the per-channel crash log, GitHub #113), for the console too (lane
    // cli2): its version, commit and channel are the CLI's options.
    const repl_crash_handler_mod = b.createModule(.{
        .root_source_file = b.path("tools/crash_handler.zig"),
        .target = target,
        .optimize = repl_optimize,
    });
    const repl_exe = b.addExecutable(.{
        .name = "repl",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/repl.zig"),
            .target = target,
            .optimize = repl_optimize,
            .imports = &.{
                .{ .name = "engine", .module = repl_graph.engine },
                .{ .name = "browser", .module = repl_graph.browser },
                .{ .name = "console", .module = repl_graph.console },
                // Real time for the console's deadlines (platform.monotonicNow).
                .{ .name = "platform", .module = repl_graph.platform },
                // Chrome's --remote-debugging-port (src/devtools; -Dcdp).
                .{ .name = "devtools", .module = repl_graph.devtools },
                // The command line, shared with the crane CLI.
                .{ .name = "browser_cli", .module = browserCliModule(b, target, repl_optimize, repl_graph.browser, repl_graph.devtools, repl_graph.platform, repl_crash_handler_mod) },
                .{ .name = "crash_handler", .module = repl_crash_handler_mod },
                .{ .name = "crane_options", .module = crane_cli_options_mod },
                .{ .name = "crane_channel", .module = craneChannelModule(b, target, repl_optimize) },
            },
        }),
    });

    // The C libraries it links are built with -Doptimize's mode and its C
    // sanitizer: a ReleaseSafe root links the full UBSan runtime they call
    // into (the runner's rule, RunnerModes.sanitize_c), or the link misses
    // __ubsan_handle_* (a kit C library built in Debug).
    if (repl_modes.sanitize_c) |sanitizer| repl_exe.root_module.sanitize_c = sanitizer;
    // And it links the runtime for C libraries built with the full sanitizer
    // (the shared graph's, in Debug), as the runners do (addWptRunner); the
    // release console's are `.trap`, so it links none.
    if (repl_c.compilesFull()) repl_exe.bundle_ubsan_rt = true;

    // The engine: its adapter's sources, its archives and their C++ runtime.
    engine.link(b, repl_exe.root_module, .{});

    // The snapshot the console's Browser starts from is inside it (the
    // browser module's startup data, GitHub #211), so its compile waits for
    // the generator's build and run: 2-3 min on the Macs, 30-60 s on server1,
    // which went side by side with the console's compile while the console
    // read a file beside itself (the integrator's [ruling snap1-1]).
    const install_repl = b.addInstallArtifact(repl_exe, .{});
    b.getInstallStep().dependOn(&install_repl.step);
    // A release console names its build beside itself (zig-out/bin/
    // repl.modes, build_mode.zig `writeModesFile`): its modes and the CPU
    // its code is for (-Dcpu, or the build host's when none is given), in
    // the pin's own key=value lines, so the performance suite's pin records
    // the build's identity from what was built. The user, 2026-11-06:
    // published Crane numbers use a FIXED CPU target, -Dcpu=apple_m1 -
    // standardTargetOptions has no default, so without it a console is
    // tuned to whichever pool host built it (docs/performance.md).
    if (runner_release != null) {
        var modes_text: std.Io.Writer.Allocating = .init(b.allocator);
        runner_build_mode.writeModesFile(&modes_text.writer, repl_modes, target.result.cpu, runner_build_mode.cpuIsNative(target.query)) catch @panic("OOM");
        const modes_file = b.addWriteFiles().add("repl.modes", modes_text.written());
        install_repl.step.dependOn(&b.addInstallBinFile(modes_file, "repl.modes").step);
    }

    // `zig build repl-exe`: the console alone - zig-out/bin/repl and its
    // snapshot - not the install step (19 artifacts, a root-module analysis
    // of the tree each: the ReleaseSafe console took ~2 h on the Mac that
    // way, 2026-11-02).
    const repl_exe_step = b.step("repl-exe", "Build the browser console alone (zig-out/bin/repl)");
    repl_exe_step.dependOn(&install_repl.step);

    // `zig build repl -- <args>`: build the console alone, then run it.
    const run_repl = b.addRunArtifact(repl_exe);
    run_repl.step.dependOn(&install_repl.step);
    run_repl.addPassthruArgs();

    const repl_step = b.step("repl", "Run the browser console (use -- to pass args)");
    repl_step.dependOn(&run_repl.step);

    // The console-parity step: WPT parity through the shipped browser
    // (tools/console_parity.zig) - each test file of a list opened in a
    // crane, driven over CDP, against `wpt serve`, its results compared with
    // a WPT runner journal. It expands a source into the runner's own runs with
    // the runner's own parser (tests/wpt_runner/test_parser.zig, with the
    // imports the harness tests give it below), and is built for the
    // console's target: it runs where the console does.
    const parity_test_parser_mod = b.createModule(.{
        .root_source_file = b.path("tests/wpt_runner/test_parser.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "clock", .module = clock_mod },
            .{ .name = "host", .module = host_mod },
            .{ .name = "xml", .module = crane_graph.xml },
            .{ .name = "xml_document_encoding", .module = crane_graph.xml_document_encoding },
        },
    });
    // It drives a crane over CDP (tools/crane_cdp.zig on perf_bench's
    // WebSocket client, GitHub #549), as fw_matrix does.
    const parity_crane_cdp_mod = b.createModule(.{
        .root_source_file = b.path("tools/crane_cdp.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "cdp_ws", .module = b.createModule(.{ .root_source_file = b.path("tools/perf_bench/cdp.zig"), .target = target, .optimize = optimize }) }},
    });
    const console_parity_exe = b.addExecutable(.{
        .name = "console_parity",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/console_parity.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{
                .{ .name = "wpt_test_parser", .module = parity_test_parser_mod },
                .{ .name = "crane_cdp", .module = parity_crane_cdp_mod },
            },
        }),
    });
    const install_console_parity = b.addInstallArtifact(console_parity_exe, .{});
    const console_parity_step = b.step("console-parity", "Build the WPT parity tool (a crane against wpt serve) alone (zig-out/bin/console_parity)");
    console_parity_step.dependOn(&install_console_parity.step);
    const console_parity_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/console_parity.zig"),
        .target = target,
        .optimize = .Debug,
        .link_libc = true,
        .imports = &.{
            .{ .name = "wpt_test_parser", .module = b.createModule(.{
                .root_source_file = b.path("tests/wpt_runner/test_parser.zig"),
                .target = target,
                .imports = &.{
                    .{ .name = "clock", .module = testing_graph.clock },
                    .{ .name = "host", .module = testing_graph.host },
                    .{ .name = "xml", .module = testing_graph.xml },
                    .{ .name = "xml_document_encoding", .module = testing_graph.xml_document_encoding },
                },
            }) },
            .{ .name = "crane_cdp", .module = b.createModule(.{
                .root_source_file = b.path("tools/crane_cdp.zig"),
                .target = target,
                .imports = &.{.{ .name = "cdp_ws", .module = b.createModule(.{ .root_source_file = b.path("tools/perf_bench/cdp.zig"), .target = target }) }},
            }) },
        },
    }) });
    test_step.dependOn(&addSuiteRun(b, launch, console_parity_tests, "tools-console_parity", null).step);

    // tests/repl/: the browser console driven in-process (tools/repl.zig's
    // Console fed lines, its output read back), part of `zig build test`.
    // Each test starts a Browser: batch 1 (suite_configs, tests-repl).
    // Selected with the Browser's own spec name, -Dspec=browser (tests/console/
    // is the Console Standard's suite, without the engine).
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "browser")) {
        // One module each of the crash handler, the channel and the shared
        // command line for both front ends' tests.
        const crash_handler_test_mod = b.createModule(.{
            .root_source_file = b.path("tools/crash_handler.zig"),
            .target = target,
        });
        const cli_channel = craneChannelModule(b, target, optimize);
        const browser_cli_test_mod = browserCliModule(b, target, null, testing_graph.browser, testing_graph.devtools, testing_graph.platform, crash_handler_test_mod);
        const repl_test_mod = b.createModule(.{
            .root_source_file = b.path("tools/repl.zig"),
            .target = target,
            .imports = &.{
                .{ .name = "engine", .module = testing_graph.engine },
                .{ .name = "browser", .module = testing_graph.browser },
                .{ .name = "console", .module = testing_graph.console },
                .{ .name = "platform", .module = testing_graph.platform },
                .{ .name = "devtools", .module = testing_graph.devtools },
                .{ .name = "browser_cli", .module = browser_cli_test_mod },
                .{ .name = "crash_handler", .module = crash_handler_test_mod },
                .{ .name = "crane_options", .module = crane_cli_options_mod },
                .{ .name = "crane_channel", .module = cli_channel },
            },
        });
        const console_test_imports = [_]std.Build.Module.Import{
            .{ .name = "repl", .module = repl_test_mod },
            .{ .name = "browser", .module = testing_graph.browser },
            .{ .name = "engine", .module = testing_graph.engine },
            .{ .name = "console", .module = testing_graph.console },
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "crash_handler", .module = crash_handler_test_mod },
            .{ .name = "crane_options", .module = crane_cli_options_mod },
        };
        addTestFilesFromDir(b, test_step, "tests/repl", target, &console_test_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add repl test files: {}\n", .{err});
        };
        const repl_unit_tests = addModuleTestWithEngine(b, repl_test_mod, target, tests_engine_link);
        test_step.dependOn(&addSuiteRun(b, launch, repl_unit_tests, "tools-repl", null).step);

        // tests/cli/: the shipped crane CLI (tools/crane.zig) and custom crash
        // handler (tools/crash_handler.zig).
        const crane_cli_test_mod = b.createModule(.{
            .root_source_file = b.path("tools/crane.zig"),
            .target = target,
            .imports = &.{
                .{ .name = "engine", .module = testing_graph.engine },
                .{ .name = "browser", .module = testing_graph.browser },
                .{ .name = "console", .module = testing_graph.console },
                .{ .name = "platform", .module = testing_graph.platform },
                .{ .name = "devtools", .module = testing_graph.devtools },
                .{ .name = "crash_handler", .module = crash_handler_test_mod },
                .{ .name = "crane_options", .module = crane_cli_options_mod },
                .{ .name = "crane_channel", .module = cli_channel },
                .{ .name = "browser_cli", .module = browser_cli_test_mod },
            },
        });
        const crash_fixture_handler_mod = b.createModule(.{
            .root_source_file = b.path("tools/crash_handler.zig"),
            .target = target,
            .optimize = .ReleaseSafe,
        });
        const crash_fixture_exe = b.addExecutable(.{
            .name = "cli_crash_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/cli/crash_fixture.zig"),
                .target = target,
                .optimize = .ReleaseSafe,
                .strip = false,
                .link_libc = true,
                .imports = &.{
                    .{ .name = "crash_handler", .module = crash_fixture_handler_mod },
                },
            }),
        });
        // Its debug information as a shipped program's (queue 268a): a build
        // ID where the platform gives one, which a crash log entry's
        // `Images:` line names and crash_handler_test.zig reads back from the
        // file. The install step is never run: nothing installs a fixture.
        platform_build.installDebugInfo(b, crash_fixture_exe, b.addInstallArtifact(crash_fixture_exe, .{}));
        // The report fixture (lane cli3): the crash handler, the crash log
        // and the opt-in reporter wired as the front ends wire them, on the
        // testing platform, whose host requests reach loopback servers only.
        // ReleaseSafe, as the crash fixture and the shipped programs are:
        // the build ID a report's debug_meta names is written by the linker
        // an optimized build uses (the linker a Debug build uses on some
        // platforms writes none: tools/crash_report.zig parseSections).
        const report_fixture_handler_mod = b.createModule(.{
            .root_source_file = b.path("tools/crash_handler.zig"),
            .target = target,
            .optimize = .ReleaseSafe,
        });
        const report_fixture_exe = b.addExecutable(.{
            .name = "cli_report_fixture",
            .root_module = b.createModule(.{
                .root_source_file = b.path("tests/cli/report_fixture.zig"),
                .target = target,
                .optimize = .ReleaseSafe,
                .strip = false,
                .link_libc = true,
                .imports = &.{
                    .{ .name = "crash_handler", .module = report_fixture_handler_mod },
                    .{ .name = "crash_report", .module = crashReportModule(b, target, .ReleaseSafe, testing_graph.platform, report_fixture_handler_mod) },
                    .{ .name = "platform", .module = testing_graph.platform },
                },
            }),
        });
        // Its platform's C is the test graph's (Debug: full UBSan, whose
        // failed checks call the runtime); an optimized root links no UBSan
        // runtime by itself, so it bundles one, as crane does.
        if (shared_c.compilesFull()) report_fixture_exe.bundle_ubsan_rt = true;
        platform_build.installDebugInfo(b, report_fixture_exe, b.addInstallArtifact(report_fixture_exe, .{}));
        const cli_fixtures_options = b.addOptions();
        cli_fixtures_options.addOptionPath("crash_fixture", crash_fixture_exe.getEmittedBin());
        cli_fixtures_options.addOptionPath("report_fixture", report_fixture_exe.getEmittedBin());
        const cli_test_imports = [_]std.Build.Module.Import{
            .{ .name = "crane", .module = crane_cli_test_mod },
            .{ .name = "browser", .module = testing_graph.browser },
            .{ .name = "devtools", .module = testing_graph.devtools },
            .{ .name = "platform", .module = testing_graph.platform },
            .{ .name = "crash_handler", .module = crash_handler_test_mod },
            .{ .name = "cli_fixtures", .module = cli_fixtures_options.createModule() },
            .{ .name = "crane_options", .module = crane_cli_options_mod },
            .{ .name = "crane_channel", .module = cli_channel },
            // The crash reporter's copy of the checks' panic grammar is held
            // equal to invariant.zig's own (queue 270).
            .{ .name = "invariant", .module = testing_graph.invariant },
        };
        addTestFilesFromDir(b, test_step, "tests/cli", target, &cli_test_imports, true, test_selection) catch |err| {
            std.debug.print("Warning: Failed to add cli test files: {}\n", .{err});
        };
        // queue 43 ([ruling tools3-3], lane tools3): the one file whose
        // -Dtest-file build did not link, built alone as -Dtest-file builds
        // it - compiled and linked, not run - in every `zig build test` and
        // `check-tests`. It reaches the engine's C++ side without reaching the
        // engine adapter's root, so it links only through the Crane test
        // runner's reference to that root (`useCraneTestRunner`,
        // `suite_adapter_line`); the directory's own executable links
        // whatever happens, through crane_cli_test.zig.
        if (test_selection.file == null) {
            const alone_name = "mcp_flags_test-alone";
            const alone = makeTestExe(b, b.path("tests/cli/mcp_flags_test.zig"), alone_name, target, &cli_test_imports, true, test_selection.launch, test_selection.engine_link);
            const alone_config = suiteConfig(test_selection.launch.engine, "tests-cli");
            _ = useCraneTestRunner(b, alone, test_selection.launch.engine, alone_name, alone_config.state_checks, alone_config.standalone_runtime, &.{}, false, test_selection.launch.log_level);
            // Linked, not only analyzed: a compile whose binary nothing asks
            // for runs with -fno-emit-bin and never reaches the linker - the
            // first form of this check passed with the fix removed for that
            // reason alone.
            linkCheck(alone);
            test_selection.alone_check.?.dependOn(&alone.step);
        }
    }

    // ========================================================================
    // GC BENCHMARK (Phase 6 exit criterion)
    // ========================================================================

    // Same module set and link lines as the REPL, because it is the same thing:
    // a full Browser driving real JS. It differs only in what it runs and that it
    // reads resident memory between batches.
    //
    // Built in the WPT runner's root mode (ReleaseSafe by default,
    // `-Dwpt-runner-optimize=Debug` for both): its timings are bars beside the
    // runner's pages, and a Debug gc_bench measures a different engine - at -O0
    // the engine adapter's inlined C++ helpers were 45% of an indexed read
    // (tmp/plans/lane-idxfast-handoff.md). Its Crane modules and C libraries
    // are -Doptimize's, as the runner's modules are.
    const gc_bench_exe = b.addExecutable(.{
        .name = "gc_bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/gc_bench.zig"),
            .target = target,
            .optimize = gc_bench_modes.root,
            .imports = &.{
                .{ .name = "runtime", .module = runtime_mod },
                .{ .name = "engine", .module = engine_mod },
                .{ .name = "memory", .module = memory_mod },
                .{ .name = "interfaces", .module = interfaces_mod },
                .{ .name = "namespaces", .module = namespaces_mod },
                .{ .name = "fetch", .module = fetch_mod },
                .{ .name = "platform", .module = platform_mod },
                .{ .name = "html", .module = html_core_mod },
                .{ .name = "html_full", .module = html_mod },
                .{ .name = "dom", .module = dom_mod },
                .{ .name = "infra", .module = infra_mod },
                .{ .name = "browser", .module = browser_mod },
                .{ .name = "webidl", .module = webidl_mod },
                .{ .name = "dictionaries", .module = dictionaries_mod },
                // The bounded fatal path (lane infra1, queue 254).
                .{ .name = "crash_handler", .module = b.createModule(.{ .root_source_file = b.path("tools/crash_handler.zig"), .target = target, .optimize = gc_bench_modes.root }) },
            },
        }),
    });

    // Only this binary pays for the engine's live-handle accounting. It runs
    // on every handle creation, so a browser should not carry it.
    engine.link(b, gc_bench_exe.root_module, .{ .handle_accounting = true });
    // As the runner's: the full C sanitizer, and its runtime bundled for the
    // C libraries a release root links when they are built with the full
    // sanitizer (the shared graph's: -Doptimize's mode; see addWptRunner).
    if (gc_bench_modes.sanitize_c) |sanitizer| gc_bench_exe.root_module.sanitize_c = sanitizer;
    if (shared_c.compilesFull()) gc_bench_exe.bundle_ubsan_rt = true;

    b.installArtifact(gc_bench_exe);

    const run_gc_bench = b.addRunArtifact(gc_bench_exe);
    // gc_bench's own install, not the whole install step: that built all 19
    // installed artifacts, a root-module analysis of the tree each, before a
    // run that needs one of them.
    run_gc_bench.step.dependOn(&b.addInstallArtifact(gc_bench_exe, .{}).step);
    run_gc_bench.addPassthruArgs();

    const gc_bench_step = b.step("gc-bench", "Measure RSS across createElement+discard cycles (Phase 6)");
    gc_bench_step.dependOn(&run_gc_bench.step);

    // Part of `zig build test`: gc_bench's command line (the per-cycle script,
    // --body / --control), tested on its own - gc_bench.zig links the engine,
    // gc_bench_options.zig only std.
    const gc_bench_options_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/gc_bench_options.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) });
    test_step.dependOn(&addSuiteRun(b, launch, gc_bench_options_tests, "tools-gc_bench_options", null).step);

    // ========================================================================
    // WPT (Web Platform Tests) RUNNER
    // ========================================================================

    // Poison on free, std only: the sweep allocator's front
    // (runner_allocator.zig), shared with the Crane test runner, which
    // imports the same file as one beside it (lane poison2).
    const poisoning_module = b.createModule(.{
        .root_source_file = b.path("tests/test_runner/poisoning.zig"),
        .target = target,
    });

    // Unit tests for the runner's pure-Zig support modules. These import only
    // std, so they build and run without the engine or libuv - which means the parts of
    // the harness that decide *which* tests exist and *which* are in scope are
    // covered by `zig build test`, not just by the runner binary.
    {
        const harness_sources = [_][]const u8{
            "tests/wpt_runner/manifest.zig",
            "tests/wpt_runner/config.zig",
            "tests/wpt_runner/selection.zig",
            "tests/wpt_runner/journal.zig",
            "tests/wpt_runner/repeat.zig",
            // Not part of the WPT runner, but the same shape - std-only, and its
            // test blocks would otherwise never run, since the build collects
            // tests/**/*_test.zig and nothing else.
            "src/platform/memory.zig",
            "tests/wpt_runner/options.zig",
            "tests/wpt_runner/discovery.zig",
            "tests/wpt_runner/wpt_server.zig",
            "tests/wpt_runner/baseline.zig",
            "tests/wpt_runner/test_parser.zig",
            "tests/wpt_runner/output.zig",
            "tests/wpt_runner/stall_watchdog.zig",
            "tests/wpt_runner/wpt_test_ids.zig",
            "tests/wpt_runner/result_reporter.zig",
            "tests/wpt_runner/runner_allocator.zig",
            "tests/wpt_runner/script_deadline.zig",
            "tests/wpt_runner/build_mode.zig",
            "tests/wpt_runner/file_lock.zig",
            "tests/wpt_runner/work_queue.zig",
            "tests/wpt_runner/build_compare.zig",
            "tests/wpt_runner/handle_gate.zig",
            // Imported by several of the runner's modules: its own suite, so
            // that test-verify can take it (finishTestVerify).
            "tests/wpt_runner/test_harness.zig",
            // The A/B runner (lane tool1-ab) and what it shares with perf_bench
            // window: the clock, commit abbreviations, SHA256SUMS.
            "tests/wpt_runner/ab.zig",
            "tools/window_common.zig",
        };
        for (harness_sources) |src| {
            const harness_tests = b.addTest(.{
                .root_module = b.createModule(.{
                    .root_source_file = b.path(src),
                    .target = target,
                    .optimize = optimize,
                    // host is std-only (plus libc); it keeps these modules free
                    // of the engine and libuv while giving them the process std.Io.
                    .imports = &.{
                        .{ .name = "clock", .module = testing_graph.clock },
                        .{ .name = "host", .module = testing_graph.host },
                        .{ .name = "xml", .module = testing_graph.xml },
                        .{ .name = "xml_document_encoding", .module = testing_graph.xml_document_encoding },
                        // runner_allocator.zig's Poisoning (lane poison2).
                        .{ .name = "poisoning", .module = poisoning_module },
                        // ab.zig's clock and checks (tools/window_common.zig).
                        .{ .name = "window_common", .module = b.createModule(.{ .root_source_file = b.path("tools/window_common.zig"), .target = target, .optimize = optimize }) },
                        // A test's work claim, in instructions (runner_allocator.zig).
                        .{ .name = "instruction_count", .module = b.createModule(.{
                            .root_source_file = b.path("tests/support/instruction_count.zig"),
                            .target = target,
                            .optimize = optimize,
                            .imports = &.{.{ .name = "perf_counters", .module = b.createModule(.{ .root_source_file = b.path("tools/perf_bench/counters.zig"), .target = target, .optimize = optimize }) }},
                        }) },
                    },
                }),
            });
            const run_harness_tests = addSuiteRun(b, launch, harness_tests, b.fmt("wpt_runner-{s}", .{std.fs.path.stem(src)}), null);
            // test-verify for the runner's own modules (their tests live in
            // the module, no *_test.zig): -Dverify-files=tests/wpt_runner/
            // work_queue.zig verifies from this executable, the one rooted at
            // the file (finishTestVerify).
            // manifest.zig has a regression test that reads the real
            // tests/wpt/MANIFEST.json by relative path (and skips itself when
            // the WPT checkout is absent), so it must run from the repo root.
            run_harness_tests.setCwd(b.path("."));
            test_step.dependOn(&run_harness_tests.step);
        }
    }

    // Real testdriver commands and crashtest execution need the Browser graph;
    // keep these Debug native tests separate from the std-only harness modules above.
    const command_lifetime_test = "tests/wpt_runner/ar3_command_lifetime_test.zig";
    const crashtest_execution_test = "tests/wpt_runner/crashtest_execution_test.zig";
    // The directory's std-only modules (harness_sources, above) and these tests.
    recordSuiteDir(b, test_selection, "tests/wpt_runner");
    if (spec_filter == null or std.mem.eql(u8, spec_filter.?, "all") or std.mem.eql(u8, spec_filter.?, "wpt_runner")) {
        const command_test_imports = [_]std.Build.Module.Import{
            .{ .name = "clock", .module = testing_graph.clock },
            .{ .name = "host", .module = testing_graph.host },
            .{ .name = "xml", .module = testing_graph.xml },
            .{ .name = "xml_document_encoding", .module = testing_graph.xml_document_encoding },
            .{ .name = "runtime", .module = testing_graph.runtime },
            .{ .name = "engine", .module = testing_graph.engine },
            .{ .name = "interfaces", .module = testing_graph.interfaces },
            .{ .name = "html", .module = testing_graph.html_core },
            .{ .name = "html_full", .module = testing_graph.html },
            .{ .name = "dom", .module = testing_graph.dom },
            .{ .name = "browser", .module = testing_graph.browser },
            .{ .name = "cookiestore", .module = testing_graph.cookiestore },
            .{ .name = "permissions", .module = testing_graph.permissions },
            .{ .name = "credentials", .module = testing_graph.credentials },
            // The runner's testdriver local end drives the shipped remote end.
            .{ .name = "webdriver", .module = testing_graph.webdriver },
        };
        if (test_selection.file == null or std.mem.eql(u8, test_selection.file.?, command_lifetime_test)) {
            _ = addTestRoot(b, test_step, command_lifetime_test, "ar3-command-lifetime", null, target, &command_test_imports, true, launch, tests_engine_link);
        }
        if (test_selection.file == null or std.mem.eql(u8, test_selection.file.?, crashtest_execution_test)) {
            _ = addTestRoot(b, test_step, crashtest_execution_test, "crashtest-execution", null, target, &command_test_imports, true, launch, tests_engine_link);
        }
    }

    // The WPT runner's two builds (build_mode.zig `RunnerBuild`, the graphs
    // above): `wpt_runner`, the PRODUCTION run - Crane exactly as the release
    // console runs it - and `wpt_runner_bug_finding`, the same product with
    // detection added. Each is one ReleaseSafe compile of the whole tree
    // (about 12 min cold on Zig 0.17), so each has a step of its own and
    // neither step builds the other.
    // WPT build options
    const wpt_output = b.option(
        []const u8,
        "wpt-output",
        "Output path for wptreport.json (default: wpt-results/)",
    ) orelse "wpt-results";

    const wpt_verbose = b.option(
        bool,
        "wpt-verbose",
        "Show verbose output for each test",
    ) orelse false;

    const wpt_debug = b.option(
        bool,
        "wpt-debug",
        "Enable debug log output (std.log.debug) during WPT tests",
    ) orelse false;

    const wpt_runner_exe = addWptRunner(b, .production, production_build, production_graph, production_c, .{
        .target = target,
        .poisoning = poisoning_module,
        .wpt_debug = wpt_debug,
        .check_target = check_target_step,
        .engine = &engine,
    });
    const wpt_runner_check = wpt_runner_exe.check;
    // Build ONLY wpt_runner. A bare `zig build` compiles all 19 installed
    // artifacts, and every one that embeds the tree is a separate root-module
    // analysis of ~1M lines - about 6 GB of RAM each, three at a time by
    // default. On a 32 GB machine, one full build plus two agents doing the
    // same is swap, not CPU. The WPT loop needs exactly this executable:
    //
    //     zig build wpt-runner -j2 --cache-dir /tmp/<cache>
    //
    // `-j2` caps concurrent root compiles; the `wpt` step (build + run) is the
    // other single-artifact path.
    const wpt_runner_step = b.step("wpt-runner", "Build only wpt_runner, the PRODUCTION WPT runner (Crane's production configuration: published and timed); pair with -j2");
    wpt_runner_step.dependOn(&wpt_runner_exe.install.step);
    const bug_finding_runner = addWptRunner(b, .bug_finding, bug_finding_build, bug_finding_graph, bug_finding_c, .{
        .target = target,
        .poisoning = poisoning_module,
        .wpt_debug = wpt_debug,
        .check_target = check_target_step,
        .engine = &engine,
    });
    // The two runs compared (tests/wpt_runner/build_compare.zig): the
    // bug-finding run's gate - no crash, poison read, leak, double free,
    // panic, refcount or ownership violation - and every difference between
    // the runs against tools/wpt_build_differences.txt. std-only: built for
    // the host, it reads journals, result streams and logs.
    const build_compare_exe = b.addExecutable(.{
        .name = "wpt_build_compare",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/wpt_runner/build_compare.zig"),
            .target = target,
            .optimize = .ReleaseSafe,
            .imports = &.{.{ .name = "host", .module = testing_graph.host }},
        }),
    });
    const install_build_compare = b.addInstallArtifact(build_compare_exe, .{});
    b.getInstallStep().dependOn(&install_build_compare.step);
    const run_build_compare = b.addRunArtifact(build_compare_exe);
    run_build_compare.setCwd(b.path("."));
    run_build_compare.addPassthruArgs();
    const build_compare_step = b.step("wpt-build-compare", "Compare a production WPT run with a bug-finding run of the same tree: the bug-finding gate, and every difference against tools/wpt_build_differences.txt (use -- --production=<dir> --bug-finding=<dir> --log=<sweep.log>)");
    build_compare_step.dependOn(&run_build_compare.step);
    const install_build_compare_step = b.step("wpt-build-compare-exe", "Build only zig-out/bin/wpt_build_compare");
    install_build_compare_step.dependOn(&install_build_compare.step);
    // The A/B runner (tests/wpt_runner/ab.zig, lane tool1-ab): one committed
    // tool every lane runs for its targeted and full WPT A/B - base and tip
    // runners from frozen dirs, the worklist subset, the bug-finding run,
    // reruns, timers and verify, the record count before any verdict. std
    // only (with `host`), built for the target like wpt_build_compare, and
    // frozen beside the runners.
    const ab_exe = b.addExecutable(.{
        .name = "wpt_ab",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/wpt_runner/ab.zig"),
            .target = target,
            .optimize = .ReleaseSafe,
            .imports = &.{
                .{ .name = "host", .module = testing_graph.host },
                .{ .name = "window_common", .module = b.createModule(.{ .root_source_file = b.path("tools/window_common.zig"), .target = target, .optimize = .ReleaseSafe }) },
            },
        }),
    });
    const install_ab = b.addInstallArtifact(ab_exe, .{});
    b.getInstallStep().dependOn(&install_ab.step);
    const install_ab_step = b.step("wpt-ab-exe", "Build only zig-out/bin/wpt_ab, the WPT A/B runner (tests/wpt_runner/ab.zig)");
    install_ab_step.dependOn(&install_ab.step);
    const bug_finding_step = b.step("wpt-runner-bug-finding", "Build only wpt_runner_bug_finding, the BUG-FINDING WPT runner (debug allocator, poison-on-free, Debug checks, the full C sanitizer: never published or timed); pair with -j2");
    bug_finding_step.dependOn(&bug_finding_runner.install.step);

    // Add step to clear WPT ports before running
    // There used to be a `clear_ports` pre-step here that `kill -9`ed every
    // process on 8000-8003, 8443-8446 and 9000 before each run. On a machine
    // where several runners share one `wpt serve`, that killed the server out
    // from under all of them mid-run (2026-09-22 09:03, three agents), and
    // the orphaned children it left holding :8000 became the "adopted corpse"
    // failure documented in AGENTS.md. The runner now adopts a live server by
    // probing the port and deletes a stale lockfile itself, so nothing here
    // needs to kill anything.

    // Add run step for WPT runner
    const run_wpt = b.addRunArtifact(wpt_runner_exe.exe);
    // Only wpt_runner. `b.getInstallStep()` here meant `zig build wpt` built
    // all 19 installed artifacts - see the `wpt-runner` step above for the cost.
    run_wpt.step.dependOn(&wpt_runner_exe.install.step);

    // Pass build options as command-line arguments
    run_wpt.addArg(b.fmt("--output={s}", .{wpt_output}));
    if (wpt_verbose) {
        run_wpt.addArg("--verbose");
    }

    // Pass through any additional args (e.g., category filters)
    run_wpt.addPassthruArgs();

    const wpt_step = b.step("wpt", "Run Web Platform Tests (use -- to pass args like url/)");
    wpt_step.dependOn(&run_wpt.step);

    // Refresh the 0.1 progress report from whatever journals exist.
    //
    // Attached to `wpt` rather than left as a separate command anyone has to
    // remember: the report is the thing that says whether the release gate is
    // met, and a report you have to remember to regenerate is a report that is
    // usually wrong. It sat five hours stale exactly that way.
    //
    // It reads journals and writes wpt-results/progress.html, so it is safe to
    // run when no tests ran at all - it just reports the accumulated state.
    const progress_report = b.addSystemCommand(&.{ "python3", "tools/wpt_progress.py" });
    progress_report.step.dependOn(&run_wpt.step);
    wpt_step.dependOn(&progress_report.step);

    // Same thing on its own, for refreshing the page without running tests.
    const progress_step = b.step("wpt-progress", "Regenerate wpt-results/progress.html (and the public results site) from existing journals");
    const progress_only = b.addSystemCommand(&.{ "python3", "tools/wpt_progress.py" });

    // ========================================================================
    // WPT: the public results site (tools/wpt_site/)
    // ========================================================================
    // tools/wpt_site/generate.zig writes Crane's static WPT results site -
    // finished HTML for the index, every directory and every test file, the
    // social card and the hand-written assets - from the state
    // and history the progress report keeps, the worklist, and the runner's
    // per-file result streams, into wpt-results/site/. `wpt-progress` runs it
    // after every regeneration of the report; when wpt-results/site is a
    // worktree of the gh-pages branch it commits there, and it never pushes.
    // `zig build test` runs its tests.
    const wpt_site_module = b.createModule(.{
        .root_source_file = b.path("tools/wpt_site/generate.zig"),
        // A tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    const wpt_site_exe = b.addExecutable(.{ .name = "wpt_site", .root_module = wpt_site_module });
    const wpt_site_run = b.addRunArtifact(wpt_site_exe);
    wpt_site_run.has_side_effects = true;
    wpt_site_run.setCwd(b.path("."));
    wpt_site_run.addPassthruArgs();
    const wpt_site_step = b.step("wpt-site", "Regenerate the public WPT results site in wpt-results/site/ (-- --out=<dir> --no-commit ...)");
    wpt_site_step.dependOn(&wpt_site_run.step);
    // The same, after the report: every regeneration of the report regenerates the site.
    const wpt_site_after_progress = b.addRunArtifact(wpt_site_exe);
    wpt_site_after_progress.has_side_effects = true;
    wpt_site_after_progress.setCwd(b.path("."));
    wpt_site_after_progress.step.dependOn(&progress_only.step);
    progress_step.dependOn(&wpt_site_after_progress.step);
    // And after the report `wpt` refreshes, so every regeneration of the report - both
    // steps that write it - regenerates the site (the user's requirement, 2026-09-30).
    const wpt_site_after_wpt = b.addRunArtifact(wpt_site_exe);
    wpt_site_after_wpt.has_side_effects = true;
    wpt_site_after_wpt.setCwd(b.path("."));
    wpt_site_after_wpt.step.dependOn(&progress_report.step);
    wpt_step.dependOn(&wpt_site_after_wpt.step);
    const wpt_site_tests = b.addTest(.{ .root_module = wpt_site_module });
    const run_wpt_site_tests = addSuiteRun(b, launch, wpt_site_tests, "tools-wpt_site", null);
    test_step.dependOn(&run_wpt_site_tests.step);

    // ========================================================================
    // The UBSan-symbol check
    // ========================================================================
    // tools/ubsan_symbols.zig counts the `__ubsan_handle_*` symbols in a built
    // binary's symbol tables. The end of build() runs it on the production
    // runner, the bug-finding runner and the release console as part of
    // their own steps (checkLinkedC's builds). Its tests read real objects:
    // one C source compiled for ELF and for Mach-O, with the full sanitizer
    // (it calls handlers) and at `.trap` (it calls none).
    const ubsan_fixture_source = b.addWriteFiles().add("ubsan_fixture.c",
        \\int crane_fixture_add(int a, int b) { return a + b; }
        \\int crane_fixture_shift(int a, int b) { return a << b; }
        \\
    );
    const ubsan_fixtures = b.addOptions();
    // One object per format, for a target whose objects have it: the
    // platform adapters' (platform_build.object_format_fixtures).
    for (platform_build.object_format_fixtures) |format| {
        const fixture_target = b.resolveTargetQuery(std.Target.Query.parse(.{ .arch_os_abi = format.target }) catch @panic("fixture target"));
        for ([_]std.zig.SanitizeC{ .full, .trap }) |sanitizer| {
            const object = b.addObject(.{
                .name = b.fmt("ubsan_fixture_{s}_{t}", .{ format.name, sanitizer }),
                .root_module = b.createModule(.{ .target = fixture_target, .optimize = .ReleaseSafe, .sanitize_c = sanitizer }),
            });
            object.root_module.addCSourceFile(.{ .file = ubsan_fixture_source });
            ubsan_fixtures.addOptionPath(b.fmt("{s}_{t}", .{ format.name, sanitizer }), object.getEmittedBin());
        }
    }
    const ubsan_symbols_module = b.createModule(.{
        .root_source_file = b.path("tools/ubsan_symbols.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    ubsan_symbols_module.addOptions("ubsan_fixtures", ubsan_fixtures);
    const ubsan_symbols_exe = b.addExecutable(.{ .name = "ubsan_symbols", .root_module = ubsan_symbols_module });
    const ubsan_symbols_tests = b.addTest(.{ .root_module = ubsan_symbols_module });
    // Verify mode for its tests, which live in the tool, from this
    // executable (finishTestVerify): -Dverify-files=tools/ubsan_symbols.zig.
    test_step.dependOn(&addSuiteRun(b, launch, ubsan_symbols_tests, "tools-ubsan_symbols", null).step);

    // ========================================================================
    // The thread-local block check
    // ========================================================================
    // tools/thread_local_size.zig reads how many bytes of thread-local
    // storage a built binary's image carries - a per-THREAD cost: one system
    // allocates the image's whole block for a thread on its first touch of
    // any thread-local, glibc with every thread - and its largest
    // thread-local symbols. The end of build() runs it on the same three
    // binaries as the UBSan-symbol check, as part of their own steps,
    // against tools/thread_local_size_budget.txt, which only goes down
    // (`zig build thread-local-size -- --budget=<file> --lower=<bytes>`).
    // Its tests read real objects: one C source compiled for ELF and for
    // Mach-O, with a 65,536-byte thread-local array and without.
    const thread_local_fixture_source = b.addWriteFiles().add("thread_local_fixture.c",
        \\#ifdef CRANE_FIXTURE_PLAIN
        \\#define CRANE_FIXTURE_STORAGE
        \\#else
        \\#define CRANE_FIXTURE_STORAGE _Thread_local
        \\#endif
        \\CRANE_FIXTURE_STORAGE char crane_fixture_big[65536];
        \\CRANE_FIXTURE_STORAGE int crane_fixture_small = 7;
        \\char *crane_fixture_touch(void) { crane_fixture_small += 1; return crane_fixture_big; }
        \\
    );
    const thread_local_fixtures = b.addOptions();
    // One object per format, for a target whose objects have it: the
    // platform adapters' (platform_build.object_format_fixtures).
    for (platform_build.object_format_fixtures) |format| {
        const fixture_target = b.resolveTargetQuery(std.Target.Query.parse(.{ .arch_os_abi = format.target }) catch @panic("fixture target"));
        for ([_]struct { []const u8, []const []const u8 }{ .{ "", &.{} }, .{ "_plain", &.{"-DCRANE_FIXTURE_PLAIN"} } }) |variant| {
            const object = b.addObject(.{
                .name = b.fmt("thread_local_fixture_{s}{s}", .{ format.name, variant[0] }),
                .root_module = b.createModule(.{ .target = fixture_target, .optimize = .ReleaseSafe }),
            });
            object.root_module.addCSourceFile(.{ .file = thread_local_fixture_source, .flags = variant[1] });
            thread_local_fixtures.addOptionPath(b.fmt("{s}{s}", .{ format.name, variant[0] }), object.getEmittedBin());
        }
    }
    const thread_local_size_module = b.createModule(.{
        .root_source_file = b.path("tools/thread_local_size.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    thread_local_size_module.addOptions("thread_local_fixtures", thread_local_fixtures);
    const thread_local_size_exe = b.addExecutable(.{ .name = "thread_local_size", .root_module = thread_local_size_module });
    const thread_local_size_tests = b.addTest(.{ .root_module = thread_local_size_module });
    // Verify mode for its tests, which live in the tool, from this
    // executable (finishTestVerify): -Dverify-files=tools/thread_local_size.zig.
    test_step.dependOn(&addSuiteRun(b, launch, thread_local_size_tests, "tools-thread_local_size", null).step);
    // tools/thread_local_size_scope.zig, which build.zig imports too, in a
    // suite of its own: tools/ holds many suites' roots, and test-verify
    // takes a file there from the one rooted at it.
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/thread_local_size_scope.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) }), "tools-thread_local_size_scope", null).step);
    const thread_local_size_run = b.addRunArtifact(thread_local_size_exe);
    thread_local_size_run.has_side_effects = true;
    thread_local_size_run.setCwd(b.path("."));
    thread_local_size_run.addPassthruArgs();
    b.step("thread-local-size", "Report a binary's thread-local block and its largest thread-local symbols (-- [--budget=tools/thread_local_size_budget.txt] <binary>; -- --budget=<file> --lower=<bytes> records a lower budget)").dependOn(&thread_local_size_run.step);

    // ========================================================================
    // PERFORMANCE: the benchmark suite's runner and /performance/ (tools/perf_bench/)
    // ========================================================================
    // tools/perf_bench serves tests/perf/ (the engine-neutral workload
    // pages), launches each pinned engine on them - Crane's console in its
    // release build, Chrome, Firefox, Safari, Lightpanda - reads each
    // engine's process set as the pages report, writes the journal, and
    // renders /performance/ from journals (docs/performance.md). A tool:
    // std only (no engine), on the host. Its card reuses the WPT site's
    // atlas and its page the WPT site's HTML helpers.
    // Built for the build's target, as wpt_ab and wpt_build_compare are, not
    // the build graph's host (lane build435, GitHub #435, [ruling
    // build435-4]): perf_bench ships in every frozen console dir, and a dir
    // built once is copied to its siblings, so its harness takes the console's
    // CPU (-Dcpu=apple_m1, -Dcpu=baseline). Built for the host, a chat3
    // console's perf_bench was apple_m5 code (cssc, sme2p1, ...) that
    // chat.local's apple_m4 lacks: keepdrop1's SIGILL (docs/lessons/
    // workflow-a-native-cpu-default-binds-every-pool-binary-to-the-mac-that-
    // built-it.md).
    const perf_bench_module = b.createModule(.{
        .root_source_file = b.path("tools/perf_bench/main.zig"),
        .target = target,
        .optimize = .ReleaseSafe,
        // libproc (proc_pid_rusage) and mach_timebase_info are libSystem's.
        .link_libc = true,
        .imports = &.{
            .{ .name = "site_html", .module = b.createModule(.{ .root_source_file = b.path("tools/wpt_site/html.zig"), .target = target, .optimize = .ReleaseSafe }) },
            .{ .name = "site_card", .module = b.createModule(.{ .root_source_file = b.path("tools/wpt_site/card.zig"), .target = target, .optimize = .ReleaseSafe }) },
            // window.zig's clock and checks, shared with wpt_ab.
            .{ .name = "window_common", .module = b.createModule(.{ .root_source_file = b.path("tools/window_common.zig"), .target = target, .optimize = .ReleaseSafe }) },
            // The bounded fatal path (lane infra1, queue 254).
            .{ .name = "crash_handler", .module = b.createModule(.{ .root_source_file = b.path("tools/crash_handler.zig"), .target = target, .optimize = .ReleaseSafe }) },
            // The cost-row map and the memory list (lane costfast1), shared
            // with merge_gate.
            .{ .name = "cost_rows", .module = b.createModule(.{ .root_source_file = b.path("tools/cost_rows.zig"), .target = target, .optimize = .ReleaseSafe }) },
        },
    });
    const perf_bench_exe = b.addExecutable(.{ .name = "perf_bench", .root_module = perf_bench_module });
    const install_perf_bench = b.addInstallArtifact(perf_bench_exe, .{});
    const perf_bench_step = b.step("perf-bench", "Build the benchmark suite's runner and report tool alone (zig-out/bin/perf_bench)");
    perf_bench_step.dependOn(&install_perf_bench.step);
    const perf_bench_tests = b.addTest(.{ .root_module = perf_bench_module });
    const run_perf_bench_tests = addSuiteRun(b, launch, perf_bench_tests, "tools-perf_bench", null);
    test_step.dependOn(&run_perf_bench_tests.step);
    // The suite held to its pages: every page there, every workload the
    // suite lists declared by its page and none declared but unlisted.
    const perf_suite_check = b.addRunArtifact(perf_bench_exe);
    perf_suite_check.setCwd(b.path("."));
    // And every workload named by the cost-row map's targeted lines or its
    // baseline, and the memory list parsed (lane costfast1).
    perf_suite_check.addArgs(&.{ "check-suite", "--suite=tests/perf/suite.json", "--root=tests/perf", "--cost-rows=tools/merge_gate_cost_rows.txt", "--memory-paths=tools/merge_gate_memory_paths.txt" });
    perf_suite_check.addFileInput(b.path("tools/merge_gate_cost_rows.txt"));
    perf_suite_check.addFileInput(b.path("tools/merge_gate_memory_paths.txt"));
    perf_suite_check.has_side_effects = true;
    test_step.dependOn(&perf_suite_check.step);
    // The memory-per-element pages are a suite of their own (one case per
    // page, `retained`), so suite.json stays the pages every round repeats.
    const elements_suite_check = b.addRunArtifact(perf_bench_exe);
    elements_suite_check.setCwd(b.path("."));
    elements_suite_check.addArgs(&.{ "check-suite", "--suite=tests/perf/elements.json", "--root=tests/perf" });
    elements_suite_check.has_side_effects = true;
    test_step.dependOn(&elements_suite_check.step);
    // `zig build perf-bench-test`: the tool's tests and the suite check
    // alone, with build_mode's (the console's release modes).
    const perf_bench_test_step = b.step("perf-bench-test", "Run tools/perf_bench's tests, the suite check, the WPT site's tests, the runner build-mode tests and the UBSan-symbol check's tests alone");
    perf_bench_test_step.dependOn(&run_perf_bench_tests.step);
    perf_bench_test_step.dependOn(&perf_suite_check.step);
    perf_bench_test_step.dependOn(&elements_suite_check.step);
    // The WPT site's tests too: /performance/'s card draws with its atlas,
    // and the site leaves performance/ alone and links to it.
    perf_bench_test_step.dependOn(&run_wpt_site_tests.step);
    perf_bench_test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tests/wpt_runner/build_mode.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) }), "perf-build_mode", null).step);
    // The check that reads the built runners and console back (build_mode's
    // modes, as their binaries carry them).
    perf_bench_test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = ubsan_symbols_module }), "perf-ubsan_symbols", null).step);

    // ========================================================================
    // FRAMEWORKS: the JS framework compatibility matrix's harness (tools/fw_matrix/)
    // ========================================================================
    // tools/fw_matrix fetches the frameworks' pinned suites by checksum,
    // serves each suite's tree on 127.0.0.1, or starts the project's own test
    // server under the pinned Node when the manifest names one (jQuery's jtr
    // serve; the user, 2026-11-11: Node only for the framework tests), opens
    // its pages in a crane driven over CDP (a fresh one per page; GitHub
    // #549 retired the console), reads the framework's own report and writes
    // the journal (tmp/plans/framework-matrix-plan.md). A tool: std only, on
    // the host.
    // The harness side of driving a crane over CDP (tools/crane_cdp.zig, on
    // perf_bench's WebSocket client), with its own tests.
    const fw_crane_cdp_module = b.createModule(.{
        .root_source_file = b.path("tools/crane_cdp.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
        .imports = &.{.{ .name = "cdp_ws", .module = b.createModule(.{ .root_source_file = b.path("tools/perf_bench/cdp.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) }},
    });
    const run_crane_cdp_tests = addSuiteRun(b, launch, b.addTest(.{ .root_module = fw_crane_cdp_module }), "tools-crane_cdp", null);
    test_step.dependOn(&run_crane_cdp_tests.step);
    const fw_matrix_module = b.createModule(.{
        .root_source_file = b.path("tools/fw_matrix/main.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
        // The report's HTML helpers are the WPT site's (escaping, numbers),
        // and its social card the WPT site's digit atlas and PNG codec, as
        // /performance/'s is.
        .imports = &.{
            .{ .name = "site_html", .module = b.createModule(.{ .root_source_file = b.path("tools/wpt_site/html.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
            .{ .name = "site_card", .module = b.createModule(.{ .root_source_file = b.path("tools/wpt_site/card.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
            .{ .name = "crane_cdp", .module = fw_crane_cdp_module },
        },
    });
    const fw_matrix_exe = b.addExecutable(.{ .name = "fw_matrix", .root_module = fw_matrix_module });
    const install_fw_matrix = b.addInstallArtifact(fw_matrix_exe, .{});
    const fw_matrix_step = b.step("fw-matrix", "Build the JS framework matrix's harness alone (zig-out/bin/fw_matrix)");
    fw_matrix_step.dependOn(&install_fw_matrix.step);
    const fw_matrix_tests = b.addTest(.{ .root_module = fw_matrix_module });
    const run_fw_matrix_tests = addSuiteRun(b, launch, fw_matrix_tests, "tools-fw_matrix", null);
    // Its files are verified from this executable, the one rooted in
    // tools/fw_matrix/ (finishTestVerify).
    test_step.dependOn(&run_fw_matrix_tests.step);
    // The manifest and the exclusion lists, read strictly: every entry with
    // its reason, each belonging to a page.
    const fw_matrix_check = b.addRunArtifact(fw_matrix_exe);
    fw_matrix_check.setCwd(b.path("."));
    fw_matrix_check.addArgs(&.{"check"});
    fw_matrix_check.has_side_effects = true;
    test_step.dependOn(&fw_matrix_check.step);
    const fw_matrix_test_step = b.step("fw-matrix-test", "Run tools/fw_matrix's and tools/crane_cdp's tests and the manifest check alone");
    fw_matrix_test_step.dependOn(&run_fw_matrix_tests.step);
    fw_matrix_test_step.dependOn(&run_crane_cdp_tests.step);
    fw_matrix_test_step.dependOn(&fw_matrix_check.step);

    // The MCP differential suite's harness (tools/mcp_diff/, lane mcp1;
    // tmp/plans/mcp1-design.md 8): Google's chrome-devtools-mcp under Node
    // and Crane's `crane --mcp` given the same calls, their answers compared.
    // A tool: std only (and fw_matrix's static server for the fixtures).
    const mcp_diff_module = b.createModule(.{
        .root_source_file = b.path("tools/mcp_diff/main.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
        .imports = &.{
            .{ .name = "fw_server", .module = b.createModule(.{ .root_source_file = b.path("tools/fw_matrix/server.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
            // The MCP server's snapshot tree rules (std only), to replay
            // Google's numbering on Chrome's tree; perf_bench's WebSocket
            // CDP client, to read it (tools/mcp_diff/user_agent.zig).
            .{ .name = "ax_tree", .module = b.createModule(.{ .root_source_file = b.path("src/devtools/mcp/ax_tree.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
            .{ .name = "cdp_ws", .module = b.createModule(.{ .root_source_file = b.path("tools/perf_bench/cdp.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
        },
    });
    const mcp_diff_exe = b.addExecutable(.{ .name = "mcp_diff", .root_module = mcp_diff_module });
    b.step("mcp-diff", "Build the MCP differential suite's harness alone (zig-out/bin/mcp_diff)").dependOn(&b.addInstallArtifact(mcp_diff_exe, .{}).step);
    const mcp_diff_tests = b.addTest(.{ .root_module = mcp_diff_module });
    // Its files are verified from this executable, the one rooted in
    // tools/mcp_diff/ (finishTestVerify).
    test_step.dependOn(&addSuiteRun(b, launch, mcp_diff_tests, "tools-mcp_diff", null).step);

    // The approximate-geometry measurement harness (tools/geo_compare/,
    // lane geo1, GitHub #53; design tmp/plans/geo-design.md): a corpus of
    // local pages read over CDP in a reference browser and in Crane
    // (getBoundingClientRect, elementFromPoint), scored per element and per
    // feature. A tool: std only, with perf_bench's WebSocket CDP client and
    // fw_matrix's static server.
    const geo_compare_module = b.createModule(.{
        .root_source_file = b.path("tools/geo_compare/main.zig"),
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
        .imports = &.{
            .{ .name = "fw_server", .module = b.createModule(.{ .root_source_file = b.path("tools/fw_matrix/server.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
            .{ .name = "cdp_ws", .module = b.createModule(.{ .root_source_file = b.path("tools/perf_bench/cdp.zig"), .target = b.graph.host, .optimize = .ReleaseSafe }) },
        },
    });
    const geo_compare_exe = b.addExecutable(.{ .name = "geo_compare", .root_module = geo_compare_module });
    b.step("geo-compare", "Build the approximate-geometry harness alone (zig-out/bin/geo_compare)").dependOn(&b.addInstallArtifact(geo_compare_exe, .{}).step);
    const geo_compare_tests = b.addTest(.{ .root_module = geo_compare_module });
    // Its files are verified from this executable, the one rooted in
    // tools/geo_compare/ (finishTestVerify).
    const run_geo_compare_tests = addSuiteRun(b, launch, geo_compare_tests, "tools-geo_compare", null);
    test_step.dependOn(&run_geo_compare_tests.step);
    b.step("geo-compare-test", "Run tools/geo_compare's tests alone").dependOn(&run_geo_compare_tests.step);

    // tools/build_probe.zig: what the configure would ask the machine, asked
    // at make time.
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = build_probe_module }), "tools-build_probe", null).step);

    // tools/test_suites.zig: the configure-time check that every tests/<dir>/
    // with test files is a suite (checkEveryTestDirectoryIsASuite), std-only.
    const test_suites_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/test_suites.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) });
    test_step.dependOn(&addSuiteRun(b, launch, test_suites_tests, "tools-test_suites", null).step);

    // tools/zig_toolchain.zig: the configure's refusal of every Zig but the
    // pinned 0.17 (the comptime block at the top of this file), std-only.
    const zig_toolchain_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/zig_toolchain.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) });
    test_step.dependOn(&addSuiteRun(b, launch, zig_toolchain_tests, "tools-zig_toolchain", null).step);

    // The build side of the engine adapters: the std-only helpers of each
    // listed adapter's build file that hold tests of their own (the
    // protocol's `build_tests`), whichever engine this build binds.
    for (engine_build.build_tests) |build_test| {
        const build_side_tests = b.addTest(.{ .root_module = b.createModule(.{
            .root_source_file = b.path(build_test.root),
            .target = b.graph.host,
            .optimize = .Debug,
        }) });
        test_step.dependOn(&addSuiteRun(b, launch, build_side_tests, build_test.suite, null).step);
    }

    // The build side of the platform protocol: its own file's tests - the
    // list and -Dplatform's values, each target's default platform, the
    // names its options take, the conformance bindings and the lint's words -
    // std-only.
    const platform_build_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/platform/platform_build_protocol.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) });
    test_step.dependOn(&addSuiteRun(b, launch, platform_build_tests, "platform-build-protocol", null).step);

    // The kit's build side: its own file's tests - the lint's library keys,
    // the sanitizer a kit library keeps, the linked-versions test's naming -
    // std-only.
    const kit_build_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("src/platform/kit/kit_build.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) });
    test_step.dependOn(&addSuiteRun(b, launch, kit_build_tests, "platform-kit-build", null).step);

    // ========================================================================
    // COMPREHENSIVE BUILD TEST
    // ========================================================================

    const comprehensive_exe = b.addExecutable(.{
        .name = "comprehensive",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/comprehensive_test.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "crane-specs", .module = crane_specs_mod },
                .{ .name = "infra", .module = infra_mod },
                .{ .name = "webidl", .module = webidl_mod },
                .{ .name = "runtime", .module = runtime_mod },
                .{ .name = "dom", .module = dom_mod },
                .{ .name = "encoding", .module = encoding_mod },
                .{ .name = "url", .module = url_mod },
                .{ .name = "console", .module = console_mod },
                .{ .name = "streams", .module = streams_mod },
                .{ .name = "mimesniff", .module = mimesniff_mod },
                .{ .name = "interfaces", .module = interfaces_mod },
            },
        }),
    });

    b.installArtifact(comprehensive_exe);

    const comprehensive_run = b.addRunArtifact(comprehensive_exe);
    comprehensive_run.step.dependOn(b.getInstallStep());

    const comprehensive_step = b.step("comprehensive", "Build comprehensive binary with all WHATWG specs");
    comprehensive_step.dependOn(&comprehensive_run.step);

    // ========================================================================
    // INTERFACES BUILD STEP - Check that all interfaces compile
    // ========================================================================

    const interfaces_check = b.addTest(.{
        .root_module = interfaces_mod,
    });

    const run_interfaces_check = addSuiteRun(b, launch, interfaces_check, "interfaces-check", null);

    const interfaces_step = b.step("interfaces", "Check that all interfaces compile");
    interfaces_step.dependOn(&run_interfaces_check.step);

    // ========================================================================
    // LINT: the impls boundary, with no baseline
    // ========================================================================
    // AGENTS.md "The impls boundary": impls are private. tools/lint_impls_boundary.zig
    // fails on any reference into an impl from code that does not own it - the
    // module graph (check-impls-boundary, below) already rejects one from outside
    // the generated layer, and the lint also sees an impl reaching another impl's
    // file inside the impls module and a path into src/webidl/impls/. Its naming and
    // unchecked-state ratchets keep baselines that only go down (`-- --update`).
    //
    // `zig build test` depends on it, so the pre-commit suite cannot pass with a new
    // cross-impl reference. (The check it replaces listed files importing impls
    // outside allowed directories, failed on files that predated it, and so gated
    // nothing; impl-to-impl calls were not checked at all.)
    const lint_impls_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_impls_boundary.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_impls_exe = b.addExecutable(.{
        .name = "lint_impls_boundary",
        .root_module = lint_impls_module,
    });

    const lint_impls_step = b.step("lint-impls", "Fail on new references into impls (use -- --update after paying debt down)");
    const lint_impls = b.addRunArtifact(lint_impls_exe);
    // It reads src/ and the baseline, which the build graph does not track.
    lint_impls.has_side_effects = true;
    lint_impls.setCwd(b.path("."));
    lint_impls.addPassthruArgs();
    lint_impls_step.dependOn(&lint_impls.step);

    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_impls_check = b.addRunArtifact(lint_impls_exe);
    lint_impls_check.has_side_effects = true;
    lint_impls_check.setCwd(b.path("."));
    test_step.dependOn(&lint_impls_check.step);
    const lint_impls_tests = b.addTest(.{ .root_module = lint_impls_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_impls_tests, "tools-lint_impls", null).step);

    // ========================================================================
    // CHECK: the impls boundary, held by the module graph
    // ========================================================================
    // src/webidl/AGENTS.md "The impls boundary": only the generated layer -
    // the interfaces, namespaces and mixins modules - imports the impls, so
    // the compiler rejects a reference from anywhere else. Its negative test
    // and `checkImplsBoundary`, which walks every module of every compile and
    // fails this step on any other importer, are added once every step and
    // import exists (near the end of build()).
    const impls_boundary_step = b.step("check-impls-boundary", "Check that only the generated layer can import the impls (the compiler rejects any other import)");
    test_step.dependOn(impls_boundary_step);

    // ========================================================================
    // LINT: the engine boundary, as a ratchet
    // ========================================================================
    // AGENTS.md "The engine boundary": the JavaScript engine is an adapter, and
    // an engine's own code belongs in its adapter's directory under
    // src/runtime/engines/ (and the adapter's own tests) only.
    // tools/lint_engine_boundary.zig counts every engine reference elsewhere - per
    // file and per name - and fails if any rises above
    // tools/engine_boundary_baseline.txt or a new one appears. The baseline only
    // goes down: `zig build lint-engine -- --update` records a paid-down tree and
    // refuses to record an increase. `zig build test` depends on it.
    const lint_engine_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_engine_boundary.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_engine_exe = b.addExecutable(.{
        .name = "lint_engine_boundary",
        .root_module = lint_engine_module,
    });

    const lint_engine_step = b.step("lint-engine", "Fail on new references to the engine outside its adapter: the engine boundary (use -- --update after paying debt down)");
    const lint_engine = b.addRunArtifact(lint_engine_exe);
    // It reads src/, tests/, tools/ and the baseline, which the build graph does not track.
    lint_engine.has_side_effects = true;
    lint_engine.setCwd(b.path("."));
    lint_engine.addPassthruArgs();
    lint_engine_step.dependOn(&lint_engine.step);

    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_engine_check = b.addRunArtifact(lint_engine_exe);
    lint_engine_check.has_side_effects = true;
    lint_engine_check.setCwd(b.path("."));
    test_step.dependOn(&lint_engine_check.step);
    const lint_engine_tests = b.addTest(.{ .root_module = lint_engine_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_engine_tests, "tools-lint_engine", null).step);

    // ========================================================================
    // LINT: the platform boundary, as a ratchet
    // ========================================================================
    // docs/platform-protocol.md section 11: everything platform-specific goes
    // through the platform protocol (`@import("platform")`). Outside
    // src/platform/ there is no OS API and no identifier of a library the
    // platform owns. tools/lint_platform_boundary.zig counts every such
    // reference per file and key and fails if any rises above
    // tools/platform_boundary_baseline.txt or a new pair appears; the baseline
    // only goes down (`zig build lint-platform -- --update`).
    const lint_platform_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_platform_boundary.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_platform_exe = b.addExecutable(.{
        .name = "lint_platform_boundary",
        .root_module = lint_platform_module,
    });

    const lint_platform_step = b.step("lint-platform", "Fail on new OS or platform-library references outside src/platform/ (use -- --update after paying debt down)");
    const lint_platform = b.addRunArtifact(lint_platform_exe);
    // It reads src/, tests/, tools/ and the baseline, which the build graph does not track.
    lint_platform.has_side_effects = true;
    lint_platform.setCwd(b.path("."));
    lint_platform.addPassthruArgs();
    lint_platform_step.dependOn(&lint_platform.step);

    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_platform_check = b.addRunArtifact(lint_platform_exe);
    lint_platform_check.has_side_effects = true;
    lint_platform_check.setCwd(b.path("."));
    test_step.dependOn(&lint_platform_check.step);
    const lint_platform_tests = b.addTest(.{ .root_module = lint_platform_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_platform_tests, "tools-lint_platform", null).step);

    // ========================================================================
    // LINT: the build's neutrality, a plain rule
    // ========================================================================
    // The user, 2026-11-12: this file holds no code of one engine or of one
    // platform - an adapter declares its build in its own build file, behind
    // the build side of its protocol. tools/lint_build_neutral.zig finds what
    // this file and the neutral files it imports name of either, per file, per
    // word and per kind of text (code, comment, embedded script), and fails on
    // any: the migration took its baseline to zero (P4, 2026-11-24), and the
    // rule keeps none. `-- --list` prints every site. `zig build test`
    // depends on it.
    //
    // The words it looks for, a list per class, none spelled here: an
    // engine's are its adapter's own, from the engine protocol's list of
    // adapters; a platform's from the platform protocol's, which also says
    // what a branch on the target's system looks like; a library's from the
    // kit's parts (kit_build.lint_words).
    const lint_build_words = [_][]const u8{
        "--engine=" ++ engine_build.lint_words,
        "--platform=" ++ platform_build.lint_words,
        "--target=" ++ platform_build.lint_target_words,
        "--library=" ++ kit_build.lint_words,
    };
    const lint_build_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_build_neutral.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_build_exe = b.addExecutable(.{
        .name = "lint_build_neutral",
        .root_module = lint_build_module,
    });

    const lint_build_step = b.step("lint-build", "Fail when build.zig or a neutral file it imports names an engine, an operating system or a platform library (-- --list prints every site)");
    const lint_build = b.addRunArtifact(lint_build_exe);
    // It reads this file and the files it imports, which the build graph does not track.
    lint_build.has_side_effects = true;
    lint_build.setCwd(b.path("."));
    lint_build.addArgs(&lint_build_words);
    lint_build.addPassthruArgs();
    lint_build_step.dependOn(&lint_build.step);

    // Part of `zig build test`: the check itself and the tool's own tests.
    const lint_build_check = b.addRunArtifact(lint_build_exe);
    lint_build_check.has_side_effects = true;
    lint_build_check.setCwd(b.path("."));
    lint_build_check.addArgs(&lint_build_words);
    test_step.dependOn(&lint_build_check.step);
    const lint_build_tests = b.addTest(.{ .root_module = lint_build_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_build_tests, "tools-lint_build", null).step);

    // And the rule that an option belongs to its adapter, shown by the
    // configure step itself: under any other engine, each option this build's
    // engine adapter declared is one nothing declared, and is refused. Part
    // of this lint's step and of the test step.
    engine.addOptionOwnershipChecks(b, &.{ lint_build_step, test_step });
    // The same rule for the options of the platform adapter that answers for
    // the target's OS (platform_build.chooseOs).
    platform_build.addOptionOwnershipChecks(b, os_side, &.{ lint_build_step, test_step });

    // ========================================================================
    // CHECK: what a test executable is told about the engine depends on no flag
    // ========================================================================
    // A test executable's suite.zig says whether it links the engine and
    // whether it can run the many-Browsers variant's busy Browser, and the
    // Crane test runner acts on both (the engine's start before the first
    // thread, its counters in the process-state check, the Browser itself).
    // Both are what this build did, so no flag may change them - but until
    // lane build3 (2026-11-13) -Dsanitize-thread did: the question was
    // answered by looking for the engine adapter's source on the executable's
    // own module, and under the sanitizer the adapter compiles it apart. 9 of
    // the 10 engine-running test executables of a sanitizer build were told
    // they had no engine, and nothing failed.
    //
    // So the configurations themselves are compared: this build root is
    // configured once per flag set - nothing is built - and each fact's line
    // is counted in the generated files the configurations hold
    // (tools/configurations_agree.zig). The same count with and without the
    // sanitizer, and never zero. Part of the whole test run.
    const configurations_agree_module = b.createModule(.{
        .root_source_file = b.path("tools/configurations_agree.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const configurations_agree_exe = b.addExecutable(.{
        .name = "configurations_agree",
        .root_module = configurations_agree_module,
    });
    const suite_facts_step = b.step("check-suite-facts", "Check that what a test executable is told about the engine and the busy Browser is the same with and without -Dsanitize-thread (configures only; nothing is built)");
    // An engine that cannot be built links into nothing: there is no fact to
    // compare.
    if (engine.unavailable == null) {
        const plain = FlaggedConfiguration.of(b, &engine, &.{});
        const sanitized = FlaggedConfiguration.of(b, &engine, &.{"-Dsanitize-thread"});
        const many = FlaggedConfiguration.of(b, &engine, &.{"-Dmany-browsers"});
        const many_sanitized = FlaggedConfiguration.of(b, &engine, &.{ "-Dmany-browsers", "-Dsanitize-thread" });
        suite_facts_step.dependOn(&addConfigurationsAgree(b, configurations_agree_exe, "test executables told they link the engine", suite_engine_line, &.{ plain, sanitized }).step);
        suite_facts_step.dependOn(&addConfigurationsAgree(b, configurations_agree_exe, "test executables told they link the engine, in the many-Browsers variant", suite_engine_line, &.{ many, many_sanitized }).step);
        suite_facts_step.dependOn(&addConfigurationsAgree(b, configurations_agree_exe, "test executables that can run the many-Browsers variant's busy Browser", suite_browser_line, &.{ many, many_sanitized }).step);
        // And under the sanitizer the engine's startup programs run with the
        // tests' suppressions: the variable is an argument of their runs
        // (`env`, the adapter's startupRun), never missing.
        suite_facts_step.dependOn(&addConfigurationsAgree(b, configurations_agree_exe, "the engine's startup programs run with the tests' TSAN suppressions", tsan_suppressions_environment[0][0] ++ "=" ++ tsan_suppressions_environment[0][1], &.{ sanitized, many_sanitized }).step);
    }
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) {
        test_step.dependOn(suite_facts_step);
    }
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = configurations_agree_module }), "tools-configurations_agree", null).step);

    // ========================================================================
    // CHECK: the configuration is cacheable
    // ========================================================================
    // Zig 0.17 caches this file's configuration and configures again only
    // when an input it tracks changes - build.zig and what it imports, the
    // command line, and the paths the configure declared it read
    // (`b.dependOnFileContents`, `b.dependOnDirectoryContents`). A configure
    // that reads anything else - a file or directory it did not declare, a
    // program's answer - has to poison the cache, and then every `zig build`
    // configures afresh: 1.1 s and 1.6 s on the pool's two hosts against
    // 0.03 s and 0.085 s for a cached one (lanes impls9 and cfg1,
    // 2026-11-17). So nothing
    // here may poison it: what the configure reads of the checkout is a
    // tracked input, and what it would ask the machine is asked at make time.
    // Nor may a cached configuration replay the environment of the build
    // that made it (checkNoEnvironmentCopies). This check holds both: for
    // each flag set, a sub-build of this root with `--cache-poison=disallowed`
    // - under which the configure panics at the first poisoning call, naming
    // it - builds check-configure-environment, which fails on any Run step
    // that carries an environment of its own. Nothing else is built.
    const configure_cache_step = b.step("check-configure-cache", "Check that no configure of this build poisons Zig's configure cache or copies the configure-time environment into a Run step: a sub-build per flag set with --cache-poison=disallowed (nothing is compiled)");
    const configure_environment_step = b.step("check-configure-environment", "Fail on any Run step this configuration gives an environment of its own (check-configure-cache builds it under each flag set)");
    // The flag sets: the gates' own, and each one under which the configure
    // used to read the checkout or ask the machine (the one-binary layout's
    // module roots, git, the system network library's features), with this build's
    // engine. (A cross target's SDK root is asked at make time as well, by
    // the platform's build side: platform_build.chooseOs.)
    const engine_flag = b.fmt("-Dengine={t}", .{engine.name});
    for ([_][]const []const u8{
        &.{engine_flag},
        &.{ engine_flag, "-Dtest-binaries=engine" },
        &.{ engine_flag, "-Dsanitize-thread" },
        &.{ engine_flag, "-Dverify-base=HEAD" },
        &.{ engine_flag, kit_build.system_library_flag },
    }) |flags| {
        const sub_build = b.addSystemCommand(&.{ b.graph.zig_exe, "build", "check-configure-environment", "--cache-poison=disallowed" });
        sub_build.setName(b.fmt("configure this build with --cache-poison=disallowed {s}", .{std.mem.join(b.allocator, " ", flags) catch @panic("OOM")}));
        sub_build.addArgs(flags);
        // The parent's local cache; the global one travels in the
        // environment (the build command takes no --global-cache-dir).
        sub_build.addArgs(&.{ "-j2", "--cache-dir" });
        sub_build.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
        sub_build.setCwd(b.path("."));
        // The sub-build decides; this step always asks it.
        sub_build.has_side_effects = true;
        configure_cache_step.dependOn(&sub_build.step);
    }
    // And a configure that found the engine's configure-time files missing
    // is made again once they appear, in the same cache, then cached (GitHub
    // #79: a fresh pool host kept the configuration that said its archive
    // was missing until the cache was wiped). The engine names the option
    // that points `resolve` elsewhere and the files it reads there; the tool
    // configures with them missing - a missing directory, and a symbolic
    // link whose target is missing - writes them, and configures twice more
    // (tools/configure_absence_check.zig).
    const configure_absence_check_module = b.createModule(.{
        .root_source_file = b.path("tools/configure_absence_check.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    if (engine.facts.configure_reads) |reads| {
        const absence = b.addRunArtifact(b.addExecutable(.{ .name = "configure_absence_check", .root_module = configure_absence_check_module }));
        absence.setName("configure again when the engine's configure-time files appear, then from the cache");
        absence.addArg(b.fmt("--zig={s}", .{b.graph.zig_exe}));
        // The parent's local cache, where the tool's scratch directory goes.
        absence.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .prefix = "--cache-dir=", .make_absolute = true });
        absence.addArg(b.fmt("--option={s}", .{reads.directory_option}));
        for (reads.files) |f| absence.addArg(b.fmt("--file={s}", .{f}));
        absence.addArg("--needle=" ++ suite_engine_line);
        absence.addArgs(&.{ "--", engine_flag, "-j2" });
        absence.setCwd(b.path("."));
        // The configures decide; this step always asks them.
        absence.has_side_effects = true;
        configure_cache_step.dependOn(&absence.step);
    }
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = configure_absence_check_module }), "tools-configure_absence_check", null).step);
    // What a configure-time read that found nothing declares (ConfigureInputs.absent,
    // the engine adapters' build files): its own tests.
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/configure_absence.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) }), "tools-configure_absence", null).step);
    // Part of the whole test run.
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) {
        test_step.dependOn(configure_cache_step);
    }

    // ========================================================================
    // LINT: global state, as a ratchet
    // ========================================================================
    // docs/instances.md: several isolated instances run in one process, each
    // with its tabs, so a container-level `var` (shared by every instance) or
    // a `threadlocal` (per thread, neither per instance nor per tab) is state
    // without an owner. tools/lint_global_state.zig counts every one in src/ -
    // Zig through std.zig.Ast, C++ by a scan of the code - per file and
    // qualified name, and fails if any rises above
    // tools/global_state_baseline.txt or a new one appears. The baseline only
    // goes down: `zig build lint-global-state -- --update` records a paid-down
    // tree and refuses to record an increase. `zig build test` depends on it.
    const lint_global_state_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_global_state.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_global_state_exe = b.addExecutable(.{
        .name = "lint_global_state",
        .root_module = lint_global_state_module,
    });

    const lint_global_state_step = b.step("lint-global-state", "Fail on new process-global or threadlocal variables in src/ (use -- --update after removing some)");
    const lint_global_state = b.addRunArtifact(lint_global_state_exe);
    // It reads src/ and the baseline, which the build graph does not track.
    lint_global_state.has_side_effects = true;
    lint_global_state.setCwd(b.path("."));
    lint_global_state.addPassthruArgs();
    lint_global_state_step.dependOn(&lint_global_state.step);

    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_global_state_check = b.addRunArtifact(lint_global_state_exe);
    lint_global_state_check.has_side_effects = true;
    lint_global_state_check.setCwd(b.path("."));
    test_step.dependOn(&lint_global_state_check.step);

    // The merge gate (tools/merge_gate.zig, lane mergegate1, 2026-11-28): main
    // runs it before every merge - `zig build merge-gate -- --lane=<l>
    // --tip=<sha>` - and it refuses a tip whose evidence directory lacks a
    // gate's own output. Its tests run with `zig build test`, and alone with
    // `zig build test-merge-gate`; `merge-gate-exe` installs only the binary.
    const merge_gate_module = b.createModule(.{
        .root_source_file = b.path("tools/merge_gate.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
        .imports = &.{.{ .name = "release_targets", .module = b.createModule(.{ .root_source_file = b.path("tools/release/targets.zig"), .target = b.graph.host, .optimize = .Debug, .imports = &.{.{ .name = "crane_channel", .module = craneChannelModule(b, b.graph.host, .Debug) }} }) }},
    });
    const merge_gate_exe = b.addExecutable(.{ .name = "merge_gate", .root_module = merge_gate_module });
    const merge_gate_run = b.addRunArtifact(merge_gate_exe);
    // It reads git and the evidence directory, which the build graph does not track.
    merge_gate_run.has_side_effects = true;
    merge_gate_run.setCwd(b.path("."));
    merge_gate_run.addPassthruArgs();
    b.step("merge-gate", "Refuse a lane tip whose evidence lacks a gate (-- --lane=<lane> --tip=<sha>; tools/merge_gate.zig)").dependOn(&merge_gate_run.step);
    b.step("merge-gate-exe", "Build only zig-out/bin/merge_gate (tools/merge_gate.zig)").dependOn(&b.addInstallArtifact(merge_gate_exe, .{}).step);
    const merge_gate_tests = b.addTest(.{ .root_module = merge_gate_module });
    const merge_gate_tests_run = addSuiteRun(b, launch, merge_gate_tests, "tools-merge_gate", null);
    test_step.dependOn(&merge_gate_tests_run.step);
    b.step("test-merge-gate", "Run tools/merge_gate.zig's own tests").dependOn(&merge_gate_tests_run.step);
    // The rows and passes a lane's cost pair needs (tools/cost_rows.zig, lane
    // costfast1): merge_gate derives them, perf_bench checks the suite against
    // the map. A suite of its own, rooted at the file, so test-verify takes it.
    const cost_rows_tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/cost_rows.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) });
    const cost_rows_tests_run = addSuiteRun(b, launch, cost_rows_tests, "tools-cost_rows", null);
    test_step.dependOn(&cost_rows_tests_run.step);
    b.step("test-cost-rows", "Run tools/cost_rows.zig's own tests").dependOn(&cost_rows_tests_run.step);
    // The WPT directories a lane's A/B must cover (tools/ab_dirs.zig, lane
    // abfast1): a suite of its own, run in the repository's root, whose
    // committed-map test reads the map and the worklist ([ruling abfast1-5]).
    const ab_dirs_tests_run = addSuiteRun(b, launch, b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/ab_dirs.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) }), "tools-ab_dirs", null);
    ab_dirs_tests_run.setCwd(b.path("."));
    ab_dirs_tests_run.addFileInput(b.path("tools/merge_gate_ab_dirs.txt"));
    ab_dirs_tests_run.addFileInput(b.path("tests/wpt_0_1_worklist.txt"));
    test_step.dependOn(&ab_dirs_tests_run.step);
    b.step("test-ab-dirs", "Run tools/ab_dirs.zig's own tests").dependOn(&ab_dirs_tests_run.step);
    // tools/stdout_stream.zig, which many tools import by path, in a suite
    // of its own: tools/ holds many suites' roots, and test-verify takes a
    // file there from the one rooted at it.
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path("tools/stdout_stream.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    }) }), "tools-stdout_stream", null).step);
    // Unicode IDNA tables are regenerated explicitly; normal tests use inline fixtures only.
    const idna_tables_module = b.createModule(.{
        .root_source_file = b.path("tools/url/generate_idna_tables.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const idna_tables_exe = b.addExecutable(.{ .name = "idna_tables", .root_module = idna_tables_module });
    const idna_tables_run = b.addRunArtifact(idna_tables_exe);
    idna_tables_run.setCwd(b.path("."));
    idna_tables_run.has_side_effects = true;
    idna_tables_run.addPassthruArgs();
    b.step("idna-tables", "Regenerate the pinned Unicode IDNA tables from local inputs").dependOn(&idna_tables_run.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = idna_tables_module }), "tools-idna_tables", null).step);

    // Explicit, hash-pinned Unicode casing generation; tests use local fixtures.
    const case_tables_module = b.createModule(.{
        .root_source_file = b.path("tools/unicode/generate_case_tables.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const case_tables_exe = b.addExecutable(.{ .name = "case_tables", .root_module = case_tables_module });
    const case_tables_run = b.addRunArtifact(case_tables_exe);
    case_tables_run.setCwd(b.path("."));
    case_tables_run.has_side_effects = true;
    case_tables_run.addPassthruArgs();
    b.step("case-tables", "Regenerate pinned Unicode full case mappings from local inputs").dependOn(&case_tables_run.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = case_tables_module }), "tools-case_tables", null).step);

    const unicode_identifier_module = b.createModule(.{
        .root_source_file = b.path("tools/unicode/generate_identifier_tables.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const unicode_identifier_tests = b.addTest(.{ .root_module = unicode_identifier_module });
    test_step.dependOn(&addSuiteRun(b, launch, unicode_identifier_tests, "tools-unicode_identifier", null).step);

    const lint_global_state_tests = b.addTest(.{ .root_module = lint_global_state_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_global_state_tests, "tools-lint_global_state", null).step);

    // ========================================================================
    // LINT: reference counting's structural rules, as a ratchet
    // ========================================================================
    // docs/refcount-design.md section 7 step 2. tools/lint_refcount.zig
    // counts, through std.zig.Ast, every write to `.parent_node` outside
    // NodeBase's one setter and every counted reference (`Ref`, `GCReachableRef`)
    // held inside a node's own state, per file, and fails if any count rises
    // above tools/refcount_baseline.txt or a new pair appears. The baseline only
    // goes down (`zig build lint-refcount -- --update`). `zig build test`
    // depends on it.
    const lint_refcount_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_refcount.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_refcount_exe = b.addExecutable(.{
        .name = "lint_refcount",
        .root_module = lint_refcount_module,
    });
    const lint_refcount_step = b.step("lint-refcount", "Fail on a new write to .parent_node outside NodeBase's setter or a counted reference in node state (use -- --update after removing some)");
    const lint_refcount = b.addRunArtifact(lint_refcount_exe);
    // It reads src/ and the baseline, which the build graph does not track.
    lint_refcount.has_side_effects = true;
    lint_refcount.setCwd(b.path("."));
    lint_refcount.addPassthruArgs();
    lint_refcount_step.dependOn(&lint_refcount.step);
    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_refcount_check = b.addRunArtifact(lint_refcount_exe);
    lint_refcount_check.has_side_effects = true;
    lint_refcount_check.setCwd(b.path("."));
    test_step.dependOn(&lint_refcount_check.step);
    const lint_refcount_tests = b.addTest(.{ .root_module = lint_refcount_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_refcount_tests, "tools-lint_refcount", null).step);

    // ========================================================================
    // LINT: long-lived hash maps that never clear their tombstones
    // ========================================================================
    // std.HashMap deletes by tombstone and never grows while puts and removes
    // balance, so a long-lived map's free slots run out and every miss walks
    // the table (src/infra/tombstones.zig; found and fixed in the instance
    // registries, the engine adapter's wrapper cache and the timer maps).
    // tools/lint_tombstones.zig flags, through std.zig.Ast, every container
    // field or container-level `var` std hash map in src/ that its file removes
    // from with no TombstoneGuard and no `// tombstones: <why>` exemption, and
    // fails if any is missing from tools/tombstones_baseline.txt. The baseline
    // only goes down (`zig build lint-tombstones -- --update`; `-- --list`
    // prints every unguarded map). `zig build test` depends on it.
    const lint_tombstones_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_tombstones.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_tombstones_exe = b.addExecutable(.{
        .name = "lint_tombstones",
        .root_module = lint_tombstones_module,
    });
    const lint_tombstones_step = b.step("lint-tombstones", "Fail on a new long-lived std hash map that is removed from with no TombstoneGuard (use -- --update after guarding some, -- --list to see them)");
    const lint_tombstones = b.addRunArtifact(lint_tombstones_exe);
    // It reads src/ and the baseline, which the build graph does not track.
    lint_tombstones.has_side_effects = true;
    lint_tombstones.setCwd(b.path("."));
    lint_tombstones.addPassthruArgs();
    lint_tombstones_step.dependOn(&lint_tombstones.step);
    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_tombstones_check = b.addRunArtifact(lint_tombstones_exe);
    lint_tombstones_check.has_side_effects = true;
    lint_tombstones_check.setCwd(b.path("."));
    test_step.dependOn(&lint_tombstones_check.step);
    const lint_tombstones_tests = b.addTest(.{ .root_module = lint_tombstones_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_tombstones_tests, "tools-lint_tombstones", null).step);

    // ========================================================================
    // LINT: edges and keeps whose failure is dropped (lane traceerr1)
    // ========================================================================
    // engine.traceChild, traceValue and keepPlatformObjectAlive drop the
    // failure of their checked operations (traceChildChecked, ...): an owner
    // that cannot know its child's edge or its keep failed. Rulings
    // traceerr1-1..3: every call left must be one where a dropped failure only
    // leaks - classified on a `// traced-edges: leak-shape: <why>` line above
    // it - and tools/lint_traced_edges.zig fails on any other, and on any
    // count above tools/traced_edges_baseline.txt. The baseline only goes down
    // (`zig build lint-traced-edges -- --update`; `-- --list` prints every
    // site); at 0 the void helpers go. `zig build test` depends on it.
    const lint_traced_edges_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_traced_edges.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_traced_edges_exe = b.addExecutable(.{
        .name = "lint_traced_edges",
        .root_module = lint_traced_edges_module,
    });
    const lint_traced_edges_step = b.step("lint-traced-edges", "Fail on a void edge or keep call (engine.traceChild, traceValue, keepPlatformObjectAlive) not classified leak-shape, or above its baseline (use -- --update after converting some, -- --list to see them)");
    const lint_traced_edges = b.addRunArtifact(lint_traced_edges_exe);
    // It reads src/ and the baseline, which the build graph does not track.
    lint_traced_edges.has_side_effects = true;
    lint_traced_edges.setCwd(b.path("."));
    lint_traced_edges.addPassthruArgs();
    lint_traced_edges_step.dependOn(&lint_traced_edges.step);
    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_traced_edges_check = b.addRunArtifact(lint_traced_edges_exe);
    lint_traced_edges_check.has_side_effects = true;
    lint_traced_edges_check.setCwd(b.path("."));
    test_step.dependOn(&lint_traced_edges_check.step);
    const lint_traced_edges_tests = b.addTest(.{ .root_module = lint_traced_edges_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_traced_edges_tests, "tools-lint_traced_edges", null).step);

    // ========================================================================
    // LINT: checks that name their own site (lane assert1, queue 273)
    // ========================================================================
    // In ReleaseSafe LLVM tail-merges a function's identical panic calls, so
    // its std.debug.assert and `unreachable` failures share one call and name
    // no site (codeberg.org/ziglang/zig/issues/37915). src/base/invariant.zig's
    // checks call one function per site. tools/lint_invariants.zig counts the
    // std.debug.assert and bare `unreachable` left in src/ per file and kind
    // against tools/invariants_baseline.txt, which only goes down (`zig build
    // lint-invariants -- --update`; `-- --list` prints every site), and
    // refuses any alias of std.debug.assert. `zig build test` depends on it.
    const lint_invariants_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_invariants.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_invariants_exe = b.addExecutable(.{
        .name = "lint_invariants",
        .root_module = lint_invariants_module,
    });
    const lint_invariants_step = b.step("lint-invariants", "Fail on a std.debug.assert or bare unreachable in src/ above its baseline, or an alias of std.debug.assert (use -- --update after converting some to src/base/invariant.zig's checks, -- --list to see them)");
    const lint_invariants = b.addRunArtifact(lint_invariants_exe);
    // It reads src/ and the baseline, which the build graph does not track.
    lint_invariants.has_side_effects = true;
    lint_invariants.setCwd(b.path("."));
    lint_invariants.addPassthruArgs();
    lint_invariants_step.dependOn(&lint_invariants.step);
    // Part of `zig build test`: the check itself (never with --update) and the
    // tool's own tests.
    const lint_invariants_check = b.addRunArtifact(lint_invariants_exe);
    lint_invariants_check.has_side_effects = true;
    lint_invariants_check.setCwd(b.path("."));
    test_step.dependOn(&lint_invariants_check.step);
    const lint_invariants_tests = b.addTest(.{ .root_module = lint_invariants_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_invariants_tests, "tools-lint_invariants", null).step);

    // ========================================================================
    // LINT: tests do not read the host's wall clock (lane count1)
    // ========================================================================
    // The user, 2026-12-14: tests check instruction counts, not time. A test
    // asserts work as retired instructions (tests/support/instruction_count),
    // order as counted events, a product deadline on a controlled clock; wall
    // time only as a give-up limit (tests/support/give_up) or a marked lower
    // bound. tools/lint_test_clocks.zig counts every other host-clock read in
    // test code against tools/test_clocks_baseline.txt, which only goes down
    // (`-- --update`; `-- --list` prints every site). `zig build test`
    // depends on it.
    const lint_test_clocks_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_test_clocks.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_test_clocks_exe = b.addExecutable(.{
        .name = "lint_test_clocks",
        .root_module = lint_test_clocks_module,
    });
    const lint_test_clocks_step = b.step("lint-test-clocks", "Fail on a read of the host's wall clock in test code above its baseline (use -- --update after converting some to instruction counts, event counts or a controlled clock, -- --list to see them)");
    const lint_test_clocks = b.addRunArtifact(lint_test_clocks_exe);
    // It reads tests/, src/ and the baseline, which the build graph does not track.
    lint_test_clocks.has_side_effects = true;
    lint_test_clocks.setCwd(b.path("."));
    lint_test_clocks.addPassthruArgs();
    lint_test_clocks_step.dependOn(&lint_test_clocks.step);
    const lint_test_clocks_check = b.addRunArtifact(lint_test_clocks_exe);
    lint_test_clocks_check.has_side_effects = true;
    lint_test_clocks_check.setCwd(b.path("."));
    test_step.dependOn(&lint_test_clocks_check.step);
    const lint_test_clocks_tests = b.addTest(.{ .root_module = lint_test_clocks_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_test_clocks_tests, "tools-lint_test_clocks", null).step);

    // ========================================================================
    // LINT: @hasDecl probes that can never see their declaration
    // ========================================================================
    // Zig 0.17's @hasDecl is false for every declaration that is not `pub`,
    // in the probe's own file too, so a generic's optional hook declared
    // without `pub` is silently compiled out (lane tpf: the devtools tasks'
    // drop; lane tpg: a state's deinit). tools/lint_hasdecl.zig resolves each
    // @hasDecl / std.meta.hasFn / hasMethod probe's container - through
    // scopes, @import, aliases, field chains and a generic's call sites - and
    // fails, with no baseline, on a probed name declared only without `pub`;
    // a probe it cannot resolve needs a `// hasdecl: <why>` line, and the
    // unannotated ones are a ratchet in tools/hasdecl_baseline.txt (only goes
    // down: `zig build lint-hasdecl -- --update`; `-- --list` shows each).
    // `zig build test` depends on it.
    const lint_hasdecl_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_hasdecl.zig"),
        // Build-time tool: runs on the host, as codegen does. Optimized with
        // its safety checks: it tokenizes every scanned file - 77 MB, the
        // generated layer included - in every `zig build test`.
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    const lint_hasdecl_exe = b.addExecutable(.{
        .name = "lint_hasdecl",
        .root_module = lint_hasdecl_module,
    });
    const lint_hasdecl_step = b.step("lint-hasdecl", "Fail on an @hasDecl probe whose container declares the name only without pub (use -- --update after annotating unresolved probes, -- --list to see them)");
    const lint_hasdecl = b.addRunArtifact(lint_hasdecl_exe);
    // It reads src/, tools/, tests/, build.zig and the baseline, which the
    // build graph does not track.
    lint_hasdecl.has_side_effects = true;
    lint_hasdecl.setCwd(b.path("."));
    lint_hasdecl.addPassthruArgs();
    lint_hasdecl_step.dependOn(&lint_hasdecl.step);
    const lint_hasdecl_check = b.addRunArtifact(lint_hasdecl_exe);
    lint_hasdecl_check.has_side_effects = true;
    lint_hasdecl_check.setCwd(b.path("."));
    test_step.dependOn(&lint_hasdecl_check.step);
    const lint_hasdecl_tests = b.addTest(.{ .root_module = lint_hasdecl_module });
    test_step.dependOn(&addSuiteRun(b, launch, lint_hasdecl_tests, "tools-lint_hasdecl", null).step);

    // ========================================================================
    // LINT: the CSS module's two import boundaries
    // ========================================================================
    // Two cold Typed OM entries stay off CSS's parsing and computation paths
    // (Q61: the native animation-list concatenation; Q59: the canonical-text
    // inspection). Each was a `comptime {}` block that @embedFile'd and
    // searched the files it guards - 20 s of single-threaded Sema in every
    // test binary that reached src/css (lane onebin2's time report).
    // tools/lint_css_boundaries.zig checks the same files for the same
    // patterns with the same messages, once per `zig build test` (lane
    // compiletime1). Not a ratchet: any breach fails.
    const lint_css_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_css_boundaries.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_css_exe = b.addExecutable(.{
        .name = "lint_css_boundaries",
        .root_module = lint_css_module,
    });
    const lint_css_step = b.step("lint-css", "Fail when a CSS parsing/computation file reaches a cold Typed OM entry (Q59, Q61)");
    const lint_css = b.addRunArtifact(lint_css_exe);
    // It reads src/css, which the build graph does not track.
    lint_css.has_side_effects = true;
    lint_css.setCwd(b.path("."));
    lint_css_step.dependOn(&lint_css.step);
    test_step.dependOn(&lint_css.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_css_module }), "tools-lint_css", null).step);

    // ========================================================================
    // LINT: std.heap.page_allocator stays out of src/
    // ========================================================================
    // Zig's page allocator maps whole pages for every allocation: a small
    // record on it costs a page and a mapping (lane alloc1's
    // inventory; lane leak3 moved every run-time use to its owner's
    // allocator). tools/lint_page_allocator.zig fails on any use in src/
    // without a `// page-allocator: <why>` line directly above it; the
    // build-time WebIDL generator (src/webidl/codegen/) is not scanned. Not a
    // ratchet: any unmarked use fails.
    const lint_page_allocator_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_page_allocator.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_page_allocator_exe = b.addExecutable(.{
        .name = "lint_page_allocator",
        .root_module = lint_page_allocator_module,
    });
    const lint_page_allocator_step = b.step("lint-page-allocator", "Fail on a use of std.heap.page_allocator in src/ with no reviewed `// page-allocator: <why>` line above it");
    const lint_page_allocator = b.addRunArtifact(lint_page_allocator_exe);
    // It reads src/, which the build graph does not track.
    lint_page_allocator.has_side_effects = true;
    lint_page_allocator.setCwd(b.path("."));
    lint_page_allocator_step.dependOn(&lint_page_allocator.step);
    test_step.dependOn(&lint_page_allocator.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_page_allocator_module }), "tools-lint_page_allocator", null).step);

    // ========================================================================
    // LINT: Crane's public names say crane, never whatwg (GitHub #519)
    // ========================================================================
    // The project's first name stayed on its public surface after it became
    // Crane - headers, libraries, exported symbols, the bindings, a build
    // module - until GitHub #519 renamed or retired each.
    // tools/lint_product_names.zig fails on any such name coming back: a path
    // under include/, bindings/, examples/ or tests/c_abi/, a name in code
    // there, an exported Zig symbol, a build product or module name. The
    // standards body's addresses (whatwg.org) and the zig-whatwg organization
    // are not product names. Not a ratchet: any name fails.
    const lint_product_names_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_product_names.zig"),
        // Build-time tool: runs on the host, as codegen does. Optimized with
        // its safety checks: it reads every file of src/ in every
        // `zig build test` (only a file that holds the name is tokenized).
        .target = b.graph.host,
        .optimize = .ReleaseSafe,
    });
    const lint_product_names_exe = b.addExecutable(.{
        .name = "lint_product_names",
        .root_module = lint_product_names_module,
    });
    const lint_product_names_step = b.step("lint-product-names", "Fail on a public name that says whatwg - a header, library, exported symbol, binding module or package, build module (-- --list prints every site)");
    const lint_product_names = b.addRunArtifact(lint_product_names_exe);
    // It reads include/, bindings/, examples/, tests/c_abi/, src/ and
    // build.zig, which the build graph does not track.
    lint_product_names.has_side_effects = true;
    lint_product_names.setCwd(b.path("."));
    lint_product_names.addPassthruArgs();
    lint_product_names_step.dependOn(&lint_product_names.step);
    const lint_product_names_check = b.addRunArtifact(lint_product_names_exe);
    lint_product_names_check.has_side_effects = true;
    lint_product_names_check.setCwd(b.path("."));
    test_step.dependOn(&lint_product_names_check.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_product_names_module }), "tools-lint_product_names", null).step);

    // ========================================================================
    // LINT: a callback is invoked through its generated invoker
    // ========================================================================
    // WebIDL "invoke a callback function" converts each argument in F's
    // realm and the result to the return type, and codegen writes that
    // conversion from the IDL (callbacks.call.<Type>.invoke,
    // interfaces.<Interface>.invoke_<op>). tools/lint_callback_invocations.zig
    // fails on any call of the engine's callback invocation operations in
    // src/ outside the protocol, the adapters and the generated layer, but
    // for the one site it allows by name (lane bindfix2). Not a ratchet: any
    // other use fails.
    const lint_callbacks_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_callback_invocations.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_callbacks_exe = b.addExecutable(.{
        .name = "lint_callback_invocations",
        .root_module = lint_callbacks_module,
    });
    const lint_callbacks_step = b.step("lint-callbacks", "Fail on a callback invoked by hand (an engine callback invocation operation) in src/ outside the protocol, the adapters and the generated invokers");
    const lint_callbacks = b.addRunArtifact(lint_callbacks_exe);
    // It reads src/, which the build graph does not track.
    lint_callbacks.has_side_effects = true;
    lint_callbacks.setCwd(b.path("."));
    lint_callbacks_step.dependOn(&lint_callbacks.step);
    test_step.dependOn(&lint_callbacks.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_callbacks_module }), "tools-lint_callback_invocations", null).step);

    // ========================================================================
    // LINT: Crane's version is written once, in build.zig.zon
    // ========================================================================
    // The user, 2026-12-15 3:37 AM ET: "there should be one version string in
    // build.zig.zon and it should be used everywhere that needs a version
    // number." tools/lint_version_literals.zig fails on build.zig.zon's
    // version - its core and Crane's "Crane/<major>.<minor>" token - written
    // anywhere in build.zig, the installer, src/, tools/, tests/ (not
    // upstream WPT) or include/, but for a line tools/
    // version_literals_allowlist.txt lists as another program's version. Not a
    // ratchet: any other literal fails.
    const lint_version_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_version_literals.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_version_exe = b.addExecutable(.{
        .name = "lint_version_literals",
        .root_module = lint_version_module,
    });
    const lint_version_step = b.step("lint-version-literals", "Fail when Crane's version (build.zig.zon's .version) is written as a literal anywhere else in build.zig, install, src/, tools/, tests/ or include/");
    const lint_version = b.addRunArtifact(lint_version_exe);
    // It reads the tree, which the build graph does not track.
    lint_version.has_side_effects = true;
    lint_version.setCwd(b.path("."));
    lint_version.addArg("--version=" ++ package_version);
    lint_version_step.dependOn(&lint_version.step);
    test_step.dependOn(&lint_version.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_version_module }), "tools-lint_version_literals", null).step);

    // ========================================================================
    // LINT: every held computed style is released where it was taken
    // ========================================================================
    // dom.style.computedStyle answers a HELD style (a reference on a
    // refcounted ComputedStyle, lane cs1): a hold never released is a leak,
    // and one kept past the native call that took it crosses into script.
    // tools/lint_held_style.zig fails on a discarded or unbound hold, and on
    // a binding or `if` capture whose release is not the next statement,
    // in src/ and tests/, unless a `// held-style: <why>` line is directly
    // above it. Not a ratchet: any unmarked site fails.
    const lint_held_style_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_held_style.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_held_style_exe = b.addExecutable(.{
        .name = "lint_held_style",
        .root_module = lint_held_style_module,
    });
    const lint_held_style_step = b.step("lint-held-style", "Fail on a held computed style (dom.style.HeldStyle) in src/ or tests/ that is not released where it was taken, with no reviewed `// held-style: <why>` line above it");
    const lint_held_style = b.addRunArtifact(lint_held_style_exe);
    // It reads src/ and tests/, which the build graph does not track.
    lint_held_style.has_side_effects = true;
    lint_held_style.setCwd(b.path("."));
    lint_held_style_step.dependOn(&lint_held_style.step);
    test_step.dependOn(&lint_held_style.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_held_style_module }), "tools-lint_held_style", null).step);

    // ========================================================================
    // LINT: a construction that fails frees its object whole
    // ========================================================================
    // WebIDL 3.7.1 makes the object, then runs the constructor steps with it
    // as `this`; the generated call_constructor does that for an impl whose
    // steps take the object, and frees it whole when a step fails (lane
    // ctor1). tools/lint_constructors.zig flags, through std.zig.Ast, an impl
    // constructor that still makes its own object (the factory form), one
    // that releases the receiver the generated constructor frees, and a bare
    // destructor (a destructor, not a free) in any constructor, against
    // tools/constructors_baseline.txt, which only goes down (`-- --update`
    // after converting some; `-- --list` prints every one).
    const lint_constructors_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_constructors.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_constructors_exe = b.addExecutable(.{
        .name = "lint_constructors",
        .root_module = lint_constructors_module,
    });
    const lint_constructors_step = b.step("lint-constructors", "Fail on a WebIDL impl constructor that makes its own object (the factory form) or runs a bare destructor, beyond tools/constructors_baseline.txt, or that releases the receiver the generated constructor frees");
    const lint_constructors = b.addRunArtifact(lint_constructors_exe);
    // It reads src/webidl/impls/, which the build graph does not track.
    lint_constructors.has_side_effects = true;
    lint_constructors.setCwd(b.path("."));
    lint_constructors.addPassthruArgs();
    lint_constructors_step.dependOn(&lint_constructors.step);
    // Part of `zig build test`: the check itself (never with --update) and
    // the tool's own tests.
    const lint_constructors_check = b.addRunArtifact(lint_constructors_exe);
    lint_constructors_check.has_side_effects = true;
    lint_constructors_check.setCwd(b.path("."));
    test_step.dependOn(&lint_constructors_check.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_constructors_module }), "tools-lint_constructors", null).step);

    // ========================================================================
    // LINT: arrays over 64 KiB on a function's stack
    // ========================================================================
    // An optimized build inlines a callee into its caller, whose prologue
    // then reserves the callee's locals on every call: tools/repl.zig's
    // serveMcp kept 1 MiB of stdio buffers on the stack, inlined into main,
    // and every script of the release console threw "Maximum call stack
    // size exceeded" (the engine takes its stack limit from the thread's stack
    // start; lane rc8, 2026-11-24). tools/lint_stack_arrays.zig flags,
    // through std.zig.Ast, every `var` array over 64 KiB in a function or
    // test body in src/ and tools/ that tools/stack_arrays_baseline.txt does
    // not record; the baseline only goes down (`-- --update` after removing
    // some; `-- --list` prints every one). `zig build test` depends on it.
    const lint_stack_arrays_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_stack_arrays.zig"),
        // Build-time tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_stack_arrays_exe = b.addExecutable(.{
        .name = "lint_stack_arrays",
        .root_module = lint_stack_arrays_module,
    });
    const lint_stack_arrays_step = b.step("lint-stack-arrays", "Fail on a new array over 64 KiB on a function's stack in src/ or tools/ (use -- --update after removing some, -- --list to see them)");
    const lint_stack_arrays = b.addRunArtifact(lint_stack_arrays_exe);
    // It reads src/, tools/ and the baseline, which the build graph does not
    // track.
    lint_stack_arrays.has_side_effects = true;
    lint_stack_arrays.setCwd(b.path("."));
    lint_stack_arrays.addPassthruArgs();
    lint_stack_arrays_step.dependOn(&lint_stack_arrays.step);
    // Part of `zig build test`: the check itself (never with --update) and
    // the tool's own tests.
    const lint_stack_arrays_check = b.addRunArtifact(lint_stack_arrays_exe);
    lint_stack_arrays_check.has_side_effects = true;
    lint_stack_arrays_check.setCwd(b.path("."));
    test_step.dependOn(&lint_stack_arrays_check.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_stack_arrays_module }), "tools-lint_stack_arrays", null).step);

    // ========================================================================
    // LINT: direct std.heap allocators outside src/platform/
    // ========================================================================
    // Every allocation a page can cause belongs in its Browser's hardened
    // heap (allocator-hardening batch C, item 4). tools/lint_direct_allocator.zig
    // flags std.heap.{c_allocator,smp_allocator,page_allocator,PageAllocator}
    // in src/ outside src/platform/ without a reviewed `// direct-allocator:`
    // (or `// page-allocator:`) marker directly above, as a ratchet against
    // tools/direct_allocator_baseline.txt. `zig build test` depends on it.
    const lint_direct_allocator_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_direct_allocator.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_direct_allocator_exe = b.addExecutable(.{
        .name = "lint_direct_allocator",
        .root_module = lint_direct_allocator_module,
    });
    const lint_direct_allocator_step = b.step("lint-direct-allocator", "Fail on unmarked direct std.heap allocator uses in src/ outside src/platform/ beyond tools/direct_allocator_baseline.txt");
    const lint_direct_allocator = b.addRunArtifact(lint_direct_allocator_exe);
    lint_direct_allocator.has_side_effects = true;
    lint_direct_allocator.setCwd(b.path("."));
    lint_direct_allocator.addPassthruArgs();
    lint_direct_allocator_step.dependOn(&lint_direct_allocator.step);
    const lint_direct_allocator_check = b.addRunArtifact(lint_direct_allocator_exe);
    lint_direct_allocator_check.has_side_effects = true;
    lint_direct_allocator_check.setCwd(b.path("."));
    test_step.dependOn(&lint_direct_allocator_check.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_direct_allocator_module }), "tools-lint_direct_allocator", null).step);

    // ========================================================================
    // LINT: pointer-bearing fields declared align(1), align(2), or align(4)
    // ========================================================================
    // The general heap routes blocks by alignment: < @alignOf(usize) goes to
    // .bytes, >= @alignOf(usize) goes to .objects (src/runtime/heap/general.zig,
    // allocator-hardening batch C, item 4). A pointer-bearing field declared
    // align(1), align(2), or align(4) lowers its struct's alignment below
    // pointer alignment and breaks partition separation. `zig build test`
    // depends on it.
    const lint_pointer_align_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_pointer_align.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_pointer_align_exe = b.addExecutable(.{
        .name = "lint_pointer_align",
        .root_module = lint_pointer_align_module,
    });
    const lint_pointer_align_step = b.step("lint-pointer-align", "Fail on a pointer-bearing container field declared align(1), align(2), or align(4) in src/");
    const lint_pointer_align = b.addRunArtifact(lint_pointer_align_exe);
    lint_pointer_align.has_side_effects = true;
    lint_pointer_align.setCwd(b.path("."));
    lint_pointer_align_step.dependOn(&lint_pointer_align.step);
    test_step.dependOn(&lint_pointer_align.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_pointer_align_module }), "tools-lint_pointer_align", null).step);

    // ========================================================================
    // LINT: runtime file reads in tests/ declared in addSuiteRuntimeInputs
    // ========================================================================
    const lint_test_inputs_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_test_inputs.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_test_inputs_exe = b.addExecutable(.{
        .name = "lint_test_inputs",
        .root_module = lint_test_inputs_module,
    });
    const lint_test_inputs_step = b.step("lint-test-inputs", "Fail on readFileAlloc of a repo file in tests/ not declared in addSuiteRuntimeInputs");
    const lint_test_inputs = b.addRunArtifact(lint_test_inputs_exe);
    lint_test_inputs.has_side_effects = true;
    lint_test_inputs.setCwd(b.path("."));
    lint_test_inputs_step.dependOn(&lint_test_inputs.step);
    test_step.dependOn(&lint_test_inputs.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_test_inputs_module }), "tools-lint_test_inputs", null).step);

    // lint-objects-bytes (allocator-hardening design §3.1): raw byte/scalar
    // slices allocated with explicit pointer alignment would route page-controlled
    // bytes into `.objects`. `zig build test` depends on it.
    const lint_objects_bytes_module = b.createModule(.{
        .root_source_file = b.path("tools/lint_objects_bytes.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const lint_objects_bytes_exe = b.addExecutable(.{
        .name = "lint_objects_bytes",
        .root_module = lint_objects_bytes_module,
    });
    const lint_objects_bytes_step = b.step("lint-objects-bytes", "Fail on raw byte slices allocated with explicit pointer alignment into .objects in src/");
    const lint_objects_bytes = b.addRunArtifact(lint_objects_bytes_exe);
    lint_objects_bytes.has_side_effects = true;
    lint_objects_bytes.setCwd(b.path("."));
    lint_objects_bytes_step.dependOn(&lint_objects_bytes.step);
    test_step.dependOn(&lint_objects_bytes.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = lint_objects_bytes_module }), "tools-lint_objects_bytes", null).step);
    // The generated tables' tools (`addGeneratedTables`): their own tests.
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = module_config.tables.reverse_index_tool }), "tools-reverse_index_table", null).step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = module_config.tables.psl_tool }), "tools-psl_table", null).step);

    // ========================================================================
    // The code-size report
    // ========================================================================
    // tools/code_size_report.zig groups a binary's functions by generic
    // family - every instance of one generic function, as an interface
    // template's `constructorCallback` for each X, is one family - from its
    // symbol table, with count and bytes per family: what
    // LLVM emitted, so what LLVM Emit Object spent its time on (lane
    // compiletime1; Rust's cargo-llvm-lines). `zig build code-size --
    // <binary> [--top=N] [--base=<binary>] [--tsv]`.
    const code_size_module = b.createModule(.{
        .root_source_file = b.path("tools/code_size_report.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const code_size_run = b.addRunArtifact(b.addExecutable(.{ .name = "code_size_report", .root_module = code_size_module }));
    code_size_run.has_side_effects = true;
    code_size_run.setCwd(b.path("."));
    code_size_run.addPassthruArgs();
    b.step("code-size", "Group a binary's functions by generic family, with count and bytes (-- <binary> [--top=N] [--base=<binary>] [--tsv])").dependOn(&code_size_run.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = code_size_module }), "tools-code_size_report", null).step);

    // ========================================================================
    // Where two executables differ, section by section
    // ========================================================================
    // tools/section_diff.zig compares two Mach-O or ELF files region by
    // region and says whether they are the same program, leaving out what
    // names one link rather than the program (a UUID, a signature, a build
    // id, the debug information): the cold check of the build migration's
    // proof standard (tmp/plans/build-protocol-design.md 5.1a), where two
    // cold builds of one tree differ by hash. `zig build section-diff --
    // <a> <b>`; exit status 0 same, 1 differs, 2 not comparable.
    const section_diff_module = b.createModule(.{
        .root_source_file = b.path("tools/section_diff.zig"),
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const section_diff_run = b.addRunArtifact(b.addExecutable(.{ .name = "section_diff", .root_module = section_diff_module }));
    section_diff_run.has_side_effects = true;
    section_diff_run.setCwd(b.path("."));
    section_diff_run.addPassthruArgs();
    b.step("section-diff", "Compare two executables region by region: the same program, or where they differ (-- <a> <b>)").dependOn(&section_diff_run.step);
    test_step.dependOn(&addSuiteRun(b, launch, b.addTest(.{ .root_module = section_diff_module }), "tools-section_diff", null).step);

    // ========================================================================
    // WPT: the wpt.fyi upload package
    // ========================================================================
    // tools/wpt_upload_package.zig turns a supervised sweep's reports, result
    // streams and journals into gzipped wptreport chunks for wpt.fyi, and
    // `check` dry-runs wpt.fyi's shape checks over a package. It uploads
    // nothing. `zig build test` runs its tests.
    const wpt_upload_package_module = b.createModule(.{
        .root_source_file = b.path("tools/wpt_upload_package.zig"),
        // A tool: runs on the host, as codegen does.
        .target = b.graph.host,
        .optimize = .Debug,
    });
    const wpt_upload_package_exe = b.addExecutable(.{
        .name = "wpt_upload_package",
        .root_module = wpt_upload_package_module,
    });
    const wpt_upload_package_step = b.step("wpt-upload-package", "Package a WPT sweep for wpt.fyi (-- build --input=... --manifest=... --out=...), or check a package (-- check <chunk.json.gz>...)");
    const wpt_upload_package_run = b.addRunArtifact(wpt_upload_package_exe);
    wpt_upload_package_run.has_side_effects = true;
    wpt_upload_package_run.setCwd(b.path("."));
    wpt_upload_package_run.addPassthruArgs();
    wpt_upload_package_step.dependOn(&wpt_upload_package_run.step);
    const wpt_upload_package_tests = b.addTest(.{ .root_module = wpt_upload_package_module });
    test_step.dependOn(&addSuiteRun(b, launch, wpt_upload_package_tests, "tools-wpt_upload_package", null).step);

    // ========================================================================
    // CLDR DATA PIPELINE TOOLS
    // ========================================================================

    // CLDR Downloader - fetches CLDR JSON from Unicode
    const cldr_download_exe = b.addExecutable(.{
        .name = "cldr-download",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/cldr/download.zig"),
            // Build-time tool: must run on the HOST. Using `target` cross-compiled it,
            // so a cross-target build tried to build the code generator for
            // the target and then run it here.
            .target = b.graph.host,
            .optimize = optimize,
        }),
    });
    b.installArtifact(cldr_download_exe);

    const run_cldr_download = b.addRunArtifact(cldr_download_exe);
    run_cldr_download.addPassthruArgs();

    const cldr_download_step = b.step("cldr-download", "Download CLDR JSON data from Unicode");
    cldr_download_step.dependOn(&run_cldr_download.step);

    // CLDR Extractor - extracts locale data to Zig source
    const cldr_extract_exe = b.addExecutable(.{
        .name = "cldr-extract",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/cldr/extract.zig"),
            // Build-time tool: must run on the HOST. Using `target` cross-compiled it,
            // so a cross-target build tried to build the code generator for
            // the target and then run it here.
            .target = b.graph.host,
            .optimize = optimize,
        }),
    });
    b.installArtifact(cldr_extract_exe);

    const run_cldr_extract = b.addRunArtifact(cldr_extract_exe);
    run_cldr_extract.addPassthruArgs();

    const cldr_extract_step = b.step("cldr-extract", "Extract CLDR data to Zig source");
    cldr_extract_step.dependOn(&run_cldr_extract.step);

    // CLDR Encoder - encodes to binary format for Tier 2 locales
    const cldr_encode_exe = b.addExecutable(.{
        .name = "cldr-encode",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/cldr/encode.zig"),
            // Build-time tool: must run on the HOST. Using `target` cross-compiled it,
            // so a cross-target build tried to build the code generator for
            // the target and then run it here.
            .target = b.graph.host,
            .optimize = optimize,
        }),
    });
    b.installArtifact(cldr_encode_exe);

    const run_cldr_encode = b.addRunArtifact(cldr_encode_exe);
    run_cldr_encode.addPassthruArgs();

    const cldr_encode_step = b.step("cldr-encode", "Encode CLDR data to binary format");
    cldr_encode_step.dependOn(&run_cldr_encode.step);

    // ========================================================================
    // INTL BENCHMARKING TOOL
    // ========================================================================

    // Intl Benchmark - performance benchmarks for pure Zig internationalization library
    const intl_bench_exe = b.addExecutable(.{
        .name = "intl-bench",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tools/intl_bench.zig"),
            .target = target,
            .optimize = .ReleaseFast, // Always optimize for benchmarks
        }),
    });
    intl_bench_exe.root_module.addImport("intl", intl_mod);
    b.installArtifact(intl_bench_exe);

    const run_intl_bench = b.addRunArtifact(intl_bench_exe);

    const intl_bench_step = b.step("intl-bench", "Run Intl performance benchmarks");
    intl_bench_step.dependOn(&run_intl_bench.step);

    // ========================================================================
    // SETUP: Download external data files
    // ========================================================================
    // Downloads all required data files that are not committed to the repository.
    // This includes:
    // - CLDR v46.0.0 JSON data (~745MB) for internationalization
    // - Unicode data files (UnicodeData.txt, IdnaMappingTable.txt, etc.)
    // - Public Suffix List (PSL) for domain parsing
    // - IDNA test data for URL conformance tests
    // - Encoding index files for legacy encoding support
    //
    // Run: zig build setup

    const setup_step = b.step("setup", "Download external data files (CLDR, Unicode, PSL, etc.)");

    const setup_data = b.addSystemCommand(&.{
        "bash", "-c",
        \\set -e
        \\
        \\DATA_DIR="data"
        \\mkdir -p "$DATA_DIR"
        \\
        \\echo "==> Setting up external data files..."
        \\echo ""
        \\
        \\# ========================================
        \\# CLDR v46.0.0 JSON data (~745MB)
        \\# ========================================
        \\CLDR_VERSION="46.0.0"
        \\CLDR_DIR="$DATA_DIR/cldr"
        \\
        \\if [ ! -d "$CLDR_DIR/cldr-core" ]; then
        \\    echo "==> Downloading CLDR v$CLDR_VERSION JSON data..."
        \\    mkdir -p "$CLDR_DIR"
        \\    cd "$CLDR_DIR"
        \\    
        \\    # Download the full CLDR JSON release (single zip file)
        \\    echo "    Downloading cldr-$CLDR_VERSION-json-full.zip..."
        \\    curl -sL "https://github.com/unicode-org/cldr-json/releases/download/$CLDR_VERSION/cldr-$CLDR_VERSION-json-full.zip" -o "cldr-full.zip"
        \\    unzip -q "cldr-full.zip"
        \\    rm "cldr-full.zip"
        \\    
        \\    cd - > /dev/null
        \\    echo "    CLDR data downloaded successfully"
        \\else
        \\    echo "==> CLDR data already present"
        \\fi
        \\
        \\# ========================================
        \\# Unicode data files (~4MB)
        \\# ========================================
        \\UNICODE_DIR="$DATA_DIR/unicode"
        \\UNICODE_VERSION="16.0.0"
        \\
        \\if [ ! -f "$UNICODE_DIR/UnicodeData.txt" ]; then
        \\    echo "==> Downloading Unicode $UNICODE_VERSION data files..."
        \\    mkdir -p "$UNICODE_DIR"
        \\    
        \\    # Core Unicode files
        \\    curl -sL "https://www.unicode.org/Public/$UNICODE_VERSION/ucd/UnicodeData.txt" -o "$UNICODE_DIR/UnicodeData.txt"
        \\    curl -sL "https://www.unicode.org/Public/idna/$UNICODE_VERSION/IdnaMappingTable.txt" -o "$UNICODE_DIR/IdnaMappingTable.txt"
        \\    curl -sL "https://www.unicode.org/Public/$UNICODE_VERSION/ucd/extracted/DerivedBidiClass.txt" -o "$UNICODE_DIR/DerivedBidiClass.txt"
        \\    curl -sL "https://www.unicode.org/Public/$UNICODE_VERSION/ucd/DerivedCoreProperties.txt" -o "$UNICODE_DIR/DerivedCoreProperties.txt"
        \\    curl -sL "https://www.unicode.org/Public/$UNICODE_VERSION/ucd/DerivedNormalizationProps.txt" -o "$UNICODE_DIR/DerivedNormalizationProps.txt"
        \\    
        \\    echo "    Unicode data downloaded successfully"
        \\else
        \\    echo "==> Unicode data already present"
        \\fi
        \\
        \\# ========================================
        \\# Public Suffix List (~320KB)
        \\# ========================================
        \\PSL_DIR="$DATA_DIR/psl"
        \\
        \\if [ ! -f "$PSL_DIR/public_suffix_list.dat" ]; then
        \\    echo "==> Downloading Public Suffix List..."
        \\    mkdir -p "$PSL_DIR"
        \\    
        \\    curl -sL "https://publicsuffix.org/list/public_suffix_list.dat" -o "$PSL_DIR/public_suffix_list.dat"
        \\    
        \\    echo "    PSL downloaded successfully"
        \\else
        \\    echo "==> PSL already present"
        \\fi
        \\
        \\# ========================================
        \\# IDNA Test Data (~760KB)
        \\# ========================================
        \\IDNA_DIR="$DATA_DIR/idna"
        \\
        \\if [ ! -f "$IDNA_DIR/IdnaTestV2.txt" ]; then
        \\    echo "==> Downloading IDNA test data..."
        \\    mkdir -p "$IDNA_DIR"
        \\    
        \\    curl -sL "https://www.unicode.org/Public/idna/$UNICODE_VERSION/IdnaTestV2.txt" -o "$IDNA_DIR/IdnaTestV2.txt"
        \\    
        \\    echo "    IDNA test data downloaded successfully"
        \\else
        \\    echo "==> IDNA test data already present"
        \\fi
        \\
        \\# ========================================
        \\# Encoding index files
        \\# ========================================
        \\ENCODING_DIR="$DATA_DIR/encoding/indexes"
        \\
        \\if [ ! -f "$ENCODING_DIR/index-ibm866.txt" ]; then
        \\    echo "==> Downloading Encoding index files..."
        \\    mkdir -p "$ENCODING_DIR"
        \\    
        \\    # Legacy encoding indexes from encoding.spec.whatwg.org
        \\    ENCODINGS=(
        \\        "ibm866"
        \\        "iso-8859-2"
        \\        "iso-8859-3"
        \\        "iso-8859-4"
        \\        "iso-8859-5"
        \\        "iso-8859-6"
        \\        "iso-8859-7"
        \\        "iso-8859-8"
        \\        "iso-8859-10"
        \\        "iso-8859-13"
        \\        "iso-8859-14"
        \\        "iso-8859-15"
        \\        "iso-8859-16"
        \\        "koi8-r"
        \\        "koi8-u"
        \\        "macintosh"
        \\        "windows-874"
        \\        "windows-1250"
        \\        "windows-1251"
        \\        "windows-1252"
        \\        "windows-1253"
        \\        "windows-1254"
        \\        "windows-1255"
        \\        "windows-1256"
        \\        "windows-1257"
        \\        "windows-1258"
        \\        "x-mac-cyrillic"
        \\        "gb18030"
        \\        "big5"
        \\        "euc-jp"
        \\        "iso-2022-jp"
        \\        "shift_jis"
        \\        "euc-kr"
        \\    )
        \\    
        \\    for enc in "${ENCODINGS[@]}"; do
        \\        echo "    Downloading index-$enc.txt..."
        \\        curl -sL "https://encoding.spec.whatwg.org/index-$enc.txt" -o "$ENCODING_DIR/index-$enc.txt" || echo "      (not found, skipping)"
        \\    done
        \\    
        \\    echo "    Encoding indexes downloaded successfully"
        \\else
        \\    echo "==> Encoding indexes already present"
        \\fi
        \\
        \\# ========================================
        \\# W3C WebRef data (algorithms only: specs/idl is a committed, pinned
        \\# snapshot - see specs/idl/WEBREF.md - and setup never overwrites it)
        \\# ========================================
        \\SPECS_DIR="specs"
        \\
        \\if [ ! -d "$SPECS_DIR/algorithms" ]; then
        \\    echo "==> Downloading W3C WebRef data..."
        \\    
        \\    # Download tarball (no auth required for public repos)
        \\    WEBREF_TMP=$(mktemp -d)
        \\    curl -sL "https://github.com/w3c/webref/archive/refs/heads/main.tar.gz" | tar -xz -C "$WEBREF_TMP"
        \\    
        \\    # Copy to specs directory (tarball extracts to webref-main/)
        \\    mkdir -p "$SPECS_DIR"
        \\    rm -rf "$SPECS_DIR/algorithms"
        \\    cp -r "$WEBREF_TMP/webref-main/ed/algorithms" "$SPECS_DIR/algorithms"
        \\    rm -rf "$WEBREF_TMP"
        \\    
        \\    echo "    WebRef data downloaded successfully"
        \\else
        \\    echo "==> WebRef data already present"
        \\fi
        \\
        \\# ========================================
        \\# WHATWG Specifications (converted to markdown)
        \\# ========================================
        \\WHATWG_DIR="$SPECS_DIR/whatwg"
        \\
        \\# Check if pandoc is available
        \\if ! command -v pandoc &> /dev/null; then
        \\    echo "==> WARNING: pandoc not found, skipping WHATWG spec downloads"
        \\    echo "    Install pandoc to download specs: brew install pandoc"
        \\else
        \\    if [ ! -f "$WHATWG_DIR/url.md" ]; then
        \\        echo "==> Downloading WHATWG specifications..."
        \\        mkdir -p "$WHATWG_DIR"
        \\        
        \\        # List of WHATWG specs to download
        \\        WHATWG_SPECS=(
        \\            "compat"
        \\            "compression"
        \\            "console"
        \\            "dom"
        \\            "encoding"
        \\            "fetch"
        \\            "fullscreen"
        \\            "infra"
        \\            "mimesniff"
        \\            "notifications"
        \\            "quirks"
        \\            "storage"
        \\            "streams"
        \\            "url"
        \\            "urlpattern"
        \\            "webidl"
        \\            "websockets"
        \\            "xhr"
        \\        )
        \\        
        \\        for spec in "${WHATWG_SPECS[@]}"; do
        \\            echo "    Downloading $spec spec..."
        \\            ./specs/get "https://$spec.spec.whatwg.org/" "$WHATWG_DIR/" 2>/dev/null || echo "      (failed, skipping)"
        \\        done
        \\        
        \\        # Special case: cookiestore uses a different URL pattern
        \\        echo "    Downloading cookiestore spec..."
        \\        ./specs/get "https://wicg.github.io/cookie-store/" "$WHATWG_DIR/" 2>/dev/null || echo "      (failed, skipping)"
        \\        
        \\        echo "    WHATWG specs downloaded successfully"
        \\    else
        \\        echo "==> WHATWG specs already present"
        \\    fi
        \\    
        \\    # ========================================
        \\    # HTML Multipage spec (each section separate)
        \\    # ========================================
        \\    HTML_DIR="$WHATWG_DIR/html"
        \\    
        \\    # Skip if html directory has multiple markdown files (not just html.md)
        \\    HTML_FILE_COUNT=$(find "$HTML_DIR" -name "*.md" 2>/dev/null | wc -l | tr -d ' ')
        \\    if [ "$HTML_FILE_COUNT" -lt 2 ]; then
        \\        echo "==> Downloading HTML multipage specification..."
        \\        mkdir -p "$HTML_DIR"
        \\        
        \\        HTML_SECTIONS=(
        \\            "introduction"
        \\            "infrastructure"
        \\            "dom"
        \\            "semantics"
        \\            "common-microsyntaxes"
        \\            "urls-and-fetching"
        \\            "common-dom-interfaces"
        \\            "structured-data"
        \\            "sections"
        \\            "grouping-content"
        \\            "text-level-semantics"
        \\            "links"
        \\            "edits"
        \\            "embedded-content"
        \\            "images"
        \\            "iframe-embed-object"
        \\            "media"
        \\            "image-maps"
        \\            "embedded-content-other"
        \\            "tables"
        \\            "forms"
        \\            "input"
        \\            "form-elements"
        \\            "form-control-infrastructure"
        \\            "interactive-elements"
        \\            "scripting"
        \\            "canvas"
        \\            "custom-elements"
        \\            "semantics-other"
        \\            "microdata"
        \\            "interaction"
        \\            "dnd"
        \\            "popover"
        \\            "browsers"
        \\            "nav-history-apis"
        \\            "document-sequences"
        \\            "browsing-the-web"
        \\            "document-lifecycle"
        \\            "speculative-loading"
        \\            "webappapis"
        \\            "dynamic-markup-insertion"
        \\            "timers-and-user-prompts"
        \\            "system-state"
        \\            "imagebitmap-and-animations"
        \\            "comms"
        \\            "server-sent-events"
        \\            "web-messaging"
        \\            "workers"
        \\            "worklets"
        \\            "webstorage"
        \\            "syntax"
        \\            "parsing"
        \\            "named-characters"
        \\            "xhtml"
        \\            "rendering"
        \\            "obsolete"
        \\        )
        \\        
        \\        for section in "${HTML_SECTIONS[@]}"; do
        \\            echo "    Downloading html/$section..."
        \\            ./specs/get "https://html.spec.whatwg.org/multipage/$section.html" "$HTML_DIR/" 2>/dev/null || echo "      (failed, skipping)"
        \\        done
        \\        
        \\        echo "    HTML multipage spec downloaded successfully"
        \\    else
        \\        echo "==> HTML multipage spec already present"
        \\    fi
        \\fi
        \\
        \\echo ""
        \\echo "==> Setup complete!"
        \\echo ""
        \\echo "Data files are in: $DATA_DIR/"
        \\echo "  - cldr/     CLDR v$CLDR_VERSION JSON (~745MB)"
        \\echo "  - unicode/  Unicode $UNICODE_VERSION data (~4MB)"
        \\echo "  - psl/      Public Suffix List (~320KB)"
        \\echo "  - idna/     IDNA test data (~760KB)"
        \\echo "  - encoding/ Encoding indexes"
        \\echo ""
        \\echo "Spec files are in: $SPECS_DIR/"
        \\echo "  - algorithms/  W3C WebRef algorithm definitions"
        \\echo "  - idl/         W3C WebRef IDL definitions"
        \\echo "  - whatwg/      WHATWG specs (markdown)"
        \\echo "  - whatwg/html/ HTML multipage spec sections"
        \\
    });

    setup_step.dependOn(&setup_data.step);

    // The compile-only checks may carry empty stand-ins for system libraries
    // (platform_build.addStandIns), so nothing may link them: a step that asks for a
    // check's binary (an install, a run, getEmittedBin) would link against the
    // stubs. Asked or not is known here, once every step exists.
    for ([_]*std.Build.Step.Compile{ crane_check, wpt_runner_check, bug_finding_runner.check }) |check| {
        if (check.generated_bin != .none) std.debug.panic("build.zig: {s} is compile-only; nothing may ask for its binary (platform_build.addStandIns)", .{check.name});
    }
    for (target_compile_only.items) |check| {
        if (check.generated_bin != .none) std.debug.panic("build.zig: {s} is compile-only; nothing may ask for its binary (targetCheckOf)", .{check.name});
    }

    // Every src/ test block runs in some test step (tools/src_test_reach.zig):
    // known here, once every suite exists - and only where `test` makes every
    // suite. With -Dcdp=false nothing of src/devtools is compiled.
    addSrcTestReach(b, launch, test_step, spec_filter == null or std.mem.eql(u8, spec_filter.?, "all"), test_selection.file == null, if (enable_cdp) &.{} else &.{"src/devtools"});

    // Every test executable runs through the launcher; and `test-launch` is
    // the launcher runs `test` makes. Both known here, once every step exists.
    if (test_selection.one) |one| finishOneBinary(b, launch, one, test_selection.inputs) catch |err| std.debug.panic("build.zig: the one test executable: {t}", .{err});
    checkEveryTestRunsThroughTheLauncher(b, launch, test_step);
    // Only the generated layer imports an impl: known here, once every
    // module of every step exists. The negative test first: a file in a
    // module that imports what dom, html, browser, crane-specs, the lib-exports
    // suite's and libcrane's lib_exports modules and the engine adapter's
    // module import - their tables as they are now, final - cannot import the
    // impls; and one that imports the mixins cannot reach a mixin's impl
    // through them. Then the walk, which sees those cases too.
    const no_impls_module = "no module named 'impls' available within module 'root'";
    for ([_]struct { []const u8, *std.Build.Module }{
        .{ "dom", dom_mod },
        .{ "html", html_mod },
        .{ "browser", browser_mod },
        .{ "crane_specs", crane_specs_mod },
        .{ "lib_exports", lib_exports_mod },
        .{ "crane", crane_mod },
        .{ "engine_adapter", engine_impl_mod },
    }) |case| addImplsBoundaryCase(b, impls_boundary_step, target, case[0], case[1], "@import(\"impls\")", no_impls_module);
    addImplsBoundaryCase(b, impls_boundary_step, target, "mixin_impl", browser_mod, "@import(\"mixins\").ParentNode.impl", "'impl' is not marked 'pub'");
    // The HTML headless renderer's layout is the platform's (GitHub #511;
    // tmp/plans/geo-design.md 1): only the platform adapters import
    // kit_html_layout, so no consumer can read geometry around the layout
    // protocol - a file in any of these modules that tries cannot compile.
    for ([_]struct { []const u8, *std.Build.Module }{
        .{ "dom", dom_mod },
        .{ "html", html_mod },
        .{ "browser", browser_mod },
        .{ "crane_specs", crane_specs_mod },
        .{ "crane", crane_mod },
        .{ "engine_adapter", engine_impl_mod },
    }) |case| addImplsBoundaryCase(b, impls_boundary_step, target, b.fmt("{s}_to_html_layout", .{case[0]}), case[1], "@import(\"kit_html_layout\")", "no module named 'kit_html_layout' available within module 'root'");
    // Then the walk; then two cases in a copy of an impl's own import table
    // (Text's): it cannot import the impls module, nor another impl by name.
    const impl_sample = checkImplsBoundary(b, impls_boundary_step, "Text") orelse
        std.debug.panic("build.zig: no compile reaches the impl Text's module (addImplModules)", .{});
    addImplsBoundaryCase(b, impls_boundary_step, target, "impl_to_impls", impl_sample, "@import(\"impls\")", no_impls_module);
    addImplsBoundaryCase(b, impls_boundary_step, target, "impl_to_impl", impl_sample, "@import(\"Node\")", "no module named 'Node' available within module 'root'");
    addImplsBoundaryCase(b, impls_boundary_step, target, "impl_to_html_layout", impl_sample, "@import(\"kit_html_layout\")", "no module named 'kit_html_layout' available within module 'root'");
    // Every tests/<dir>/ with test files is a suite: known here, once every
    // suite has been added - when no -Dspec or -Dtest-file skipped some.
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) {
        checkEveryTestDirectoryIsASuite(b, test_selection.suite_dirs.items, test_selection.inputs);
    }
    if (launch.sanitize_thread) instrumentForThreadSanitizer(b, launch);
    finishTestVerify(b, launch);

    // Every C library each build links is compiled in the mode and with the
    // C sanitizer that build's modes say (build_mode.zig checkCLibraries),
    // known here, once every graph is configured: a dependency instance two
    // graphs share and each writes to fails the configuration, naming the
    // artifact, instead of silently crossing graphs (lane buildfix1,
    // 2026-11-10: generation 214's production runner linked the bug-finding
    // graph's full-sanitizer TLS and compression libraries, and main's release console did
    // not link). The production runner and the release console are held to
    // the release build's modes, the bug-finding runner to its own; every
    // build on the shared graph to -Doptimize's mode at Zig's default
    // sanitizer (production_c, bug_finding_c, shared_c).
    // Both directions (the integrator, 2026-11-10): the production runner
    // and the release console carry no `.full` C and no UBSan runtime; the
    // bug-finding runner carries `.full` everywhere, every kit C library
    // included, and the runtime it calls.
    const checked_builds = [_]CheckedBuild{
        .{ .exe = wpt_runner_exe.exe, .root = .root(production_build.modes), .c = production_c, .step = wpt_runner_step },
        .{ .exe = bug_finding_runner.exe, .root = .root(bug_finding_build.modes), .c = bug_finding_c, .step = bug_finding_step },
        .{ .exe = repl_exe, .root = .root(repl_modes), .c = repl_c, .step = if (runner_release != null) repl_exe_step else null },
        // The release crane, Crane as it ships, on the production graph in
        // its modes (lane norepl1: the binary the merge smoke proves).
        .{ .exe = crane_release_exe, .root = .root(crane_release_modes), .c = production_c, .step = crane_release_step },
        .{ .exe = gc_bench_exe, .root = .root(gc_bench_modes), .c = shared_c, .step = null },
    };
    checkLinkedC(b, &checked_builds);
    // And once built, each of the three binaries is read back: its symbol
    // tables name a `__ubsan_handle_*` exactly when its modes need the
    // runtime (tools/ubsan_symbols.zig), as part of its own step.
    for (checked_builds) |checked| if (checked.step) |step| {
        const check = b.addRunArtifact(ubsan_symbols_exe);
        check.addArg(if (checked.needsUbsanRuntime()) "--expect=some" else "--expect=none");
        check.addArg(b.fmt("--name={s}", .{checked.exe.name}));
        check.addFileArg(checked.exe.getEmittedBin());
        // Checked, not inherited: no side effects, so Zig's cache reruns it
        // only when the binary (its file argument) changes, and its stderr
        // is shown when it fails.
        check.expectExitCode(0);
        step.dependOn(&check.step);
        // And its thread-local block is within the budget
        // (tools/thread_local_size.zig): what every thread of the build pays
        // for touching a thread-local. The budget is a file argument, so a
        // changed budget reruns the check.
        const thread_local_check = b.addRunArtifact(thread_local_size_exe);
        thread_local_check.addPrefixedFileArg("--budget=", b.path("tools/thread_local_size_budget.txt"));
        thread_local_check.addArg(b.fmt("--name={s}", .{checked.exe.name}));
        thread_local_check.addFileArg(checked.exe.getEmittedBin());
        thread_local_check.expectExitCode(0);
        step.dependOn(&thread_local_check.step);
    };
    // Every test executable carries production's thread-local layout, held
    // to the same budget (part of the test step): where a system's C library
    // puts a thread's static thread-local block inside its stack, a larger
    // block in a test executable makes threads that production starts with
    // a small stack fail to start there - a JavaScript engine's profiler
    // thread did, a fatal check on every console.profile, while the test
    // runner kept Zig std's 256 KB thread-local signal stack (lane tpf,
    // 2026-11-22; tests/test_runner/runner.zig's std_options).
    //
    // Each check hangs off its executable's own suite run, not off `test`:
    // hung off `test` for every executable any step runs, it made
    // `zig build test -Dtest-file=X` compile every suite the selection had
    // skipped - test-browser's lib-exports test executable, a whole
    // engine link, among them (lane flk4, 2026-11-22).
    //
    // Not under -Dsanitize-thread: an instrumented executable carries
    // ThreadSanitizer's runtime's own thread-local block
    // (`__tsan::cur_thread_placeholder`, 1,856 of its 1,992 bytes on server1),
    // not production's layout, which is what the budget holds; held to it,
    // every suite of the sanitizer build failed its check
    // (tools/thread_local_size_scope.zig, pinned by the tool's tests). The
    // plain build checks the same executables against the budget.
    if (thread_local_size_scope.checksTestExecutables(.{ .sanitize_thread = launch.sanitize_thread })) {
        for (launch.test_exes.items, launch.test_runs.items) |test_exe, run| {
            const thread_local_check = b.addRunArtifact(thread_local_size_exe);
            thread_local_check.setName(b.fmt("thread-local block {s}", .{test_exe.name}));
            thread_local_check.addPrefixedFileArg("--budget=", b.path("tools/thread_local_size_budget.txt"));
            thread_local_check.addArg(b.fmt("--name={s}", .{test_exe.name}));
            thread_local_check.addFileArg(test_exe.getEmittedBin());
            thread_local_check.expectExitCode(0);
            run.step.dependOn(&thread_local_check.step);
        }
    }

    // Every Run step of an executable the engine was linked into declares
    // the engine's startup data as an input (checkStartupInputs), so a
    // changed snapshot runs it again: part of the whole test run.
    declareStartupInputs(b, &engine, engine_startup_inputs.items);
    const startup_inputs_step = b.step("check-startup-inputs", "Check that every Run step of an executable that links the engine declares the engine's startup data as an input, so a changed snapshot never replays a cached result (nothing is compiled)");
    checkStartupInputs(b, &engine, engine_startup_inputs.items, startup_inputs_step);
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) test_step.dependOn(startup_inputs_step);

    // No Run step replays the configure-time environment from a cached
    // configuration (checkNoEnvironmentCopies): part of check-configure-cache.
    checkNoEnvironmentCopies(b, configure_environment_step);

    // Every compile builds all its modules for its own target (GitHub #458),
    // checked in this configuration and - part of the whole test run - in
    // one whose target is not the host's: a native configuration's target IS
    // the host's, which hides a host program that imports the target's
    // modules, so the check also configures this build under -Dcpu=baseline,
    // as the release builds are made (configures only; nothing is built).
    const one_target_step = b.step("check-one-target", "Check that every program builds all its modules for its own target - a host tool never imports the build target's modules (configures only; nothing is built)");
    checkOneTargetPerCompile(b, one_target_step);
    if ((spec_filter == null or std.mem.eql(u8, spec_filter.?, "all")) and test_selection.file == null) {
        const baseline_check = b.addSystemCommand(&.{ b.graph.zig_exe, "build", "check-one-target", "-Dcpu=baseline", b.fmt("-Dengine={t}", .{engine.name}) });
        baseline_check.setName("check-one-target under -Dcpu=baseline");
        baseline_check.addArg("--cache-dir");
        baseline_check.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
        baseline_check.setCwd(b.path("."));
        baseline_check.has_side_effects = true;
        test_step.dependOn(one_target_step);
        test_step.dependOn(&baseline_check.step);
    }

    // The kit's system library: whatever is built, its WebSocket check
    // runs with it, as the configure-time warning it replaces did - but for
    // the configuration's own check, which builds nothing.
    if (system_library_check) |check| for (b.top_level_steps.values()) |top| {
        if (&top.step != configure_environment_step) top.step.dependOn(&check.step);
    };

    // A cross build's graph, read here, once every step exists, and made
    // after the loop above so that it compiles nothing (checkCrossLinks).
    checkCrossLinks(b, b.step("check-cross-links", "Fail when a program the release steps reach links an artifact built for another CPU architecture or OS: configure a release target with -Dtarget, -Dcpu and the nightly's emulator flag (tools/release/targets.zig checkArgs; nothing is compiled)"), &.{ "crane-release", "crane-lib-release" });
}

/// The mode and C sanitizer one part of a build compiles its C with (null:
/// Zig's default for the mode): its root's own C and C++, or the C libraries
/// it links.
const CModes = struct {
    optimize: std.builtin.OptimizeMode,
    sanitize_c: ?std.zig.SanitizeC,

    /// What `modes` give the C libraries.
    fn libraries(modes: runner_build_mode.RunnerModes) CModes {
        return .{ .optimize = modes.c_libraries, .sanitize_c = modes.sanitize_c };
    }

    /// What `modes` give the root (the engine adapter's C++).
    fn root(modes: runner_build_mode.RunnerModes) CModes {
        return .{ .optimize = modes.root, .sanitize_c = modes.sanitize_c };
    }

    /// Whether this C is compiled with the full sanitizer, whose failed
    /// checks call the UBSan runtime.
    fn compilesFull(self: CModes) bool {
        return runner_build_mode.effectiveSanitizeC(self.sanitize_c, self.optimize) == .full;
    }
};

/// A build checkLinkedC checks: its executable, what its modes give its root
/// and its C libraries, and the step that builds it alone, which also reads
/// the built binary back (tools/ubsan_symbols.zig) - none for a build no
/// step names.
const CheckedBuild = struct {
    exe: *std.Build.Step.Compile,
    root: CModes,
    c: CModes,
    step: ?*std.Build.Step,

    fn needsUbsanRuntime(self: CheckedBuild) bool {
        return runner_build_mode.needsUbsanRuntimeFor(self.root.optimize, self.root.sanitize_c, self.c.optimize, self.c.sanitize_c);
    }
};

/// Fails the configuration unless each of `builds` is what its modes say
/// (build_mode.zig checkCLibraries): its root, and every C library it links,
/// in its modes' mode and C sanitizer; and Zig's UBSan runtime linked exactly
/// when they need it. What a build links is found from its executable: every
/// library artifact reachable through the link entries of the modules in its
/// graph, and of those libraries in turn (what the kit's network library
/// links). A kit library whose sanitizer is its own in every mode is held
/// to it (kit_build.expectedSanitizer).
fn checkLinkedC(b: *std.Build, builds: []const CheckedBuild) void {
    const gpa = b.allocator;
    var linked: std.ArrayList(runner_build_mode.LinkedCLibrary) = .empty;
    var runtimes: std.ArrayList(runner_build_mode.LinkedUbsanRuntime) = .empty;
    for (builds) |checked| {
        const root = checked.exe.root_module;
        const root_optimize = root.optimize orelse .debug;
        linked.append(gpa, .{
            .build = checked.exe.name,
            .library = "the root",
            .artifact = @intFromPtr(checked.exe),
            .optimize = root_optimize,
            .sanitize_c = root.sanitize_c,
            .want_optimize = checked.root.optimize,
            .want_sanitize_c = checked.root.sanitize_c,
        }) catch @panic("OOM");
        // Zig links the runtime when asked (bundle_ubsan_rt), and by default
        // when the root compiles its own C at the full sanitizer.
        runtimes.append(gpa, .{
            .build = checked.exe.name,
            .links = checked.exe.bundle_ubsan_rt orelse (runner_build_mode.effectiveSanitizeC(root.sanitize_c, root_optimize) == .full),
            .needs = checked.needsUbsanRuntime(),
        }) catch @panic("OOM");
        var modules: std.array_hash_map.Auto(*std.Build.Module, void) = .empty;
        var libraries: std.array_hash_map.Auto(*std.Build.Step.Compile, void) = .empty;
        modules.put(gpa, checked.exe.root_module, {}) catch @panic("OOM");
        var next: usize = 0;
        while (next < modules.count()) : (next += 1) {
            const module = modules.keys()[next];
            for (module.import_table.values()) |imported| modules.put(gpa, imported, {}) catch @panic("OOM");
            for (module.link_objects.items) |object| switch (object) {
                .other_step => |other| if (other.kind == .lib) {
                    libraries.put(gpa, other, {}) catch @panic("OOM");
                    modules.put(gpa, other.root_module, {}) catch @panic("OOM");
                },
                else => {},
            };
        }
        for (libraries.keys()) |library| {
            linked.append(gpa, .{
                .build = checked.exe.name,
                .library = library.name,
                .artifact = @intFromPtr(library),
                .optimize = library.root_module.optimize orelse .debug,
                .sanitize_c = library.root_module.sanitize_c,
                .want_optimize = checked.c.optimize,
                .want_sanitize_c = kit_build.expectedSanitizer(library.name) orelse checked.c.sanitize_c,
            }) catch @panic("OOM");
        }
    }
    var report: std.Io.Writer.Allocating = .init(gpa);
    const problems = runner_build_mode.checkCLibraries(&report.writer, linked.items, runtimes.items) catch @panic("OOM");
    if (problems == 0) return;
    std.debug.print("error: build.zig: {d} problem(s) with the C a build compiles and links (tests/wpt_runner/build_mode.zig checkCLibraries):\n{s}", .{ problems, report.written() });
    std.process.exit(1);
}

/// Every Crane module, built for one platform (docs/platform-protocol.md 1.1).
///
/// build.zig builds its module graph once per platform an invocation needs: the
/// WPT runner and the test tiers against `testing`, the library, the CLI and a
/// cross-target build against the target's platform. Each artifact is its own compile, so
/// a second graph costs no extra analysis; within one compile every file belongs
/// to one module, so an artifact takes ALL its Crane modules from one graph
/// (docs/lessons/architecture-a-module-bound-twice-cannot-share-a-compile.md).
const CraneModules = struct {
    /// The platform binding's options module (tests/platform reads it).
    platform_options: *std.Build.Module,
    /// The platform binding's <time.h> module (tests/platform reads it).
    c_time: *std.Build.Module,
    /// src/root.zig, every module: public as "crane-specs" (until GitHub
    /// #519, "whatwg").
    crane_specs: *std.Build.Module,
    clock: *std.Build.Module,
    host: *std.Build.Module,
    memory: *std.Build.Module,
    process: *std.Build.Module,
    /// src/base/invariant.zig: the checks that name their own site.
    invariant: *std.Build.Module,
    infra: *std.Build.Module,
    webidl: *std.Build.Module,
    storage: *std.Build.Module,
    cookiestore: *std.Build.Module,
    runtime: *std.Build.Module,
    /// The engine adapter's module: what the facade binds as `engine_impl`.
    engine_impl: *std.Build.Module,
    codegen: *std.Build.Module,
    callbacks: *std.Build.Module,
    dictionaries: *std.Build.Module,
    enums: *std.Build.Module,
    namespaces: *std.Build.Module,
    typedefs: *std.Build.Module,
    interfaces: *std.Build.Module,
    webcrypto: *std.Build.Module,
    credentials: *std.Build.Module,
    eventsource: *std.Build.Module,
    engine: *std.Build.Module,
    dom: *std.Build.Module,
    quirks: *std.Build.Module,
    css: *std.Build.Module,
    selector: *std.Build.Module,
    mixins: *std.Build.Module,
    encoding: *std.Build.Module,
    url: *std.Build.Module,
    urlpattern: *std.Build.Module,
    console: *std.Build.Module,
    streams_common: *std.Build.Module,
    streams_event_loop: *std.Build.Module,
    streams_async_promise: *std.Build.Module,
    streams_test_event_loop: *std.Build.Module,
    streams_queue: *std.Build.Module,
    streams_read_request: *std.Build.Module,
    streams_write_request: *std.Build.Module,
    streams_read_into_request: *std.Build.Module,
    streams_pull_into_descriptor: *std.Build.Module,
    streams: *std.Build.Module,
    mimesniff: *std.Build.Module,
    compression: *std.Build.Module,
    file: *std.Build.Module,
    fs: *std.Build.Module,
    referrer_policy: *std.Build.Module,
    csp: *std.Build.Module,
    fetch: *std.Build.Module,
    xhr: *std.Build.Module,
    trusted_types: *std.Build.Module,
    hr_time: *std.Build.Module,
    websocket: *std.Build.Module,
    platform: *std.Build.Module,
    /// The bound platform adapter's own module (platform_build.Binding.adapter).
    platform_adapter: *std.Build.Module,
    html_core: *std.Build.Module,
    html: *std.Build.Module,
    service_worker: *std.Build.Module,
    xml: *std.Build.Module,
    xml_document_encoding: *std.Build.Module,
    permissions: *std.Build.Module,
    browser: *std.Build.Module,
    webdriver: *std.Build.Module,
    devtools: *std.Build.Module,
    intl: *std.Build.Module,
};

/// One graph of Crane modules for `platform`. The graph of the target's own platform
/// is `public`: its modules are registered by name (b.addModule) for packages that
/// depend on Crane; any other graph is private to this build.
/// What `addWptRunner` needs beside the build and its graph.
const WptRunnerContext = struct {
    target: std.Build.ResolvedTarget,
    /// runner_allocator.zig's poisoning front (tests/test_runner/poisoning.zig).
    poisoning: *std.Build.Module,
    /// -Dwpt-debug.
    wpt_debug: bool,
    check_target: *std.Build.Step,
    /// The build's engine, which the runner links.
    engine: *const engine_build.Engine,
};

/// One built WPT runner (`addWptRunner`).
const WptRunner = struct {
    exe: *std.Build.Step.Compile,
    install: *std.Build.Step.InstallArtifact,
    /// The runner without a binary, for check-target: no snapshot (nothing
    /// runs), no link.
    check: *std.Build.Step.Compile,
};

/// One build of tests/wpt_runner/main.zig (build_mode.zig `RunnerBuild`):
/// `build.modes` decide its root's mode, its C sanitizer and its allocator,
/// `graph` is the module graph it links (`runnerGraph`), and its
/// `wpt_options` tell main.zig which build it is; `c_libraries` is what that
/// graph's C libraries are built with.
fn addWptRunner(b: *std.Build, which: runner_build_mode.RunnerBuild, config: runner_build_mode.Build, graph: CraneModules, c_libraries: CModes, ctx: WptRunnerContext) WptRunner {
    const imports = b.allocator.dupe(std.Build.Module.Import, &.{
        // The sweep allocator's poisoning front (runner_allocator.zig), shared
        // with the Crane test runner (lane poison2).
        .{ .name = "poisoning", .module = ctx.poisoning },
        .{ .name = "clock", .module = graph.clock },
        .{ .name = "host", .module = graph.host },
        .{ .name = "xml", .module = graph.xml },
        .{ .name = "xml_document_encoding", .module = graph.xml_document_encoding },
        .{ .name = "runtime", .module = graph.runtime },
        .{ .name = "engine", .module = graph.engine },
        .{ .name = "interfaces", .module = graph.interfaces },
        .{ .name = "namespaces", .module = graph.namespaces },
        .{ .name = "fetch", .module = graph.fetch },
        // Platform abstraction for timer backend
        .{ .name = "platform", .module = graph.platform },
        // HTML event loop and timer manager (core module without interfaces)
        .{ .name = "html", .module = graph.html_core },
        // HTML full module with custom_elements for thread-local cleanup
        .{ .name = "html_full", .module = graph.html },
        // DOM module for mutation observer thread-local cleanup
        .{ .name = "dom", .module = graph.dom },
        // Infra primitives
        .{ .name = "infra", .module = graph.infra },
        // Browser module for single-isolate WPT execution
        .{ .name = "browser", .module = graph.browser },
        // WebIDL module for Optional type wrappers
        .{ .name = "webidl", .module = graph.webidl },
        // Dictionaries module for Event init dictionaries
        .{ .name = "dictionaries", .module = graph.dictionaries },
        // Storage module for cleanup
        .{ .name = "storage", .module = graph.storage },
        // File module for blob URL store cleanup
        .{ .name = "file", .module = graph.file },
        // The cookie store, for testdriver's cookie commands (test_driver.zig)
        .{ .name = "cookiestore", .module = graph.cookiestore },
        // Permissions, for testdriver's set_permission (test_driver.zig).
        .{ .name = "permissions", .module = graph.permissions },
        // WebAuthn's WebDriver extension commands, for testdriver's virtual
        // authenticator commands (test_driver.zig; lane webauthn1).
        .{ .name = "credentials", .module = graph.credentials },
        // Crane's shipped WebDriver remote end, which the runner drives as
        // wptrunner's executor drives a browser's (testdriver_client.zig;
        // lane vendor1, GH #283).
        .{ .name = "webdriver", .module = graph.webdriver },
        // The bounded fatal path (tools/crash_handler.zig BoundedStdHandler;
        // lane infra1, queue 254).
        .{ .name = "crash_handler", .module = b.createModule(.{ .root_source_file = b.path("tools/crash_handler.zig"), .target = ctx.target, .optimize = config.modes.root }) },
    }) catch @panic("OOM");

    const exe = b.addExecutable(.{
        .name = which.binaryName(),
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/wpt_runner/main.zig"),
            .target = ctx.target,
            .optimize = config.modes.root,
            .imports = imports,
        }),
    });
    ctx.engine.link(b, exe.root_module, .{});
    // The sanitizer of the engine adapter's C++ (build_mode.zig, RunnerModes.sanitize_c):
    // the production run's is its release mode's own (.trap), as the
    // console's; the bug-finding run's is `.full`, so a failed check names
    // itself in a ReleaseSafe runner as it does in Debug.
    if (config.modes.sanitize_c) |sanitizer| exe.root_module.sanitize_c = sanitizer;
    // The full sanitizer's handlers (___ubsan_handle_*) are called from C
    // libraries built as artifacts of their own, which a release root does not
    // bundle a runtime for: without this a ReleaseSafe bug-finding runner fails
    // to link on them (the kit's TLS library). Only that build: the production run's C
    // libraries are `.trap`, which calls no handler, so it links no runtime -
    // as the release console links none (build_mode.zig needsUbsanRuntimeFor).
    if (c_libraries.compilesFull()) exe.bundle_ubsan_rt = true;
    const install = b.addInstallArtifact(exe, .{});
    b.getInstallStep().dependOn(&install.step);

    const options = b.addOptions();
    options.addOption(bool, "debug_enabled", ctx.wpt_debug);
    // Crane's version (build.zig.zon's): the report's run_info.browser_version.
    options.addOption([]const u8, "crane_version", package_version);
    // Which build this is (build_mode.zig RunnerBuild): what its banner
    // names, what its journal records carry, and everything main.zig does
    // differently in the bug-finding build.
    options.addOption(bool, "production", which == .production);
    // For the build banner: the root's mode is the runner's own builtin.mode.
    options.addOption(std.builtin.OptimizeMode, "crane_modules_mode", config.modes.crane_modules);
    options.addOption(std.builtin.OptimizeMode, "c_libraries_mode", config.modes.c_libraries);
    // libc's malloc (the production run's, as the console's) or the leak-
    // and double-free-detecting allocator (the bug-finding run's).
    options.addOption(bool, "production_allocator", config.modes.allocator == .production);
    // The build's identity, as repl.modes spells the console's
    // (build_mode.zig `describe`), for the banner.
    var described: [160]u8 = undefined;
    options.addOption([]const u8, "modes", b.dupe(runner_build_mode.describe(&described, config.modes) catch @panic("modes")));
    exe.root_module.addOptions("wpt_options", options);

    const check = addCompileCheck(b, b.fmt("{s}_check", .{which.binaryName()}), "tests/wpt_runner/main.zig", ctx.target, config.modes.root, imports, ctx.engine);
    check.root_module.addOptions("wpt_options", options);
    ctx.check_target.dependOn(&check.step);
    return .{ .exe = exe, .install = install, .check = check };
}

/// What `runnerGraph` reuses or builds from: the invocation's module
/// configuration and the graphs it already has.
const RunnerGraphContext = struct {
    module_config: ModuleConfig,
    target_platform: Platform,
    /// The target platform's public graph, in -Doptimize's mode.
    shared: CraneModules,
    /// The tests' platform's graph (platform_build.tests_platform), in
    /// -Doptimize's mode.
    tests: CraneModules,
};

/// The C++ standard library the product holds - the engine's answer (the
/// engine build protocol's `cxxLibrary`) - in the kit's words
/// (`kit_build.CxxLibrary`), for the C++ the kit compiles: one C++ library
/// in the binary. Null when the engine names none.
fn kitCxxLibrary(b: *std.Build, engine: *const engine_build.Engine) ?kit_build.CxxLibrary {
    const library = engine.cxxLibrary(b) orelse return null;
    return .{ .flags = library.flags, .include_dirs = library.include_dirs, .link_objects = library.link_objects, .system_libraries = library.system_libraries };
}

/// The module graph a WPT runner build links (tests/wpt_runner/build_mode.zig
/// `Build`): its platform graph's existing one when its Crane modules and C
/// libraries are the shared graph's - -Doptimize's mode, at Zig's default C
/// sanitizer for it (`RunnerModes.ownGraph`) - or with the kit's system
/// library, which cannot be built per mode; else a private graph of that
/// platform in its modes, over C libraries of its own (kit_build.libraries:
/// new artifacts per call) built at its root's
/// sanitizer. Private: the target platform's public graph registers its
/// modules by name, once (docs/lessons/workflow-a-second-graph-of-the-target-
/// platform-must-be-private.md).
fn runnerGraph(b: *std.Build, target: std.Build.ResolvedTarget, runner: runner_build_mode.Build, ctx: RunnerGraphContext) CraneModules {
    // The console's graph is the target platform's; the other one a runner
    // build may name, the tests' platform's (build_mode.zig `PlatformGraph`).
    const console = runner.platform == .console;
    const platform: Platform = if (console) ctx.target_platform else platform_build.tests_platform;
    const existing = if (console) ctx.shared else ctx.tests;
    if (!runner.modes.ownGraph(ctx.module_config.optimize) or ctx.module_config.kit_options.system_library) return existing;
    var config = ctx.module_config;
    config.optimize = runner.modes.crane_modules;
    config.libraries = kit_build.libraries(b, target, runner.modes.c_libraries, runner.modes.sanitize_c, platform_build.prepareC(target), .{
        .options = config.kit_options,
        .without = config.platform_without,
        .cxx = kitCxxLibrary(b, config.engine),
    });
    // A private graph (`public` false).
    return addCraneModules(b, target, platform, config, false);
}

/// Every Crane module, for `platform`. `public`: the graph registers its
/// modules by name, for dependent packages - the target platform's own
/// graph, and only that one (a name is registered once).
fn addCraneModules(b: *std.Build, target: std.Build.ResolvedTarget, platform: Platform, config: ModuleConfig, public: bool) CraneModules {
    const optimize = config.optimize;
    const debug_options = config.debug_options;
    const system_library = config.kit_options.system_library;
    const enable_http2 = config.kit_options.http2;
    // ========================================================================
    // LIBRARY MODULE
    // ========================================================================

    const crane_specs_mod = graphModule(b, public, "crane-specs", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
    });

    // ========================================================================
    // INDIVIDUAL SPEC MODULES
    // ========================================================================

    // Process clocks. Zig 0.16 removed std.time's milliTimestamp/nanoTimestamp/
    // timestamp/sleep/Timer; the replacements live on std.Io and need an Io value
    // in scope. src/platform/clock.zig provides them over libc instead, so the 203
    // call sites do not have to wait for the Io architecture.
    //
    // ZERO dependencies, deliberately. It is imported by fetch, storage, runtime,
    // impls and others, and platform_mod already imports fetch - so putting the
    // clock in platform would make fetch -> platform -> fetch. A leaf module cannot
    // participate in a cycle.
    const clock_mod = graphModule(b, public, "clock", .{
        .root_source_file = b.path("src/platform/clock.zig"),
        .target = target,
    });
    clock_mod.link_libc = true;

    // The process std.Io. Zig 0.16 moved the filesystem, networking and timers onto
    // std.Io, which is passed like an Allocator; Crane has ~150 filesystem sites in
    // leaf code reached from C-ABI callbacks that cannot take another parameter.
    // Zero dependencies for the same reason as clock_mod.
    const host_mod = graphModule(b, public, "host", .{
        .root_source_file = b.path("src/platform/host.zig"),
        .target = target,
    });
    host_mod.link_libc = true;

    // Current resident memory, for measuring whether memory is actually reclaimed.
    // Zero dependencies for the same reason as clock_mod and host_mod: it is read
    // from measurement loops in leaf code, and a leaf module cannot form a cycle.
    const memory_mod = graphModule(b, public, "memory", .{
        .root_source_file = b.path("src/platform/memory.zig"),
        .target = target,
    });
    memory_mod.link_libc = true;

    // The process's start-up phase and its hook slots (src/process: start.zig,
    // hook.zig's Hook(T) and List(T, capacity)), written while the process
    // starts and frozen after. ZERO dependencies for the same reason as
    // clock_mod: every layer declares hook slots - src/dom, but also the
    // runtime tier, the engine adapter, fetch and hr_time below it - and a leaf
    // module cannot form a cycle. dom re-exports it (dom.Hook,
    // dom.process_start).
    const process_mod = graphModule(b, public, "process", .{
        .root_source_file = b.path("src/process/root.zig"),
        .target = target,
    });

    // Crane's checks that name their own site (src/base/invariant.zig,
    // queue 273): invariant.assert / fail / unexpected, one panic call per
    // site, which LLVM cannot tail-merge as it merges std.debug.assert's.
    // ZERO dependencies for the same reason as clock_mod: every module of
    // the graph imports it (`importInEveryModule`, below), and a leaf
    // module cannot form a cycle.
    const invariant_mod = graphModule(b, public, "invariant", .{
        .root_source_file = b.path("src/base/invariant.zig"),
        .target = target,
    });

    const infra_mod = graphModule(b, public, "infra", .{
        .root_source_file = b.path("src/infra/root.zig"),
        .target = target,
    });
    infra_mod.addImport("clock", clock_mod);
    infra_mod.addImport("host", host_mod);

    const webidl_mod = graphModule(b, public, "webidl", .{
        .root_source_file = b.path("src/webidl/root.zig"),
        .target = target,
    });
    webidl_mod.addImport("infra", infra_mod);
    // src/webidl/root.zig re-exports codegen/root.zig, so the codegen sources are
    // part of THIS module, not just of codegen_mod - and they need host for std.Io.
    webidl_mod.addImport("host", host_mod);
    webidl_mod.addImport("clock", clock_mod);
    webidl_mod.addOptions("debug_options", debug_options);

    // Storage module (IndexedDB and Storage Standard backend)
    const storage_mod = graphModule(b, public, "storage", .{
        .root_source_file = b.path("src/storage/root.zig"),
        .target = target,
    });
    storage_mod.addImport("clock", clock_mod);
    storage_mod.addImport("host", host_mod);
    storage_mod.addImport("infra", infra_mod);

    // CookieStore module (WHATWG Cookie Store API)
    const cookiestore_mod = graphModule(b, public, "cookiestore", .{
        .root_source_file = b.path("src/cookiestore/root.zig"),
        .target = target,
    });
    cookiestore_mod.addImport("clock", clock_mod);
    cookiestore_mod.addImport("host", host_mod);

    // Runtime module (WebIDL runtime infrastructure)
    const runtime_mod = graphModule(b, public, "runtime", .{
        .root_source_file = b.path("src/runtime/root.zig"),
        .target = target,
    });
    runtime_mod.addImport("clock", clock_mod);
    runtime_mod.addImport("process", process_mod);
    runtime_mod.addImport("host", host_mod);
    runtime_mod.addImport("webidl", webidl_mod);
    runtime_mod.addImport("infra", infra_mod);
    runtime_mod.addImport("storage", storage_mod);
    runtime_mod.addOptions("debug_options", debug_options);
    runtime_mod.addOptions("runtime_options", config.runtime_options);

    // The engine adapter's module: the root file and the name its build file
    // gives (`facts`). What it imports is that file's list too, wired at the
    // end of this function, where every module the list may name exists.
    const engine_impl_mod = graphModule(b, public, config.engine.facts.module_name, .{
        .root_source_file = b.path(config.engine.facts.module_root),
        .target = target,
    });

    // JS bindings module
    const js_bindings_mod = graphModule(b, public, "js_bindings", .{
        .root_source_file = b.path("src/js_bindings/root.zig"),
        .target = target,
    });
    js_bindings_mod.addImport("runtime", runtime_mod);

    // WebIDL codegen module
    const codegen_mod = graphModule(b, public, "codegen", .{
        .root_source_file = b.path("src/webidl/codegen/root.zig"),
        .target = target,
    });
    codegen_mod.addImport("webidl", webidl_mod);
    codegen_mod.addImport("infra", infra_mod);
    codegen_mod.addImport("host", host_mod);

    // ========================================================================
    // WEBIDL CALLBACKS MODULE
    // ========================================================================

    const callbacks_mod = graphModule(b, public, "callbacks", .{
        .root_source_file = b.path("src/webidl/callbacks/root.zig"),
        .target = target,
    });
    callbacks_mod.addImport("runtime", runtime_mod);
    callbacks_mod.addImport("webidl", webidl_mod); // For Opt wrapper in optional parameters

    // ========================================================================
    // WEBIDL DICTIONARIES MODULE
    // ========================================================================

    const dictionaries_mod = graphModule(b, public, "dictionaries", .{
        .root_source_file = b.path("src/webidl/dictionaries/root.zig"),
        .target = target,
    });
    dictionaries_mod.addImport("runtime", runtime_mod);
    dictionaries_mod.addImport("webidl", webidl_mod);

    // ========================================================================
    // WEBIDL ENUMS MODULE
    // ========================================================================

    const enums_mod = graphModule(b, public, "enums", .{
        .root_source_file = b.path("src/webidl/enums/root.zig"),
        .target = target,
    });

    // ========================================================================
    // WEBIDL NAMESPACES MODULE
    // ========================================================================

    const namespaces_mod = graphModule(b, public, "namespaces", .{
        .root_source_file = b.path("src/webidl/namespaces/root.zig"),
        .target = target,
    });
    namespaces_mod.addImport("runtime", runtime_mod);
    namespaces_mod.addImport("webidl", webidl_mod); // For Opt wrapper in optional parameters
    namespaces_mod.addOptions("debug_options", debug_options);

    // ========================================================================
    // WEBIDL TYPEDEFS MODULE
    // ========================================================================

    const typedefs_mod = graphModule(b, public, "typedefs", .{
        .root_source_file = b.path("src/webidl/typedefs/root.zig"),
        .target = target,
    });
    typedefs_mod.addImport("runtime", runtime_mod);
    typedefs_mod.addImport("callbacks", callbacks_mod);
    typedefs_mod.addImport("webidl", webidl_mod);
    typedefs_mod.addImport("dictionaries", dictionaries_mod);
    typedefs_mod.addImport("enums", enums_mod);

    // ========================================================================
    // INTERFACES MODULE (WebIDL interface definitions)
    // All interfaces in one module so they can import each other with relative paths
    // ========================================================================

    const interfaces_mod = graphModule(b, public, "interfaces", .{
        .root_source_file = b.path("src/webidl/interfaces/root.zig"),
        .target = target,
    });
    interfaces_mod.addImport("runtime", runtime_mod);
    interfaces_mod.addImport("webidl", webidl_mod); // For Opt wrapper and other WebIDL types

    // ========================================================================
    // IMPLEMENTATIONS MODULE (WebIDL interface implementations)
    // ========================================================================
    //
    // Private to the generated layer (src/webidl/AGENTS.md "The impls
    // boundary"): the interfaces, namespaces and mixins modules import it,
    // nothing else does (checkImplsBoundary holds that for every compile),
    // so the compiler rejects an impl reference from any other module. Never
    // a graph field, and never registered by name for packages that depend
    // on Crane (b.addModule): no module outside this function can name it.
    // Its root only names the impls, each a module of its own: the imports
    // added to it below are what every impl imports, and `addImplModules`
    // (at the end of this function) moves them onto each impl's module.
    const impls_mod = b.createModule(.{
        .root_source_file = b.path("src/webidl/impls/root.zig"),
        .target = target,
    });
    impls_mod.addImport("clock", clock_mod);
    impls_mod.addImport("host", host_mod);
    impls_mod.addImport("runtime", runtime_mod);
    impls_mod.addImport("storage", storage_mod); // For IndexedDB and Storage impl connections
    impls_mod.addImport("cookiestore", cookiestore_mod); // For CookieStore impl

    // Web Cryptography API primitives. Keep the pure algorithms independently
    // testable; their tests use std.testing.allocator and injected Io.
    const webcrypto_mod = graphModule(b, public, "webcrypto", .{
        .root_source_file = b.path("src/webcrypto/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    impls_mod.addImport("webcrypto", webcrypto_mod);
    webcrypto_mod.addImport("runtime", runtime_mod);

    const eventsource_mod = graphModule(b, public, "eventsource", .{
        .root_source_file = b.path("src/eventsource/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    eventsource_mod.addImport("infra", infra_mod);
    impls_mod.addImport("eventsource", eventsource_mod);
    impls_mod.addOptions("debug_options", debug_options);

    // ========================================================================
    // ENGINE PROTOCOL (module `engine`)
    // ========================================================================
    //
    // AGENTS.md "The engine boundary": consumers `@import("engine")` and call
    // `engine.op(...)`. The facade forwards every operation, inline, to
    // `engine_impl.protocol` - the adapter `-Dengine=` selects - so dispatch
    // is static, and a missing or mis-typed adapter function is a compile
    // error in the facade. `engine_impl` is the adapter's own module
    // (`engine_impl_mod`, above): the protocol functions live beside the
    // adapter files they call, and a file of another module cannot import
    // those by relative path. One module each, shared by every artifact:
    // binding it adds no root-module analysis.
    const engine_protocol_root = b.path("src/runtime/engine_protocol.zig");
    const engine_mod = graphModule(b, public, "engine", .{
        .root_source_file = engine_protocol_root,
        .target = target,
    });
    engine_mod.addImport("runtime", runtime_mod);
    engine_mod.addImport("engine_impl", engine_impl_mod);
    impls_mod.addImport("engine", engine_mod);
    webcrypto_mod.addImport("engine", engine_mod);
    // The runtime reaches the engine the way everything else does: an
    // unwrapped instance asks engine.hasWrapper, [PutForwards] and
    // [Replaceable] setters use its Set and DefineOwnProperty. The facade
    // imports runtime, so this is a cycle - the same shape as facade and
    // adapter.
    runtime_mod.addImport("engine", engine_mod);

    // Cross-imports for WebIDL modules
    interfaces_mod.addImport("engine", engine_mod); // For callback interface typed invoke helpers
    interfaces_mod.addImport("interfaces", interfaces_mod); // Self-import for cross-interface refs
    interfaces_mod.addImport("impls", impls_mod);
    namespaces_mod.addImport("impls", impls_mod); // Namespaces need access to impls
    namespaces_mod.addImport("interfaces", interfaces_mod);
    namespaces_mod.addImport("typedefs", typedefs_mod);
    namespaces_mod.addImport("dictionaries", dictionaries_mod);
    namespaces_mod.addImport("enums", enums_mod);
    namespaces_mod.addImport("callbacks", callbacks_mod);
    interfaces_mod.addImport("typedefs", typedefs_mod);
    interfaces_mod.addImport("dictionaries", dictionaries_mod);
    interfaces_mod.addImport("enums", enums_mod);
    interfaces_mod.addImport("callbacks", callbacks_mod);
    callbacks_mod.addImport("engine", engine_mod);
    callbacks_mod.addImport("interfaces", interfaces_mod);
    callbacks_mod.addImport("typedefs", typedefs_mod);
    callbacks_mod.addImport("dictionaries", dictionaries_mod);
    callbacks_mod.addImport("enums", enums_mod);
    impls_mod.addImport("interfaces", interfaces_mod);
    impls_mod.addImport("typedefs", typedefs_mod);
    impls_mod.addImport("dictionaries", dictionaries_mod);
    impls_mod.addImport("enums", enums_mod);
    impls_mod.addImport("callbacks", callbacks_mod);
    impls_mod.addImport("webidl", webidl_mod); // For error types and WebIDL infrastructure

    // Dictionaries module needs typedefs, enums and callbacks for RequestInit and other dictionaries
    dictionaries_mod.addImport("typedefs", typedefs_mod);
    dictionaries_mod.addImport("enums", enums_mod);
    dictionaries_mod.addImport("callbacks", callbacks_mod);

    // AGENTS.md "The engine boundary": no module outside the engine adapter
    // (and its tests and tools) imports the adapter's module - the module
    // graph, not only lint-engine, keeps the engine inside its adapter. The
    // engine is reached through `engine`, which this file binds to the
    // adapter.

    // DOM module
    const dom_mod = graphModule(b, public, "dom", .{
        .root_source_file = b.path("src/dom/root.zig"),
        .target = target,
    });
    // The refcount audit's comptime switch (dom_options.refcount_audit).
    dom_mod.addOptions("dom_options", config.dom_options);
    dom_mod.addImport("clock", clock_mod);
    // hook.zig and process_start.zig re-export the process module.
    dom_mod.addImport("process", process_mod);
    dom_mod.addImport("host", host_mod);
    dom_mod.addImport("infra", infra_mod);
    // The user agent's cookie jar, which a settings object hands out.
    dom_mod.addImport("cookiestore", cookiestore_mod);
    dom_mod.addImport("webcrypto", webcrypto_mod);
    webcrypto_mod.addImport("dom", dom_mod);
    dom_mod.addImport("webidl", webidl_mod);
    dom_mod.addImport("runtime", runtime_mod);
    dom_mod.addImport("storage", storage_mod);
    dom_mod.addImport("engine", engine_mod);
    dom_mod.addImport("interfaces", interfaces_mod);
    // CSP violation events (csp_violations.zig): a queued task run in the
    // global's realm (the engine protocol), and the event's init dictionary.
    dom_mod.addImport("engine", engine_mod);
    dom_mod.addImport("dictionaries", dictionaries_mod);
    dom_mod.addImport("enums", enums_mod);
    dom_mod.addImport("typedefs", typedefs_mod);
    dom_mod.addImport("callbacks", callbacks_mod);

    // Quirks module (WHATWG Quirks Mode Standard)
    const quirks_mod = graphModule(b, public, "quirks", .{
        .root_source_file = b.path("src/quirks/root.zig"),
        .target = target,
    });

    // CSS module (CSS property value parser)
    const css_mod = graphModule(b, public, "css", .{
        .root_source_file = b.path("src/css/root.zig"),
        .target = target,
    });
    css_mod.addImport("quirks", quirks_mod);
    // The CSSOM's model (src/dom/cssom.zig) holds a sheet's parsed rules.
    dom_mod.addImport("css", css_mod);

    // Selector module (CSS Selectors Level 4 implementation)
    const selector_mod = graphModule(b, public, "selector", .{
        .root_source_file = b.path("src/selector/root.zig"),
        .target = target,
    });
    selector_mod.addImport("infra", infra_mod);
    selector_mod.addImport("dom", dom_mod);
    selector_mod.addImport("quirks", quirks_mod);

    // Add selector to dom (after selector_mod is defined to avoid undefined reference)
    dom_mod.addImport("selector", selector_mod);
    // Add unified interfaces module
    dom_mod.addImport("interfaces", interfaces_mod);
    // The generated interfaces' defaults run src/dom's algorithms: an event
    // handler IDL attribute's getter and setter (dom.event_handlers).
    interfaces_mod.addImport("dom", dom_mod);

    // MIXINS MODULE (Shared WebIDL mixin implementations)
    // ========================================================================
    const mixins_mod = graphModule(b, public, "mixins", .{
        .root_source_file = b.path("src/webidl/mixins/root.zig"),
        .target = target,
    });
    mixins_mod.addImport("runtime", runtime_mod);
    mixins_mod.addImport("interfaces", interfaces_mod);
    mixins_mod.addImport("impls", impls_mod);
    mixins_mod.addImport("selector", selector_mod);
    mixins_mod.addImport("typedefs", typedefs_mod);
    mixins_mod.addImport("enums", enums_mod);
    mixins_mod.addImport("dictionaries", dictionaries_mod);
    mixins_mod.addImport("callbacks", callbacks_mod);
    mixins_mod.addImport("webidl", webidl_mod);
    mixins_mod.addImport("mixins", mixins_mod); // Self-import for cross-mixin refs
    // A mixin module's defaults run src/dom's algorithms, as an interface's do.
    mixins_mod.addImport("dom", dom_mod);

    // Add mixins to impls (so impls can use shared mixin code)
    impls_mod.addImport("mixins", mixins_mod);
    // Add selector to impls (for ParentNode querySelector/querySelectorAll)
    impls_mod.addImport("selector", selector_mod);
    // Add css to impls (the CSS namespace: CSS.supports, CSS.escape)
    impls_mod.addImport("css", css_mod);

    // Add mixins to interfaces (for ParentNode.NodeOrString and other mixin types)
    interfaces_mod.addImport("mixins", mixins_mod);

    const encoding_mod = graphModule(b, public, "encoding", .{
        .root_source_file = b.path("src/encoding/root.zig"),
        .target = target,
    });
    encoding_mod.addImport("infra", infra_mod);
    encoding_mod.addImport("webidl", webidl_mod);
    for (reverse_index_table_names, config.tables.reverse_index) |name, table| {
        encoding_mod.addAnonymousImport(b.fmt("reverse_index_{s}", .{name}), .{ .root_source_file = table });
    }
    css_mod.addImport("encoding", encoding_mod);

    // URL internal modules that generated interfaces need
    // URL internal modules need to be created first for cross-dependencies
    const url_internal_host_mod = b.createModule(.{
        .root_source_file = b.path("src/url/internal/host.zig"),
        .target = target,
    });

    // Cookies share URL's PSL without depending on the URL/WebIDL facade.
    const public_suffix_mod = b.createModule(.{
        .root_source_file = b.path("src/url/public_suffix.zig"),
        .target = target,
    });
    public_suffix_mod.addImport("host", url_internal_host_mod);
    public_suffix_mod.addAnonymousImport("psl_table", .{ .root_source_file = config.tables.psl });
    cookiestore_mod.addImport("public_suffix", public_suffix_mod);

    const url_internal_path_mod = b.createModule(.{
        .root_source_file = b.path("src/url/internal/path.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "infra", .module = infra_mod },
        },
    });

    const url_blob_url_mod = b.createModule(.{
        .root_source_file = b.path("src/url/blob_url.zig"),
        .target = target,
    });

    const url_internal_url_record_mod = b.createModule(.{
        .root_source_file = b.path("src/url/internal/url_record.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "host", .module = url_internal_host_mod },
            .{ .name = "path", .module = url_internal_path_mod },
            .{ .name = "blob_url", .module = url_blob_url_mod },
        },
    });

    const url_parser_api_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/api_url_parser.zig"),
        .target = target,
    });

    const url_host_serializer_mod = b.createModule(.{
        .root_source_file = b.path("src/url/serialization/host_serializer.zig"),
        .target = target,
    });
    url_host_serializer_mod.addImport("host", url_internal_host_mod);
    url_host_serializer_mod.addImport("infra", infra_mod);

    const url_path_serializer_mod = b.createModule(.{
        .root_source_file = b.path("src/url/serialization/url_path_serializer.zig"),
        .target = target,
    });
    url_path_serializer_mod.addImport("url_record", url_internal_url_record_mod);
    url_path_serializer_mod.addImport("infra", infra_mod);

    const url_serializer_mod = b.createModule(.{
        .root_source_file = b.path("src/url/serialization/url_serializer.zig"),
        .target = target,
    });
    url_serializer_mod.addImport("url_record", url_internal_url_record_mod);
    url_serializer_mod.addImport("path_serializer", url_path_serializer_mod);
    url_serializer_mod.addImport("host_serializer", url_host_serializer_mod);
    url_serializer_mod.addImport("infra", infra_mod);

    const url_basic_parser_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/basic_url_parser.zig"),
        .target = target,
    });
    url_basic_parser_mod.addImport("infra", infra_mod);
    url_basic_parser_mod.addImport("url_record", url_internal_url_record_mod);
    url_basic_parser_mod.addImport("host", url_internal_host_mod);
    url_basic_parser_mod.addImport("path", url_internal_path_mod);

    // Add imports to url_parser_api_mod now that dependencies are defined
    url_parser_api_mod.addImport("infra", infra_mod);
    url_parser_api_mod.addImport("url_record", url_internal_url_record_mod);
    url_parser_api_mod.addImport("basic_parser", url_basic_parser_mod);
    // encodingParseAndSerialize serializes what it parses.
    url_parser_api_mod.addImport("url_serializer", url_serializer_mod);

    const url_parser_state_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/parser_state.zig"),
        .target = target,
    });

    const url_helpers_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/helpers.zig"),
        .target = target,
    });

    // Add late imports to url_basic_parser_mod now that helpers and parser_state are defined
    url_basic_parser_mod.addImport("parser_state", url_parser_state_mod);
    url_basic_parser_mod.addImport("helpers", url_helpers_mod);

    const url_percent_encoding_mod = b.createModule(.{
        .root_source_file = b.path("src/url/encoding/percent_encoding.zig"),
        .target = target,
        .imports = &[_]std.Build.Module.Import{
            .{ .name = "infra", .module = infra_mod },
        },
    });

    const url_encode_sets_mod = b.createModule(.{
        .root_source_file = b.path("src/url/encoding/encode_sets.zig"),
        .target = target,
    });

    const url_search_params_impl_mod = b.createModule(.{
        .root_source_file = b.path("src/url/internal/url_search_params_impl.zig"),
        .target = target,
        .imports = &[_]std.Build.Module.Import{
            .{ .name = "infra", .module = infra_mod },
        },
    });

    const url_form_parser_mod = b.createModule(.{
        .root_source_file = b.path("src/url/form_urlencoded/parser.zig"),
        .target = target,
    });
    url_form_parser_mod.addImport("infra", infra_mod);
    url_form_parser_mod.addImport("percent_encoding", url_percent_encoding_mod);

    const url_form_serializer_mod = b.createModule(.{
        .root_source_file = b.path("src/url/form_urlencoded/serializer.zig"),
        .target = target,
    });
    url_form_serializer_mod.addImport("form_parser", url_form_parser_mod);
    url_form_serializer_mod.addImport("infra", infra_mod);
    url_form_serializer_mod.addImport("percent_encoding", url_percent_encoding_mod);
    url_form_serializer_mod.addImport("encode_sets", url_encode_sets_mod);

    // Additional URL modules for internal use
    const url_validation_mod = b.createModule(.{
        .root_source_file = b.path("src/url/validation.zig"),
        .target = target,
    });

    const url_ipv4_serializer_mod = b.createModule(.{
        .root_source_file = b.path("src/url/serialization/ipv4_serializer.zig"),
        .target = target,
        .imports = &[_]std.Build.Module.Import{
            .{ .name = "infra", .module = infra_mod },
        },
    });

    const url_ipv6_serializer_mod = b.createModule(.{
        .root_source_file = b.path("src/url/serialization/ipv6_serializer.zig"),
        .target = target,
        .imports = &[_]std.Build.Module.Import{
            .{ .name = "infra", .module = infra_mod },
        },
    });

    // Add serializer dependencies to host_serializer (needed after ipv4/ipv6 serializers are defined)
    url_host_serializer_mod.addImport("ipv4_serializer", url_ipv4_serializer_mod);
    url_host_serializer_mod.addImport("ipv6_serializer", url_ipv6_serializer_mod);

    const url_ipv4_parser_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/ipv4_parser.zig"),
        .target = target,
    });

    const url_ipv6_parser_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/ipv6_parser.zig"),
        .target = target,
    });

    const url_idna_mod = b.createModule(.{
        .root_source_file = b.path("src/url/idna/root.zig"),
        .target = target,
    });
    url_idna_mod.addImport("infra", infra_mod);

    const url_host_parser_mod = b.createModule(.{
        .root_source_file = b.path("src/url/parser/host_parser.zig"),
        .target = target,
    });
    url_host_parser_mod.addImport("infra", infra_mod);
    url_host_parser_mod.addImport("idna", url_idna_mod);
    url_host_parser_mod.addImport("validation", url_validation_mod);
    url_host_parser_mod.addImport("host", url_internal_host_mod);
    url_host_parser_mod.addImport("ipv4_parser", url_ipv4_parser_mod);
    url_host_parser_mod.addImport("ipv6_parser", url_ipv6_parser_mod);
    url_host_parser_mod.addImport("percent_encoding", url_percent_encoding_mod);
    url_host_parser_mod.addImport("encode_sets", url_encode_sets_mod);

    // Add host_parser import to url_basic_parser_mod now that it's defined
    url_basic_parser_mod.addImport("host_parser", url_host_parser_mod);

    const url_windows_drive_mod = b.createModule(.{
        .root_source_file = b.path("src/url/internal/windows_drive.zig"),
        .target = target,
        .imports = &[_]std.Build.Module.Import{
            .{ .name = "infra", .module = infra_mod },
        },
    });

    // Add remaining imports to url_basic_parser_mod now that all dependencies are defined
    url_basic_parser_mod.addImport("percent_encoding", url_percent_encoding_mod);
    url_basic_parser_mod.addImport("encode_sets", url_encode_sets_mod);
    url_basic_parser_mod.addImport("windows_drive", url_windows_drive_mod);
    // The URL parser's query state percent-encodes after encoding with the
    // given encoding (HTML "encoding-parse a URL": the document's).
    url_basic_parser_mod.addImport("encoding", encoding_mod);

    const url_special_schemes_mod = b.createModule(.{
        .root_source_file = b.path("src/url/internal/special_schemes.zig"),
        .target = target,
    });

    const url_origin_mod_internal = b.createModule(.{
        .root_source_file = b.path("src/url/origin.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "url_record", .module = url_internal_url_record_mod },
            .{ .name = "host", .module = url_internal_host_mod },
            .{ .name = "host_serializer", .module = url_host_serializer_mod },
            .{ .name = "path", .module = url_internal_path_mod },
            .{ .name = "path_serializer", .module = url_path_serializer_mod },
            .{ .name = "api_url_parser", .module = url_parser_api_mod },
        },
    });

    const url_equivalence_mod = b.createModule(.{
        .root_source_file = b.path("src/url/equivalence.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "url_record", .module = url_internal_url_record_mod },
            .{ .name = "host", .module = url_internal_host_mod },
            .{ .name = "url_serializer", .module = url_serializer_mod },
            .{ .name = "path", .module = url_internal_path_mod },
        },
    });

    // Add dependencies for internal modules
    url_search_params_impl_mod.addImport("form_parser", url_form_parser_mod);
    url_search_params_impl_mod.addImport("form_serializer", url_form_serializer_mod);

    url_ipv4_parser_mod.addImport("infra", infra_mod);
    url_ipv4_parser_mod.addImport("validation", url_validation_mod);
    url_ipv6_parser_mod.addImport("infra", infra_mod);
    url_ipv6_parser_mod.addImport("validation", url_validation_mod);
    url_percent_encoding_mod.addImport("encode_sets", url_encode_sets_mod);
    url_blob_url_mod.addImport("origin", url_origin_mod_internal);
    url_blob_url_mod.addImport("api_url_parser", url_parser_api_mod);

    // Main url module
    const url_mod = graphModule(b, public, "url", .{
        .root_source_file = b.path("src/url/root.zig"),
        .target = target,
    });
    url_mod.addImport("public_suffix", public_suffix_mod);
    url_mod.addImport("infra", infra_mod);
    url_mod.addImport("webidl", webidl_mod);
    url_mod.addImport("encoding", encoding_mod);
    url_mod.addImport("url_search_params_impl", url_search_params_impl_mod);
    url_mod.addImport("url_record", url_internal_url_record_mod);
    url_mod.addImport("host_serializer", url_host_serializer_mod);
    url_mod.addImport("basic_parser", url_basic_parser_mod);
    url_mod.addImport("parser_state", url_parser_state_mod);
    url_mod.addImport("encode_sets", url_encode_sets_mod);
    url_mod.addImport("percent_encoding", url_percent_encoding_mod);
    url_mod.addImport("windows_drive", url_windows_drive_mod);
    url_mod.addImport("special_schemes", url_special_schemes_mod);
    url_mod.addImport("validation", url_validation_mod);
    url_mod.addImport("host", url_internal_host_mod);
    url_mod.addImport("ipv4_parser", url_ipv4_parser_mod);
    url_mod.addImport("ipv6_parser", url_ipv6_parser_mod);
    url_mod.addImport("idna", url_idna_mod);
    url_mod.addImport("host_parser", url_host_parser_mod);
    url_mod.addImport("ipv4_serializer", url_ipv4_serializer_mod);
    url_mod.addImport("ipv6_serializer", url_ipv6_serializer_mod);
    url_mod.addImport("helpers", url_helpers_mod);
    url_mod.addImport("origin", url_origin_mod_internal);
    url_mod.addImport("blob_url", url_blob_url_mod);
    url_mod.addImport("equivalence", url_equivalence_mod);
    url_mod.addImport("path_serializer", url_path_serializer_mod);

    // URL infrastructure modules for impls (needed by URL.zig and URLSearchParams.zig impl)
    impls_mod.addImport("url_record", url_internal_url_record_mod);
    impls_mod.addImport("api_parser", url_parser_api_mod);
    impls_mod.addImport("basic_parser", url_basic_parser_mod);
    impls_mod.addImport("url_serializer", url_serializer_mod);
    impls_mod.addImport("host_serializer", url_host_serializer_mod);
    impls_mod.addImport("path_serializer", url_path_serializer_mod);
    impls_mod.addImport("origin", url_origin_mod_internal);
    impls_mod.addImport("percent_encoding", url_percent_encoding_mod);
    impls_mod.addImport("encode_sets", url_encode_sets_mod);
    impls_mod.addImport("parser_state", url_parser_state_mod);
    impls_mod.addImport("form_parser", url_form_parser_mod);
    impls_mod.addImport("form_serializer", url_form_serializer_mod);

    // Infra module for URLSearchParams (List type)
    impls_mod.addImport("infra", infra_mod);

    // Encoding module for TextDecoder/TextEncoder implementations
    impls_mod.addImport("encoding", encoding_mod);
    eventsource_mod.addImport("encoding", encoding_mod);

    // ========================================================================
    // URLPATTERN MODULE (WHATWG URLPattern Standard)
    // ========================================================================

    const urlpattern_mod = graphModule(b, public, "urlpattern", .{
        .root_source_file = b.path("src/urlpattern/root.zig"),
        .target = target,
    });
    urlpattern_mod.addImport("url", url_mod);
    // A component's regular expression is ECMAScript RegExpCreate and
    // RegExpBuiltinExec, done by the engine (src/urlpattern/regexp.zig).
    urlpattern_mod.addImport("engine", engine_mod);

    const console_mod = graphModule(b, public, "console", .{
        .root_source_file = b.path("src/console/root.zig"),
        .target = target,
    });
    console_mod.addImport("webidl", webidl_mod);
    console_mod.addImport("interfaces", interfaces_mod);
    console_mod.addImport("namespaces", namespaces_mod);
    // The Console Standard's printer (src/console/printer.zig) reads values
    // through the engine protocol.
    console_mod.addImport("engine", engine_mod);
    console_mod.addImport("runtime", runtime_mod);
    // The console namespace's impl prints through it.
    impls_mod.addImport("console", console_mod);

    // Streams internal modules (used by both root.zig and generated interfaces)
    // All internal files need to import each other via modules to avoid circular file ownership

    const streams_common_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/common.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "webidl", .module = webidl_mod },
        },
    });

    const streams_event_loop_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/event_loop.zig"),
        .target = target,
    });

    const streams_async_promise_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/async_promise.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "event_loop", .module = streams_event_loop_mod },
            .{ .name = "common", .module = streams_common_mod },
            .{ .name = "webidl", .module = webidl_mod },
            .{ .name = "infra", .module = infra_mod },
        },
    });

    const streams_test_event_loop_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/test_event_loop.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "event_loop", .module = streams_event_loop_mod },
            .{ .name = "infra", .module = infra_mod },
        },
    });

    const streams_queue_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/queue_with_sizes.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "infra", .module = infra_mod },
            .{ .name = "common", .module = streams_common_mod },
        },
    });

    const streams_read_request_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/read_request.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "common", .module = streams_common_mod },
        },
    });

    const streams_write_request_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/write_request.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "queue_with_sizes", .module = streams_queue_mod },
            .{ .name = "async_promise", .module = streams_async_promise_mod },
            .{ .name = "event_loop", .module = streams_event_loop_mod },
            .{ .name = "webidl", .module = webidl_mod },
        },
    });

    const streams_read_into_request_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/read_into_request.zig"),
        .target = target,
    });

    const streams_pull_into_descriptor_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/pull_into_descriptor.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "webidl", .module = webidl_mod },
        },
    });

    const streams_async_iterator_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/async_iterator.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "common", .module = streams_common_mod },
        },
    });

    const streams_message_port_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/message_port.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "infra", .module = infra_mod },
            .{ .name = "common", .module = streams_common_mod },
        },
    });

    const streams_view_construction_mod = b.createModule(.{
        .root_source_file = b.path("src/streams/internal/view_construction.zig"),
        .target = target,
        .imports = &.{
            .{ .name = "webidl", .module = webidl_mod },
            .{ .name = "pull_into_descriptor", .module = streams_pull_into_descriptor_mod },
        },
    });

    // Main streams module
    const streams_mod = graphModule(b, public, "streams", .{
        .root_source_file = b.path("src/streams/root.zig"),
        .target = target,
    });
    streams_mod.addImport("infra", infra_mod);
    streams_mod.addImport("webidl", webidl_mod);
    streams_mod.addImport("runtime", runtime_mod);
    streams_mod.addImport("dom", dom_mod);

    // Add event loop to runtime for async operations (streams, promises)
    runtime_mod.addImport("event_loop", streams_event_loop_mod);

    // Add internal modules so root.zig can access them
    streams_mod.addImport("common", streams_common_mod);
    streams_mod.addImport("event_loop", streams_event_loop_mod);
    streams_mod.addImport("async_promise", streams_async_promise_mod);
    streams_mod.addImport("test_event_loop", streams_test_event_loop_mod);
    streams_mod.addImport("queue_with_sizes", streams_queue_mod);
    streams_mod.addImport("read_request", streams_read_request_mod);
    streams_mod.addImport("read_into_request", streams_read_into_request_mod);
    streams_mod.addImport("pull_into_descriptor", streams_pull_into_descriptor_mod);
    streams_mod.addImport("write_request", streams_write_request_mod);
    streams_mod.addImport("view_construction", streams_view_construction_mod);
    streams_mod.addImport("async_iterator", streams_async_iterator_mod);
    streams_mod.addImport("message_port", streams_message_port_mod);
    // Add unified interfaces module
    streams_mod.addImport("interfaces", interfaces_mod);

    // Add streams event loop to interfaces for ReadableStreamBYOBReader init
    interfaces_mod.addImport("streams_event_loop", streams_event_loop_mod);

    // Add streams modules to impls for ReadableStream, WritableStream, TransformStream implementations
    impls_mod.addImport("streams_common", streams_common_mod);
    impls_mod.addImport("streams_event_loop", streams_event_loop_mod);
    impls_mod.addImport("streams_async_promise", streams_async_promise_mod);
    impls_mod.addImport("streams_test_event_loop", streams_test_event_loop_mod);
    impls_mod.addImport("streams_queue", streams_queue_mod);
    impls_mod.addImport("streams_read_request", streams_read_request_mod);
    impls_mod.addImport("streams_write_request", streams_write_request_mod);
    impls_mod.addImport("streams_read_into_request", streams_read_into_request_mod);
    impls_mod.addImport("streams_pull_into_descriptor", streams_pull_into_descriptor_mod);
    impls_mod.addImport("streams_internal", streams_message_port_mod);

    // DOM module for XPath implementations
    impls_mod.addImport("dom", dom_mod);

    // Quirks module for Document quirks mode support
    impls_mod.addImport("quirks", quirks_mod);

    // ArrayBufferView is part of runtime module, no separate module needed
    // (ReadableStreamBYOBReader accesses it via runtime.arraybuffer_view)

    const compression_mod = graphModule(b, public, "compression", .{
        .root_source_file = b.path("src/compression/root.zig"),
        .target = target,
    });
    impls_mod.addImport("compression", compression_mod);

    const mimesniff_mod = graphModule(b, public, "mimesniff", .{
        .root_source_file = b.path("src/mimesniff/root.zig"),
        .target = target,
    });
    mimesniff_mod.addImport("infra", infra_mod);
    impls_mod.addImport("mimesniff", mimesniff_mod); // FileReader's package data parses a Blob's type

    // File API module (W3C File API - Blob, File, FileReader)
    const file_mod = graphModule(b, public, "file", .{
        .root_source_file = b.path("src/file/root.zig"),
        .target = target,
    });
    file_mod.addImport("clock", clock_mod);
    file_mod.addImport("host", host_mod);
    file_mod.addImport("infra", infra_mod);
    file_mod.addImport("encoding", encoding_mod);
    file_mod.addImport("mimesniff", mimesniff_mod);
    file_mod.addImport("blob_url", url_blob_url_mod);
    // file_mod.addImport("streams", streams_mod);

    // Add file module to impls (for Blob, File, FileReader implementations)
    impls_mod.addImport("file", file_mod);
    // dom.browser_state: a realm reaches its Browser's blob URL store, a
    // supplement of the Browser's scope (docs/instances.md).
    dom_mod.addImport("file", file_mod);

    // File System Access API module (WHATWG File System Standard)
    const fs_mod = graphModule(b, public, "fs", .{
        .root_source_file = b.path("src/fs/root.zig"),
        .target = target,
    });
    fs_mod.addImport("clock", clock_mod);
    fs_mod.addImport("host", host_mod);
    // fs_mod dependencies will be added as implementation progresses:
    // fs_mod.addImport("storage", storage_mod);
    // fs_mod.addImport("streams", streams_mod);

    // Add fs to storage module for StorageManager.getDirectory()
    // Per WHATWG File System spec, navigator.storage.getDirectory() returns FileSystemDirectoryHandle
    storage_mod.addImport("fs", fs_mod);

    // Referrer Policy module (W3C Referrer Policy)
    const referrer_policy_mod = graphModule(b, public, "referrer_policy", .{
        .root_source_file = b.path("src/referrer_policy/root.zig"),
        .target = target,
    });

    // CSP module (W3C Content Security Policy Level 3)
    const csp_mod = graphModule(b, public, "csp", .{
        .root_source_file = b.path("src/csp/root.zig"),
        .target = target,
    });
    csp_mod.addImport("clock", clock_mod);
    csp_mod.addImport("host", host_mod);

    // Fetch API module (WHATWG Fetch Standard)
    const fetch_mod = graphModule(b, public, "fetch", .{
        .root_source_file = b.path("src/fetch/root.zig"),
        .target = target,
    });
    fetch_mod.addImport("clock", clock_mod);
    fetch_mod.addImport("process", process_mod);
    fetch_mod.addImport("host", host_mod);
    fetch_mod.addImport("referrer_policy", referrer_policy_mod);
    // The user agent's product token and client hints name Crane's version
    // (build_options.crane_version; src/fetch/internal/user_agent.zig).
    fetch_mod.addImport("build_options", config.build_options_module);
    // A request's policy container holds its client's CSP list, which main
    // fetch checks the request against (CSP 4.1).
    fetch_mod.addImport("csp", csp_mod);
    // HTTP-redirect fetch parses a `Location` value against the response URL.
    // The same three URL modules `xhr_mod` takes, for the same reason.
    fetch_mod.addImport("url_record", url_internal_url_record_mod);
    fetch_mod.addImport("basic_parser", url_basic_parser_mod);
    fetch_mod.addImport("url_serializer", url_serializer_mod);
    // Main fetch step 12 and the CORS check compare origins (URL "origin").
    fetch_mod.addImport("origin", url_origin_mod_internal);
    // Main fetch step 19: a JavaScript MIME type essence match (MIME Sniffing).
    fetch_mod.addImport("mimesniff", mimesniff_mod);
    // HTTP-network-or-cache fetch sends and stores cookies in the jar.
    fetch_mod.addImport("cookiestore", cookiestore_mod);
    // TRANSITIONAL: what fetch and WebCrypto link of the kit's libraries
    // directly, until their code moves behind the platform protocol
    // (kit_build.TransitionalLinks names the step that retires each).
    const transitional: kit_build.TransitionalLinks = .{
        .fetch = fetch_mod,
        .webcrypto = webcrypto_mod,
        .options = config.kit_options,
        .libraries = config.libraries,
    };
    kit_build.addFetchOptions(b, transitional);
    // A base64 data: URL body is Infra's forgiving-base64 decode.
    fetch_mod.addImport("infra", infra_mod);
    // ORB step 15 (whatwg/fetch#1755): Fetch's legacy extract an encoding and Encoding's decode.
    fetch_mod.addImport("encoding", encoding_mod);

    kit_build.linkTransitional(b, target, platform_build.prepareC(target), transitional);

    // fetch_mod dependencies will be added as implementation progresses:
    // fetch_mod.addImport("url", url_mod);
    // fetch_mod.addImport("streams", streams_mod);

    // XMLHttpRequest module (WHATWG XHR Standard)
    const xhr_mod = graphModule(b, public, "xhr", .{
        .root_source_file = b.path("src/xhr/root.zig"),
        .target = target,
    });
    xhr_mod.addImport("clock", clock_mod);
    xhr_mod.addImport("host", host_mod);
    xhr_mod.addImport("fetch", fetch_mod); // XHR uses Fetch infrastructure
    xhr_mod.addImport("mimesniff", mimesniff_mod); // XHR uses MIME type parsing for overrideMimeType
    // open() resolves a relative URL against the document base URL, which needs
    // the URL parser. Without this, `parseURL` accepted only absolute http(s),
    // data and file URLs and threw SyntaxError on everything else - and every
    // WPT XHR test asks for `resources/*.py`, so `send()` was never reached.
    // `url_mod`'s root does not re-export the serializer, and the parser is
    // reachable only as `url.parser.basic_url_parser`, so take the same three
    // modules `impls_mod` does (build.zig:1332-1335).
    xhr_mod.addImport("url_record", url_internal_url_record_mod);
    xhr_mod.addImport("basic_parser", url_basic_parser_mod);
    xhr_mod.addImport("url_serializer", url_serializer_mod);
    //
    // `runtime` is deliberately NOT an import here. `src/xhr/internal/context.zig`
    // was the only file that wanted it, for a `runtime.event_loop.Scheduler`
    // that does not exist; that file is gone. Keeping xhr free of `runtime`
    // also breaks the cycle `impls -> xhr -> runtime -> <the engine adapter's
    // module> -> impls`, which is what stopped `xhr_mod` from being cloned into
    // a test root, and lets the test block below run without linking the engine.

    // Allow impls to access fetch for Headers, Request, Response implementations
    impls_mod.addImport("fetch", fetch_mod);
    impls_mod.addImport("url", url_mod); // For Request constructor URL parsing
    impls_mod.addImport("urlpattern", urlpattern_mod); // For URLPattern implementation
    impls_mod.addImport("xhr", xhr_mod); // For FormData implementation

    // Trusted Types module (W3C Trusted Types)
    const trusted_types_mod = graphModule(b, public, "trusted_types", .{
        .root_source_file = b.path("src/trusted_types/root.zig"),
        .target = target,
    });
    // trusted_types_mod dependencies will be added as implementation progresses:
    // trusted_types_mod.addImport("infra", infra_mod);
    // trusted_types_mod.addImport("webidl", webidl_mod);

    // Add trusted_types to impls for TrustedHTML, TrustedScript, etc. implementations
    impls_mod.addImport("trusted_types", trusted_types_mod);

    // Add csp to impls for Document CSP checks
    impls_mod.addImport("csp", csp_mod);

    // HR-Time module (W3C High Resolution Time)
    const hr_time_mod = graphModule(b, public, "hr_time", .{
        .root_source_file = b.path("src/hr_time/root.zig"),
        .target = target,
    });
    hr_time_mod.addImport("clock", clock_mod);
    hr_time_mod.addImport("process", process_mod);
    hr_time_mod.addImport("host", host_mod);

    // Add hr_time to impls for Performance implementation
    impls_mod.addImport("hr_time", hr_time_mod);
    // fetch's connection timing info is coarsened on hr_time's grid
    // (fetch_timing.coarsenTime -> hr_time.coarsen.coarsenMilliseconds).
    fetch_mod.addImport("hr_time", hr_time_mod);

    // WebSocket module (WHATWG WebSockets API)
    const websocket_mod = graphModule(b, public, "websocket", .{
        .root_source_file = b.path("src/websocket/root.zig"),
        .target = target,
    });
    // WebSocket needs fetch for its network backend
    websocket_mod.addImport("fetch", fetch_mod);
    // The opening handshake's cookies come from and go to the jar.
    websocket_mod.addImport("cookiestore", cookiestore_mod);

    // Add websocket to impls for WebSocket interface implementation
    impls_mod.addImport("websocket", websocket_mod);

    // The platform protocol (module `platform`, src/platform/protocol.zig),
    // bound to this graph's platform. A leaf: it no longer imports fetch.
    const platform_binding = platform_build.binding(b, target, .{
        .platform = platform,
        .libraries = config.libraries,
        .module_path = config.platform_module,
        .without = config.platform_without,
        .static = config.platform_static,
        .http2 = enable_http2 and !system_library,
        .public = public,
        .clock = clock_mod,
        .host = host_mod,
        .memory = memory_mod,
        .mimesniff = mimesniff_mod,
    });
    const platform_mod = platform_binding.facade;
    compression_mod.addImport("platform", platform_mod);
    fetch_mod.addImport("platform", platform_mod);
    // A profile directory's HTTP cache commits on storage's commit timer
    // (fetch/cache/persistence.zig).
    fetch_mod.addImport("storage", storage_mod);
    dom_mod.addImport("platform", platform_mod);
    storage_mod.addImport("platform", platform_mod);
    // A scope with no Browser (a unit test's, the standalone one) reserves
    // its heap at its first object with the platform's address space
    // (runtime.BrowserScope.heapEngine; allocator-hardening batch A). No new
    // cycle: runtime already reaches platform through storage.
    runtime_mod.addImport("platform", platform_mod);
    // The cookie jar's persistence in a profile directory: the platform's
    // stores, and storage's commit timer (cookiestore/storage_integration.zig).
    cookiestore_mod.addImport("platform", platform_mod);
    cookiestore_mod.addImport("storage", storage_mod);
    // Secure Contexts "is origin potentially trustworthy?", which decides
    // whether a request URL is deemed secure for cookies (GH #233).
    cookiestore_mod.addImport("referrer_policy", referrer_policy_mod);
    // A Browser's network context keeps its connection share in the kit,
    // and fetch's transfers and WebSocket's handshakes take the Browser's
    // network options (proxy, TLS, user agent) from it.
    fetch_mod.addImport(kit_build.network_share_import, platform_binding.network_share);
    websocket_mod.addImport("platform", platform_mod);
    const platform_options_mod = platform_binding.options;

    // HTML Core module (WHATWG HTML Standard) - Interface-free subset
    // Contains parser (§13), window (§7), event loop (§8.1.7), structured clone (§2.7)
    // This module can be safely imported by impls without creating a cycle.
    // NO imports of: interfaces, impls, runtime
    //
    // ARCHITECTURAL NOTE: fetch_mod is safe to import here because:
    // - fetch_mod only imports: referrer_policy_mod (no cycles possible)
    // - This enables real HTTP(S) fetching for navigation and workers
    // - See whatwg-aujed for the analysis that led to this decision
    const html_core_mod = graphModule(b, public, "html_core", .{
        .root_source_file = b.path("src/html/root.zig"),
        .target = target,
    });
    html_core_mod.addImport("clock", clock_mod);
    html_core_mod.addImport("host", host_mod);
    html_core_mod.addImport("infra", infra_mod);
    html_core_mod.addImport("dom", dom_mod);
    html_core_mod.addImport("eventsource", eventsource_mod);
    html_core_mod.addImport("platform", platform_mod);
    html_core_mod.addImport("fetch", fetch_mod);
    html_core_mod.addImport("csp", csp_mod);
    html_core_mod.addImport("storage", storage_mod); // For web_storage.zig Storage backend
    html_core_mod.addImport("encoding", encoding_mod); // For iframe document loading encoding detection
    // HTML "determining the character encoding": the transport layer's charset
    // is the charset parameter of the Content-Type, parsed as a MIME type.
    html_core_mod.addImport("mimesniff", mimesniff_mod);
    // WorkerLocation's origin is the URL Standard's origin of the worker's URL.
    html_core_mod.addImport("origin", url_origin_mod_internal);
    html_core_mod.addImport("basic_parser", url_basic_parser_mod);
    // A browsing context reaches the user agent's cookie jar.
    html_core_mod.addImport("cookiestore", cookiestore_mod);

    // HTML module (full WHATWG HTML Standard) - Includes interface-dependent code
    // Uses full.zig as root which re-exports html_core plus adds interface access.
    // Contains everything in html_core PLUS access to:
    // - interfaces module (for script execution files)
    // - runtime module (for JS execution context)
    // It never imports the impls (src/webidl/AGENTS.md "The impls boundary"):
    // it reaches every type through its interface.
    //
    // Dependency graph:
    //   html_core_mod ← infra, dom, platform (NO interfaces)
    //        ↓
    //   impls_mod ← html_core_mod, html_mod, interfaces_mod, ...
    //   html_mod ← interfaces_mod, runtime_mod (CAN use interfaces)
    const html_mod = graphModule(b, public, "html", .{
        .root_source_file = b.path("src/html/full.zig"),
        .target = target,
    });
    // Import html_core as a module (not file import) to avoid file ownership conflicts
    html_mod.addImport("html_core", html_core_mod);
    // Interface access for script execution files (now in src/html/)
    html_mod.addImport("interfaces", interfaces_mod);
    html_mod.addImport("runtime", runtime_mod);
    html_mod.addImport("platform", platform_mod);
    // WebIDL types needed by custom_elements.zig and upgrade.zig
    html_mod.addImport("webidl", webidl_mod);
    // Dependencies for script_execution.zig and script_runner.zig
    html_mod.addImport("infra", infra_mod);
    html_mod.addImport("fetch", fetch_mod);
    html_mod.addImport("csp", csp_mod);
    // The engine protocol (AGENTS.md "The engine boundary"): html's
    // engine-neutral code calls `engine.op`.
    html_mod.addImport("engine", engine_mod);
    html_mod.addImport("dictionaries", dictionaries_mod);
    html_mod.addImport("callbacks", callbacks_mod);
    // The Unicode bidi classes, for HTML's directionality (form_associated.zig).
    html_mod.addImport("url", url_mod);
    // DOM module for document_internals access in parser_script_execution.zig
    html_mod.addImport("dom", dom_mod);
    // HTML "encoding-parse a URL" (html.encoding_parse) runs the URL parser
    // with a document's encoding.
    html_mod.addImport("api_parser", url_parser_api_mod);
    // A style sheet's @import rules, for style_sheet_loading.zig.
    html_mod.addImport("css", css_mod);
    // The img element's and the speculative HTML parser's source and link
    // type checks (html.image_source_selection, html.link_types).
    html_mod.addImport("mimesniff", mimesniff_mod);

    // The XML parser (XML 1.0 + Namespaces in XML): engine- and DOM-free, no
    // imports. HTML's XML tree builder (src/html/xml_document_parser.zig)
    // turns its events into a Document.
    const xml_mod = graphModule(b, public, "xml", .{
        .root_source_file = b.path("src/xml/root.zig"),
        .target = target,
    });
    html_mod.addImport("xml", xml_mod);

    // One owner per graph for these engine-free HTML data/decoding files.
    // The XML metadata harness uses them without HTML core's DOM or fetch.
    const html_encoding_sniffing_mod = graphModule(b, public, "html_encoding_sniffing", .{
        .root_source_file = b.path("src/html/parser/encoding_sniffing.zig"),
        .target = target,
    });
    html_encoding_sniffing_mod.addImport("encoding", encoding_mod);
    html_encoding_sniffing_mod.addImport("mimesniff", mimesniff_mod);
    const html_entities_mod = graphModule(b, public, "html_entities", .{
        .root_source_file = b.path("src/html/parser/entities.zig"),
        .target = target,
    });
    html_core_mod.addImport("html_encoding_sniffing", html_encoding_sniffing_mod);
    html_core_mod.addImport("html_entities", html_entities_mod);
    const xml_document_encoding_mod = graphModule(b, public, "xml_document_encoding", .{
        .root_source_file = b.path("src/html/xml_document_encoding.zig"),
        .target = target,
    });
    xml_document_encoding_mod.addImport("xml", xml_mod);
    xml_document_encoding_mod.addImport("encoding", encoding_mod);
    xml_document_encoding_mod.addImport("html_encoding_sniffing", html_encoding_sniffing_mod);
    xml_document_encoding_mod.addImport("html_entities", html_entities_mod);
    html_core_mod.addImport("xml_document_encoding", xml_document_encoding_mod);

    // Add html_core to impls for DOMParser, innerHTML, document.write, Window implementations
    // Using html_core (not html) to avoid cycle: impls → html → interfaces → impls
    impls_mod.addImport("html_core", html_core_mod);

    // Add platform to impls for Worker to access TimerBackend
    impls_mod.addImport("platform", platform_mod);

    // Add html_core and csp to dom for document_internals
    dom_mod.addImport("html_core", html_core_mod);
    dom_mod.addImport("api_parser", url_parser_api_mod);
    dom_mod.addImport("csp", csp_mod);
    dom_mod.addImport("trusted_types", trusted_types_mod);
    // A settings object is a request's client: global_settings.requestClient
    // hands fetch what "populate request from client" reads.
    dom_mod.addImport("fetch", fetch_mod);
    dom_mod.addImport("mimesniff", mimesniff_mod); // The shared image decoder sniffs per MIME Sniffing.
    // Document's state type (dom.document_state) holds its active parser,
    // html's DocumentParser. The edge adds no cycle: dom already reached
    // html through impls.
    dom_mod.addImport("html", html_mod);

    // Add html to impls for script execution algorithms
    // Note: This creates html ↔ impls mutual dependency. Zig handles this because
    // the dependency is only at the module level, not at function call time during
    // module initialization. The imports are lazy (evaluated when used).
    impls_mod.addImport("html", html_mod);

    // Service Workers (W3C): a Browser's registrations, jobs and service
    // worker records (a BrowserScope supplement), the job thread, and what a
    // realm keeps of them. Its threads are html's worker threads; the impls
    // reach it for navigator.serviceWorker and the service worker globals.
    const service_worker_mod = graphModule(b, public, "service_worker", .{
        .root_source_file = b.path("src/service_worker/root.zig"),
        .target = target,
    });
    service_worker_mod.addImport("runtime", runtime_mod);
    service_worker_mod.addImport("engine", engine_mod);
    service_worker_mod.addImport("platform", platform_mod);
    service_worker_mod.addImport("html", html_mod);
    service_worker_mod.addImport("html_core", html_core_mod);
    service_worker_mod.addImport("fetch", fetch_mod);
    service_worker_mod.addImport("dom", dom_mod);
    service_worker_mod.addImport("webidl", webidl_mod);
    service_worker_mod.addImport("interfaces", interfaces_mod);
    service_worker_mod.addImport("dictionaries", dictionaries_mod);
    service_worker_mod.addImport("enums", enums_mod);
    service_worker_mod.addImport("typedefs", typedefs_mod);
    // Setup ServiceWorkerGlobalScope step 1: the unsafe creation time.
    service_worker_mod.addImport("hr_time", hr_time_mod);
    // The URL Standard's parser, serializer and origins (scope and script URL
    // checks, registration matching).
    service_worker_mod.addImport("basic_parser", url_basic_parser_mod);
    service_worker_mod.addImport("url_serializer", url_serializer_mod);
    service_worker_mod.addImport("url_record", url_internal_url_record_mod);
    service_worker_mod.addImport("origin", url_origin_mod_internal);
    // Static routing: a router condition's URL pattern (Parse URL Pattern,
    // Match Router Condition).
    service_worker_mod.addImport("urlpattern", urlpattern_mod);
    // Cookie Store: a registration's cookie change subscription list and
    // "process cookie changes" step 2 (cookiestore imports neither
    // service_worker nor anything that does: no cycle).
    service_worker_mod.addImport("cookiestore", cookiestore_mod);
    // Cache Storage's operations run on the Browser's storage sequence with
    // a profile directory (storage.StorageSequence; lane prof2). storage
    // imports nothing of service_worker: no cycle.
    service_worker_mod.addImport("storage", storage_mod);
    impls_mod.addImport("service_worker", service_worker_mod);

    // Permissions module (W3C Permissions API)
    const permissions_mod = graphModule(b, public, "permissions", .{
        .root_source_file = b.path("src/permissions/root.zig"),
        .target = target,
    });

    // Add permissions to impls for navigator.permissions implementation
    permissions_mod.addImport("runtime", runtime_mod);
    impls_mod.addImport("permissions", permissions_mod);

    // Credential Management and Web Authentication (src/credentials; lane
    // webauthn1): the authenticator model, the per-tab virtual authenticators
    // and their WebDriver automation, and the client steps the WebAuthn impls
    // delegate to. Its realm-free files import only std, webcrypto and url.
    const credentials_mod = graphModule(b, public, "credentials", .{
        .root_source_file = b.path("src/credentials/root.zig"),
        .target = target,
    });
    credentials_mod.addImport("webcrypto", webcrypto_mod);
    credentials_mod.addImport("url", url_mod);
    credentials_mod.addImport("runtime", runtime_mod);
    credentials_mod.addImport("engine", engine_mod);
    credentials_mod.addImport("dom", dom_mod);
    credentials_mod.addImport("html", html_mod);
    credentials_mod.addImport("platform", platform_mod);
    credentials_mod.addImport("interfaces", interfaces_mod);
    credentials_mod.addImport("dictionaries", dictionaries_mod);
    impls_mod.addImport("credentials", credentials_mod);

    // Browser module - the browser implementation the WPT runner drives
    const browser_mod = graphModule(b, public, "browser", .{
        .root_source_file = b.path("src/browser/root.zig"),
        .target = target,
    });
    browser_mod.addImport("clock", clock_mod);
    browser_mod.addImport("host", host_mod);
    browser_mod.addImport("engine", engine_mod);
    browser_mod.addImport("runtime", runtime_mod);
    browser_mod.addImport("interfaces", interfaces_mod);
    // Timers and animation frames invoke through their generated invokers
    // (Context.invokeTimerHandler, invokeFrameRequestCallback; lane bindfix2).
    browser_mod.addImport("callbacks", callbacks_mod);
    // crane.Process installs the mixins' hooks (mixins.installHooks).
    browser_mod.addImport("mixins", mixins_mod);
    browser_mod.addImport("namespaces", namespaces_mod);
    browser_mod.addImport("fetch", fetch_mod);
    // The Browser owns the user agent's cookie jar.
    browser_mod.addImport("cookiestore", cookiestore_mod);
    // The Browser hands its profile directory's stores to its storage
    // (src/browser/profile_stores.zig).
    browser_mod.addImport("storage", storage_mod);
    browser_mod.addImport("webidl", webidl_mod);
    browser_mod.addImport("dom", dom_mod);
    browser_mod.addImport("html", html_mod);
    // The platform protocol: the Browser's platform state, clock and seed.
    browser_mod.addImport("platform", platform_mod);
    // A navigation's URL string is parsed and serialized before it is fetched.
    browser_mod.addImport("basic_parser", url_basic_parser_mod);
    browser_mod.addImport("url_serializer", url_serializer_mod);
    // The Browser's Clear-Site-Data handler clears its service worker
    // registrations (src/browser/clear_site_data.zig).
    browser_mod.addImport("service_worker", service_worker_mod);
    // A test graph's own engine startup data, which a Browser started with
    // no snapshot path restores from; none in a products' graph
    // (ModuleConfig.startup_data; GitHub #105).
    browser_mod.addImport("startup_data", config.startup_data);

    // WebDriver module - W3C WebDriver protocol implementation for wptrunner
    const webdriver_mod = graphModule(b, public, "webdriver", .{
        .root_source_file = b.path("src/webdriver/root.zig"),
        .target = target,
    });
    webdriver_mod.addImport("clock", clock_mod);
    webdriver_mod.addImport("host", host_mod);
    webdriver_mod.addImport("browser", browser_mod);
    // A session id's random bits (protocol.generateSessionId).
    webdriver_mod.addImport("platform", platform_mod);
    // The WebAuthn extension commands (WebAuthn 11.3-11.10).
    webdriver_mod.addImport("credentials", credentials_mod);
    // The remote end steps (src/webdriver/remote_end.zig), on the Browser's
    // thread: element references and retrieval read the DOM through its
    // generated interfaces, script runs through the engine protocol, and
    // input goes through html's user input (lane vendor1, GH #283).
    webdriver_mod.addImport("runtime", runtime_mod);
    webdriver_mod.addImport("engine", engine_mod);
    webdriver_mod.addImport("dom", dom_mod);
    webdriver_mod.addImport("interfaces", interfaces_mod);
    webdriver_mod.addImport("html", html_mod);
    webdriver_mod.addImport("cookiestore", cookiestore_mod);
    webdriver_mod.addImport("permissions", permissions_mod);
    // Execute Script's functions are invoked through their generated
    // invoker (callback Function; lint-callbacks).
    webdriver_mod.addImport("callbacks", callbacks_mod);
    // New Session's browserVersion: Crane's (build_options.crane_version).
    webdriver_mod.addImport("build_options", config.build_options_module);

    // The Chrome DevTools Protocol remote end (src/devtools; -Dcdp). Off, its
    // root is src/devtools/unavailable.zig, which imports nothing: the
    // console and WebDriver keep their one import and answer "built without
    // CDP support".
    const devtools_mod = graphModule(b, public, "devtools", .{
        .root_source_file = b.path(if (config.cdp) "src/devtools/root.zig" else "src/devtools/unavailable.zig"),
        .target = target,
    });
    if (config.cdp) {
        devtools_mod.addImport("platform", platform_mod);
        devtools_mod.addImport("browser", browser_mod);
        devtools_mod.addImport("html", html_mod);
        // Network.emulateNetworkConditionsByRule's urlPattern (lane mcp4 F1).
        devtools_mod.addImport("urlpattern", urlpattern_mod);
        devtools_mod.addImport("dom", dom_mod);
        devtools_mod.addImport("runtime", runtime_mod);
        devtools_mod.addImport("engine", engine_mod);
        devtools_mod.addImport("fetch", fetch_mod);
        devtools_mod.addImport("infra", infra_mod);
        devtools_mod.addImport("url", url_mod); // the MCP server's validateUrl (lane mcp1)
        devtools_mod.addImport("cookiestore", cookiestore_mod); // the CDP cookie commands (lane cookie1, GH #229)
        devtools_mod.addImport("credentials", credentials_mod); // the WebAuthn domain (lane webauthn1)
        // The page-side domains read documents and nodes through their
        // generated interfaces (DOM.describeNode, Page.getFrameTree), as the
        // console does - never an impl.
        devtools_mod.addImport("interfaces", interfaces_mod);
        devtools_mod.addImport("build_options", config.build_options_module);
        // GET /json/protocol serves the pinned definitions (server.zig
        // protocolJson).
        devtools_mod.addAnonymousImport("browser_protocol.json", .{ .root_source_file = b.path("specs/devtools-protocol/browser_protocol.json") });
        devtools_mod.addAnonymousImport("js_protocol.json", .{ .root_source_file = b.path("specs/devtools-protocol/js_protocol.json") });
    }
    // New Session's se:cdp capability (W3C WebDriver; Selenium 4).
    webdriver_mod.addImport("devtools", devtools_mod);

    // Intl module - ECMA-402 Internationalization APIs (pure Zig ICU replacement)
    const intl_mod = graphModule(b, public, "intl", .{
        .root_source_file = b.path("src/intl/root.zig"),
        .target = target,
    });
    intl_mod.addImport("infra", infra_mod);
    intl_mod.addImport("host", host_mod);
    html_mod.addImport("intl", intl_mod);

    // Wire spec modules into the crane-specs module
    crane_specs_mod.addImport("infra", infra_mod);
    crane_specs_mod.addImport("webidl", webidl_mod);
    crane_specs_mod.addImport("runtime", runtime_mod);
    crane_specs_mod.addImport("dom", dom_mod);
    crane_specs_mod.addImport("encoding", encoding_mod);
    crane_specs_mod.addImport("url", url_mod);
    crane_specs_mod.addImport("console", console_mod);
    crane_specs_mod.addImport("streams", streams_mod);
    crane_specs_mod.addImport("mimesniff", mimesniff_mod);
    crane_specs_mod.addImport("interfaces", interfaces_mod);
    crane_specs_mod.addImport("quirks", quirks_mod);
    crane_specs_mod.addImport("css", css_mod);
    crane_specs_mod.addImport("file", file_mod);
    crane_specs_mod.addImport("fs", fs_mod);
    crane_specs_mod.addImport("fetch", fetch_mod);
    crane_specs_mod.addImport("trusted_types", trusted_types_mod);
    crane_specs_mod.addImport("csp", csp_mod);
    crane_specs_mod.addImport("hr_time", hr_time_mod);
    crane_specs_mod.addImport("websocket", websocket_mod);
    crane_specs_mod.addImport("permissions", permissions_mod);
    crane_specs_mod.addImport("html", html_mod);
    crane_specs_mod.addImport("browser", browser_mod);
    crane_specs_mod.addImport("intl", intl_mod);

    // The engine adapter's module imports what its build file lists
    // (`facts.imports`), in the list's order - the order is part of every
    // compile that takes the module. Each name is one of the modules this
    // graph offers an adapter, or one of three options modules.
    const offered_to_engine = [_]std.Build.Module.Import{
        .{ .name = "clock", .module = clock_mod },
        .{ .name = "process", .module = process_mod },
        .{ .name = "infra", .module = infra_mod },
        .{ .name = "host", .module = host_mod },
        .{ .name = "runtime", .module = runtime_mod },
        .{ .name = "engine", .module = engine_mod },
        .{ .name = "interfaces", .module = interfaces_mod },
        .{ .name = "dictionaries", .module = dictionaries_mod },
        .{ .name = "webidl", .module = webidl_mod },
        .{ .name = "typedefs", .module = typedefs_mod },
        .{ .name = "namespaces", .module = namespaces_mod },
        .{ .name = "dom", .module = dom_mod },
        .{ .name = "event_loop", .module = streams_event_loop_mod },
        .{ .name = "streams_async_promise", .module = streams_async_promise_mod },
        .{ .name = "intl", .module = intl_mod },
        .{ .name = "fetch", .module = fetch_mod },
        .{ .name = "platform", .module = platform_mod },
        .{ .name = "invariant", .module = invariant_mod },
        // The one build_options module the graph's other importers share
        // (ModuleConfig `build_options_module`): a second module of the same
        // file in one compilation is refused.
        .{ .name = "build_options", .module = config.build_options_module },
    };
    const options_offered_to_engine = [_]struct { name: []const u8, options: *std.Build.Step.Options }{
        .{ .name = "debug_options", .options = debug_options },
        // The adapter's own build options (its build file's, the engine's
        // `adapterOptions`): this module alone imports them.
        .{ .name = "adapter_options", .options = config.engine_adapter_options },
    };
    next_engine_import: for (config.engine.facts.imports) |name| {
        for (options_offered_to_engine) |offered| if (std.mem.eql(u8, offered.name, name)) {
            engine_impl_mod.addOptions(name, offered.options);
            continue :next_engine_import;
        };
        for (offered_to_engine) |offered| if (std.mem.eql(u8, offered.name, name)) {
            engine_impl_mod.addImport(name, offered.module);
            continue :next_engine_import;
        };
        std.debug.panic("the engine adapter's module imports \"{s}\" (its build file's facts.imports), which is no module this graph offers an adapter: add it to addCraneModules' offered_to_engine", .{name});
    }

    // Every Crane module imports `invariant` (queue 273). After the engine
    // adapter's own list, which names it, and before the impls share their
    // imports, so each impl has it too.
    importInEveryModule(b, &.{ crane_specs_mod, engine_impl_mod, impls_mod }, "invariant", invariant_mod);

    // Last: every import the impls share is known, so each impl becomes a
    // module of its own (`addImplModules`).
    addImplModules(b, impls_mod, target, config.impl_names);

    const result: CraneModules = .{
        .crane_specs = crane_specs_mod,
        .clock = clock_mod,
        .host = host_mod,
        .memory = memory_mod,
        .process = process_mod,
        .invariant = invariant_mod,
        .infra = infra_mod,
        .webidl = webidl_mod,
        .storage = storage_mod,
        .cookiestore = cookiestore_mod,
        .runtime = runtime_mod,
        .engine_impl = engine_impl_mod,
        .codegen = codegen_mod,
        .callbacks = callbacks_mod,
        .dictionaries = dictionaries_mod,
        .enums = enums_mod,
        .namespaces = namespaces_mod,
        .typedefs = typedefs_mod,
        .interfaces = interfaces_mod,
        .webcrypto = webcrypto_mod,
        .credentials = credentials_mod,
        .eventsource = eventsource_mod,
        .engine = engine_mod,
        .dom = dom_mod,
        .quirks = quirks_mod,
        .css = css_mod,
        .selector = selector_mod,
        .mixins = mixins_mod,
        .encoding = encoding_mod,
        .url = url_mod,
        .urlpattern = urlpattern_mod,
        .console = console_mod,
        .streams_common = streams_common_mod,
        .streams_event_loop = streams_event_loop_mod,
        .streams_async_promise = streams_async_promise_mod,
        .streams_test_event_loop = streams_test_event_loop_mod,
        .streams_queue = streams_queue_mod,
        .streams_read_request = streams_read_request_mod,
        .streams_write_request = streams_write_request_mod,
        .streams_read_into_request = streams_read_into_request_mod,
        .streams_pull_into_descriptor = streams_pull_into_descriptor_mod,
        .streams = streams_mod,
        .mimesniff = mimesniff_mod,
        .compression = compression_mod,
        .file = file_mod,
        .fs = fs_mod,
        .referrer_policy = referrer_policy_mod,
        .csp = csp_mod,
        .fetch = fetch_mod,
        .xhr = xhr_mod,
        .trusted_types = trusted_types_mod,
        .hr_time = hr_time_mod,
        .websocket = websocket_mod,
        .platform = platform_mod,
        .platform_adapter = platform_binding.adapter,
        .platform_options = platform_options_mod,
        .c_time = platform_binding.c_time,
        .html_core = html_core_mod,
        .html = html_mod,
        .service_worker = service_worker_mod,
        .xml = xml_mod,
        .xml_document_encoding = xml_document_encoding_mod,
        .permissions = permissions_mod,
        .browser = browser_mod,
        .webdriver = webdriver_mod,
        .devtools = devtools_mod,
        .intl = intl_mod,
    };
    // And every other module of the graph (webdriver, devtools and the rest
    // no root above reaches), with each impl already given it through the
    // table the impls share.
    inline for (@typeInfo(CraneModules).@"struct".field_names) |name| importInEveryModule(b, &.{@field(result, name)}, "invariant", invariant_mod);
    return result;
}
