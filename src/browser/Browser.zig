//! Browser - Single V8 Isolate Browser Implementation
//!
//! This module implements a browser abstraction that maintains a single V8 isolate
//! for its entire lifetime, creating new V8 contexts per navigation. This is more
//! efficient than creating/destroying isolates per page.
//!
//! ## Architecture
//!
//! ```
//! Browser (single isolate)
//!     └── Context (per navigation)
//!             ├── Window globals
//!             ├── Document
//!             └── WebIDL bindings
//! ```
//!
//! ## Snapshot Support
//!
//! For fast startup, the browser can use V8 heap snapshots containing pre-registered
//! WebIDL interfaces. When a snapshot is available:
//! - Isolate is created from snapshot (~2ms vs ~40ms fresh)
//! - Contexts skip interface registration (already in snapshot)
//!
//! Every program carries this build's snapshot (process.zig `own_snapshot`,
//! GitHub #211). Write one to a file, for a host that passes it explicitly:
//! ```bash
//! zig build snapshot-generator -- crane_snapshot.bin
//! ```
//!
//! ## Usage
//!
//! ```zig
//! const browser = @import("browser");
//!
//! var b = try browser.Browser.init(allocator, .{});
//! defer b.deinit();
//!
//! // Navigate creates new context, preserves storage
//! try b.navigate("http://example.com/test.html");
//!
//! // Execute script in current context
//! const result = try b.evaluateScript("document.title");
//! ```
//!
//! ## Specification References
//!
//! - HTML Standard: Browsing contexts https://html.spec.whatwg.org/multipage/document-sequences.html
//! - HTML Standard: Navigation and session history https://html.spec.whatwg.org/multipage/nav-history-apis.html

const std = @import("std");
const builtin = @import("builtin");
const invariant = @import("invariant");
const log = std.log.scoped(.browser);
const engine = @import("engine");
const runtime = @import("runtime");
const namespaces = @import("namespaces");
const interfaces = @import("interfaces");
const html_mod = @import("html");

const context_mod = @import("Context.zig");
const Context = context_mod.Context;
const cookiestore = @import("cookiestore");
const clock = @import("clock");
const host = @import("host");
/// The page agent's event loop - the host's (HTML 8.1.7).
const EventLoop = @import("event_loop.zig").EventLoop;
const NetworkIdleness = @import("network_idleness.zig").NetworkIdleness;
const FetchDispatch = @import("fetch_dispatch.zig").FetchDispatch;
const Process = @import("process.zig").Process;
const platform = @import("platform");
/// What the Browser tells its host as it happens: tabs and frames.
pub const host_events = @import("host_events.zig");
/// A script value as the host API hands it out (BiDi's RemoteValue, JSON).
pub const remote_value = @import("remote_value.zig");

/// A similar-origin window agent's host hooks: HostPromiseRejectionTracker
/// and "notify about rejected promises" (html/rejected_promises.zig), and
/// HostLoadImportedModule and HostGetImportMetaProperties - import() in a
/// Window realm loads through the document's module map
/// (html/script_execution.zig).
const window_agent_hooks: engine.HostHooks = blk: {
    const html = @import("html");
    var hooks = html.rejected_promises.hooks;
    hooks.afterMicrotaskCheckpoint = html.microtask_checkpoint.afterMicrotaskCheckpoint;
    hooks.loadImportedModule = html.script_execution.module_hooks.loadImportedModule;
    hooks.importMetaUrl = html.script_execution.module_hooks.importMetaUrl;
    hooks.importMetaResolve = html.script_execution.module_hooks.importMetaResolve;
    hooks.ensureCanCompileStrings = html.code_generation.hooks.ensureCanCompileStrings;
    hooks.getCodeForEval = html.code_generation.hooks.getCodeForEval;
    hooks.ensureCanCompileWasmBytes = html.code_generation.hooks.ensureCanCompileWasmBytes;
    if (engine.capabilities.html_constructor != .unsupported) hooks.htmlConstructor = html.custom_element_constructor.hooks;
    hooks.agentClusterOf = html.agent_clusters.agentClusterOf;
    hooks.crossOriginIsolatedCapability = html.agent_clusters.crossOriginIsolatedCapability;
    if (html.webassembly_streaming.supported) hooks.compilePotentialWebAssemblyResponse = html.webassembly_streaming.compilePotentialWebAssemblyResponse;
    hooks.recordTimingInfoForUserCallback = @import("dom").script_timing.userCallbackHook;
    hooks.recordTimingInfoForPromiseResolver = @import("dom").script_timing.promiseResolverHook;
    // HTML 8.1.4.5: the agent's script reached its memory limit - the
    // Browser crashes, never the process (GH #418).
    if (engine.capabilities.memory_limit != .unsupported) hooks.scriptExceededMemoryLimit = windowAgentExceededMemoryLimit;
    break :blk hooks;
};

/// engine.HostHooks.scriptExceededMemoryLimit for a Browser's window agent:
/// its script reached the agent's memory limit and the engine killed it -
/// so the Browser has crashed, every document of the agent with it (every
/// tab and frame of this Browser: they share its one engine agent), as a
/// renderer process's crash takes the tabs it ran (GH #418, [ruling
/// oom418-1]). Record only, from inside the engine's collection on the
/// Browser's thread: the AgentHost's flag. The Browser's loop reads it as the
/// killed script unwinds into it - after the task and before any wait - and
/// ends; its host then ends the Browser (`crashed`).
fn windowAgentExceededMemoryLimit(hook_host: ?*anyopaque, _: *engine.Agent) void {
    const agent_host: *@import("html").agent_host.AgentHost = @ptrCast(@alignCast(hook_host orelse return));
    agent_host.noteMemoryLimitExceeded();
}

/// Browser configuration options
/// BrowserConfig.general_memory's choices.
pub const GeneralMemory = enum { crane, host };

pub const BrowserConfig = struct {
    /// The Profile this Browser shares with other Browsers (browser.Profile,
    /// lane conc1 B1b): the web state its scope's profile-owned supplements
    /// are (runtime.BrowserScope.ScopeOwner) - one copy for all of them,
    /// reached from each Browser's threads. Held from `init` to the end of
    /// `deinit`. Null (the default): every supplement is this Browser's own.
    /// A Profile with a profile directory keeps it (Profile.Options
    /// .profile_dir): `profile_dir` names that one or none
    /// (error.ProfileDirectoryDiffers; lane conc1 B5c-1).
    profile: ?*@import("Profile.zig").Profile = null,
    /// The Browser's profile directory (docs/instances.md): its stores
    /// persist under it, and it is the Browser's alone while it lives - a
    /// second live Browser given the same directory fails to start with
    /// error.ProfileInUse, as Chrome's profile lock refuses one. Null (the
    /// default): in memory, nothing written to disk. The console's
    /// --user-data-dir / --profile set it. BORROWED for `init`.
    profile_dir: ?[]const u8 = null,
    /// Initial URL to navigate to (optional)
    initial_url: ?[]const u8 = null,
    /// Enable debug logging
    debug: bool = false,
    /// The snapshot the process starts from (process.zig
    /// Options.snapshot_path), if this Browser starts it: null is this
    /// build's own - the one built into the program (GitHub #211); a path is
    /// that file instead (an override); "" is none, and this Browser makes
    /// its realms without one.
    snapshot_path: ?[]const u8 = null,
    /// Whether to log performance information
    log_performance: bool = false,
    /// A certificate authority bundle this Browser trusts besides the
    /// system's (PEM; the WPT runner's tools/certs/cacert.pem). Copied.
    ca_bundle_path: ?[]const u8 = null,
    /// The Browser's user agent string: the `User-Agent` its requests send
    /// and navigator.userAgent in its windows and workers (Fetch's
    /// "environment default `User-Agent` value"). Null: Crane's default
    /// (fetch.internal.user_agent). Copied.
    user_agent: ?[]const u8 = null,
    /// Where its requests go - WebDriver's proxy configuration. Explicit
    /// proxies only (docs/instances.md): a PAC file and auto-detection make
    /// `init` fail with error.NotSupported. Copied.
    proxy: Proxy = .system,
    /// WebDriver's acceptInsecureCerts: TLS certificates are not verified.
    accept_insecure_certs: bool = false,
    /// Which tabs have system focus (HTML 6.6.2; the user's ruling
    /// 2026-11-19, "Host decides, headless default"): every one, as headless
    /// Chrome's (the default), or only the tab the host activates - a host
    /// that renders narrows focus to the tab it shows, through
    /// `activateTab`.
    focus: FocusModel = .every_tab,
    /// Whether a platform object's freed state - its State block, and a
    /// node's NodeBase released at its teardown - is overwritten with the
    /// poison byte (runtime.ArenaAllocator.poison_freed), so a read after the
    /// free faults instead of finding the old bytes - and kept out of reuse
    /// for a while, so the poison is still there when a stale read comes
    /// (runtime.ArenaAllocator.quarantine_freed, lane uaf1). For the WPT
    /// bug-finding runner, which poisons its allocator's frees by default
    /// (the user, 2026-11-05); off by default - never in a product build. A
    /// Debug build poisons either way, without the quarantine.
    poison_freed_state: bool = false,
    /// Where the Browser's general memory comes from (allocator-hardening
    /// design 4.2): `.crane`, its heap's objects and bytes partitions
    /// (runtime.heap.general) - the default, and what every WPT run uses;
    /// or `.host`, the allocator `init` is given, for an embedder that must
    /// account the Browser's memory itself, giving up those partitions'
    /// hardening (as V8 takes an embedder's ArrayBuffer::Allocator). A test
    /// that injects allocation failures through the allocator it gives
    /// `init` asks for `.host`, so its failures reach the Browser's memory.
    general_memory: GeneralMemory = .crane,
    /// How many pages the back/forward cache keeps (back_forward_cache.zig):
    /// 8 by default - Firefox's desktop cap, for the whole Browser
    /// (back_forward_cache.zig `default_size` says why). 0 keeps none.
    back_forward_cache_size: usize = @import("back_forward_cache.zig").default_size,
    /// How long a page stays in the back/forward cache, in seconds: 600, as
    /// Blink (BackForwardCacheImpl::GetTimeToLiveInBackForwardCache).
    back_forward_cache_ttl_seconds: u64 = @import("back_forward_cache.zig").default_ttl_seconds,
    /// The Browser's HTTP cache (in memory, shared by its tabs, frames and
    /// workers): its byte cap - default 50 MiB, Chromium's in-memory
    /// backend's - and per-response cap - default an eighth of that, as
    /// Chromium and Gecko both derive it. A max_bytes of 0: no HTTP cache.
    http_cache: HttpCacheConfig = .{},
    /// The user's preferences its documents' media queries answer (Media
    /// Queries 5 section 12): prefers-color-scheme, -reduced-motion,
    /// -contrast, -reduced-transparency and forced-colors. The embedder's,
    /// never the operating system's (main's ruling icon2-1, 2026-11-29): the
    /// default is light, no-preference and no forced colors on every OS, and
    /// the console and the WPT runner keep it. Given to the platform as
    /// BrowserOptions.preferences (docs/platform-protocol.md 3.1, 6.10.4); a
    /// host's emulation (CDP Emulation.setEmulatedMedia) overrides it per tab.
    preferences: platform.UserPreferences = .{},
    /// The platform's own per-Browser options (docs/platform-protocol.md
    /// 3.2), given to the Browser's platform state: on the testing
    /// platform, the opt-in deterministic modes - a virtual clock
    /// (`virtual_clock`, `virtual_clock_wall_start_ms`) and a random seed
    /// (`random_seed`) - among others. Code meant for every platform leaves
    /// it `.{}`, which is real time and the engine's own entropy.
    platform: platform.PlatformBrowserOptions = .{},
    /// The memory limit of each of the Browser's agents' script, in bytes
    /// (engine.AgentOptions.memory_limit): its window agent's and every
    /// worker it starts - as Chrome's --js-flags=--max-old-space-size sizes
    /// every isolate of a renderer. Script that reaches it is killed and the
    /// Browser crashes (its window agent's) or the worker is killed (a
    /// worker's), never the process (GH #418). Null, the default: the
    /// engine's own ceiling, which it sizes from the machine's memory.
    js_memory_limit: ?usize = null,
    /// Whether the Browser's realms expose the testing APIs - the TestUtils
    /// Standard's TestUtils namespace, TestUtils.gc() (GitHub #601). Off by
    /// default: the Standard's section 3 lets them be enabled only "in
    /// testing configurations ... when a specific non-default preference is
    /// set", and a page that can force a full collection at will reaches
    /// collection-timing bugs from the web. A launch option, never a build:
    /// WPT runs the release build exactly and turns it on, as Gecko's WPT
    /// profile sets dom.testing.testutils.enabled (StaticPrefList.yaml,
    /// default false) and Chromium's WPT runs pass --js-flags=--expose-gc
    /// (V8's expose_gc, default false) to the shipped binary. crane's
    /// --enable-test-utils and the C API's enable_test_utils set it. Every
    /// realm of the Browser follows it (its scope's `test_utils`), its
    /// workers' included; a Browser made with a Profile must ask for the
    /// Profile's setting (error.ProfileTestUtilsDiffers).
    enable_test_utils: bool = false,

    pub const HttpCacheConfig = @import("fetch").network.NetworkContext.HttpCacheConfig;

    /// `focus`: every tab has system focus, or only the active one.
    pub const FocusModel = enum { every_tab, active_tab };

    pub const Proxy = union(enum) {
        /// The process's proxy settings (curl reads http_proxy, https_proxy
        /// and no_proxy from the environment). The default.
        system,
        /// No proxy.
        direct,
        /// A proxy per scheme and the hosts that bypass it.
        manual: @import("fetch").network.NetworkContext.Proxy.Manual,
        /// Chrome's proxy rules - `--proxy-server` / `--proxy-bypass-list`,
        /// CDP Target.createBrowserContext {proxyServer, proxyBypassList}
        /// (fetch/network/proxy_rules.zig). BORROWED until Browser.init
        /// returns: the network context keeps a copy.
        rules: *const @import("fetch").network.NetworkContext.ProxyRules,
        /// A proxy auto-config file's URL: not supported.
        pac: []const u8,
        /// Proxy auto-detection (WPAD): not supported.
        autodetect,
    };
};

/// Browser instance managing a single V8 isolate
pub const Browser = struct {
    /// What a host attached to the Browser's developer console receives
    /// (`attachDeveloperConsole`).
    pub const developer_console = @import("dom").developer_console;
    /// Why a Browser crashed (`crashed`).
    pub const CrashReason = host_events.CrashReason;

    allocator: std.mem.Allocator,
    /// The page's agent (engine.createAgent) - lives for the entire browser
    /// lifetime.
    agent: ?*engine.Agent,
    agent_host: *@import("html").agent_host.AgentHost,
    /// Current browsing context (V8 context + DOM)
    current_context: ?*Context,
    /// Browser configuration
    config: BrowserConfig,
    /// Whether the browser has been initialized
    initialized: bool,
    /// V8 event loop with timer support
    event_loop: ?*EventLoop,
    /// Whether isolate was created from a snapshot (affects context initialization)
    used_snapshot: bool,
    /// The user agent's cookie jar: one for every window, frame and worker
    /// this Browser runs - a supplement of its scope, which ends with it.
    /// Fetch sends and stores through it, and document.cookie and
    /// cookieStore read and write it; a realm reaches it through its
    /// settings object (dom.global_settings.cookieJarOf). Its change hook is
    /// the Browser's CookieStore listeners (dom.cookie_change_listeners).
    ///
    /// Reached from the Browser's window thread and every worker's: whoever
    /// reads or writes it holds its lock (CookieJar, "One jar serves every
    /// thread of a Browser").
    cookie_jar: *cookiestore.CookieJar,
    /// The Browser's scope: its per-Browser state, as supplements every realm
    /// of it reaches (ContextData.browser_scope; docs/instances.md rule 2) -
    /// its live workers (html.WorkerRegistry) - and the slab and arena every
    /// platform object of it comes from. Ends after every realm and every
    /// worker thread.
    scope: *runtime.BrowserScope,
    /// The tabs the host opened beside its first page (`createTab`), in the
    /// order they were made: each a page of its own (a Context) in a new
    /// browsing context group, whose realms are entered per call, as every
    /// realm is (engine.createWindowRealm), so that tabs end in any order.
    /// The first page stays `current_context`.
    tabs: std.ArrayListUnmanaged(*Context) = .empty,
    /// The tab the host last activated (`activateTab`), or the first page's.
    /// Every tab is focused and visible unless the host narrowed focus to its
    /// active tab (the tab-focus ruling, 2026-11-19; BrowserConfig.focus):
    /// then this tab alone has system focus.
    active_tab: ?TabId = null,
    /// The host's listeners: what the Browser tells its host as it happens
    /// (host_events).
    listeners: host_events.Listeners = .{},
    /// Each navigable's document's fetches in flight and its network
    /// idleness detector, whose milestones the listeners hear
    /// (network_idleness.zig; GitHub #529).
    network_idleness: NetworkIdleness,
    /// The Browser's fetch observer: what this thread's slot of its network
    /// context holds - the count's calls, then a fetch listener's
    /// (fetch_dispatch.zig, `setFetchListener`).
    fetch_dispatch: FetchDispatch,
    /// `announceCrash` has told the listeners (once).
    crash_announced: bool = false,
    /// Tabs whose navigations wait before their fetch until the host
    /// releases them (`createTab`'s hold_first_navigation, CDP's
    /// waitForDebuggerOnStart): the navigation observer's hold point
    /// (html.navigation.observer, N3), released by `releaseTab`.
    paused_tabs: std.ArrayListUnmanaged(TabId) = .empty,
    /// The open tabs the host has been told of (`tab_created`), so that
    /// each is told gone (`tab_destroyed`) exactly once.
    known_tabs: std.ArrayListUnmanaged(TabId) = .empty,
    /// The URL `createTab` is about to navigate the tab it is making to,
    /// for the call that makes it: the host hears its `tab_created` as the
    /// traversable is made, at about:blank, before that navigation starts
    /// (GitHub #535). BORROWED from `createTab`; null outside it.
    creating_tab_url: ?[]const u8 = null,
    /// Every tab a page opens from now on starts paused
    /// (`holdTabsOpenedByPages`; CDP Target.setAutoAttach
    /// {waitForDebuggerOnStart}).
    hold_page_tabs: bool = false,
    /// The agent's inspector client (installed at init when the engine has
    /// inspector_protocol), BORROWED by the engine for the agent's life.
    inspector_client: engine.InspectorClient = .{},
    /// The debugger asked its paused message loop to end
    /// (quitMessageLoopOnPause).
    debugger_quit: bool = false,
    /// Host evaluations awaiting a promise (`evaluateInTab` with
    /// await_promise): each is told its result when the promise settles, or
    /// that the Browser ended first.
    pending_evaluations: std.ArrayListUnmanaged(*PendingEvaluation) = .empty,
    /// A test build's hold on `runEventLoopBlocking` and
    /// `runEventLoopUntilIdle` (RunProbe), its type
    /// chosen in the field: `void` in any other build - no byte, no
    /// instruction, and nothing more for a release build to analyze ([ruling
    /// flk441-1]'s form).
    run_probe: if (builtin.is_test) RunProbe else void = if (builtin.is_test) .{} else {},

    /// A tab: its top-level traversable's browsing context id.
    pub const TabId = host_events.TabId;

    /// What a test build holds `runEventLoopBlocking` with (`run_probe`;
    /// named only in that field's test-build type): a thread held at the
    /// wait's named step - after its first clock read, before its first turn
    /// - as a thread descheduled on a loaded host is held there
    /// (tests/browser/flk444_run_event_loop_blocking_test.zig, GH #444).
    pub const RunProbe = struct {
        /// Called with the call's `timeout_ms` at that step, on the
        /// Browser's thread. Set before the call.
        before_first_turn: ?RunHold = null,
    };

    /// `RunProbe.before_first_turn`.
    pub const RunHold = struct {
        context: *anyopaque,
        call: *const fn (context: *anyopaque, timeout_ms: u64) void,
    };

    fn logHeapAllocCallback(_: ?*anyopaque, partition: runtime.heap.PartitionId, size: usize, address: usize) void {
        platform.logHeapAlloc(platform.heap_zone_tag_base + @backingInt(partition), size, address);
    }

    fn logHeapFreeCallback(_: ?*anyopaque, partition: runtime.heap.PartitionId, address: usize) void {
        platform.logHeapFree(platform.heap_zone_tag_base + @backingInt(partition), address);
    }

    /// The Darwin `malloc_logger` observer `Browser.init` installs when built
    /// with `-Dheap-alloc-log=true` (`[V2] D8`, Batch C item 5; zero cost when
    /// false). Parameterized so tests pin both build configurations in one binary.
    pub fn defaultAllocObserver(comptime enabled: bool) ?runtime.heap.AllocObserver {
        if (!enabled) return null;
        return .{
            .on_alloc = logHeapAllocCallback,
            .on_free = logHeapFreeCallback,
        };
    }

    /// The level of the line a Browser logs when its heap got a rung below
    /// the full one (`init`, after `reserveHeap`): a diagnostic for the
    /// person reading a run's log, and a line below its reader's log level
    /// is never written (docs/lessons/debugging-a-diagnostic-below-the-
    /// consumer-s-log-level-does.md), so the WPT runner asserts at compile
    /// time that it logs this level (tests/wpt_runner/main.zig). The gate
    /// does not read the line: it reads `heapRung` from each journal record
    /// (audit report-B H1).
    pub const heap_rung_log_level: std.log.Level = .warn;

    /// The rung of the heap's reservation ladder this Browser got
    /// (runtime.BrowserScope.Heap.Rung; null: no heap - a platform with no
    /// address space to reserve). Below `.full` its general memory is the
    /// host allocator's, not its heap's pools (`init`). The WPT runner
    /// records it with every file (journal.Record.heap_rung), and the
    /// bug-finding gate fails a run whose Browsers fell off the full rung
    /// (tests/wpt_runner/build_compare.zig `HeapRungs`; allocator-hardening
    /// design 10.2).
    pub fn heapRung(self: *const Browser) ?runtime.BrowserScope.Heap.Rung {
        const reserved = self.scope.heap orelse return null;
        return reserved.rung;
    }

    /// Initialize a new Browser instance
    ///
    /// Creates a V8 isolate that will be reused across all navigations.
    /// The isolate is only destroyed when the browser is deinitialized.
    ///
    /// If a V8 snapshot is available, uses it for fast isolate startup (~2ms vs ~40ms).
    /// Note: The snapshot contains V8 builtins only. WebIDL interfaces are registered
    /// at runtime on each context creation.
    pub fn init(allocator: std.mem.Allocator, config: BrowserConfig) !*Browser {
        const browser = try make(allocator, config);
        // From here the Browser owns everything it made. A first page that
        // cannot be made ends it as `deinit` ends every Browser, in the same
        // order: what was made of the page (its realm, its traversable), the
        // lists its record holds (the tab id the page's creation reported),
        // its loop, its agent, its scope, its Profile. `make`'s errdefers
        // undo only `make`'s steps: run for a failed navigate, they left the
        // record's lists, and a page whose load failed with its realm, in the
        // heap (GH #313; lesson debugging-end-cleanup-at-the-ownership-
        // transfer).
        errdefer browser.deinit();
        // Always create initial about:blank context - a real browser always has a window/document
        // Then navigate to initial URL if specified
        const initial_url = config.initial_url orelse "about:blank";
        try browser.navigate(initial_url, .window);
        return browser;
    }

    /// A Browser with everything but its first page (`init` opens it): each
    /// step's failure undoes what the steps before it made.
    fn make(allocator: std.mem.Allocator, config: BrowserConfig) !*Browser {
        // What every Browser shares - the engine, the snapshot, every hook -
        // is the process's, started once before any Browser (process.zig). A
        // host that has not started it gets it started here, for the
        // process's life.
        // Explicit proxies only (docs/instances.md, the user's decision).
        switch (config.proxy) {
            .pac, .autodetect => return error.NotSupported,
            else => {},
        }
        // A Profile's profile directory is the Profile's - its lock, stores,
        // writer and timers (lane conc1 B5c-1): a Browser of it names that
        // directory or none.
        if (config.profile) |profile| if (config.profile_dir) |dir| if (!profile.hasDirectory(dir)) return error.ProfileDirectoryDiffers;
        // The same for the testing APIs (GitHub #601): the realms a Profile
        // hosts - its shared and service workers - serve every Browser of
        // it, so its Browsers ask for its setting (Profile.Options
        // .enable_test_utils), which crane and CDP give both from one
        // command line.
        if (config.profile) |profile| if (profile.scope.test_utils != config.enable_test_utils) return error.ProfileTestUtilsDiffers;
        Process.ensureStarted(.{ .snapshot_path = config.snapshot_path }) catch return error.V8InitFailed;
        // A Profile's network is configured once, by its first Browser, and a
        // Browser that asks for other options is refused here, before
        // anything of it is made (lane conc1 B5b; NetworkContext
        // .configureShared, error.ProfileNetworkDiffers).
        if (config.profile) |profile| try (try profile.scope.of(@import("fetch").network.NetworkContext)).configureShared(networkOptions(config, null));

        // The platform objects of this Browser, and their side tables, come
        // from its own scope (made below, before its first realm), never from
        // another Browser's: nothing process-wide is started here.

        // Agents are made from the process's snapshot, unless this Browser
        // asked for none (an empty snapshot_path).
        const no_snapshot = if (config.snapshot_path) |path| path.len == 0 else false;
        const from_snapshot = Process.hasSnapshot() and !no_snapshot;
        if (config.log_performance) {
            std.log.info("Browser starting {s} a snapshot", .{if (from_snapshot) "from" else "without"});
        }

        // HTML "obtain a similar-origin window agent": [[CanBlock]] false -
        // Atomics.wait() throws a TypeError rather than freezing the page's
        // one thread, as Blink's main thread does; a dedicated worker's agent
        // keeps it - and the host's hooks (window_agent_hooks).
        // The Browser's scope, which its realms carry, and its platform
        // state (docs/platform-protocol.md section 3), before its agent and
        // its event loop: the agent takes the Browser's clock and the seed
        // of its random stream, the loop its clock (platform.browserClock,
        // platform.fillBrowserRandom) - the testing platform's opt-in
        // virtual clock and seed, or none: the engine's own clock and
        // entropy, exactly as before. Ended after the agent and the loop,
        // here as in `deinit`.
        // The Profile it shares, held for its life - let go after its scope
        // ended (`deinit`), which is after every listener of it stopped.
        if (config.profile) |profile| profile.retain();
        errdefer if (config.profile) |profile| profile.release();
        const scope = try allocator.create(runtime.BrowserScope);
        errdefer allocator.destroy(scope);
        scope.* = runtime.BrowserScope.init(allocator);
        errdefer scope.deinit();
        // Before its first supplement: the profile-owned ones are the
        // Profile's from the start.
        if (config.profile) |profile| scope.profile = profile.scope;
        // The testing APIs (GitHub #601), before its first realm: every realm
        // of the Browser - its workers' too - reads its scope's switch as its
        // namespaces are installed (runtime.ContextData.exposesTestUtils).
        scope.test_utils = config.enable_test_utils;
        // The config turns the poison on, never off: a Debug build's scope
        // poisons already (runtime.BrowserScope.poisonsFreedStateByDefault).
        // And with it the heap's bug-finding detection, which no default
        // turns on (runtime.heap.Config.bug_finding: an 8 MiB quarantine,
        // inaccessible freed State spans, allocation sites), set before the
        // heap starts below.
        if (config.poison_freed_state) {
            scope.arena.poison_freed = true;
            scope.arena.quarantine_freed = true;
        }
        // The Browser's receiver for platform events first: the platform's
        // observers (memory pressure) report through it from threads of
        // their own, from the moment the platform state exists until it
        // ends, so it is the scope's earlier supplement and ends after it.
        // It has no loop to post to until `attach`, below.
        const platform_events = try @import("platform_events.zig").make(scope);
        const browser_platform = @import("html").platform_state.createWith(scope, &.{
            .platform = config.platform,
            // A Profile's Browser opens no directory: its stores are the Profile's.
            .profile_dir = if (config.profile == null) if (config.profile_dir) |dir| platform.Str.from(dir) else null else null,
            .preferences = config.preferences,
        }, platform_events.eventSink()) catch |err| return switch (err) {
            // Another live Browser holds the profile directory.
            error.Busy => error.ProfileInUse,
            else => err,
        };
        const browser_clock = platform.browserClock(browser_platform);
        var random_seed: u64 = undefined;
        const seeded = platform.fillBrowserRandom(browser_platform, std.mem.asBytes(&random_seed));
        // The Browser's heap: one reservation of address space, named as
        // this scope's (runtime.BrowserScope.reserveHeap), its generations
        // seeded from the Browser's stream after the agent's seed is drawn,
        // so a seeded run replays both. A Browser that cannot reserve fails
        // here, cleanly; the scope's end releases it, last.
        try scope.reserveHeap(platform, browser_platform);
        // Wire Darwin `malloc_logger` callouts when built with
        // `-Dheap-alloc-log=true` (`[V2] D8`, Batch C item 5; zero cost when
        // false, matching tools/gc_bench.zig).
        if (comptime defaultAllocObserver(runtime.heap.heap_alloc_log_enabled)) |observer| {
            if (scope.existingHeapEngine()) |eng| eng.setAllocObserver(observer);
        }
        // The Browser's end reports what is still alive in its heap, where
        // the heap records sites (Debug builds, the bug-finding run).
        scope.report_heap_leaks = true;
        // A rung below the full one (RLIMIT_AS, a sanitizer's address map)
        // has no objects range: its objects partition shares the cage
        // (runtime.heap.Engine.init; the integrator's ruling, 2026-11-23).
        if (scope.heap) |reserved| if (reserved.rung != .full) {
            if (comptime std.log.logEnabled(heap_rung_log_level, .browser)) std.options.logFn(heap_rung_log_level, .browser, "the Browser's heap got the {t} rung: its objects partition is in the cage's upper half", .{reserved.rung});
        };
        // The Browser's general memory (allocator-hardening batch B): from
        // here on its agent, its realms, its tables and its states allocate
        // from its heap's objects and bytes partitions, when the platform
        // selects Crane's pools (platform.general_memory == .crane_pools),
        // the rung has them (runtime.heap.general), and the embedder did not
        // ask for `.host`; otherwise general memory stays on the host's
        // allocator (design 4.2). The host's allocator keeps only the
        // Browser's own record and its scope, made before and ended after.
        if (scope.heap) |reserved| if (platform.general_memory == .crane_pools and reserved.general_pools and config.general_memory == .crane) {
            // The window agent's: its cache serves this thread - the
            // Browser's, which its window agent runs on - without a lock
            // (runtime.heap.AgentCache); another thread's call through it
            // takes the shared path.
            const window_cache = try (try scope.heapEngine()).attachAgent();
            scope.useGeneralAllocator(window_cache.allocator());
        };
        // Its cache of its Profile's heap (GH #413, lane conc1, [ruling
        // conc1-58]), on this thread, when the Profile's memory is a general
        // heap: the Profile's state this Browser's thread works on is made
        // and freed through it with no lock. Detached in `deinit`, before the
        // Profile is let go; a call through it after that takes the shared
        // path, so nothing stored depends on this Browser living.
        if (config.profile) |profile| if (profile.scope.general) if (runtime.heap.general.engineOf(profile.scope.allocator)) |profile_engine| {
            scope.profile_cache = try profile_engine.attachAgent();
        };
        errdefer if (scope.profile_cache) |cache| {
            cache.engine.detachAgent(cache);
            scope.profile_cache = null;
        };
        const memory = scope.allocator;

        const agent_host = try memory.create(@import("html").agent_host.AgentHost);
        agent_host.* = @import("html").agent_host.AgentHost.init(memory);
        errdefer {
            agent_host.deinit();
            memory.destroy(agent_host);
        }
        // The memory limit of every worker agent the Browser starts, read as
        // each is made (html.worker_host.AgentMemoryLimit; GH #418); its window
        // agent's is given below.
        if (config.js_memory_limit) |bytes| (try scope.of(@import("html").worker_host.AgentMemoryLimit)).bytes = bytes;
        // The loop's cross-thread sink, made before the agent so the agent is
        // made with it (GH #469): a task the engine posts for the agent from
        // another thread - the collection a memory-pressure notice asks for
        // (the cage budget's nudge, GH #422), an Atomics.waitAsync a worker's
        // notify resolves - wakes the Browser's loop; without it the task
        // waited for the loop's next wake of its own. A worker's loop exists
        // before its agent and gives it the same (html/worker_host.zig). The
        // agent takes a reference of its own (protocol_agents.createAgent,
        // released at its end); the loop takes this one
        // (EventLoop.initWithClockAndSink). From the host's memory: its
        // holders may release it after the Browser ended (EventLoop.initWithClock).
        const loop_sink = try runtime.TaskSink.create(scope.host_allocator);
        // The agent's host and host state: the Browser's AgentHost.
        const agent = engine.createAgent(@import("dom").agent_hosts.agentOptions(agent_host, .{
            .can_block = false,
            .from_snapshot = from_snapshot,
            .hooks = &window_agent_hooks,
            .allocator = memory,
            // A collected node's teardown is queued here, for the event loop
            // to run between tasks (runtime.gc.DeferredTeardown).
            .deferred_teardown = &agent_host.deferred_teardown,
            // The Browser's DOM, which its engine is told about as it grows
            // and shrinks (runtime.gc.ExternalMemory).
            .external_memory = &scope.dom_memory,
            // Date reads the Browser's clock when it has one of its own.
            .clock = if (browser_clock.wall_now) |wall_now| .{ .context = browser_clock.context, .wall_now = wall_now } else null,
            // Math.random replays from the Browser's stream when it has one.
            .random_seed = if (seeded) random_seed else null,
            // The agent's memory limit (GH #418).
            .memory_limit = config.js_memory_limit,
            // Its wake from other threads (GH #469).
            .engine_task_sink = loop_sink,
        })) catch {
            loop_sink.release();
            return error.V8InitFailed;
        };

        // What the agent really is: one asked for the snapshot is made without
        // it while the process's live isolates were made without it (V8 keeps
        // one read-only heap per process; the engine says so at warn), and
        // its realms are then made afresh rather than failing a restore each.
        const restored = engine.agentRestoredFromSnapshot(agent);
        return initBrowserWithAgent(memory, agent, agent_host, restored, config, scope, browser_clock, loop_sink);
    }

    /// The network options `config` asks for (NetworkContext.Options), its
    /// trust store reading `browser_platform` (null: the host's view, or a
    /// Profile's store platform, NetworkContext.shareIn).
    fn networkOptions(config: BrowserConfig, browser_platform: ?*platform.BrowserPlatform) @import("fetch").network.NetworkContext.Options {
        return .{
            .ca_bundle_path = config.ca_bundle_path,
            .platform = browser_platform,
            .user_agent = config.user_agent,
            .proxy = switch (config.proxy) {
                .system => .system,
                .direct => .direct,
                .manual => |manual| .{ .manual = manual },
                .rules => |rules| .{ .rules = rules },
                .pac, .autodetect => invariant.fail(@src(), "init refused pac and autodetect proxies"),
            },
            .accept_insecure_certs = config.accept_insecure_certs,
            .http_cache = config.http_cache,
        };
    }

    /// Complete browser initialization with its agent.
    fn initBrowserWithAgent(
        allocator: std.mem.Allocator,
        agent: *engine.Agent,
        agent_host: *@import("html").agent_host.AgentHost,
        used_snapshot: bool,
        config: BrowserConfig,
        scope: *runtime.BrowserScope,
        browser_clock: platform.BrowserClock,
        loop_sink: *runtime.TaskSink,
    ) !*Browser {
        errdefer engine.destroyAgent(agent);

        // The agent's event loop, with its timers (the host's), and the sink
        // its agent was made with (GH #469): the loop takes `loop_sink`'s
        // reference; until it has, a failure releases it here.
        const event_loop = allocator.create(EventLoop) catch |err| {
            loop_sink.release();
            return err;
        };
        errdefer allocator.destroy(event_loop);
        event_loop.* = EventLoop.initWithClockAndSink(agent, allocator, browser_clock, loop_sink) catch |err| {
            loop_sink.release();
            return err;
        };
        // A start that fails from here ends the loop it made - its timers,
        // its sink, what was queued - before the agent ends (GH #310).
        errdefer event_loop.deinit();
        // The agent's deferred teardown queue, which the loop runs between
        // tasks, and its fetches, which the loop pumps.
        event_loop.deferred_teardown = &agent_host.deferred_teardown;
        event_loop.fetches = &agent_host.fetches;
        // The agent killed - at its memory limit (GH #418; `crashed`), or by
        // its host at shutdown (BrowserHost.endPages, GH #161): the loop runs
        // and waits for nothing more, nor does a pause.
        event_loop.agent_killed = &agent_host.killed;
        if (scope.of(runtime.BrowserPause)) |pause| pause.agent_killed = &agent_host.killed else |_| {}
        // The Browser's heap: its quarantine runs while the loop runs a
        // task, and its empty spans go back when the loop is idle
        // (allocator-hardening batch A).
        event_loop.heap = scope.existingHeapEngine();
        // The pause a CPU throttle's debt is paid in (EventLoop.throttleAfterWork).
        event_loop.pause = scope.of(runtime.BrowserPause) catch null;
        // The cached localStorage areas the end of each task checkpoints,
        // once the Browser makes them (GH #413, lane conc1 #413-5b).
        event_loop.storage_checkpoint = &scope.storage_checkpoint;
        // Platform events become this loop's tasks from now on
        // (platform_events.zig); a Browser that fails to start lets go.
        if (@import("platform_events.zig").of(scope)) |platform_events| {
            platform_events.attach(event_loop);
            // A heap partition past 90% of its address space is answered as
            // critical memory pressure (runtime.heap, design 5.4).
            if (scope.existingHeapEngine()) |heap| heap.pressure_hook = .{ .context = platform_events, .call = @import("platform_events.zig").PlatformEvents.heapPressure };
        }
        errdefer if (@import("platform_events.zig").of(scope)) |platform_events| platform_events.detach();

        // The user agent's cookie jar, and the CookieStores that hear it:
        // the listeners are its change hook from before any realm can change
        // it. (The jar first: supplements end in reverse, so the listeners
        // go before the jar they hear.)
        const cookie_jar = try scope.of(cookiestore.CookieJar);
        (try scope.of(@import("dom").cookie_change_listeners.CookieChangeListeners)).hearJar(cookie_jar);
        // A Browser made with a Profile hears the other Browsers' changes to
        // its shared local storage, for the storage event (lane conc1 B3;
        // dom.storage_events): on its window thread, through its loop's
        // sink, from before any realm can change the storage until its end.
        if (config.profile != null) {
            const user_agent_storage = try scope.of(@import("storage").UserAgentStorage);
            if (user_agent_storage.shared) (try scope.of(@import("dom").storage_events.Relay)).hearIn(user_agent_storage, scope, event_loop.taskSink());
        }
        // The Browser's network: its connections, its TLS options, its
        // WebSocket gate - every request of its realms carries it. A
        // Profile's when the Browser shares one, configured at the start
        // (`init`, lane conc1 B5b).
        const network = try scope.of(@import("fetch").network.NetworkContext);
        if (config.profile == null) try network.configure(networkOptions(config, if (scope.existing(@import("html").platform_state.PlatformState)) |state| state.browser else null));
        // What a response's Clear-Site-Data header clears: this Browser's
        // state, never another's (src/browser/clear_site_data.zig) - or,
        // when it shares a Profile, the Profile's Browsers' (the Profile's
        // handler, Profile.create), this one among them until its end.
        if (config.profile == null) network.site_data = @import("clear_site_data.zig").clearerFor(scope);
        const site_data_browsers = if (config.profile != null) try scope.of(@import("clear_site_data.zig").ProfileBrowsers) else null;
        if (site_data_browsers) |browsers| try browsers.attach(scope);
        errdefer if (site_data_browsers) |browsers| browsers.detach(scope);

        // The profile's stores (D6, the user's ruling 2026-11-21): a Browser
        // given a profile directory persists its web state there, its
        // platform state's stores (profile_stores.zig); one with none keeps
        // it in memory, as before.
        if (scope.existing(@import("html").platform_state.PlatformState)) |state| {
            if (state.browser) |browser_platform| {
                // IndexedDB keeps its databases in the platform's stores in
                // both modes (approved 8:44 PM ET) - a Profile's in its
                // store platform, which Profile.create attached (lane conc1
                // B3).
                if (config.profile == null) try @import("profile_stores.zig").attachPlatform(scope, browser_platform);
                if (config.profile == null) if (config.profile_dir) |profile_dir| try @import("profile_stores.zig").attach(scope, browser_platform, event_loop, profile_dir);
            }
        }

        // The back/forward cache, on the Browser's loop, as configured.
        (try scope.of(@import("back_forward_cache.zig").BackForwardCache)).configure(event_loop, config.back_forward_cache_size, config.back_forward_cache_ttl_seconds);

        // The Browser's own record: the host's, as its scope is (ended after
        // the heap).
        const browser = try scope.host_allocator.create(Browser);
        errdefer scope.host_allocator.destroy(browser);

        browser.* = Browser{
            .allocator = allocator,
            .agent = agent,
            .agent_host = agent_host,
            .current_context = null,
            .config = config,
            .initialized = true,
            .event_loop = event_loop,
            .used_snapshot = used_snapshot,
            .cookie_jar = cookie_jar,
            .scope = scope,
            .network_idleness = .init(allocator),
            .fetch_dispatch = undefined,
        };

        // The Browser's navigation observer (html.navigation.observer): its
        // one slot, set once to the Browser's own dispatcher, which fans each
        // milestone out to the host's listeners (host_events) and answers
        // the hold point for paused tabs.
        const navigables = try scope.table(.navigables, html_mod.Navigables);
        navigables.observer = .{ .context = browser, .notify = notifyMilestone, .hold_first_navigation = holdsNavigation };
        // And its document-start hook (html.navigation.document_start): the
        // host's scripts for each new document, fanned out the same way.
        navigables.document_start = .{ .context = browser, .run = runDocumentStart };
        // And its user prompt hook (html.navigation.user_prompts): each
        // simple dialog's opening and closing.
        navigables.user_prompts = .{ .context = browser, .opening = dialogOpening, .closed = dialogClosed };
        // And its new-window hook (html.navigation.window_open).
        navigables.window_open = .{ .context = browser, .opened = windowOpened };
        // And its file chooser hook (html.navigation.file_chooser).
        navigables.file_chooser = .{ .context = browser, .opening = fileChooserOpening };
        // And its first-touch hook for frames on their initial about:blank.
        navigables.frame_touched = .{ .context = browser, .touched = frameTouched };
        // And its fetch observer (fetch.network.observer: this thread's slot
        // of its network context), set once to its own dispatcher: each
        // fetch's start and end counted for its document's network
        // idleness, and every call passed on to its fetch listener
        // (DevTools) while it has one (fetch_dispatch.zig; GitHub #529).
        browser.fetch_dispatch = .{ .idleness = &browser.network_idleness };
        try network.setObserver(browser.fetch_dispatch.observer());
        errdefer network.clearObserver();
        // The agent's inspector client (the engine protocol's
        // inspector_protocol): Runtime.runIfWaitingForDebugger releases the
        // tab's start hold, a debugger pause runs the Browser's nested
        // message loop (runtime.BrowserPause, policy .debugger), and the DOM's
        // objects get Blink's RemoteObject subtypes and descriptions
        // (inspector_values.zig: a node is subtype "node").
        if (comptime engine.capabilities.inspector_protocol != .unsupported) {
            browser.inspector_client = .{
                .host = browser,
                .runIfWaitingForDebugger = inspectorRunIfWaiting,
                .runMessageLoopOnPause = inspectorRunMessageLoopOnPause,
                .quitMessageLoopOnPause = inspectorQuitMessageLoopOnPause,
                .valueSubtype = @import("inspector_values.zig").valueSubtype,
                .descriptionForValueSubtype = @import("inspector_values.zig").description,
            };
            engine.installInspectorClient(agent, &browser.inspector_client);
        }

        return browser;
    }

    /// Deinitialize the browser and release all resources
    ///
    /// This destroys the V8 isolate and all associated contexts.
    /// What the profile's stores have pending is written first
    /// (profile_stores.flush).
    pub fn deinit(self: *Browser) void {
        // Every worker thread of this Browser ends first - terminated, then
        // joined - before the page's teardown and before the runtime's
        // allocators go: the slab and arena every platform object comes from
        // must outlive every thread (workers design 2.4). What the workers
        // posted to this loop since is dropped with it.
        if (self.scope.existing(@import("html").WorkerRegistry)) |registry| {
            registry.terminateAll();
            registry.joinAll();
        }
        // The pages the back/forward cache keeps leave first: their realms
        // are children of the page's (which would end them), and their
        // eviction needs the loop, which ends below.
        @import("back_forward_cache.zig").evictAllIn(self.scope);
        // Then its popups: "destroy a top-level traversable" for each - its
        // documents destroyed, its realm ended - before the page. A popup is
        // the Browser's, no realm's child, so the page's end would leave its
        // realm alive for the agent's end (dom.auxiliary_navigables.Popups).
        @import("dom").auxiliary_navigables.closeAll(self.scope);
        // The host evaluations still awaiting a promise are told the Browser
        // ended first, while the agent lives (their reactions are dropped
        // with it).
        self.failPendingEvaluations();
        // The tabs the host opened, the last made first: "destroy a
        // top-level traversable" for each, as for the first page below - no
        // unload, as at every Browser's end (BiDi's removeUserContext closes
        // without prompting). Every realm is entered per call, so they end in
        // any order, the first page's too.
        while (self.tabs.pop()) |ctx| {
            if (ctx.browsing_context) |bc| @import("dom").navigables.destroyDocumentsAtBrowserEnd(bc);
            ctx.deinit();
            self.allocator.destroy(ctx);
        }
        self.tabs.deinit(self.allocator);
        self.paused_tabs.deinit(self.allocator);
        // What the pages' end tells the host from here on reaches nobody.
        self.listeners.deinit(self.allocator);
        self.listeners = .{};
        // Destroy current context if any
        if (self.current_context) |ctx| {
            // HTML "destroy a top-level traversable" step 2: "destroy a
            // document and its descendants" - every frame's document is
            // destroyed and its fetches aborted before the realms end
            // (dom.navigables.destroyDocumentsAtBrowserEnd).
            if (ctx.browsing_context) |bc| @import("dom").navigables.destroyDocumentsAtBrowserEnd(bc);
            ctx.deinit();
            self.allocator.destroy(ctx);
            self.current_context = null;
        }
        // The page's fetches still in flight release what they hold - a
        // promise, and through it the realm - while the isolate lives.
        _ = self.agent_host.fetches.sweep();

        // No script of this Browser runs from here: its localStorage writes
        // still in its cached areas' records reach the Profile's shared
        // areas now, told to the other Browsers while this one's Relay still
        // hears, and the scope's slot is cleared before the scope frees the
        // areas (dom.storage_checkpoint; GH #413, lane conc1 #413-5b,
        // [ruling conc1-71]). A crashed Browser's too: what its script wrote
        // before the kill is kept, whatever step the kill ended (EventLoop.
        // endOfTask; GH #418, [ruling oom418-18]).
        @import("dom").storage_checkpoint.finish(self.scope);

        // What the profile's stores still have pending is written now
        // (profile_stores.zig; Chromium LocalStorageImpl::ShutDown), while
        // the event loop and the platform state live; nothing without a
        // profile directory.
        @import("profile_stores.zig").flush(self.scope);

        // Its fetch observer goes, then its network idleness - its checks
        // cancelled while the loop lives: a fetch that ends from here on (a
        // keepalive request kept until its agent's end) reaches nobody
        // (GitHub #529).
        if (self.scope.existing(@import("fetch").network.NetworkContext)) |network| network.clearObserver();
        self.network_idleness.deinit();

        // Cleanup event loop. Platform events stop becoming its tasks first:
        // the platform's observers post until the platform state ends,
        // below, and a post from now on finds no loop. So do the other
        // Browsers' storage changes (lane conc1 B3): the relay stops hearing
        // its Profile's storage before the loop's sink goes.
        if (@import("platform_events.zig").of(self.scope)) |platform_events| platform_events.detach();
        if (self.scope.existing(@import("dom").storage_events.Relay)) |relay| relay.stop();
        // Its Profile's network outlives it (lane conc1 B5b): a response's
        // Clear-Site-Data no longer reaches this Browser, and its thread's
        // fetch observer goes, whatever its DevTools did - the OS may give
        // the thread's id to a later Browser of the Profile.
        if (self.config.profile != null) {
            if (self.scope.existing(@import("clear_site_data.zig").ProfileBrowsers)) |browsers| browsers.detach(self.scope);
            if (self.scope.existing(@import("fetch").network.NetworkContext)) |network| network.clearObserver();
            // Its pages left their Profile's shared workers' owner sets at
            // their ends; none keeps this Browser's scope or loop past it
            // (lane conc1 B6a-1).
            if (self.scope.existing(@import("html").worker_host.SharedWorkerManager)) |manager| _ = manager.removeOwnersIn(self.scope);
        }
        if (self.event_loop) |event_loop| {
            event_loop.deinit();
            self.allocator.destroy(event_loop);
        }

        if (self.agent) |agent| {
            // Release queued handles while the agent exists; AgentHost outlives it.
            self.agent_host.releasePendingCustomElements();
            // The agent runs no more script: its node wrappers end now, each
            // one's reference let go, so the drain below frees the trees
            // only wrappers held and the sweep after it finds no node a
            // wrapper still points at (engine.releaseNodeWrappers; the
            // wrapper redesign's P2: a node's wrapper is its agent's, and its
            // realm's end no longer lets it go).
            engine.releaseNodeWrappers(agent);
            // No node waits for its deferred teardown: each realm's end
            // (current_context's, above) drained its own, and what the counts
            // queued after - a holder its realm's teardown released - goes
            // now (refcount step 7; a retired realm's trees are left to the
            // sweep below). The sweep frees what is left of the DOM without
            // teardowns, so a node still queued would be torn down after it.
            self.agent_host.deferred_teardown.drainAll();
            invariant.assert(self.agent_host.deferred_teardown.isEmpty(), @src());
            // Every node the counts could free is freed: what is left is a
            // tree something still holds at the agent's end - a leak the
            // sweep below hides (refcount design step 7, decision D9).
            _ = @import("dom").refcount_teardown.agentEnded(self.scope, &self.agent_host.deferred_teardown);
            // IMPORTANT: Clean up orphaned DOM nodes BEFORE the agent ends!
            // DOM node internal states may use the agent's allocator, which
            // its end frees. Every type's side table of THIS Browser is swept
            // (dom.teardown_sweeps) - never another Browser's.
            @import("dom").teardown_sweeps.runAll(self.scope);

            // The agent's inspector client points at this Browser: gone
            // before the agent ends.
            if (comptime engine.capabilities.inspector_protocol != .unsupported) engine.installInspectorClient(agent, null);
            // Release the rejection tracker's promise handles - this agent's,
            // on its host, and no other Browser's - while the agent that
            // owns them still exists.
            @import("html").rejected_promises.releaseAgent(agent);

            // The end of the agent (engine.destroyAgent): its hooks forgotten,
            // the engine's per-isolate and per-thread state torn down in
            // order, its garbage collected, its isolate disposed.
            engine.destroyAgent(agent);
            self.agent_host.deinit();
            self.allocator.destroy(self.agent_host);

            // Every Window is gone now, so the browsing contexts their
            // containers retired while a Window might still read them
            // (BrowsingContext.discard) can finally be freed - this
            // Browser's, never another's.
            if (@import("dom").browser_state.existingNavigablesIn(self.scope)) |navigables| navigables.freeRetired();
        }

        // The Browser's scope: every realm and every worker thread is gone,
        // and every agent's fetches with its host. Its supplements end - its
        // network context closes its connections (each HTTP/2 one with a
        // GOAWAY), its own and no other Browser's - then its side tables
        // (what their entries still hold of the engine is released without
        // it), then its slab and arena - every platform object of this
        // Browser, and none of another's - and last its heap's reservation.
        // Its platform state ends first.
        // The host's allocator made the scope and this record; everything
        // else of the Browser is its heap's, ended with the scope.
        const host_allocator = self.scope.host_allocator;
        // Its cache of the Profile's heap outlives the scope's end, whose
        // supplements free what they hold of the Profile through it; it goes
        // before the Profile does (GH #413, [ruling conc1-58]).
        const profile_cache = self.scope.profile_cache;
        self.known_tabs.deinit(self.allocator);
        @import("html").platform_state.destroy(self.scope);
        self.scope.deinit();
        host_allocator.destroy(self.scope);
        if (profile_cache) |cache| cache.engine.detachAgent(cache);
        // Its Profile, last: the scope's listeners heard the Profile's jar
        // until the scope ended. Another Browser may keep it alive.
        const profile = self.config.profile;

        self.initialized = false;
        host_allocator.destroy(self);
        if (profile) |held| held.release();
    }

    /// Navigation options
    pub const NavigateOptions = struct {
        /// Leave the new traversable on its initial about:blank document:
        /// the caller loads it (Context.loadPage, Context.loadHTML).
        skip_load: bool = false,
    };

    /// Open `url` in a FRESH top-level traversable - a new tab, the page
    /// before it closed: the Browser's page ends (its realm, its traversable)
    /// and a new one is made, as HTML "create a fresh top-level traversable"
    /// does: "create a new top-level traversable" - a browsing context and
    /// its initial about:blank document of a new opaque origin, in a realm of
    /// its own (Context.init) - then HTML "navigate" of it to `url` with user
    /// involvement "browser UI" (Context.loadPage), waited for until the
    /// page's document has committed and its parser has run as far as it
    /// can (Context.loadByNavigating). Storage, cookies and the
    /// HTTP cache are the Browser's and persist. To navigate the page the
    /// Browser shows instead - its session history kept - `navigateInPlace`.
    pub fn navigate(self: *Browser, url: []const u8, context_type: context_mod.ContextType) !void {
        return self.navigateWithOptions(url, context_type, .{});
    }

    /// Navigate to a URL with options
    pub fn navigateWithOptions(
        self: *Browser,
        url: []const u8,
        context_type: context_mod.ContextType,
        options: NavigateOptions,
    ) !void {
        const agent = self.agent orelse return error.NotInitialized;

        // Destroy current context if any
        var replaced_tab: ?TabId = null;
        if (self.current_context) |old_ctx| {
            // The pages the back/forward cache keeps for the page that ends
            // leave with it, first (Context.deinit evicts its own
            // traversable's), and so do those of every popup it opened, whose
            // realms descend from its realm (`evictPagesOpenedFrom`); another
            // tab's stay restorable (lane bfh1, GitHub #534: a host page's own
            // pages are cached too now).
            if (old_ctx.browsing_context) |old_bc| self.evictPagesOpenedFrom(old_bc);
            // HTML "close a top-level traversable" for the page the fresh one
            // replaces - its tab closes - before it is destroyed: beforeunload
            // (checking if unloading is canceled), then pagehide and unload,
            // children first ("definitely close" step 3; life1's audit N7).
            // It was destroyed without them, which no browser does to a tab
            // it closes. A shown prompt the user answered "stay" leaves the
            // page as it is.
            if (unloadHostPage(old_ctx, .prompt) == .canceled) return error.CloseCanceled;
            replaced_tab = if (old_ctx.browsing_context) |bc| bc.id else null;
            old_ctx.deinit();
            self.allocator.destroy(old_ctx);
            self.current_context = null;
            // Fetch's "terminate a fetch group" for the page that ended, now
            // rather than at the next turn's pump.
            _ = self.agent_host.fetches.sweep();

            // Drain all pending timer close callbacks first
            // When timers are cancelled in Context.deinit(), libuv schedules close callbacks.
            // These MUST be processed before GC can clean up timer-related V8 objects.
            if (self.event_loop) |event_loop| {
                _ = event_loop.drainCloseCallbacks();
            }

            // The page was let go: what it held is garbage now, and the
            // engine collects it before the next page's realm is made
            // (engine.notifyMemoryPressure .critical - on V8,
            // Isolate::MemoryPressureNotification(kCritical): one full
            // collection, a second when the first left much to free). This is
            // critical for sequential test execution to prevent heap growth.
            // KNOWN, queued (lane v8up b5, tmp/plans/feature-queue.md): not a
            // browser's path - when a page goes Blink tells V8 only that a
            // context was disposed (V8GCForContextDispose::
            // NotifyContextDisposed, which the realm's end sends), and sends
            // critical pressure at a navigation only on low-end Android.
            engine.notifyMemoryPressure(agent, .critical);
        }

        // The URL to navigate to is the parsed URL, serialized: a space in a
        // query - `?timeout set to expiring value` - is percent-encoded
        // there, where curl refuses it raw and the load failed with
        // NetworkError. A string that does not parse is used as given.
        const serialized = serializedUrl(self.allocator, url);
        defer if (serialized) |s| self.allocator.free(s);

        // Create new context
        // Pass used_snapshot flag so Context knows whether to skip
        // initializeBindings. Under narrowed focus the fresh page has system
        // focus when it becomes the active tab - the Browser's first page, or
        // the one replacing it (`newTabsFocused`).
        const becomes_active = self.active_tab == null or self.active_tab == replaced_tab;
        self.newTabsFocused(becomes_active);
        const made = Context.init(
            self.allocator,
            agent,
            self.cookie_jar,
            serialized orelse url,
            self.event_loop,
            context_type,
            self.used_snapshot,
            self.scope,
        );
        // Only the page made now: a popup its load opens starts without.
        self.newTabsFocused(false);
        const ctx = try made;
        // The new traversable is the Browser's page from here, whatever its
        // first navigation does: one that fails leaves it on that
        // navigation's error page, as a browser's tab does, and the error
        // says so (CDP's Page.navigate errorText).
        self.current_context = ctx;
        // The host heard the fresh tab come from the navigation observer
        // (navigable_created) as it was made; the old one is told gone now
        // if its destruction did not say so.
        if (replaced_tab) |id| self.tabGone(id);
        if (ctx.browsing_context) |bc| {
            if (self.active_tab == null or self.active_tab == replaced_tab) self.active_tab = bc.id;
        }
        if (!options.skip_load) try ctx.loadPage();
    }

    /// HTML "navigate" the page this Browser shows to `url`, in place: the
    /// same top-level traversable - its session history, its WindowProxy -
    /// as an address bar navigates its tab (Context.navigate; the navigation
    /// runs as tasks, so run the event loop for it). With no page yet, the
    /// first one is opened (`navigate`). `navigate` itself opens a FRESH
    /// traversable each time - what the WPT runner wants for each file.
    ///
    /// A page with no traversable record (error.NoTraversable: a worker's
    /// page, or a record that could not be made) cannot be navigated, and
    /// says so: it is not replaced by a fresh traversable behind the
    /// caller's back, which no browser's address bar does (lane loadpath1).
    pub fn navigateInPlace(self: *Browser, url: []const u8) !void {
        const ctx = self.current_context orelse return self.navigate(url, .window);
        try ctx.navigate(url);
    }

    /// `url` parsed with the basic URL parser and serialized; null when it
    /// does not parse. Owned by `allocator`.
    fn serializedUrl(allocator: std.mem.Allocator, url: []const u8) ?[]u8 {
        var record = @import("basic_parser").parse(allocator, url, null) catch return null;
        defer record.deinit();
        return @constCast(@import("url_serializer").serialize(allocator, &record, false) catch return null);
    }

    /// Evaluate JavaScript in the current context: its completion value,
    /// OWNED - `release` it (Context.evaluateScript).
    pub fn evaluateScript(self: *Browser, script: []const u8) !engine.Owned {
        const ctx = self.current_context orelse return error.NoContext;
        return ctx.evaluateScript(script);
    }

    /// `runEventLoopBlocking`, its answer dropped: wait for work, at most
    /// `timeout_ms`, then run the loop until it is idle.
    pub fn runEventLoop(self: *Browser, timeout_ms: u64) !void {
        _ = try self.runEventLoopBlocking(timeout_ms);
    }

    /// Run the event loop until it is idle - nothing pending
    /// (EventLoop.hasPendingWork: no runnable task, post, teardown, running
    /// worker, idle request, fetch in flight or referenced timer) - at most
    /// `bound_ms` of real time. Whether any turn did work.
    ///
    /// For a caller that means "let what is queued run out": a settle, a
    /// benchmark's batch. A loop that is idle already runs one turn that
    /// waits for nothing - its microtasks, what is runnable now - and the
    /// call returns. A loop with work runs its turns as
    /// `runEventLoopBlocking`'s do, each waiting for the loop's next wake-up
    /// (a timer, a post, the network), until no work is left or the bound
    /// passes.
    ///
    /// The wait-for-work entry is `runEventLoopBlocking`: its first turn
    /// sleeps until the loop's next wake-up even when nothing is pending, so
    /// a caller that only wanted the loop run until idle slept its whole
    /// bound whenever the loop went idle with no last task (GH #630:
    /// gc_bench --loop waited its 600 s bound on such batches). The two are
    /// the modes every engine keeps apart:
    /// - Chromium: RunLoop::RunUntilIdle sets quit_when_idle_ and runs;
    ///   MessagePumpDefault::Run calls DoIdleWork, which quits a
    ///   quit-when-idle run (ThreadControllerWithMessagePumpImpl::DoIdleWork,
    ///   ShouldQuitWhenIdle), and checks keep_running_ BEFORE
    ///   event_.TimedWait - a run until idle never waits; Run() waits for
    ///   work (base/run_loop.cc, base/message_loop/message_pump_default.cc,
    ///   base/task/sequence_manager/thread_controller_with_message_pump_impl.cc;
    ///   chromium f3054a1b0784, read 2026-12-18).
    /// - Gecko: NS_ProcessPendingEvents processes events with
    ///   ProcessNextEvent(false), mayWait false, until none was processed or
    ///   its timeout passes; SpinEventLoopUntil's NS_ProcessNextEvent(thread,
    ///   true) is the waiting form (xpcom/threads/nsThreadUtils.cpp,
    ///   SpinEventLoopUntil.h; firefox 2161b67e58b2).
    /// - WebKit on glib: RunLoop::cycle is runGLibMainLoopIteration
    ///   (MayBlock::No), its poll timeout forced to 0, where run() iterates
    ///   with MayBlock::Yes (Source/WTF/wtf/glib/RunLoopGLib.cpp). The
    ///   counterexample is WebKit's Cocoa port: its cycle is
    ///   CFRunLoopRunInMode(mode, 0.05, true), which may sleep 50 ms with
    ///   nothing to do (Source/WTF/wtf/cf/RunLoopCF.cpp; WebKit
    ///   7121b50e53bd) - the bounded stall this entry exists to avoid.
    /// - libuv: uv_run runs no iteration when the loop is not alive, and
    ///   uv__backend_timeout is 0 with no active handle or request - an idle
    ///   loop never sleeps (src/unix/core.c; libuv 822b345855a0).
    /// Crane's idle is libuv's "alive" rather than Chromium's "no immediate
    /// task": a referenced timer is pending work, which the run waits for;
    /// an unreferenced one (a document's network idleness check) is not.
    ///
    /// At least one turn runs (GH #444): the bound is checked after each
    /// turn, never before the first, and (0) is one non-blocking turn. A
    /// post that lands after the entry's look is taken by that turn if it
    /// lands before it, and otherwise left to the next caller - "may return
    /// too early", as Chromium's run_loop.h warns of RunUntilIdle, and what
    /// a run until idle means. On a virtual clock the idle turn moves
    /// nothing: a non-blocking turn never fast-forwards ([ruling
    /// flk444-3]).
    pub fn runEventLoopUntilIdle(self: *Browser, bound_ms: u64) !bool {
        return self.runTurns(bound_ms, .until_idle);
    }

    /// Wait for work, at most `timeout_ms` of real time, then run the event
    /// loop until it is idle (EventLoop.hasPendingWork), within the same
    /// bound. Whether any turn did work.
    ///
    /// The first turn sleeps until the loop's next wake-up - a timer
    /// (referenced or not), an idle period, an engine task, the idle memory
    /// steps, a post from another thread, the network - or `timeout_ms`,
    /// even when nothing is pending: what a caller waiting for something to
    /// happen wants, and how an idle Browser sleeps instead of spinning (GH
    /// #138, #201). A caller that only wants the loop run until it is idle
    /// calls `runEventLoopUntilIdle`, which does not sleep on an idle loop
    /// (GH #630).
    ///
    /// At least one turn runs, whatever the clock says when it starts: the
    /// deadline is checked after each turn, never before the first. (0) is
    /// a single non-blocking turn.
    pub fn runEventLoopBlocking(self: *Browser, timeout_ms: u64) !bool {
        return self.runTurns(timeout_ms, .wait_for_work);
    }

    /// What the first turn of `runTurns` may wait for.
    const RunMode = enum {
        /// Its next wake-up, even with nothing pending (`runEventLoopBlocking`).
        wait_for_work,
        /// Nothing, when nothing is pending as it starts
        /// (`runEventLoopUntilIdle`).
        until_idle,
    };

    /// The turns of `runEventLoopBlocking` and `runEventLoopUntilIdle`:
    /// they differ only in the first turn's wait (`RunMode`).
    fn runTurns(self: *Browser, timeout_ms: u64, mode: RunMode) !bool {
        const event_loop = self.event_loop orelse return error.NotInitialized;
        const start_time = clock.monotonicMillis();
        const deadline = start_time + @as(i64, @intCast(timeout_ms));
        var did_work = false;
        // A test build's hold at this step (`run_probe`).
        if (comptime builtin.is_test) if (self.run_probe.before_first_turn) |hold| hold.call(hold.context, timeout_ms);

        // A run until idle on a loop with nothing pending: its one turn
        // waits for nothing (GH #630). Looked at after the hold, just
        // before the turn: a post landing between the look and the turn is
        // taken by the turn.
        var first_waits = mode == .wait_for_work or event_loop.hasPendingWork();

        // The first turn runs before any deadline check (GH #444, [ruling
        // flk444-1]): (0) is the single non-blocking check its doc promises,
        // and a thread that lost its whole budget between the clock read
        // above and the turn - descheduled on a loaded host - still ends the
        // task its caller meant to end. Checked first, the deadline let such
        // a call run no turn at all: (0) never ran one, and oom418's
        // reservations test found a write's storage reservation still held,
        // once in about 20,000 loaded runs.
        var now = start_time;
        while (true) {
            // A crashed Browser's loop runs nothing more (`crashed`).
            if (event_loop.agentKilled()) break;

            // One turn, waiting up to `remaining` ms for work - not at all
            // once the deadline has passed (a non-blocking check), nor in
            // an idle run's first turn. Every later turn runs because work
            // is pending, so it has a wake-up to wait for.
            const remaining: u64 = if (!first_waits or now >= deadline) 0 else @intCast(deadline - now);
            first_waits = true;
            if (event_loop.runOnceBlocking(remaining)) {
                did_work = true;
            }

            // Idle: nothing left to run.
            if (!event_loop.hasPendingWork()) {
                break;
            }
            now = clock.monotonicMillis();
            if (now >= deadline) {
                break;
            }
        }

        return did_work;
    }

    /// Why the Browser has crashed, or null while it has not: its window
    /// agent's script reached its memory limit and the engine killed the
    /// agent (HTML 8.1.4.5; engine.HostHooks.scriptExceededMemoryLimit; GH
    /// #418). A crashed Browser runs no script and no task again - its event
    /// loop stops, and `spinEventLoopUntil` fails with error.RendererCrashed -
    /// and every tab and frame of it is gone with its renderer, as a Chrome
    /// renderer process's crash takes the tabs it ran. What is left for its
    /// host is to tell its listeners (host_events `crashed`) and end it
    /// (`deinit`), which frees everything and runs none of its pages'
    /// script. Any thread (an atomic).
    pub fn crashed(self: *const Browser) ?CrashReason {
        return if (self.agent_host.memoryLimitExceeded()) .out_of_memory else null;
    }

    /// The condition `spinEventLoopUntil` waits for: `met(context)` is asked
    /// between turns of the event loop. It must not run script.
    pub const SpinGoal = context_mod.SpinGoal;

    /// How `spinEventLoopUntil` ended.
    pub const SpinOutcome = context_mod.SpinOutcome;

    /// HTML "spin the event loop" until `goal` is met (8.1.7.3), for a host
    /// that waits from outside any task - the browser console waiting for an
    /// evaluation, WebDriver for a script's promise: the event loop's turns
    /// run - tasks, timers, the network, posted work, microtask checkpoints
    /// - exactly as `runEventLoopBlocking` runs them, until `goal` is met or
    /// `timeout_ms` (real time) passes. The goal is asked before the first
    /// turn and after each, so a goal a checkpoint meets is seen at once. An
    /// idle turn sleeps until the loop's next wake-up - a timer, an idle
    /// period, an engine task, a post from another thread - so what meets
    /// the goal must be one of those, or a time the goal names
    /// (`SpinGoal.next_look`): nothing turns the loop just to look (GH
    /// #201).
    ///
    /// The spec's steps, for a caller with no running task: 1-4 there is no
    /// task to stop and the JavaScript execution context stack is empty; 5
    /// "perform a microtask checkpoint" - each turn's first step; 6.1 "wait
    /// until the condition goal is met" - the turns below; 6.2 the steps
    /// after the spin are the caller's, which runs them once this returns.
    /// Unlike runEventLoopBlocking it does not stop when the loop has no
    /// pending work: what meets the goal may come from outside it (another
    /// thread's post wakes the loop), and only the deadline ends the wait.
    ///
    /// error.Reentrant from inside a turn of this Browser's loop (a task, a
    /// timer, a microtask): spinning there would run the loop inside itself,
    /// which runOnceBlocking refuses.
    pub fn spinEventLoopUntil(self: *Browser, goal: SpinGoal, timeout_ms: u64) !SpinOutcome {
        const event_loop = self.event_loop orelse return error.NotInitialized;
        // A host waiting for a goal: a virtual clock may move to an
        // unreferenced timer for it (EventLoop.goal_spins; GitHub #529).
        event_loop.goal_spins += 1;
        defer event_loop.goal_spins -= 1;
        return context_mod.spinEventLoopUntil(event_loop, goal, timeout_ms);
    }

    // ========================================================================
    // Network idleness (GitHub #529)
    // ========================================================================

    //
    // Each navigable's current document has a count of its fetches in flight
    // and, from its DOMContentLoaded, an idleness detector, whose
    // network_almost_idle and network_idle milestones every listener hears
    // (network_idleness.zig: Blink's IdlenessDetector). On the Browser's
    // thread.

    /// Navigable `navigable`'s current document's fetches in flight.
    pub fn networkRequestsInFlight(self: *Browser, navigable: u64) u32 {
        return self.network_idleness.inFlight(navigable);
    }

    /// A host waits for navigable `navigable`'s network idleness: its
    /// document's detector starts now if it has none - a document past its
    /// DOMContentLoaded, or one that fires none, as a navigable's initial
    /// about:blank (Blink's LocalFrame::RequestNetworkIdleCallback ->
    /// IdlenessDetector::StartIfNeeded). Its milestones come as any
    /// document's.
    pub fn requestNetworkIdle(self: *Browser, navigable: u64) void {
        self.network_idleness.startIfNeeded(navigable);
    }

    /// When navigable `navigable`'s current document's network went almost
    /// idle and idle, as far as it has (each set as its quiet began, whether
    /// or not its milestone has come: Blink's GetNetworkAlmostIdleTime /
    /// GetNetworkIdleTime) - what a host that came later replays. Null
    /// before the document's detector started.
    pub fn networkQuietStarts(self: *Browser, navigable: u64) ?@import("network_idleness.zig").QuietStarts {
        return self.network_idleness.quietStarts(navigable);
    }

    /// Every call of the Browser's fetch observer is passed on to `listener`
    /// from now on - DevTools' Network events and Fetch interception - or to
    /// nobody (null). The Browser keeps its thread's slot of its network
    /// context (fetch_dispatch.zig); a listener never sets the slot itself.
    pub fn setFetchListener(self: *Browser, listener: ?@import("fetch").network.observer.Observer) !void {
        self.fetch_dispatch.listener = listener;
        const network = try self.scope.of(@import("fetch").network.NetworkContext);
        try network.setObserver(self.fetch_dispatch.observer());
    }

    // ========================================================================
    // The host's view of its top-level traversables
    // ========================================================================
    //
    // A host shows its Browser's top-level traversables (HTML 7.3.1.2) - the
    // host page's, and every popup window.open() or a link's or form's target
    // made ("every popup is a tab", docs/instances.md) - and drives them as a
    // browser's UI does: navigate one, reload it, traverse its history, close
    // it. Each is named by the id of its top-level browsing context, which it
    // keeps for its life; an id whose traversable has closed names nothing
    // (null, or error.NoSuchTraversable). On the Browser's window thread, from
    // outside script (a task of the loop, or between its turns).
    //
    // The host opens tabs of its own beside its first page (`createTab`):
    // each a host-made top-level traversable in a new browsing context
    // group, whose realms are entered per call - as every realm is, the
    // first page's too (engine.createWindowRealm) - so that tabs close in any
    // order (lane console's HOST-OPENED TABS design; lane cdph; lane bfh1).

    /// One top-level traversable, as `traversables` lists it.
    pub const TraversableInfo = struct {
        /// Its top-level browsing context's id.
        id: u64,
        /// Its active document's URL and title. OWNED (`freeTraversables`).
        url: []u8,
        title: []u8,
        /// Who made it: the host (the Browser's first page, or a tab it
        /// opened), or a page's script (a popup).
        made_by: host_events.MadeBy,
        /// The traversable whose page opened it, while it lives and the popup
        /// was not opened with noopener; null otherwise.
        opener: ?u64,
    };

    /// Every top-level traversable of this Browser that is not closed: the
    /// host page's first, then the popups in the order they were made.
    /// OWNED by `allocator`: `freeTraversables`.
    pub fn traversables(self: *Browser, allocator: std.mem.Allocator) ![]TraversableInfo {
        var list: std.ArrayListUnmanaged(TraversableInfo) = .empty;
        errdefer {
            for (list.items) |info| {
                allocator.free(info.url);
                allocator.free(info.title);
            }
            list.deinit(allocator);
        }
        const host_id = self.hostTraversableId();
        var contexts: std.ArrayListUnmanaged(*html_mod.BrowsingContext) = .empty;
        defer contexts.deinit(allocator);
        if (@import("dom").browser_state.existingNavigablesIn(self.scope)) |navigables| {
            for (navigables.contexts()) |bc| {
                if (!isOpenTopLevel(bc)) continue;
                try contexts.append(allocator, bc);
            }
        }
        std.mem.sort(*html_mod.BrowsingContext, contexts.items, host_id, struct {
            fn lessThan(host_tab: ?u64, a: *html_mod.BrowsingContext, b: *html_mod.BrowsingContext) bool {
                if (host_tab) |h| {
                    if (a.id == h) return b.id != h;
                    if (b.id == h) return false;
                }
                return a.id < b.id;
            }
        }.lessThan);
        for (contexts.items) |bc| {
            const document: ?*runtime.Instance = if (bc.getActiveDocument()) |d| @ptrCast(@alignCast(d)) else null;
            const url = try documentUrl(allocator, document);
            errdefer allocator.free(url);
            const title = try documentTitle(allocator, document);
            errdefer allocator.free(title);
            const opener: ?u64 = if (bc.opener) |o| (if (!bc.disowned and isOpenTopLevel(o)) o.id else null) else null;
            try list.append(allocator, .{
                .id = bc.id,
                .url = url,
                .title = title,
                .made_by = if (self.isHostTraversable(bc)) .host else .page,
                .opener = opener,
            });
        }
        return list.toOwnedSlice(allocator);
    }

    /// The ids of the open top-level traversables, in `traversables`'
    /// order, written into `out` (as many as fit): how many there are.
    /// Allocates nothing - a host asks between turns of the loop.
    pub fn traversableIds(self: *Browser, out: []u64) usize {
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return 0;
        const host_id = self.hostTraversableId();
        var count: usize = 0;
        if (host_id) |h| if (self.openTraversable(h) != null) {
            if (count < out.len) out[count] = h;
            count += 1;
        };
        const first_popup = count;
        for (navigables.contexts()) |bc| {
            if (!isOpenTopLevel(bc)) continue;
            if (host_id) |h| if (bc.id == h) continue;
            if (count < out.len) out[count] = bc.id;
            count += 1;
        }
        const written = @min(count, out.len);
        if (written > first_popup) std.mem.sort(u64, out[first_popup..written], {}, std.sort.asc(u64));
        return count;
    }

    /// Free what `traversables` returned.
    pub fn freeTraversables(allocator: std.mem.Allocator, list: []TraversableInfo) void {
        for (list) |info| {
            allocator.free(info.url);
            allocator.free(info.title);
        }
        allocator.free(list);
    }

    /// The host page's top-level traversable: the Browser's first tab.
    pub fn hostTraversableId(self: *Browser) ?u64 {
        const ctx = self.current_context orelse return null;
        const bc = ctx.browsing_context orelse return null;
        return bc.id;
    }

    /// The realm of traversable `id`'s active window - where script typed
    /// into its console runs, and what follows its navigations - or null
    /// while it has none (a navigation between two Windows) or once it has
    /// closed.
    pub fn traversableRealm(self: *Browser, id: u64) ?runtime.Context {
        const window = self.traversableWindow(id) orelse return null;
        return window.ctx;
    }

    /// Traversable `id`'s active window (its Window), or null.
    pub fn traversableWindow(self: *Browser, id: u64) ?*runtime.Instance {
        const bc = self.openTraversable(id) orelse return null;
        const window = bc.getActiveWindow() orelse return null;
        return @ptrCast(@alignCast(window));
    }

    /// Where traversable `id` is, read without running script or
    /// allocating - a host asks between turns of the loop. Null once it has
    /// closed.
    pub const TraversableState = struct {
        /// Its active document, as an identity to tell one document from the
        /// next with `document_generation` (a freed document's address is
        /// reused): never dereferenced by the caller. Null between two
        /// documents.
        document: ?*anyopaque,
        document_generation: u64,
        /// The active document is its initial about:blank one.
        initial_about_blank: bool,
        /// A navigation of it is under way, or a traversal or reload queued
        /// on its session history traversal queue.
        navigating: bool,
        /// The active document's load event has run: HTML "the end" step 7
        /// makes its readiness "complete" and fires load in one task.
        loaded: bool,
        /// The URL the navigation under way navigates to, when it is a
        /// navigation (not a traversal or a reload queued): BORROWED, valid
        /// until the loop's next turn.
        navigating_to: ?[]const u8 = null,
    };

    pub fn traversableState(self: *Browser, id: u64) ?TraversableState {
        const bc = self.openTraversable(id) orelse return null;
        const document: ?*runtime.Instance = if (bc.getActiveDocument()) |d| @ptrCast(@alignCast(d)) else null;
        const integration = integrationOf(bc);
        const navigating = if (integration) |i| i.ongoing_navigation != .none else false;
        const queued = if (bc.traversal_queue) |queue| queue.items.items.len > 0 or queue.running != null else false;
        const loaded = if (document) |d| ((interfaces.Document.get_readyState(d) catch ._loading_) == ._complete_) else false;
        var navigating_to: ?[]const u8 = null;
        if (integration) |i| switch (i.ongoing_navigation) {
            .id => |navigation_id| if (bc.navigables) |navigables| {
                if (navigables.navigation(navigation_id)) |record| navigating_to = @import("dom").navigables.navigationUrl(record);
            },
            else => {},
        };
        return .{
            .navigating_to = navigating_to,
            .document = if (document) |d| @ptrCast(d) else null,
            .document_generation = if (document) |d| runtime.SlabAllocator.generationOf(d) else 0,
            .initial_about_blank = if (document) |d| @import("dom").document_lifecycle.isInitialAboutBlank(d) else false,
            .navigating = navigating or queued,
            .loaded = loaded,
        };
    }

    /// Traversable `id`'s active document's URL ("about:blank" while it has
    /// none). OWNED by `allocator`; error.NoSuchTraversable once it closed.
    pub fn traversableUrl(self: *Browser, allocator: std.mem.Allocator, id: u64) ![]u8 {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        const document: ?*runtime.Instance = if (bc.getActiveDocument()) |d| @ptrCast(@alignCast(d)) else null;
        return documentUrl(allocator, document);
    }

    /// The response status of the navigation that made traversable `id`'s
    /// active document - its navigation timing entry's responseStatus - or
    /// 0: a document no response made (about:blank, a srcdoc, an error
    /// document) has no entry, and one fetched from no network a status of 0.
    pub fn traversableStatus(self: *Browser, id: u64) u16 {
        const window = self.traversableWindow(id) orelse return 0;
        const entry = @import("dom").performance_timeline.navigationEntryOf(window.ctx) orelse return 0;
        return interfaces.PerformanceResourceTiming.get_responseStatus(entry) catch 0;
    }

    /// HTML "navigate" traversable `id` to `url` as the browser's UI does -
    /// its address bar: the host page's through its record
    /// (Context.navigate, user involvement "browser UI"), a popup's through
    /// its navigable's own navigate with no source document. The navigation
    /// runs as tasks of the loop: run it to see the new document.
    /// error.InvalidUrl for a `url` the basic URL parser does not take as an
    /// absolute URL: nothing is navigated.
    pub fn navigateTraversable(self: *Browser, id: u64, url: []const u8) !void {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        const serialized = serializedUrl(self.allocator, url) orelse return error.InvalidUrl;
        defer self.allocator.free(serialized);
        if (self.hostContextOf(bc)) |ctx| return ctx.navigate(serialized);
        const integration = integrationOf(bc) orelse return error.NoSuchTraversable;
        // A "browser UI" navigation: no sourceDocument, the user's own
        // (navigate step 5) - as the host page's address bar navigates.
        integration.navigate(serialized, .{ .browser_ui = true });
    }

    /// What `navigateNavigable` carries besides its URL (N5: CDP
    /// Page.navigate's `referrer` and `referrerPolicy`).
    pub const NavigateNavigableOptions = struct {
        /// The request's referrer, a URL. BORROWED for the call.
        referrer: ?[]const u8 = null,
        referrer_policy: @import("fetch").internal.ReferrerPolicy = .empty,
        /// The page transition the browser records for a traversable's
        /// navigation (CDP Page.navigate's transitionType: Chrome's
        /// LoadURLParams transition_type); null: typed. A frame's history
        /// step takes its top-level step's, whatever is named (Chrome:
        /// "Subframe navigations get their transition type from the
        /// renderer", PageHandler::Navigate).
        transition: ?PageTransition = null,
        /// Headers the host adds to this navigation's request alone - kept
        /// through its redirects, never on its document's later requests -
        /// each replacing a same-name header before main fetch adds its
        /// defaults: Chrome's LoadURLParams.extra_headers, Gecko's
        /// LoadURIOptions.headers, WebKit's loadRequest with an
        /// NSURLRequest's headers (GitHub #465's --html-markdown-negotiate;
        /// [rulings md1-9 G5, md1-12]). BORROWED for the call.
        request_headers: []const RequestHeader = &.{},
    };

    /// One header of a navigation's own (`request_headers`): fetch's
    /// name/value pair.
    pub const RequestHeader = @import("dom").top_level_traversables.RequestHeader;

    /// Chrome's page transition of a history step, as the browser records
    /// it (joint_history.NavigationEntryRecord.Transition: user agent data,
    /// never read by HTML).
    pub const PageTransition = html_mod.navigation.joint_history.NavigationEntryRecord.Transition;

    /// HTML "navigate" navigable `id` - a tab, or a frame in one - to `url`
    /// as the browser's UI does (user involvement "browser UI", no
    /// sourceDocument), with `options`' referrer: CDP Page.navigate,
    /// whatever frame it names (Chrome: NavigationController::LoadURL on
    /// that frame's FrameTreeNode). The navigation runs as tasks; returns
    /// the id of the cross-document navigation it started (the navigation
    /// observer's navigation_id, CDP's loaderId), or 0 when none started (a
    /// fragment navigation, one refused). error.NoSuchTab for an id that
    /// names no live navigable of this Browser; error.InvalidUrl.
    pub fn navigateNavigable(self: *Browser, id: u64, url: []const u8, options: NavigateNavigableOptions) !u64 {
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return error.NoSuchTab;
        const bc = navigables.byId(id) orelse return error.NoSuchTab;
        if (bc.is_closed or bc.active_window == null) return error.NoSuchTab;
        const serialized = serializedUrl(self.allocator, url) orelse return error.InvalidUrl;
        defer self.allocator.free(serialized);
        if (bc.parent == null) if (self.hostContextOf(bc)) |ctx| {
            return ctx.navigateWithOptions(serialized, .{ .referrer = options.referrer, .referrer_policy = options.referrer_policy, .transition = options.transition, .request_headers = options.request_headers });
        };
        const integration = integrationOf(bc) orelse return error.NoSuchTab;
        var started: u64 = 0;
        integration.navigate(serialized, .{
            .browser_ui = true,
            .referrer_url = options.referrer,
            .referrer_policy = options.referrer_policy,
            .started_navigation_id = &started,
            .page_transition = if (bc.parent == null) options.transition else null,
            .request_headers = options.request_headers,
        });
        return started;
    }

    /// HTML "reload" traversable `id`'s navigable, as the browser's reload
    /// button does: with userInvolvement "browser UI", so "reload" step 1 -
    /// the navigation API's navigate event, which the page could cancel - is
    /// skipped (History's reload steps for its active window). The page's
    /// own location.reload() is "none" and fires it.
    pub fn reloadTraversable(self: *Browser, id: u64) !void {
        const window = self.traversableWindow(id) orelse return error.NoSuchTraversable;
        // The browser's record of the current history step takes the
        // reload transition as the reload begins, its id kept (Chrome's
        // NavigationControllerImpl::Reload: SetTransitionType(RELOAD) on the
        // entry, then NavigateToExistingPendingEntry). User agent data: a
        // reload the page makes changes no record (JointHistory.recordReload).
        if (self.openTraversable(id)) |bc| if (bc.ensureHistoryEntries(&historyDocumentInfo)) |history| history.recordReload() else |_| {};
        @import("dom").history_traversal.reloadWithUserInvolvement(window, .browser_ui);
    }

    /// HTML "traverse the history by a delta" for traversable `id`, as a
    /// browser's back (-1) and forward (+1) buttons do: no sourceDocument
    /// (step 3's allowed-to-navigate check is the document's, and the user
    /// is not a document), its steps appended to the traversable's session
    /// history traversal queue (step 4). False when there is no entry `delta`
    /// steps away (step 4.4 would return): nothing is queued. The traversal
    /// runs as tasks of the loop.
    pub fn traverseHistoryByDelta(self: *Browser, id: u64, delta: i32) !bool {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        const history = try bc.ensureHistoryEntries(&historyDocumentInfo);
        const apply_history_step = html_mod.navigation.apply_history_step;
        const predicted = history.predictedStepByDelta(delta) orelse return false;
        const cross_document = switch (predicted) {
            .listed => |target| apply_history_step.changesDocument(bc, history, target),
            .pushed => false,
        };
        apply_history_step.traverse(bc, self.allocator, .{ .delta = delta }, .{ .cross_document_delta = cross_document, .delta_navigable = bc.id });
        return true;
    }

    /// One entry of `navigationHistory` (joint_history.NavigationEntry), its
    /// strings in the caller's allocator.
    pub const NavigationHistoryEntry = html_mod.navigation.joint_history.NavigationEntry;

    /// Traversable `id`'s history as the browser lists it - what Chrome's
    /// NavigationController gives CDP's Page.getNavigationHistory: each step
    /// of its joint session history in order (the id of the entry that
    /// introduced it, the traversable's URL there, the browser's record of
    /// the step: joint_history.NavigationEntryRecord), and the current
    /// step's index. Everything is copied into `arena`, which is meant to be
    /// one (nothing is freed on an error).
    pub fn navigationHistory(self: *Browser, id: u64, arena: std.mem.Allocator) !struct { entries: []NavigationHistoryEntry, current: usize } {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        const history = try bc.ensureHistoryEntries(&historyDocumentInfo);
        var list: std.ArrayList(NavigationHistoryEntry) = .empty;
        defer list.deinit(self.allocator);
        const current = try history.navigationEntries(self.allocator, &list);
        const out = try arena.alloc(NavigationHistoryEntry, list.items.len);
        for (list.items, out) |e, *o| o.* = .{
            .id = e.id,
            .url = try arena.dupe(u8, e.url),
            .title = try arena.dupe(u8, e.title),
            .transition = e.transition,
            .user_typed_url = try arena.dupe(u8, e.user_typed_url),
        };
        return .{ .entries = out, .current = current };
    }

    /// A traversable's top-level session history saved past its documents
    /// (html.navigation.joint_history.Saved; GH #420): what the browser
    /// keeps of a tab whose renderer crashed, for the tab that revives it
    /// (`CreateTabOptions.restore`).
    pub const SavedHistory = html_mod.navigation.joint_history.Saved;

    /// Traversable `id`'s session history, saved in `allocator`
    /// (`SavedHistory`, owned: its `deinit`): its own entries, without
    /// their documents. On the crashed tab's Browser, before it ends.
    pub fn saveSessionHistory(self: *Browser, id: u64, allocator: std.mem.Allocator) !SavedHistory {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        const history = try bc.ensureHistoryEntries(&historyDocumentInfo);
        return history.saveTopLevel(allocator);
    }

    /// The browser prunes traversable `id`'s history to its current step
    /// (Chrome's NavigationController::PruneAllButLastCommitted, CDP's
    /// Page.resetNavigationHistory): joint_history.pruneAllButCurrent. False
    /// when it cannot now (a traversal running, a navigation's entry pending).
    pub fn pruneNavigationHistory(self: *Browser, id: u64) !bool {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        const history = try bc.ensureHistoryEntries(&historyDocumentInfo);
        return history.pruneAllButCurrent();
    }

    /// Traversable `id`'s active document reports its title `title`: the
    /// browser's record of the current history step takes it (Chrome's
    /// WebContentsImpl::UpdateTitle sets the committed entry's title; CDP's
    /// getNavigationHistory lists it). User agent data only: nothing of
    /// HTML's reads it.
    pub fn recordNavigationEntryTitle(self: *Browser, id: u64, title: []const u8) void {
        const bc = self.openTraversable(id) orelse return;
        const history = bc.ensureHistoryEntries(&historyDocumentInfo) catch return;
        history.recordTitle(title);
    }

    /// HTML "close a top-level traversable" for `id` as a page's
    /// window.close() would - prompting to unload: its documents are asked
    /// about unloading (beforeunload), unloaded and destroyed, and its
    /// browsing context closed - a popup, or a tab the host opened
    /// (`closeTab`). The Browser's first page closes only with the Browser
    /// (or `closeTab`): error.HostTraversable.
    pub fn closeTraversable(self: *Browser, id: u64) !void {
        const bc = self.openTraversable(id) orelse return error.NoSuchTraversable;
        if (self.isFirstPage(bc)) return error.HostTraversable;
        self.closeTab(id, .{ .prompt_unload = true }) catch |err| switch (err) {
            error.NoSuchTab => return error.NoSuchTraversable,
            else => return err,
        };
    }

    /// How many top-level traversables are open.
    pub fn traversableCount(self: *Browser) usize {
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return 0;
        var count: usize = 0;
        for (navigables.contexts()) |bc| {
            if (isOpenTopLevel(bc)) count += 1;
        }
        return count;
    }

    /// Where traversable `id` is in `traversables`' order, from 0 (the host
    /// page's); null once it has closed. Allocates nothing.
    pub fn traversableIndex(self: *Browser, id: u64) ?usize {
        const target = self.openTraversable(id) orelse return null;
        const host_id = self.hostTraversableId();
        if (host_id) |h| if (target.id == h) return 0;
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return null;
        var index: usize = if (host_id != null and self.openTraversable(host_id.?) != null) 1 else 0;
        for (navigables.contexts()) |bc| {
            if (!isOpenTopLevel(bc) or bc.id == target.id) continue;
            if (host_id) |h| if (bc.id == h) continue;
            if (bc.id < target.id) index += 1;
        }
        return index;
    }

    /// Where a Window realm of this Browser is shown: the top-level
    /// traversable it is in, and whether it is a frame's (a child
    /// navigable's) rather than the traversable's own. Null for a realm that
    /// is not a Window's, or one no browsing context shows any more. On the
    /// Browser's window thread.
    pub const RealmSource = struct { traversable: u64, frame: bool };

    pub fn realmSource(self: *Browser, realm: runtime.Context) ?RealmSource {
        _ = self;
        if (!realm.isWindow()) return null;
        const record = realm.getRealm() orelse return null;
        const global: *runtime.Instance = @ptrCast(@alignCast(record.global_object orelse return null));
        const bc = @import("dom").browser_state.browsingContextOf(global) orelse return null;
        return .{ .traversable = bc.getTop().id, .frame = bc.parent != null };
    }

    /// The open top-level browsing context with this id.
    fn openTraversable(self: *Browser, id: u64) ?*html_mod.BrowsingContext {
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return null;
        const bc = navigables.byId(id) orelse return null;
        return if (isOpenTopLevel(bc)) bc else null;
    }

    /// Whether `bc` is a traversable the host made: its first page, or a tab
    /// it opened.
    fn isHostTraversable(self: *Browser, bc: *const html_mod.BrowsingContext) bool {
        return self.hostContextOf(bc) != null;
    }

    /// Whether `bc` is the Browser's first page's (`current_context`).
    fn isFirstPage(self: *Browser, bc: *const html_mod.BrowsingContext) bool {
        const host_id = self.hostTraversableId() orelse return false;
        return bc.id == host_id;
    }

    /// The page (Context) the host made for `bc`: its first page, or a tab
    /// it opened. Null for a popup.
    fn hostContextOf(self: *Browser, bc: *const html_mod.BrowsingContext) ?*Context {
        if (self.current_context) |ctx| if (ctx.browsing_context) |own| if (own == bc) return ctx;
        for (self.tabs.items) |ctx| {
            if (ctx.browsing_context) |own| if (own == bc) return ctx;
        }
        return null;
    }

    /// A top-level browsing context still shown: not a frame's, not closed,
    /// not orphaned (a group switch's leftover).
    fn isOpenTopLevel(bc: *const html_mod.BrowsingContext) bool {
        return bc.parent == null and !bc.is_closed and !bc.orphaned and bc.active_window != null;
    }

    /// The navigable integration that drives `bc` - a popup's, or the host
    /// page's record - if it lives.
    fn integrationOf(bc: *html_mod.BrowsingContext) ?*html_mod.IFrameIntegration {
        const navigables = bc.navigables orelse return null;
        for (navigables.integrations.items) |integration| {
            if (integration.browsing_context == bc) return integration;
        }
        return null;
    }

    /// What a traversable's session history records about a document (its
    /// URL and origin, serialized), read through the interfaces - the
    /// `info_of` of BrowsingContext.ensureHistoryEntries, as History's own.
    fn historyDocumentInfo(document_ptr: *anyopaque, allocator: std.mem.Allocator) anyerror!html_mod.navigation.joint_history.DocumentInfo {
        const document: *runtime.Instance = @ptrCast(@alignCast(document_ptr));
        const url = try documentUrl(allocator, document);
        errdefer allocator.free(url);
        const window = (interfaces.Document.get_defaultView(document) catch null) orelse return .{ .url = url, .origin = try allocator.dupe(u8, "null") };
        const origin = interfaces.Window.get_origin(window) catch return .{ .url = url, .origin = try allocator.dupe(u8, "null") };
        defer window.ctx.allocator.free(origin);
        return .{ .url = url, .origin = try allocator.dupe(u8, origin) };
    }

    /// `document`'s URL, "about:blank" for none. OWNED by `allocator`.
    fn documentUrl(allocator: std.mem.Allocator, document: ?*runtime.Instance) ![]u8 {
        const d = document orelse return allocator.dupe(u8, "about:blank");
        const url = interfaces.Document.get_URL(d) catch return allocator.dupe(u8, "about:blank");
        defer d.ctx.allocator.free(url);
        return allocator.dupe(u8, if (url.len == 0) "about:blank" else url);
    }

    /// `document`'s title, "" for none. OWNED by `allocator`.
    fn documentTitle(allocator: std.mem.Allocator, document: ?*runtime.Instance) ![]u8 {
        const d = document orelse return allocator.dupe(u8, "");
        var title = interfaces.Document.get_title(d) catch return allocator.dupe(u8, "");
        defer title.deinit(d.ctx.allocator);
        return allocator.dupe(u8, title.asSlice());
    }

    // ========================================================================
    // Tabs: the host API (instances design 5.1, roadmap `instances` item
    // "Host API"; lane cdph). On the Browser's thread, from outside script;
    // BrowserHost runs them there for a host on another thread.
    // ========================================================================

    /// One tab, as `listTabs` lists it.
    pub const TabInfo = TraversableInfo;

    pub const CreateTabOptions = struct {
        /// Where its first navigation goes; null or "about:blank": it stays
        /// on its initial about:blank document, as a new tab opened at
        /// about:blank does. Parsed with the basic URL parser
        /// (error.InvalidUrl when it is no absolute URL).
        url: ?[]const u8 = null,
        /// Not made the active tab (WebDriver BiDi browsingContext.create
        /// `background`, CDP Target.createTarget `background`).
        background: bool = false,
        /// Its first navigation waits until the host releases it
        /// (`releaseTab`): CDP's Target.setAutoAttach waitForDebuggerOnStart,
        /// Chrome's TargetHandler throttle - the runner attaches before the
        /// page runs anything.
        hold_first_navigation: bool = false,
        /// The id its top-level traversable takes, drawn earlier on another
        /// thread (html.window.browsing_context.reserveContextId): CDP's
        /// Target.createTarget answered before the tab is made (GH #130).
        /// Null: a new one.
        reserved_id: ?TabId = null,
        /// A session history the tab takes in place of its initial entry
        /// (`SavedHistory`, borrowed): a tab revived after its renderer
        /// crashed (GH #420), whose entries Chrome's NavigationController
        /// kept. `url` is then not navigated to: the tab waits for the
        /// host's reload, navigation or traversal.
        restore: ?*const SavedHistory = null,
        /// What the restored current entry keeps (`RestoreCurrent`):
        /// `afresh` for the tab the host reloads next (Page.reload of a
        /// crashed tab).
        restore_current: RestoreCurrent = .kept,
        /// The page transition the browser records for its first
        /// navigation's history step: CDP Target.createTarget's
        /// auto_toplevel (Chrome's ChromeDevToolsManagerDelegate::
        /// CreateNewTarget, NavigateParams(..., PAGE_TRANSITION_AUTO_TOPLEVEL)).
        /// Null: typed, as the address bar's.
        transition: ?PageTransition = null,
        /// Headers for its first navigation's request alone
        /// (`NavigateNavigableOptions.request_headers`). BORROWED for the
        /// call.
        request_headers: []const RequestHeader = &.{},
    };

    pub const RestoreCurrent = html_mod.navigation.joint_history.RestoreCurrent;

    /// Open a tab: HTML "create a fresh top-level traversable" - "create a
    /// new top-level traversable" with a null opener, so a browsing context
    /// and its initial about:blank document of a new opaque origin in a new
    /// browsing context group (a top-level browsing context's own: the tab
    /// shares no group with the Browser's other tabs), in a realm of its own
    /// entered per call - then HTML "navigate" it to `options.url` with user
    /// involvement "browser UI" (the navigation runs as tasks of the loop).
    /// The host hears `tab_created` before the navigation starts. Its id is
    /// its top-level browsing context's, for its life.
    pub fn createTab(self: *Browser, options: CreateTabOptions) !TabId {
        const agent = self.agent orelse return error.NotInitialized;
        const requested = options.url orelse "about:blank";
        const serialized = serializedUrl(self.allocator, requested) orelse return error.InvalidUrl;
        defer self.allocator.free(serialized);
        try self.tabs.ensureUnusedCapacity(self.allocator, 1);
        // Under narrowed focus a tab opened in the foreground starts with the
        // system focus, which the active tab loses (below); one in the
        // background starts without it.
        const foreground = !options.background or self.active_tab == null;
        self.newTabsFocused(foreground);
        // Its tab_created names where its first navigation goes: the URL
        // navigated to below, or about:blank for a tab that stays on its
        // initial document - a restored one waits on the host's own
        // reload, navigation or traversal.
        self.creating_tab_url = if (options.restore != null) "about:blank" else serialized;
        defer self.creating_tab_url = null;
        // A reserved id goes to the first browsing context made here: the
        // tab's top-level one, which its first Window makes.
        const navigables = if (options.reserved_id != null) try self.scope.table(.navigables, html_mod.Navigables) else null;
        if (navigables) |n| n.reserved_id = options.reserved_id;
        defer if (navigables) |n| {
            n.reserved_id = null;
        };
        const made = Context.init(
            self.allocator,
            agent,
            self.cookie_jar,
            "about:blank",
            self.event_loop,
            .window,
            self.used_snapshot,
            self.scope,
        );
        self.newTabsFocused(false);
        const ctx = try made;
        const bc = ctx.browsing_context orelse {
            ctx.deinit();
            self.allocator.destroy(ctx);
            return error.ContextCreateFailed;
        };
        const id = bc.id;
        self.tabs.appendAssumeCapacity(ctx);
        // The tab that was active loses the system focus to it (as a
        // browser window's tab strip moves it), its pages hearing so.
        if (foreground and self.narrowsFocus()) if (self.activeTab()) |previous| if (previous != id) {
            if (self.openTraversable(previous)) |previous_bc| html_mod.focus.setSystemFocus(previous_bc, false);
        };
        if (foreground) self.active_tab = id;
        // The host heard `tab_created` as the traversable was made (the
        // navigation observer's navigable_created). A held tab's navigation
        // parks at the observer's hold point, after beforeunload and before
        // its fetch (N3), until `releaseTab`.
        if (options.hold_first_navigation) try self.paused_tabs.append(self.allocator, id);
        if (options.restore) |saved| {
            try self.restoreHistory(bc, saved, options.restore_current);
            return id;
        }
        if (std.mem.eql(u8, serialized, "about:blank")) return id;
        _ = try ctx.navigateWithOptions(serialized, .{ .transition = options.transition, .request_headers = options.request_headers });
        return id;
    }

    /// `CreateTabOptions.restore` for the new tab `bc`: its initial entry
    /// gives way to the saved history, and its initial about:blank document
    /// - which it shows until the host's reload, navigation or traversal
    /// replaces it - is no longer "initial about:blank", so a navigation
    /// from it pushes after the restored current entry (Chrome 157,
    /// wpt-results/lanes/crash420/evidence/probe/result2-chrome-navnav.txt;
    /// [ruling crash420-8]).
    fn restoreHistory(self: *Browser, bc: *html_mod.BrowsingContext, saved: *const SavedHistory, current: RestoreCurrent) !void {
        _ = self;
        const history = try bc.ensureHistoryEntries(&historyDocumentInfo);
        try history.restore(bc.id, saved, current);
        if (bc.getActiveDocument()) |document| @import("dom").document_lifecycle.clearInitialAboutBlank(@ptrCast(@alignCast(document)));
    }

    pub const CloseTabOptions = struct {
        /// Prompt to unload first: the beforeunload event at each of its
        /// documents (HTML "definitely close" step 2) - BiDi
        /// browsingContext.close {promptUnload: true}, CDP Page.close. False
        /// (CDP Target.closeTarget, BiDi's default): unload runs, beforeunload
        /// does not, as Chrome's WebContentsImpl::ClosePage.
        prompt_unload: bool = false,
    };

    /// HTML "close a top-level traversable" for tab `tab` - one the host
    /// opened, its first page, or a popup a page made - then it is
    /// destroyed: its documents unloaded (pagehide, unload) and destroyed,
    /// its browsing context closed, and a host-made tab's realm ended. The
    /// host hears `tab_destroyed` after. error.NoSuchTab when no open tab
    /// has that id; error.CloseCanceled when a shown beforeunload prompt was
    /// answered "stay" (nothing changed).
    pub fn closeTab(self: *Browser, tab: TabId, options: CloseTabOptions) !void {
        const bc = self.openTraversable(tab) orelse return error.NoSuchTab;
        const prompt: @import("dom").auxiliary_navigables.Prompt = if (options.prompt_unload) .prompt else .skip;
        if (self.hostContextOf(bc)) |ctx| {
            if (unloadHostPage(ctx, prompt) == .canceled) return error.CloseCanceled;
            self.endHostPage(ctx);
        } else {
            const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return error.NoSuchTab));
            switch (@import("dom").auxiliary_navigables.definitelyClose(window, prompt)) {
                .not_top_level => return error.NoSuchTab,
                .canceled => return error.CloseCanceled,
                .closed => {},
            }
        }
        self.tabGone(tab);
        self.releaseIfNoTabLeft();
    }

    /// The Browser's last tab is closed: no page is left for its agent to
    /// keep anything of, and what the closed ones held is garbage. Chrome
    /// ends the renderer process at this point - RenderProcessHostImpl::
    /// Cleanup shuts it down once no RenderFrameHost listener, keep-alive,
    /// shutdown-delay or worker reference is left (content/browser/
    /// renderer_host/render_process_host_impl.cc, Chromium 157.0.8103.78) -
    /// and the OS takes back every page's memory with it. A Browser outlives
    /// its last tab - it is a browser context, which a client may open a tab
    /// in again (chrome-devtools-mcp never disposes its isolated contexts) -
    /// so it gives that memory back the way the OS's critical memory pressure
    /// has it given back (platform_events.zig `releaseMemory`): a full
    /// collection at the loop's next task, then the heap's relief and the
    /// allocator's release - with no memory-pressure level, which would keep
    /// the Browser's back/forward cache down for the tabs it opens next
    /// (GitHub #590). Without it, the closed pages stayed until
    /// V8's memory reducer collected them, 30 s after their contexts were
    /// disposed (GH #138: 87 MB of five closed pages' heap until then). A tab
    /// closed while others stay open is left to the engine's own pacing, as
    /// a renderer whose other frames live on is in Chrome.
    fn releaseIfNoTabLeft(self: *Browser) void {
        var first: [1]u64 = undefined;
        if (self.traversableIds(&first) != 0) return;
        const events = @import("platform_events.zig").of(self.scope) orelse return;
        events.releaseMemory();
    }

    /// Release tab `tab`'s navigations held before their fetch (CDP
    /// Runtime.runIfWaitingForDebugger): it is no longer paused, and a
    /// navigation parked at the hold point goes on from a task
    /// (html.navigation.observer.release). Nothing for a tab not paused.
    pub fn releaseTab(self: *Browser, tab: TabId) void {
        const index = self.pausedIndex(tab) orelse return;
        _ = self.paused_tabs.orderedRemove(index);
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return;
        html_mod.navigation.observer.release(navigables, tab);
    }

    /// Whether tab `tab` is paused (its navigations wait for `releaseTab`).
    pub fn isTabHeld(self: *Browser, tab: TabId) bool {
        return self.pausedIndex(tab) != null;
    }

    /// Every tab a page opens from now on (window.open, a link's or form's
    /// target) starts paused until `releaseTab` - CDP's
    /// Target.setAutoAttach {waitForDebuggerOnStart: true} - or, with
    /// false, starts as usual.
    pub fn holdTabsOpenedByPages(self: *Browser, hold: bool) void {
        self.hold_page_tabs = hold;
    }

    /// Make tab `tab` the active one (BiDi browsingContext.activate, CDP
    /// Target.activateTarget, WebDriver Switch To Window, crane_tab_activate).
    /// The tab-focus ruling (the user, 2026-11-19: "Host decides, headless
    /// default"): with every tab focused - headless Chrome's, the default -
    /// this changes what `activeTab` answers, and nothing a page can observe;
    /// a host that narrows focus to its active tab (BrowserConfig.focus =
    /// .active_tab) moves the system focus with it (HTML 6.6.2): the tab
    /// that had it loses it, then `tab` gains it, each heard by its pages
    /// (html.focus.setSystemFocus).
    pub fn activateTab(self: *Browser, tab: TabId) !void {
        const bc = self.openTraversable(tab) orelse return error.NoSuchTab;
        if (self.narrowsFocus()) {
            if (self.activeTab()) |previous| if (previous != tab) if (self.openTraversable(previous)) |previous_bc| {
                html_mod.focus.setSystemFocus(previous_bc, false);
            };
            html_mod.focus.setSystemFocus(bc, true);
        }
        self.active_tab = tab;
    }

    /// Whether the host narrowed system focus to its active tab
    /// (BrowserConfig.focus).
    fn narrowsFocus(self: *const Browser) bool {
        return self.config.focus == .active_tab;
    }

    /// Whether a tab made from now on starts with system focus
    /// (html.Navigables.tab_system_focus): always, unless the host narrowed
    /// focus - then only the tab about to become the active one (`focused`).
    fn newTabsFocused(self: *Browser, focused: bool) void {
        const navigables = self.scope.table(.navigables, @import("dom").browser_state.Navigables) catch return;
        navigables.tab_system_focus = focused or !self.narrowsFocus();
    }

    /// Under narrowed focus, after the active tab went: the tab `activeTab`
    /// answers now - the first open one - is the active tab and has the
    /// system focus, as a browser activates a neighbour of a closed tab.
    fn focusNextActiveTab(self: *Browser) void {
        if (!self.narrowsFocus()) return;
        const id = self.activeTab() orelse return;
        const bc = self.openTraversable(id) orelse return;
        self.active_tab = id;
        html_mod.focus.setSystemFocus(bc, true);
    }

    /// The tab the host last activated, while it is open; else the first
    /// open one; null with none.
    pub fn activeTab(self: *Browser) ?TabId {
        if (self.active_tab) |id| if (self.openTraversable(id) != null) return id;
        var first: [1]u64 = undefined;
        return if (self.traversableIds(&first) > 0) first[0] else null;
    }

    /// Every open tab: the first page's, then the others in the order they
    /// were made. OWNED: `freeTabs`.
    pub fn listTabs(self: *Browser, allocator: std.mem.Allocator) ![]TabInfo {
        return self.traversables(allocator);
    }

    pub fn freeTabs(allocator: std.mem.Allocator, tabs: []TabInfo) void {
        freeTraversables(allocator, tabs);
    }

    /// The realm of tab `tab`'s active Window, or null.
    pub fn tabRealm(self: *Browser, tab: TabId) ?runtime.Context {
        return self.traversableRealm(tab);
    }

    /// The tab `realm`'s window is in: its browsing context's top-level
    /// traversable. Null for a realm that is no window of this thread's
    /// Browser (a worklet's, a realm with no global). Reads only: callable
    /// inside an engine interrupt (BrowserHost.ScriptAbort).
    pub fn tabOfRealm(realm: runtime.Context) ?TabId {
        const record = realm.getRealm() orelse return null;
        const global = record.global_object orelse return null;
        const window: *runtime.Instance = @ptrCast(@alignCast(global));
        const bc = @import("dom").browser_state.browsingContextOf(window) orelse return null;
        return bc.getTop().id;
    }

    /// `listener` hears the Browser's events from now on (host_events), on
    /// this thread, until `removeListener`.
    pub fn addListener(self: *Browser, listener: host_events.Listener) !void {
        try self.listeners.add(self.allocator, listener);
    }

    pub fn removeListener(self: *Browser, listener: host_events.Listener) void {
        self.listeners.remove(listener);
    }

    /// The Browser's host tells its listeners the Browser has crashed
    /// (host_events `crashed`; `crashed` says why), once, on this thread,
    /// before it ends the Browser - while its tabs are still listed, so a
    /// listener can name each (CDP: Inspector.targetCrashed and
    /// Target.targetCrashed per tab). False, telling nobody, when it has not
    /// crashed or was announced already.
    pub fn announceCrash(self: *Browser) bool {
        const reason = self.crashed() orelse return false;
        if (self.crash_announced) return false;
        self.crash_announced = true;
        self.listeners.emit(.{ .crashed = .{ .reason = reason } });
        return true;
    }

    /// Whether the Browser's agent was killed by its host - its pages ended
    /// for good at a shutdown (BrowserHost.endPages, engine.killAgent; GH
    /// #161) - rather than at its memory limit (`crashed`). Any thread.
    pub fn endedByHost(self: *const Browser) bool {
        return self.crashed() == null and self.agent_host.killed.load(.acquire);
    }

    /// Tell the host's listeners, once, that the Browser ends because its
    /// host ended its pages (host_events `ended_by_host`), on its thread,
    /// while its tabs are still listed: each lets go of what it keeps on
    /// this thread, whose posted commands are dropped from now on. Never a
    /// crash. False when it was not ended by its host, or was told already.
    pub fn announceEndedByHost(self: *Browser) bool {
        if (!self.endedByHost() or self.crash_announced) return false;
        self.crash_announced = true;
        self.listeners.emit(.ended_by_host);
        return true;
    }

    /// One navigable and its descendants, as `navigableTree` gives them
    /// (WebDriver BiDi browsingContext.Info).
    pub const NavigableInfo = struct {
        id: u64,
        /// Its parent navigable; null for a tab.
        parent: ?u64,
        /// The traversable whose page opened it (a tab only).
        opener: ?u64,
        /// Its active document's URL. OWNED.
        url: []u8,
        /// Its child navigables, to the depth asked for. OWNED.
        children: []NavigableInfo,
    };

    /// BiDi browsingContext.getTree: every open tab with its frames, or the
    /// navigable `root` (a tab or a frame) and its descendants, each to
    /// `max_depth` levels below it (null: all). OWNED: `freeNavigableTree`.
    /// error.NoSuchTab for a `root` that names no open navigable.
    pub fn navigableTree(self: *Browser, allocator: std.mem.Allocator, root: ?u64, max_depth: ?u32) ![]NavigableInfo {
        var list: std.ArrayListUnmanaged(NavigableInfo) = .empty;
        errdefer {
            for (list.items) |*info| freeNavigableInfo(allocator, info);
            list.deinit(allocator);
        }
        if (root) |id| {
            const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return error.NoSuchTab;
            const bc = navigables.byId(id) orelse return error.NoSuchTab;
            if (bc.is_closed or bc.active_window == null) return error.NoSuchTab;
            try list.append(allocator, try navigableInfoOf(allocator, bc, max_depth));
        } else {
            var ids: [256]u64 = undefined;
            const count = @min(self.traversableIds(&ids), ids.len);
            for (ids[0..count]) |id| {
                const bc = self.openTraversable(id) orelse continue;
                try list.append(allocator, try navigableInfoOf(allocator, bc, max_depth));
            }
        }
        return list.toOwnedSlice(allocator);
    }

    pub fn freeNavigableTree(allocator: std.mem.Allocator, tree: []NavigableInfo) void {
        for (tree) |*info| freeNavigableInfo(allocator, info);
        allocator.free(tree);
    }

    fn freeNavigableInfo(allocator: std.mem.Allocator, info: *NavigableInfo) void {
        for (info.children) |*child| freeNavigableInfo(allocator, child);
        allocator.free(info.children);
        allocator.free(info.url);
    }

    fn navigableInfoOf(allocator: std.mem.Allocator, bc: *html_mod.BrowsingContext, depth_left: ?u32) !NavigableInfo {
        const document: ?*runtime.Instance = if (bc.getActiveDocument()) |d| @ptrCast(@alignCast(d)) else null;
        const url = try documentUrl(allocator, document);
        errdefer allocator.free(url);
        var children: std.ArrayListUnmanaged(NavigableInfo) = .empty;
        errdefer {
            for (children.items) |*child| freeNavigableInfo(allocator, child);
            children.deinit(allocator);
        }
        const descend = if (depth_left) |left| left > 0 else true;
        if (descend) {
            for (bc.children.items) |child| {
                if (child.is_closed or child.active_window == null) continue;
                try children.append(allocator, try navigableInfoOf(allocator, child, if (depth_left) |left| left - 1 else null));
            }
        }
        const opener: ?u64 = if (bc.parent == null) (if (bc.opener) |o| (if (!bc.disowned and isOpenTopLevel(o)) o.id else null) else null) else null;
        return .{
            .id = bc.id,
            .parent = if (bc.parent) |p| p.id else null,
            .opener = opener,
            .url = url,
            .children = try children.toOwnedSlice(allocator),
        };
    }

    /// What `evaluateInTab` evaluates with.
    pub const EvaluateOptions = struct {
        /// When the completion value is a promise, wait for it to settle and
        /// answer its value or its reason (BiDi script.evaluate awaitPromise).
        await_promise: bool = false,
        /// The tab's document gets an activation notification first, as a
        /// user's input would give it (BiDi script.evaluate userActivation;
        /// HTML 6.4.3 "activation notification").
        user_activation: bool = false,
        /// How deep arrays and objects are serialized (remote_value; BiDi
        /// serializationOptions maxObjectDepth).
        max_depth: u32 = 1,
        /// How deep a node's children are serialized (BiDi
        /// serializationOptions maxDomDepth; 0, its default, gives none).
        max_dom_depth: u32 = 0,
        /// Whose shadow roots' children are serialized (BiDi
        /// serializationOptions includeShadowTree).
        include_shadow_tree: remote_value.ShadowTree = .none,

        /// The serialization options a result is serialized with.
        fn serialization(self: EvaluateOptions) remote_value.Options {
            return .{ .max_depth = self.max_depth, .max_dom_depth = self.max_dom_depth, .include_shadow_tree = self.include_shadow_tree };
        }
    };

    /// An evaluation's answer: a BiDi script.RemoteValue (`success`), or an
    /// exception's details (`exception`: {"text", "url", "lineNumber",
    /// "columnNumber", "exception": RemoteValue}). `json` is BORROWED for
    /// the callback.
    pub const EvaluateResult = struct {
        kind: enum { success, exception },
        json: []const u8,
    };

    /// Who hears an evaluation's answer, on the Browser's thread - at once,
    /// or when its promise settles. error.NoSuchTab, error.BrowserEnded (the
    /// Browser ended first), error.RealmEnded (the tab's document went
    /// first), or an engine error.
    pub const EvaluateCallback = struct {
        context: *anyopaque,
        done: *const fn (context: *anyopaque, result: anyerror!EvaluateResult) void,
    };

    /// Evaluate `source` as a classic script in tab `tab`'s active document's
    /// realm (BiDi script.evaluate, the host API's `evaluate`): its
    /// completion value, or what it threw - the host's script, never
    /// reported to the page's Window. `callback` hears the answer exactly
    /// once.
    pub fn evaluateInTab(self: *Browser, tab: TabId, source: []const u8, options: EvaluateOptions, callback: EvaluateCallback) void {
        const realm = self.tabRealm(tab) orelse return callback.done(callback.context, error.NoSuchTab);
        if (options.user_activation) {
            if (self.traversableWindow(tab)) |window| {
                if (interfaces.Window.get_document(window)) |document| html_mod.user_activation.notifyActivation(document) else |_| {}
            }
        }
        var capture: ExceptionCapture = .{ .allocator = self.allocator, .realm = realm, .serialization = options.serialization() };
        defer capture.deinit();
        const completion = engine.evaluateClassicScript(realm, .{ .utf8 = source }, "", null, .{ .report = ExceptionCapture.report, .host = &capture }) catch |err| {
            if (capture.json) |details| return callback.done(callback.context, .{ .kind = .exception, .json = details });
            return callback.done(callback.context, err);
        };
        defer completion.release();
        if (options.await_promise) {
            // BiDi script.evaluate: "If awaitPromise is true and
            // evaluationStatus.[[Value]] is a Promise" - PromiseResolve
            // answers the same object for a promise of %Promise%, so the
            // two are the same value exactly then.
            if (engine.promiseResolve(realm, completion.borrow())) |resolved| switch (resolved) {
                .normal => |promise| {
                    defer promise.release();
                    if (engine.sameValue(realm, promise.borrow(), completion.borrow())) {
                        return self.awaitEvaluation(realm, promise.borrow(), options, callback);
                    }
                },
                .throw => |thrown| thrown.release(),
            } else |_| {}
        }
        const json = remote_value.serialize(self.allocator, realm, completion.borrow(), options.serialization()) catch |err| return callback.done(callback.context, err);
        defer self.allocator.free(json);
        callback.done(callback.context, .{ .kind = .success, .json = json });
    }

    fn awaitEvaluation(self: *Browser, realm: runtime.Context, promise: runtime.JSValue, options: EvaluateOptions, callback: EvaluateCallback) void {
        const pending = self.allocator.create(PendingEvaluation) catch return callback.done(callback.context, error.OutOfMemory);
        pending.* = .{ .browser = self, .allocator = self.allocator, .realm = realm, .callback = callback, .serialization = options.serialization() };
        self.pending_evaluations.append(self.allocator, pending) catch {
            self.allocator.destroy(pending);
            return callback.done(callback.context, error.OutOfMemory);
        };
        engine.reactToPromise(realm, promise, &PendingEvaluation.steps, pending) catch |err| {
            _ = self.pending_evaluations.pop();
            self.allocator.destroy(pending);
            return callback.done(callback.context, err);
        };
    }

    /// Every host evaluation still awaiting a promise hears that the Browser
    /// ended; its reaction, which the engine drops with the agent, then only
    /// frees it.
    fn failPendingEvaluations(self: *Browser) void {
        while (self.pending_evaluations.pop()) |pending| {
            pending.browser = null;
            const callback = pending.callback;
            pending.answered = true;
            callback.done(callback.context, error.BrowserEnded);
        }
        self.pending_evaluations.deinit(self.allocator);
    }

    /// One host evaluation awaiting its promise.
    const PendingEvaluation = struct {
        /// Null once the Browser ended (it answered the callback then).
        browser: ?*Browser,
        allocator: std.mem.Allocator,
        realm: runtime.Context,
        callback: EvaluateCallback,
        serialization: remote_value.Options,
        answered: bool = false,

        const steps: engine.PromiseReactionSteps = .{ .fulfilled = fulfilled, .rejected = rejected, .dropped = dropped };

        fn fulfilled(data: ?*anyopaque, value: runtime.JSValue) void {
            const self: *PendingEvaluation = @ptrCast(@alignCast(data.?));
            self.answer(.success, value);
        }

        fn rejected(data: ?*anyopaque, reason: runtime.JSValue) void {
            const self: *PendingEvaluation = @ptrCast(@alignCast(data.?));
            self.answer(.exception, reason);
        }

        /// The reaction ended unrun: the tab's realm ended, or the agent.
        fn dropped(data: ?*anyopaque) void {
            const self: *PendingEvaluation = @ptrCast(@alignCast(data.?));
            if (!self.answered) {
                self.answered = true;
                self.forget();
                self.callback.done(self.callback.context, error.RealmEnded);
            }
            self.allocator.destroy(self);
        }

        fn answer(self: *PendingEvaluation, kind: @FieldType(EvaluateResult, "kind"), value: runtime.JSValue) void {
            defer self.allocator.destroy(self);
            if (self.answered) return;
            self.answered = true;
            self.forget();
            const json = switch (kind) {
                .success => remote_value.serialize(self.allocator, self.realm, value, self.serialization),
                .exception => exceptionDetailsJson(self.allocator, self.realm, "Uncaught (in promise)", "", 0, 0, value, self.serialization),
            } catch |err| return self.callback.done(self.callback.context, err);
            defer self.allocator.free(json);
            self.callback.done(self.callback.context, .{ .kind = kind, .json = json });
        }

        fn forget(self: *PendingEvaluation) void {
            const browser = self.browser orelse return;
            for (browser.pending_evaluations.items, 0..) |item, i| {
                if (item != self) continue;
                _ = browser.pending_evaluations.swapRemove(i);
                return;
            }
        }
    };

    /// What a host evaluation threw, as exception details JSON.
    const ExceptionCapture = struct {
        allocator: std.mem.Allocator,
        realm: runtime.Context,
        serialization: remote_value.Options,
        json: ?[]u8 = null,

        fn report(capture: ?*anyopaque, info: *const engine.ErrorInfo) void {
            const self: *ExceptionCapture = @ptrCast(@alignCast(capture.?));
            if (self.json != null) return;
            self.json = exceptionDetailsJson(self.allocator, info.realm orelse self.realm, info.message, info.filename, info.lineno, info.colno, info.error_value, self.serialization) catch null;
        }

        fn deinit(self: *ExceptionCapture) void {
            if (self.json) |json| self.allocator.free(json);
        }
    };

    fn exceptionDetailsJson(allocator: std.mem.Allocator, realm: runtime.Context, text: []const u8, url: []const u8, line: u32, column: u32, exception: runtime.JSValue, serialization: remote_value.Options) ![]u8 {
        const value = try remote_value.serialize(allocator, realm, exception, serialization);
        defer allocator.free(value);
        var out: std.Io.Writer.Allocating = .init(allocator);
        errdefer out.deinit();
        try out.writer.writeAll("{\"text\":");
        try std.json.Stringify.encodeJsonString(text, .{}, &out.writer);
        try out.writer.writeAll(",\"url\":");
        try std.json.Stringify.encodeJsonString(url, .{}, &out.writer);
        try out.writer.print(",\"lineNumber\":{d},\"columnNumber\":{d},\"exception\":{s}}}", .{ line, column, value });
        return out.toOwnedSlice();
    }

    /// HTML "close a top-level traversable" for a page the host made, up to
    /// its destruction, which is the host's (`endHostPage`): beforeunload
    /// when `prompt` asks for it, then pagehide and unload, children first,
    /// and its documents destroyed (dom.auxiliary_navigables.definitelyClose,
    /// whose host-page branch leaves the page to its host).
    fn unloadHostPage(ctx: *Context, prompt: @import("dom").auxiliary_navigables.Prompt) @import("dom").auxiliary_navigables.CloseOutcome {
        const bc = ctx.browsing_context orelse return .closed;
        const window: *runtime.Instance = @ptrCast(@alignCast(bc.getActiveWindow() orelse return .closed));
        return @import("dom").auxiliary_navigables.definitelyClose(window, prompt);
    }

    /// The back/forward cache's pages of every traversable `ending` opened -
    /// its popups, and theirs - leave now, while `ending`'s realm and the
    /// loop live: each one's realm descends from `ending`'s (a popup's first
    /// realm is made with its creator's as its parent, every later one with
    /// the one before it), and a realm ends before its parent. Another tab's
    /// pages, and the popups another page opened, stay (lane bfh1, GitHub
    /// #534; bfb_cache_test "the page that opened a popup ending evicts its
    /// cached pages first").
    fn evictPagesOpenedFrom(self: *Browser, ending: *html_mod.BrowsingContext) void {
        const cache = self.scope.existing(@import("back_forward_cache.zig").BackForwardCache) orelse return;
        const navigables = @import("dom").browser_state.existingNavigablesIn(self.scope) orelse return;
        for (navigables.contexts()) |bc| {
            if (bc == ending or bc.parent != null) continue;
            // The opener chain, bounded: an opener is set as a context is
            // made, so it never loops; the bound is a guard.
            var opener = bc.opener;
            var depth: usize = 0;
            while (opener) |o| : ({
                opener = o.opener;
                depth += 1;
            }) {
                if (depth == 64) break;
                if (o != ending) continue;
                cache.evictTraversable(@ptrCast(bc));
                break;
            }
        }
    }

    /// "Destroy a top-level traversable" for a page the host made, once it
    /// is unloaded: its realm ended (Context.deinit), its fetches let go.
    fn endHostPage(self: *Browser, ctx: *Context) void {
        // The page's own cached pages leave with it (Context.deinit evicts
        // its traversable's, first), and so do those of every popup it
        // opened (`evictPagesOpenedFrom`); another tab's stay restorable
        // (lane bfh1, GitHub #534).
        if (ctx.browsing_context) |bc| self.evictPagesOpenedFrom(bc);
        if (self.current_context == ctx) {
            self.current_context = null;
        } else for (self.tabs.items, 0..) |tab, i| {
            if (tab != ctx) continue;
            _ = self.tabs.orderedRemove(i);
            break;
        }
        ctx.deinit();
        self.allocator.destroy(ctx);
        // Fetch's "terminate a fetch group" for the page that ended, now.
        _ = self.agent_host.fetches.sweep();
        if (self.event_loop) |event_loop| _ = event_loop.drainCloseCallbacks();
    }

    /// Tab `tab` is gone: no longer paused, another tab active if it was,
    /// and the host told (`tab_destroyed`, after the close steps) unless the
    /// navigation observer told it already.
    fn tabGone(self: *Browser, tab: TabId) void {
        if (self.pausedIndex(tab)) |index| _ = self.paused_tabs.orderedRemove(index);
        const was_active = self.active_tab == tab;
        if (was_active) self.active_tab = null;
        if (self.forgetKnownTab(tab)) self.listeners.emit(.{ .tab_destroyed = .{ .tab = tab } });
        if (was_active) self.focusNextActiveTab();
    }

    fn pausedIndex(self: *Browser, tab: TabId) ?usize {
        return std.mem.indexOfScalar(TabId, self.paused_tabs.items, tab);
    }

    /// Whether `tab` was known (and now is not).
    fn forgetKnownTab(self: *Browser, tab: TabId) bool {
        const index = std.mem.indexOfScalar(TabId, self.known_tabs.items, tab) orelse return false;
        _ = self.known_tabs.swapRemove(index);
        return true;
    }

    // ------------------------------------------------------------------------
    // The navigation observer's dispatcher
    // ------------------------------------------------------------------------

    /// html.navigation.observer: one milestone of one of the Browser's
    /// navigables, at its spec step. A navigable made or destroyed is told
    /// to the host as a tab or a frame first; then every milestone is passed
    /// on as it is. Records and fans out only: no script runs here.
    fn notifyMilestone(context: *anyopaque, milestone: *const html_mod.navigation.observer.Milestone) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        // The navigables' network idleness first: a commit starts a count
        // over, DOMContentLoaded starts its detector, a navigable's end
        // takes them.
        self.network_idleness.onMilestone(milestone);
        const id = milestone.navigable_id;
        switch (milestone.event) {
            .navigable_created => |created| if (created.parent_id) |parent| {
                self.listeners.emit(.{ .frame_created = .{ .navigable = id, .parent = parent } });
            } else {
                self.known_tabs.append(self.allocator, id) catch {};
                // CDP's waitForDebuggerOnStart: a popup starts paused.
                if (created.created_by == .page and self.hold_page_tabs and self.pausedIndex(id) == null) {
                    self.paused_tabs.append(self.allocator, id) catch {};
                }
                // Where its first navigation goes: a page's popup's is the
                // milestone's (the open steps know it), the host's own tab's
                // createTab's.
                const first_url = switch (created.created_by) {
                    .host => self.creating_tab_url orelse created.url,
                    .page => created.url,
                };
                self.listeners.emit(.{ .tab_created = .{
                    .tab = id,
                    .opener = created.opener_id,
                    .made_by = switch (created.created_by) {
                        .host => .host,
                        .page => .page,
                    },
                    .url = first_url,
                } });
            },
            .navigable_destroyed => if (self.forgetKnownTab(id)) {
                if (self.pausedIndex(id)) |index| _ = self.paused_tabs.orderedRemove(index);
                self.listeners.emit(.{ .tab_destroyed = .{ .tab = id } });
                // A tab its page closed (window.close()) that was the active
                // one: the next has the focus.
                if (self.active_tab == id) {
                    self.active_tab = null;
                    self.focusNextActiveTab();
                }
            } else {
                self.listeners.emit(.{ .frame_destroyed = .{ .navigable = id } });
            },
            else => {},
        }
        self.listeners.emit(.{ .navigation = milestone });
    }

    /// html.navigation.document_start: a new document of one of the
    /// Browser's navigables is ready for host scripts, before its own run -
    /// passed to the listeners, which may run script for it.
    fn runDocumentStart(context: *anyopaque, start: *const html_mod.navigation.document_start.Start) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        self.listeners.emit(.{ .document_start = start });
    }

    /// html.navigation.user_prompts: a simple dialog opens - told to the
    /// listeners (host_events' dialog_opening), before this thread pauses.
    fn dialogOpening(context: *anyopaque, opening: *const html_mod.navigation.user_prompts.Opening) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        self.listeners.emit(.{ .dialog_opening = opening });
    }

    /// html.navigation.user_prompts: the dialog closed.
    fn dialogClosed(context: *anyopaque, closed: *const html_mod.navigation.user_prompts.Closed) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        self.listeners.emit(.{ .dialog_closed = closed });
    }

    /// html_core BrowsingContext.touchedByScript: script reached a frame's
    /// initial about:blank Window for the first time.
    fn frameTouched(context: *anyopaque, navigable: u64) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        self.listeners.emit(.{ .frame_touched = .{ .navigable = navigable } });
    }

    /// html.navigation.window_open: a page asks for a new window, before it
    /// is made.
    fn windowOpened(context: *anyopaque, opened: *const html_mod.navigation.window_open.Opened) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        self.listeners.emit(.{ .window_open = opened });
    }

    /// html.navigation.file_chooser: an `<input type="file">` is opening a
    /// file chooser.
    fn fileChooserOpening(context: *anyopaque, opening: *const html_mod.navigation.file_chooser.Opening) void {
        const self: *Browser = @ptrCast(@alignCast(context));
        self.listeners.emit(.{ .file_chooser_opening = opening });
    }

    /// The inspector client's runIfWaitingForDebugger: group `group` is a
    /// tab (devtools contexts.groupOf), whose start hold goes.
    fn inspectorRunIfWaiting(client_host: ?*anyopaque, group: engine.InspectorGroup) void {
        const self: *Browser = @ptrCast(@alignCast(client_host orelse return));
        self.releaseTab(group);
    }

    /// The inspector client's runMessageLoopOnPause: the debugger paused
    /// script of tab `group`. This thread blocks in a nested loop that runs
    /// only the session messages posted to it (BrowserHost.postSessionMessage
    /// - the inspector's, which resume or step) until quitMessageLoopOnPause:
    /// no task, timer or rendering runs meanwhile. Blink's
    /// MainThreadDebugger::runMessageLoopOnPause -> ClientMessageLoop::Run
    /// (third_party/blink/renderer/core/inspector/main_thread_debugger.cc;
    /// BSD-3, reproduced, not copied).
    fn inspectorRunMessageLoopOnPause(client_host: ?*anyopaque, group: engine.InspectorGroup) void {
        _ = group;
        const self: *Browser = @ptrCast(@alignCast(client_host orelse return));
        const pause = self.scope.of(runtime.BrowserPause) catch return;
        self.debugger_quit = false;
        const Quit = struct {
            fn met(context: *anyopaque) bool {
                const browser: *Browser = @ptrCast(@alignCast(context));
                return browser.debugger_quit;
            }
        };
        pause.pauseUntil(.{ .context = self, .met = Quit.met }, .debugger);
    }

    /// The inspector client's quitMessageLoopOnPause (Debugger.resume, a
    /// step): the nested loop ends after the message that asked.
    fn inspectorQuitMessageLoopOnPause(client_host: ?*anyopaque) void {
        const self: *Browser = @ptrCast(@alignCast(client_host orelse return));
        self.debugger_quit = true;
        if (self.scope.existing(runtime.BrowserPause)) |pause| pause.notify();
    }

    /// html.navigation.observer: whether navigable `navigable_id`'s
    /// navigation waits before its fetch - while its tab is paused.
    fn holdsNavigation(context: *anyopaque, navigable_id: u64) bool {
        const self: *Browser = @ptrCast(@alignCast(context));
        return self.pausedIndex(navigable_id) != null;
    }

    // ========================================================================
    // The developer console
    // ========================================================================

    /// The host shows this Browser's developer console from now on: the
    /// console output of every realm of it - its pages, their frames and
    /// popups, its workers - and their unhandled exceptions and rejections
    /// are reported to `host` (dom.developer_console: on the realm's thread,
    /// with the console's lock held; it runs no script), and no longer
    /// printed to stderr. Until `detachDeveloperConsole`, which a host calls
    /// before it ends.
    pub fn attachDeveloperConsole(self: *Browser, host_console: developer_console.Host) !void {
        try developer_console.attach(self.scope, host_console);
    }

    /// The host no longer shows the console: no report reaches it once this
    /// returns (one under way on a worker's thread has ended).
    pub fn detachDeveloperConsole(self: *Browser) void {
        developer_console.detach(self.scope);
    }

    /// The host's memory-pressure notification: the system is short of
    /// memory (an embedder forwarding the OS's signal, as Android WebView
    /// forwards onTrimMemory), or a remote end simulates it
    /// (Memory.simulatePressureNotification, src/devtools/domains/memory.zig).
    /// It is the platform's own event - the `memory_pressure` PlatformEvent,
    /// handed to the EventSink the platform's observers post through
    /// (platform_events.zig) - so it is answered exactly as the OS's is: at
    /// `.critical` by tasks of the window's loop and of every running
    /// worker's, at `.warning` and `.normal` by nothing but the Browser's
    /// back/forward cache, which keeps the level until the next one (GitHub
    /// #590: none kept while critical, 3 at a warning; back_forward_cache.zig
    /// `moderate_pressure_size`) - an embedder that raised it lowers it
    /// with `.normal`. Chrome's embedders
    /// call base::MemoryPressureListener::NotifyMemoryPressure, which is the
    /// path its own monitor takes (base/memory/memory_pressure_listener.cc,
    /// Chromium 157.0.8103.78). Any thread, while the Browser lives; nothing
    /// runs inside the call.
    pub fn notifyMemoryPressure(self: *Browser, level: platform.MemoryPressureLevel) void {
        const events = @import("platform_events.zig").of(self.scope) orelse return;
        const sink = events.eventSink();
        const event: platform.PlatformEvent = .{ .kind = .memory_pressure, .memory_pressure = level };
        sink.post(sink.context, &event);
    }

    /// Get the current URL
    pub fn getCurrentUrl(self: *Browser) ?[]const u8 {
        const ctx = self.current_context orelse return null;
        return ctx.url;
    }

    /// Check if browser is initialized
    pub fn isInitialized(self: *Browser) bool {
        return self.initialized and self.agent != null;
    }

    /// The page's agent (for advanced usage: engine operations that take one).
    pub fn getAgent(self: *Browser) ?*engine.Agent {
        return self.agent;
    }

    /// The current page's realm (for advanced usage)
    pub fn getRealm(self: *Browser) ?runtime.Context {
        const ctx = self.current_context orelse return null;
        return ctx.realm;
    }

    /// Check if the browser was initialized from a V8 snapshot
    ///
    /// Returns true if the browser's isolate was created from a snapshot,
    /// which means interface bindings are pre-registered and context creation
    /// is faster.
    pub fn isUsingSnapshot(self: *Browser) bool {
        return self.used_snapshot;
    }
};

test "Browser - basic lifecycle" {
    const testing = std.testing;
    const allocator = testing.allocator;

    // Note: This test requires V8 to be initialized, which may not be available
    // in all test environments. Skip if V8 is not available.
    var browser = Browser.init(allocator, .{}) catch |err| {
        // V8 not available in test environment
        if (err == error.V8InitFailed) return;
        return err;
    };
    defer browser.deinit();

    try testing.expect(browser.isInitialized());
    try testing.expect(browser.getAgent() != null);
}

comptime {
    // No byte of a Browser outside a test build (`Browser.run_probe`), and
    // no instruction: its hold is called only under `comptime
    // builtin.is_test` (`Browser.runEventLoopBlocking`).
    if (!builtin.is_test) std.debug.assert(@sizeOf(@FieldType(Browser, "run_probe")) == 0);
}
