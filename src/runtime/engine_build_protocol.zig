//! THE BUILD SIDE OF THE ENGINE PROTOCOL (docs/engine-protocol.md, 7b).
//!
//! What is one engine's in the build - its `-D` options, its sources, its
//! link inputs, its Zig module, its startup data and its own tests
//! (tmp/plans/build-protocol-design.md) - is declared by the engine's
//! adapter, in a build file beside its code,
//! `engines/<engine>/engine_build.zig`, and never by the root build.zig (the
//! user, 2026-11-12: "I don't want any of the v8 code in build.zig, the valid
//! flags should be in the js engine protocol"). This file is the protocol's
//! part: the list of adapters, `-Dengine`, the interface every adapter's
//! build file exports with the check that holds each to it, and the handle
//! the root build.zig asks. The root build names no adapter and no adapter's
//! option.
//!
//! What an adapter's build file exports (`checkAdapter` holds each one to
//! exactly these types, as engine_protocol.zig holds an adapter's
//! operations):
//!
//!   pub const Options = struct { ... };       // what the command line gave
//!   pub fn declareOptions(b: *std.Build, target: std.Build.ResolvedTarget) Options
//!   pub fn apply(options: Options, adapter_options: *std.Build.Step.Options) void
//!   pub fn isDefaultFor(target: std.Target) bool
//!   pub const Resolved = struct { ... };      // what this build links
//!   pub fn resolve(b: *std.Build, target: std.Build.ResolvedTarget, options: Options) Resolution(Resolved)
//!   pub fn link(b: *std.Build, module: *std.Build.Module, resolved: *const Resolved, request: LinkRequest) void
//!   pub fn cxxLibrary(b: *std.Build, resolved: *const Resolved) ?CxxLibrary
//!   pub fn addStartupData(b: *std.Build, options: Options, request: StartupRequest) ?*std.Build.Step
//!   pub const facts: Facts = .{ ... };
//!
//! An adapter that is not the build's engine is never asked to declare its
//! options, so they do not exist in that build: the configure step refuses
//! them by itself, as it refuses any `-D` nothing declared.
//!
//! Run by `zig build`'s configure step, not compiled into Crane: std and
//! build files only.
//!
//! (The list names each adapter's directory, so tools/lint_engine_boundary.zig
//! exempts this one file, and tools/lint_build_neutral.zig does not count it:
//! it is where the build side meets the adapters.)

const std = @import("std");
/// The launcher's row types, which an adapter's own test directory's row
/// (`Tests.suite`) is made of: a std-only build file the root build.zig
/// imports too.
const test_suites = @import("../../tools/test_suites.zig");

/// The engine adapters, by their `-Dengine` name: each one's build file. A
/// new adapter is a directory, a build file and a line here; Zig imports by
/// a literal path only, so one file has to list them, and it is this one.
pub const adapters = .{
    .v8 = @import("engines/v8/engine_build.zig"),
    .jsc = @import("engines/jsc/engine_build.zig"),
    .quickjs = @import("engines/quickjs/engine_build.zig"),
};

/// The values `-Dengine` takes: the list's own names.
pub const Name = std.meta.FieldEnum(@TypeOf(adapters));

/// What an adapter's `resolve` answers.
pub fn Resolution(comptime Resolved: type) type {
    return union(enum) {
        /// What this build links.
        ready: Resolved,
        /// The adapter cannot be built for this target, with these options or
        /// on this machine: the reason, as the user reads it. The build still
        /// configures; each step that needs the engine fails with it.
        unavailable: []const u8,
    };
}

/// What one artifact asks when the build's engine is linked into it
/// (`Engine.link`). It says what the artifact is, in the build's own words;
/// what each field means for an engine - a source compiled apart, a define -
/// is its adapter's business.
pub const LinkRequest = struct {
    /// False: the adapter's own sources are compiled into the artifact and
    /// nothing is linked - a compile-only check, whose binary nobody asks
    /// for.
    link: bool = true,
    /// The artifact has modules instrumented for ThreadSanitizer
    /// (-Dsanitize-thread: the test executables and what shares their
    /// modules).
    thread_sanitized: bool = false,
    /// Compile in the engine's live-handle accounting: for the one binary
    /// that reports it, never a product.
    handle_accounting: bool = false,
    /// The artifact is one of many that link the engine in this one
    /// configuration (the test executables), so what the adapter compiles of
    /// its own is the same for every one of them: compiled once and shared
    /// rather than into each (GitHub #445: Zig keeps a C source of an
    /// artifact's root module apart for that artifact, and a cold `zig build
    /// test` compiled V8's wrapper 26 times from byte-identical command lines).
    one_of_many: bool = false,
};

/// The C++ standard library a product that links the engine holds: the
/// engine's own, whatever other C++ the product compiles. A binary holds ONE
/// C++ library: two (each with its own runtime - operator new and delete,
/// the __cxa_* functions, the exception type info) clash at link time, as a
/// thread-sanitized build's two did over the __cxa_guard functions on Linux
/// (engines/v8/engine_build.zig `addSource`). So every other C++ source the
/// product compiles - the platform kit's network TLS library (kit/curl's
/// BoringSSL, queue 276) - compiles against this one and links it, as
/// Chromium compiles BoringSSL against the libc++ it links into Chrome
/// (build/config/c++/BUILD.gn, use_custom_libcxx). What it is per engine:
/// V8's archives bring Chromium's libc++ (std::__Cr), its headers and its
/// archive; an engine of the system (JavaScriptCore on iOS and macOS) links
/// the SDK's libc++ (libc++.tbd), whose headers are the SDK's own.
/// docs/engine-protocol.md 7b.
pub const CxxLibrary = struct {
    /// What every C++ source compiled against the library is given: its
    /// configuration's -D macros, and what keeps any other C++ library's
    /// headers out (-nostdinc++).
    flags: []const []const u8,
    /// The library's headers, as -I directories before any other.
    include_dirs: []const std.Build.LazyPath,
    /// What an artifact that holds such C++ links for it: the library's
    /// archives, or its shared libraries by path. An artifact that links the
    /// engine links these already; one that does not (a test of the kit
    /// alone) links them from here.
    link_objects: []const std.Build.LazyPath,
    /// System libraries an artifact links for it (the SDK's `c++`).
    system_libraries: []const []const u8 = &.{},
};

/// How a set of artifacts links the build's engine: the engine, and what
/// each of them asks of it. The root build makes one for its products and
/// one for its test executables, and passes them where artifacts are made.
pub const Link = struct {
    engine: *const Engine,
    request: LinkRequest = .{},

    /// Link the engine into `module`: see `Engine.link`.
    pub fn into(link: Link, b: *std.Build, module: *std.Build.Module) void {
        link.engine.link(b, module, link.request);
    }
};

/// What the neutral build asks about an adapter.
pub const Facts = struct {
    /// The words that name this engine: what `zig build lint-build` looks for
    /// in the root build.zig and the neutral files it imports.
    words: []const []const u8,
    /// The root file of the adapter's Zig module, relative to the build root:
    /// the module the engine protocol's facade binds as `engine_impl`.
    module_root: []const u8,
    /// The name the adapter's module is registered under, and the import name
    /// the adapter's own tests and tools reach it by.
    module_name: []const u8,
    /// What the adapter's module imports, by import name, in the order the
    /// imports are added. The order is part of every compile that takes the
    /// module (a compile is cached on its command line), so a new import goes
    /// at the end unless its cost is known. Each name is a module the root
    /// build offers an adapter (its `addCraneModules`): Crane's own modules,
    /// the engine protocol's facade ("engine") and the options modules
    /// ("build_options", "debug_options" and the adapter's own,
    /// "adapter_options").
    imports: []const []const u8,
    /// The facade compiles against this adapter with no engine linked: while
    /// the adapter cannot be built nothing else compiles its protocol root,
    /// so the engine protocol's tests are compiled against it, in a compile
    /// of its own (`engineless`).
    engineless: bool,
    /// The std-only files of the adapter's build side that hold tests of
    /// their own - its build file's helpers - relative to the build root.
    /// The test step runs each (`build_tests`).
    build_tests: []const []const u8 = &.{},
    /// The adapter's own test directory, which only a build of this engine
    /// runs; null when it has none.
    tests: ?Tests = null,
    /// What a program that runs the engine starts from, made by this build
    /// (`addStartupData`) and built into every product (`ProductStartup`);
    /// null when the engine needs nothing.
    startup: ?Startup = null,
    /// The scope that -Ddebug-scope names to show the adapter's own debug
    /// output (debug_options.debug_scope; its debug.zig reads it); null when
    /// it prints none.
    debug_scope: ?[]const u8 = null,
    /// What the adapter's `resolve` reads from the machine at configure
    /// time, for `check-configure-cache`'s missing-then-present case
    /// (tools/configure_absence_check.zig, GitHub #79); null when it reads
    /// nothing there.
    configure_reads: ?ConfigureReads = null,
};

/// The files an adapter's `resolve` reads at configure time (a prebuilt
/// engine's facts beside its archive), and how a build points it at another
/// directory to read them from (`Facts.configure_reads`).
pub const ConfigureReads = struct {
    /// The option, without `-D`, that names the directory `resolve` reads.
    directory_option: []const u8,
    /// The files it reads there, relative to that directory: with all of
    /// them there, the engine is ready (and the build's test executables
    /// link it).
    files: []const []const u8,
};

/// An engine's startup data (`Facts.startup`): a file this build makes that
/// every program running the engine starts from - built into each product
/// (`ProductStartup`; GitHub #211), read by path in a test build - and a copy
/// of it for the adapter's own tests. What it is, and the programs and steps
/// that make it, are the adapter's (`addStartupData`).
pub const Startup = struct {
    /// The import name under which the adapter's own tests (`Tests.imports`)
    /// reach this build's copy: an options module whose `path` is the file.
    test_import: []const u8,
};

/// What the root build gives an adapter to make its startup data
/// (`Engine.addStartupData`), in the build's own words.
pub const StartupRequest = struct {
    /// The modules a program the adapter builds for it may import, by name:
    /// Crane's own (the products' graph) and the adapter's module, under
    /// `Facts.module_name`. The adapter picks them in its own order
    /// (`importsByName`).
    modules: []const std.Build.Module.Import,
    /// How such a program links the engine: as the test executables do,
    /// since it shares their modules (under -Dsanitize-thread, instrumented
    /// ones).
    link: Link,
    /// The tests' copy (`Startup.test_import`): the options module
    /// `Engine.startupTestOptions` made, to which the adapter adds `path`.
    test_options: *std.Build.Step.Options,
    /// The products' copy (`Engine.startupProducts`): the adapter builds the
    /// startup data it makes for the build's target into every product
    /// (`ProductStartup.embed`), or says why there is none
    /// (`ProductStartup.none`) - exactly one of the two.
    products: ProductStartup,
    /// Where the adapter lists every file of its startup data a program
    /// reads when it starts - the tests' copy and the installed one. The
    /// root build declares each an input of every Run step that runs an
    /// executable the engine was linked into, so a step whose executable
    /// did not change still runs again when the startup data did, instead
    /// of replaying a result made with another (GitHub #105).
    inputs: *std.ArrayList(std.Build.LazyPath),
    /// What every run of such a program needs for the modules it shares
    /// with the tests (-Dsanitize-thread: their suppressions file, as an
    /// input, from the build root); null: none.
    prepare_run: ?*const fn (*std.Build, *std.Build.Step.Run) void = null,
    /// Variables every run of such a program needs in its environment
    /// (-Dsanitize-thread: TSAN_OPTIONS naming the tests' suppressions), set
    /// over the build's environment at make time: the adapter makes each run
    /// with `startupRun`, which runs the program through `env`. Never
    /// `Run.setEnvironmentVariable`: it copies the whole configure-time
    /// environment into the configuration, and a cached configuration
    /// replays it to every later build (lane cfg1).
    run_environment: []const [2][]const u8 = &.{},
};

/// The startup data built into every product (GitHub #211): the module
/// every products graph's browser module imports as "startup_data" (browser
/// process.zig, build.zig ModuleConfig.startup_data) - one module for every
/// product of the build: the CLI, the console, the WPT runners, gc_bench,
/// libcrane.a and the Zig package. Its root, engine-neutral, reads two facts
/// and, when there is one, the file the adapter embeds; a test build's graph
/// imports the tests' copy under the same name instead, by path
/// (`Startup.test_import`).
///
/// A program carries what it starts from, as V8's own embedded blob is
/// compiled into d8 (src/snapshot/mksnapshot.cc WriteSnapshotFileData:
/// `alignas(kPointerAlignment) static const uint8_t blob_data[]`, returned
/// by Snapshot::DefaultSnapshotBlob) and Node's into node
/// (src/node_snapshotable.cc FormatBlob, SnapshotBuilder::
/// GetEmbeddedSnapshotData): a copied or moved binary starts with it.
/// Chrome keeps its blob a file beside the binary (gni/v8.gni:
/// v8_use_external_startup_data defaults to !is_ios) so its many renderer
/// processes map one copy; Crane's Browsers share one process, and a
/// program's read-only pages are mapped from its file all the same.
pub const ProductStartup = struct {
    /// What the browser module imports as "startup_data".
    module: *std.Build.Module,
    /// `embedded` (bool) and `none` (why there is no startup data; ""
    /// when there is), which the root reads.
    facts: *std.Build.Step.Options,

    /// The module's root, relative to the build root.
    pub const root_source = "src/runtime/engine_startup_data.zig";
    /// The import name the embedded file is built in under (the root's
    /// `@embedFile`).
    pub const embed_import = "engine_startup_blob";
    /// The import name of `facts`.
    pub const facts_import = "engine_startup_facts";

    /// A module whose facts the adapter (or `Engine.startupProducts`)
    /// fills in.
    pub fn create(b: *std.Build) ProductStartup {
        const facts = b.addOptions();
        // One module every products graph shares, rooted - as an options
        // module is - at a file the build writes: a copy of `root_source`,
        // so no graph takes it for one of its own src/ modules, which each
        // get that graph's `invariant` (build.zig importInEveryModule).
        const root = b.addWriteFiles().addCopyFile(b.path(root_source), "engine_startup_data.zig");
        const module = b.createModule(.{ .root_source_file = root });
        module.addImport(facts_import, facts.createModule());
        return .{ .module = module, .facts = facts };
    }

    /// Build `file` - the startup data made for the build's target - into
    /// every product.
    pub fn embed(self: ProductStartup, file: std.Build.LazyPath) void {
        self.module.addAnonymousImport(embed_import, .{ .root_source_file = file });
        self.facts.addOption(bool, "embedded", true);
        self.facts.addOption([]const u8, "none", "");
    }

    /// The products carry no startup data, and `why` - a program logs it
    /// when it starts without (browser process.zig), never silently.
    pub fn none(self: ProductStartup, why: []const u8) void {
        self.facts.addOption(bool, "embedded", false);
        self.facts.addOption([]const u8, "none", why);
    }
};

/// A run of `exe`, a program an adapter builds for its startup data: plain
/// (`addRunArtifact`) when `request` names no variables, else `env
/// NAME=VALUE ... <exe>`, so the variables reach the program over the
/// environment the build has when it runs, not the one it had when it was
/// configured (`StartupRequest.run_environment`). The caller adds the
/// program's arguments.
pub fn startupRun(b: *std.Build, exe: *std.Build.Step.Compile, request: StartupRequest) *std.Build.Step.Run {
    if (request.run_environment.len == 0) return b.addRunArtifact(exe);
    const run = b.addSystemCommand(&.{"env"});
    run.setName(b.fmt("run exe {s}", .{exe.name}));
    for (request.run_environment) |pair| run.addArg(b.fmt("{s}={s}", .{ pair[0], pair[1] }));
    run.addArtifactArg(exe);
    return run;
}

/// The imports `names` asks for, in its order, each the module of that name
/// in `offered`: a build file names what a compile imports, and the order is
/// part of that compile. A name nothing offers fails the configure, naming
/// `who` asked for it.
pub fn importsByName(b: *std.Build, names: []const []const u8, offered: []const std.Build.Module.Import, who: []const u8) []const std.Build.Module.Import {
    const imports = b.allocator.alloc(std.Build.Module.Import, names.len) catch @panic("OOM");
    next: for (names, imports) |name, *import| {
        for (offered) |o| if (std.mem.eql(u8, o.name, name)) {
            import.* = o;
            continue :next;
        };
        std.debug.panic("{s} import \"{s}\", which is no module the build offers them", .{ who, name });
    }
    return imports;
}

/// A suite's launcher settings and the parts of a row
/// (tools/test_suites.zig): what an adapter's `Tests.suite` is made of.
pub const SuiteConfig = test_suites.SuiteConfig;
pub const DeclaredTest = test_suites.DeclaredTest;

/// An engine adapter's own test directory (`Facts.tests`): its tests reach
/// the adapter's module itself, which nothing else of the test layout may.
/// The root build makes it a suite like any tests/<dir>/ when the adapter is
/// the build's engine, from these facts alone.
pub const Tests = struct {
    /// The directory, relative to the build root: "tests/<name>". Its suite
    /// is named from it as every directory's is ("tests-<name>").
    dir: []const u8,
    /// The -Dspec value that selects it.
    spec: []const u8,
    /// What its test root imports, by import name, in the order the imports
    /// are added - part of the compile, as `Facts.imports` is. Each name is
    /// one the root build offers an adapter's tests: the testing graph's
    /// modules, the adapter's own module (`Facts.module_name`) and this
    /// build's startup data for tests.
    imports: []const []const u8,
    /// The suite's row of launcher settings (as build.zig's `suite_configs`
    /// rows are for the other directories).
    suite: SuiteConfig,
    /// The tests to run once more in processes that start the engine late -
    /// on a later thread, beside threads that already exist, as a host that
    /// skips the early start does - as a launcher test-name filter that also
    /// matches inside a joined executable (so it begins with `*`). Null: none.
    late_start: ?[]const u8 = null,
};

/// One std-only file of an adapter's build side whose tests the test step
/// runs.
pub const BuildTest = struct {
    /// Its suite's name: "<adapter>-build-<the file's stem>".
    suite: []const u8,
    /// The file, relative to the build root.
    root: []const u8,
};

/// Every listed adapter's `facts.build_tests`, whichever engine the build
/// binds: they test build files, and every configure compiles every listed
/// adapter's.
pub const build_tests: []const BuildTest = tests: {
    var list: []const BuildTest = &.{};
    for (std.meta.fieldNames(@TypeOf(adapters))) |name| {
        for (@field(adapters, name).facts.build_tests) |root| {
            list = list ++ &[_]BuildTest{.{ .suite = name ++ "-build-" ++ std.fs.path.stem(root), .root = root }};
        }
    }
    break :tests list;
};

// The build side's conformance check, as engine_protocol.zig's is for
// operations: an adapter whose build file lacks a declaration, or declares
// one with another type, does not configure - and the error names both.
comptime {
    for (std.meta.fieldNames(@TypeOf(adapters))) |name| checkAdapter(name, @field(adapters, name));
}

fn checkAdapter(comptime name: []const u8, comptime A: type) void {
    const who = "engine adapter '" ++ name ++ "' (src/runtime/engines/" ++ name ++ "/engine_build.zig)";
    for ([_][]const u8{ "Options", "Resolved" }) |decl| {
        if (!@hasDecl(A, decl) or @TypeOf(@field(A, decl)) != type) @compileError(who ++ " lacks `pub const " ++ decl ++ " = struct { ... };`");
    }
    conforms(who, A, "declareOptions", fn (*std.Build, std.Build.ResolvedTarget) A.Options);
    conforms(who, A, "apply", fn (A.Options, *std.Build.Step.Options) void);
    conforms(who, A, "isDefaultFor", fn (std.Target) bool);
    conforms(who, A, "resolve", fn (*std.Build, std.Build.ResolvedTarget, A.Options) Resolution(A.Resolved));
    conforms(who, A, "link", fn (*std.Build, *std.Build.Module, *const A.Resolved, LinkRequest) void);
    conforms(who, A, "cxxLibrary", fn (*std.Build, *const A.Resolved) ?CxxLibrary);
    conforms(who, A, "addStartupData", fn (*std.Build, A.Options, StartupRequest) ?*std.Build.Step);
    if (!@hasDecl(A, "facts") or @TypeOf(A.facts) != Facts) @compileError(who ++ " lacks `pub const facts: engine_build.Facts`");
}

fn conforms(comptime who: []const u8, comptime A: type, comptime decl: []const u8, comptime Expected: type) void {
    if (!@hasDecl(A, decl)) @compileError(who ++ " lacks `" ++ decl ++ "`: " ++ @typeName(Expected));
    const Actual = @TypeOf(@field(A, decl));
    if (Actual != Expected) @compileError(who ++ ": `" ++ decl ++ "` is " ++ @typeName(Actual) ++ "; the build protocol's is " ++ @typeName(Expected));
}

/// Every listed adapter's own test directory (`Facts.tests`), whichever
/// engine the build binds: the root build records another adapter's as a
/// suite, which only a build of that engine runs.
pub const test_dirs: []const []const u8 = dirs: {
    var list: []const []const u8 = &.{};
    for (std.meta.fieldNames(@TypeOf(adapters))) |name| {
        if (@field(adapters, name).facts.tests) |tests| list = list ++ &[_][]const u8{tests.dir};
    }
    break :dirs list;
};

/// A listed adapter the facade compiles against with no engine linked.
pub const Engineless = struct {
    /// The adapter's `-Dengine` name.
    name: []const u8,
    /// Its module's root file, relative to the build root.
    module_root: []const u8,
};

/// The listed adapters whose `facts.engineless` is true, in the list's order.
pub const engineless: []const Engineless = list: {
    var found: []const Engineless = &.{};
    for (std.meta.fieldNames(@TypeOf(adapters))) |name| {
        const facts = @field(adapters, name).facts;
        if (facts.engineless) found = found ++ &[_]Engineless{.{ .name = name, .module_root = facts.module_root }};
    }
    break :list found;
};

/// Every listed adapter's words, comma-separated: the engine keys of
/// `zig build lint-build`, from the list itself - so the root build.zig spells
/// no engine to look for one, and a new adapter is covered the day it is
/// listed.
pub const lint_words: []const u8 = words: {
    var text: []const u8 = "";
    for (std.meta.fieldNames(@TypeOf(adapters))) |name| {
        for (@field(adapters, name).facts.words) |word| text = text ++ (if (text.len == 0) "" else ",") ++ word;
    }
    break :words text;
};

/// What `choose` keeps of the chosen adapter `A`.
fn StateOf(comptime A: type) type {
    return struct {
        options: A.Options,
        resolution: Resolution(A.Resolved),
    };
}

/// The build's engine: the chosen adapter, behind functions with no adapter
/// type in them.
pub const Engine = struct {
    /// The adapter this build binds.
    name: Name,
    /// Why this build's engine cannot be built for this target, with these
    /// options or on this machine; null when it can.
    unavailable: ?[]const u8,
    /// The step that fails with `unavailable`: every artifact that needs the
    /// engine depends on it (`failModule`). Null when the engine can be built.
    unavailable_step: ?*std.Build.Step,
    /// The names of the `-D` options the chosen adapter declared, in its
    /// order.
    option_names: []const []const u8,
    /// What the neutral build asks about the chosen adapter: its module's
    /// root file, name and imports.
    facts: Facts,
    /// The chosen adapter's `StateOf`.
    state: *const anyopaque,
    vtable: *const VTable,
    /// The modules this build linked the engine into (`link`, with a request
    /// that links): what `isLinkedInto` answers from.
    linked: *std.AutoHashMapUnmanaged(*std.Build.Module, void),

    const VTable = struct {
        apply: *const fn (state: *const anyopaque, adapter_options: *std.Build.Step.Options) void,
        link: *const fn (state: *const anyopaque, b: *std.Build, module: *std.Build.Module, request: LinkRequest) void,
        cxxLibrary: *const fn (state: *const anyopaque, b: *std.Build) ?CxxLibrary,
        addStartupData: *const fn (state: *const anyopaque, b: *std.Build, request: StartupRequest) ?*std.Build.Step,
    };

    /// The adapter's own options module: its compile-time values, which only
    /// the engine adapter's module imports, as "adapter_options" - the one
    /// options module that carries an engine value (the shared
    /// `build_options` has none since batch E5 of
    /// tmp/plans/build-protocol-design.md).
    pub fn adapterOptions(engine: *const Engine, b: *std.Build) *std.Build.Step.Options {
        const adapter_options = b.addOptions();
        engine.vtable.apply(engine.state, adapter_options);
        return adapter_options;
    }

    /// Link the engine into `module`: the adapter's own sources, their
    /// flags and include paths, and - unless `request.link` is false - the
    /// engine's archives, frameworks and system libraries. An engine that
    /// cannot be built adds nothing of itself: whatever takes the module
    /// fails with the adapter's reason (`failModule`).
    ///
    /// `module` must be one the caller owns exclusively - a module created
    /// for a single artifact, never one shared through `addImport`. A
    /// module's link objects belong to every artifact downstream of it, so
    /// linking the engine into a shared module puts a second copy of the
    /// adapter's sources into each consumer that already compiles one: 844
    /// duplicate symbol definitions, measured.
    pub fn link(engine: *const Engine, b: *std.Build, module: *std.Build.Module, request: LinkRequest) void {
        if (engine.unavailable != null) return engine.failModule(b, module);
        engine.vtable.link(engine.state, b, module, request);
        if (request.link) engine.linked.put(b.allocator, module, {}) catch @panic("OOM");
    }

    /// The C++ standard library the product holds (`CxxLibrary`): what any
    /// other C++ the product compiles is compiled against and links. Null
    /// when the engine cannot be built (whatever links it fails with the
    /// adapter's reason, `link`) or brings no C++ library of its own.
    pub fn cxxLibrary(engine: *const Engine, b: *std.Build) ?CxxLibrary {
        if (engine.unavailable != null) return null;
        return engine.vtable.cxxLibrary(engine.state, b);
    }

    /// The options module through which the adapter's own tests reach this
    /// build's startup data (`Startup.test_import`), made empty for
    /// `addStartupData` to fill: null when the engine has none. Call it once,
    /// before the adapter's tests are wired; they import its module.
    pub fn startupTestOptions(engine: *const Engine, b: *std.Build) ?*std.Build.Step.Options {
        if (engine.facts.startup == null) return null;
        return b.addOptions();
    }

    /// The startup data built into every product (`ProductStartup`), made
    /// for `addStartupData` to fill: an engine with no startup data says so
    /// here. Call it once, before the products' graphs are made; their
    /// browser modules import its module.
    pub fn startupProducts(engine: *const Engine, b: *std.Build) ProductStartup {
        const products: ProductStartup = .create(b);
        if (engine.facts.startup == null) products.none("this build's engine starts from no startup data");
        return products;
    }

    /// The engine's startup data (`Facts.startup`): the adapter's programs and
    /// steps that make it, the products' copy into `request.products`, the
    /// tests' copy into `request.test_options`, and the install a host may
    /// pass a program as an explicit file (the `snapshot` step's; no
    /// product depends on it: each carries its own). Returns that install;
    /// null when the engine has none, or makes none for the build's target.
    /// An engine that cannot be built still adds its steps: what links it
    /// fails with the adapter's reason (`link`).
    pub fn addStartupData(engine: *const Engine, b: *std.Build, request: StartupRequest) ?*std.Build.Step {
        if (engine.facts.startup == null) return null;
        return engine.vtable.addStartupData(engine.state, b, request);
    }

    /// Whether this build linked the engine into `module`: its own record of
    /// the `link` calls it made with a request that links - never a look at
    /// what the adapter put where. An adapter may compile its sources into
    /// the module or apart, into a library beside it (as the V8 adapter does
    /// for a thread-sanitized artifact), and the artifact links the engine
    /// either way: a predicate that inspected the module's own sources
    /// answered "no" for every test executable of a -Dsanitize-thread build
    /// (docs/lessons/architecture-a-predicate-that-inspects-sources-answers-wrong-when-the-build-compiles-them-apart.md).
    /// The root build's `check-suite-facts` holds the result.
    pub fn isLinkedInto(engine: *const Engine, module: *std.Build.Module) bool {
        return engine.linked.contains(module);
    }

    /// Make every compile that takes `module` fail with the reason this
    /// build's engine cannot be built, and add nothing else to it: the module
    /// gets one empty C file that only a step depending on the failing one
    /// can produce. Only for an engine that is `unavailable`.
    pub fn failModule(engine: *const Engine, b: *std.Build, module: *std.Build.Module) void {
        const marker = b.addWriteFiles();
        marker.step.dependOn(engine.unavailable_step.?);
        module.addCSourceFile(.{ .file = marker.add("engine_unavailable.c", ""), .flags = &.{} });
    }

    /// The rule that an option belongs to its adapter, run: for every OTHER
    /// listed adapter, one configure of this build root with `-Dengine=<it>`
    /// and each option this build's adapter declared - the configure step
    /// itself must refuse every one ("invalid option"), since only the chosen
    /// adapter is asked to declare. Each of `dependants` depends on them.
    /// Nothing is compiled: the configure fails before any step runs. An
    /// adapter with no option has nothing another build could be given.
    pub fn addOptionOwnershipChecks(engine: *const Engine, b: *std.Build, dependants: []const *std.Build.Step) void {
        if (engine.option_names.len == 0) return;
        inline for (comptime std.meta.fieldNames(@TypeOf(adapters))) |other| {
            if (!std.mem.eql(u8, other, @tagName(engine.name))) {
                const check = b.addSystemCommand(&.{ b.graph.zig_exe, "build", "--list-steps", "-Dengine=" ++ other });
                check.setName(b.fmt("the {t} adapter's options are refused under -Dengine={s}", .{ engine.name, other }));
                for (engine.option_names) |option| {
                    check.addArg(b.fmt("-D{s}=1", .{option}));
                    check.expectStdErrMatch(b.fmt("invalid option: \"{s}\"", .{option}));
                }
                check.expectExitCode(1);
                // The parent's local cache; the global one travels in the
                // environment (the build command takes no --global-cache-dir).
                check.addArg("--cache-dir");
                check.addDirectoryArg2(std.Build.LazyPath.cache_root, .{ .make_absolute = true });
                check.setCwd(b.path("."));
                // The sub-configure decides; this step always asks it.
                check.has_side_effects = true;
                for (dependants) |dependant| dependant.dependOn(&check.step);
            }
        }
    }
};

fn vtableOf(comptime A: type) *const Engine.VTable {
    const State = StateOf(A);
    const functions = struct {
        fn apply(state: *const anyopaque, adapter_options: *std.Build.Step.Options) void {
            const typed: *const State = @ptrCast(@alignCast(state));
            A.apply(typed.options, adapter_options);
        }
        fn link(state: *const anyopaque, b: *std.Build, module: *std.Build.Module, request: LinkRequest) void {
            const typed: *const State = @ptrCast(@alignCast(state));
            switch (typed.resolution) {
                .ready => |*resolved| A.link(b, module, resolved, request),
                // `Engine.link` asks only an engine that can be built.
                .unavailable => unreachable,
            }
        }
        fn cxxLibrary(state: *const anyopaque, b: *std.Build) ?CxxLibrary {
            const typed: *const State = @ptrCast(@alignCast(state));
            return switch (typed.resolution) {
                .ready => |*resolved| A.cxxLibrary(b, resolved),
                // `Engine.cxxLibrary` asks only an engine that can be built.
                .unavailable => unreachable,
            };
        }
        fn addStartupData(state: *const anyopaque, b: *std.Build, request: StartupRequest) ?*std.Build.Step {
            const typed: *const State = @ptrCast(@alignCast(state));
            return A.addStartupData(b, typed.options, request);
        }
        const table: Engine.VTable = .{ .apply = apply, .link = link, .cxxLibrary = cxxLibrary, .addStartupData = addStartupData };
    };
    return &functions.table;
}

/// The engine of a build for `target` when -Dengine does not say: the first
/// listed adapter that claims the target.
fn defaultFor(target: std.Target) Name {
    inline for (comptime std.meta.fieldNames(@TypeOf(adapters))) |name| {
        if (@field(adapters, name).isDefaultFor(target)) return @field(Name, name);
    }
    std.debug.panic("no engine adapter is the default for a {t} target: pass -Dengine", .{target.os.tag});
}

/// Whether `name` is a listed adapter's name.
fn isListed(name: []const u8) bool {
    return std.meta.stringToEnum(Name, name) != null;
}

/// Fail the configure when a directory under src/runtime/engines/ is not a
/// listed adapter. The list is what `-Dengine` offers, what the conformance
/// check holds to the interface and what the build-neutrality lint takes its
/// engine words from: an adapter's directory it lacks would be none of the
/// three, silently. (A listed adapter without its directory or its build
/// file cannot happen: the list imports the file.) The pattern of the root
/// build.zig's check that every test directory is a suite.
///
/// What it reads - the directory's entries, by name and kind - is a tracked
/// input of Zig's configure cache (`dependOnDirectoryContents` records
/// exactly those), so a new directory there configures again and fails here,
/// and an unchanged one leaves the cached configuration in use (lane cfg1).
fn checkListIsComplete(b: *std.Build) void {
    const io = b.graph.io;
    const engines_path = "src/runtime/engines";
    b.dependOnDirectoryContents(b.path(engines_path));
    var engines = b.root.root_dir.handle.openDir(io, engines_path, .{ .iterate = true }) catch |err|
        std.debug.panic("the engine build protocol cannot open {s} to check its list of adapters: {t}", .{ engines_path, err });
    defer engines.close(io);
    var entries = engines.iterate();
    while (entries.next(io) catch |err| std.debug.panic("the engine build protocol cannot read {s}: {t}", .{ engines_path, err })) |entry| {
        if (entry.kind != .directory or isListed(entry.name)) continue;
        std.debug.panic(
            "{s}/{s}/ is an engine adapter the build protocol does not list: give it an engine_build.zig (the interface: src/runtime/engine_build_protocol.zig) and a line in that file's `adapters`",
            .{ engines_path, entry.name },
        );
    }
}

/// Declare `-Dengine`, ask ONLY the chosen adapter to declare its options
/// and to resolve what it links, and hand back the build's engine. Called
/// once, before anything links the engine.
pub fn choose(b: *std.Build, target: std.Build.ResolvedTarget) Engine {
    checkListIsComplete(b);
    const name = b.option(Name, "engine", "The JavaScript engine: the adapter this build binds (default: the target's)") orelse defaultFor(target.result);
    switch (name) {
        inline else => |tag| {
            const A = @field(adapters, @tagName(tag));
            const state = b.allocator.create(StateOf(A)) catch @panic("OOM");
            // What the adapter declares is what the options map gains.
            const declared_before = b.available_options_map.count();
            const options = A.declareOptions(b, target);
            const option_names = b.allocator.dupe([]const u8, b.available_options_map.keys()[declared_before..]) catch @panic("OOM");
            state.* = .{ .options = options, .resolution = A.resolve(b, target, options) };
            const unavailable: ?[]const u8 = switch (state.resolution) {
                .ready => null,
                .unavailable => |reason| reason,
            };
            const linked = b.allocator.create(std.AutoHashMapUnmanaged(*std.Build.Module, void)) catch @panic("OOM");
            linked.* = .empty;
            return .{
                .name = tag,
                .unavailable = unavailable,
                .unavailable_step = if (unavailable) |reason| &b.addFail(reason).step else null,
                .option_names = option_names,
                .facts = A.facts,
                .state = state,
                .vtable = vtableOf(A),
                .linked = linked,
            };
        },
    }
}
