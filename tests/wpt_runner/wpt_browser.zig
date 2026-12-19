//! WPT Browser Adapter
//!
//! This module wraps the production Browser API from `src/browser/` and adds
//! WPT-specific functionality like testharness.js loading and test completion detection.
//!
//! ## Architecture
//!
//! ```
//! WptBrowser (this file)
//!     │
//!     ├── Uses Browser (src/browser/Browser.zig) for:
//!     │   - V8 isolate management (single isolate, multiple contexts)
//!     │   - Context creation with proper WebIDL bindings
//!     │   - Event loop with libuv timers
//!     │   - HTML parsing with script execution
//!     │
//!     └── Adds WPT-specific:
//!         - testharness.js loading
//!         - Test completion detection via add_completion_callback
//!         - Test result collection
//!         - Script loading from WPT root
//! ```
//!
//! ## Why This Exists
//!
//! The Browser API in `src/browser/` is a general-purpose headless browser.
//! WPT tests need additional functionality:
//! - Loading testharness.js before each test
//! - Detecting when tests complete (via completion callbacks)
//! - Collecting test results in a specific format
//! - Loading scripts relative to WPT root
//!
//! This adapter provides that functionality while delegating core browser
//! behavior to the production Browser implementation.

const std = @import("std");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const Context = browser_mod.Context;

const test_harness = @import("test_harness.zig");
const testdriver_client = @import("testdriver_client.zig");
const test_parser = @import("test_parser.zig");
const host = @import("host");
const config = @import("config.zig");
const wpt_server = @import("wpt_server.zig");
const clock = @import("clock");
/// The JavaScript engine, for one operation: abortRunningScript at a run's
/// ceiling (script_deadline.zig), when the engine has it.
const engine = @import("engine");
const runtime = @import("runtime");
const dom = @import("dom");
/// The shared workers' manager (html.worker_host.SharedWorkerManager), for
/// the settle.
const html = @import("html_full");
const interfaces = @import("interfaces");
const script_deadline = @import("script_deadline.zig");

const log = std.log.scoped(.wpt_browser);

/// Default WPT test origin, used when no test URL is in hand.
///
/// Most tests run here, but a `.https.` test is fetched from
/// `https://web-platform.test:8443` (an `.h2.` one from :9000) and must be
/// told so — see `originOfUrl`.
const WPT_ORIGIN = "http://web-platform.test:8000";

const originOfUrl = wpt_server.originOfUrl;

/// Apply WPT URL rewrites (matching wpt serve behavior from tools/serve/serve.py)
/// These rewrites map friendly URLs to the actual file locations
fn applyWptRewrites(url: []const u8) []const u8 {
    // WebIDLParser.js -> webidl2.js (the actual file location)
    if (std.mem.eql(u8, url, "/resources/WebIDLParser.js")) {
        return "/resources/webidl2/lib/webidl2.js";
    }
    // Add more rewrites here as needed (from tools/serve/serve.py and tools/wpt/testfiles.py)
    return url;
}

/// WPT Browser - wraps Browser API with WPT-specific functionality
pub const WptBrowser = struct {
    allocator: std.mem.Allocator,
    /// Underlying browser instance (manages V8 isolate and event loop)
    browser: *Browser,
    /// WPT root directory for loading scripts
    wpt_root: []const u8,
    /// wptrunner's executors/test-wait.js with its class name filled in
    /// ("test-wait", as its crashtest executor fills it): `runCrashtest`.
    test_wait_js: ?[]const u8 = null,
    /// wptrunner's executors/testharness_webdriver_resume.js: the script its
    /// testharness executor runs (Execute Async Script) to read the page's
    /// next testdriver message.
    resume_js: ?[]const u8 = null,
    /// Number of tests run
    tests_run: usize,
    /// testdriver's local end: wptrunner's executor half, a WebDriver
    /// client of Crane's shipped remote end (testdriver_client.zig).
    client: *testdriver_client.Client,
    /// Ends script still running past a run's ceiling (script_deadline.zig):
    /// its thread runs only where the engine can abort a running script.
    script_deadline: script_deadline.ScriptDeadline = .{ .abort = abortAgentScript },

    /// Initialize WptBrowser with a fresh Browser instance. `poison_freed_state`:
    /// the runner poisons its allocator's frees (main.zig `poisoning`), so the
    /// Browser poisons the platform objects' freed state too
    /// (BrowserConfig.poison_freed_state).
    pub fn init(allocator: std.mem.Allocator, wpt_root: []const u8, poison_freed_state: bool) !*WptBrowser {
        const self = try allocator.create(WptBrowser);
        errdefer allocator.destroy(self);

        // Trust WPT's certificate authority, so `.https.` tests can be fetched
        // from :8443 at all. `wpt serve` signs its leaf certificate with a CA
        // it generates itself; nothing in the system trust store knows it.
        // The Browser's network context copies the path.
        const ca = try wptCertificateAuthority(allocator, wpt_root);
        defer if (ca) |path| allocator.free(path);

        // Create the underlying browser (manages V8 isolate)
        // The Browser Crane's own browser makes (tools/crane.zig, main): its
        // BrowserConfig's defaults, and nothing crane does not set - no
        // `log_performance`, which the runner used to turn on (the user,
        // 2026-11-09: "We should never special case something"). What the
        // runner adds is what WPT needs and a browser gets the same way: WPT's
        // certificate authority (the console's --ca-bundle) - and in the
        // bug-finding run alone the poisoned frees.
        // Media decoding is the compiled-in platform's capability
        // (media_decoding: kit/media_decoding's WAV in the default
        // platforms), as image decoding and the clipboard are - nothing a
        // host passes (the user, 2026-11-09 21:09 UTC: "The platform itself
        // that is compiled in will decide if these features are built within
        // the platform or dynamically link out to existing capabilities on
        // the platform").
        // And the TestUtils switch (GitHub #601): WPT's tests call
        // TestUtils.gc() (common/gc.js, Crane's own tests), which the
        // TestUtils Standard keeps out of a shipping configuration - the
        // console's --enable-test-utils, as Gecko's WPT profile sets
        // dom.testing.testutils.enabled and Chromium's WPT runs pass
        // --js-flags=--expose-gc to the shipped Chrome.
        const browser_instance = try Browser.init(allocator, .{
            .ca_bundle_path = ca,
            .poison_freed_state = poison_freed_state,
            .enable_test_utils = true,
        });
        errdefer browser_instance.deinit();
        // The production configuration only: the Browser's general memory is
        // its heap's (BrowserConfig.general_memory = .crane, allocator-
        // hardening batch B) wherever its rung has general pools - never the
        // embedder option `.host`.
        if (browser_instance.scope.heap) |heap| if (heap.general_pools and !browser_instance.scope.general) return error.GeneralMemoryNotProduction;

        const client = try testdriver_client.Client.create(allocator, browser_instance);
        errdefer client.destroy();

        self.* = WptBrowser{
            .allocator = allocator,
            .browser = browser_instance,
            .wpt_root = try allocator.dupe(u8, wpt_root),
            .tests_run = 0,
            .client = client,
        };
        if (comptime engine.capabilities.script_abort != .unsupported) try self.script_deadline.start();

        // A Web Worker's blob: script is resolved by fetch's scheme fetch
        // "blob", whose resolver crane.Process installs at start - on every
        // thread, a nested worker's too.

        // The harness is the page's own: testharness.js, the runner's
        // testharnessreport.js, testdriver.js and the runner's
        // testdriver-vendor.js are fetched from `wpt serve` where the page
        // includes them (wpt_server.zig serves the runner's two), as in a
        // browser under wptrunner. No realm gets anything of the runner's:
        // testdriver's actions reach the runner through the page's own
        // message queue, which the runner reads as wptrunner's executor
        // does (testdriver_client.zig).
        self.test_wait_js = self.loadTestWait() catch null;
        self.resume_js = self.loadWptScript("tools/wptrunner/wptrunner/executors/testharness_webdriver_resume.js") catch null;

        return self;
    }

    /// WPT's own certificate authority, for the Browser to trust: its path
    /// (OWNED), or null if the checkout has none.
    ///
    /// Only adds a CA; it does not relax verification. A `.https.` test served
    /// with a certificate this CA did not sign should still fail, because that
    /// is a real defect in the server, not in the test.
    fn wptCertificateAuthority(allocator: std.mem.Allocator, wpt_root: []const u8) !?[]u8 {
        const ca = try std.fs.path.join(allocator, &.{ wpt_root, "tools/certs/cacert.pem" });
        host.cwd().access(host.io(), ca, .{}) catch |err| {
            // Not fatal: a run that touches no `.https.` test never needs it.
            log.warn("no WPT certificate authority at {s} ({}); .https. tests will fail to connect", .{ ca, err });
            allocator.free(ca);
            return null;
        };
        return ca;
    }

    /// Settle the Browser onto a clean initial `about:blank` realm and force
    /// full GC + deferred-teardown drain so `wpt_runner_bug_finding` can
    /// sample net V8 handle deltas across a file boundary (`handle_gate.zig`).
    /// How `settleForHandleGate` ended.
    pub const Settle = struct {
        /// The end condition held: the event loop has no pending work (no
        /// runnable task, no worker it owns still running, no fetch in
        /// flight, no active timer, no teardown waiting) and no agent beyond
        /// the clean reading's is alive.
        settled: bool,
        rounds: usize,
        pending_work: bool,
        /// Live agents beyond `target_agents` when it ended (0 when settled).
        extra_agents: u64,
        /// The pages the back/forward cache keeps at the reading - 0 so far
        /// in every reading (lane hsettle1's probe, 2026-11-28: the settle's
        /// close of the file's popups and its navigation evict them all), so
        /// a later path that keeps one shows on the file's line.
        kept_pages: usize = 0,
    };

    /// The bound: rounds of one event-loop turn of at most 25 ms each.
    pub const settle_max_rounds = 80;

    /// Close the file's page and settle the Browser for the handle gate's
    /// reading (handle_gate.zig): navigate to about:blank, then run
    /// GC + deferred teardown and let the event loop turn until the closed
    /// page is really gone - the loop has no pending work
    /// (EventLoop.hasPendingWork: no worker this loop owns is running, no
    /// task, fetch, timer or teardown pending) and the process has no more
    /// live agents than at the clean reading (`target_agents`, the
    /// diagnostic counter live_agents: a worker's agent ends on its own
    /// thread) - then GC twice more so what that end released is collected.
    /// `settle_max_rounds` bounds it; a reading taken at the bound is
    /// `settled = false`, and the runner says so beside the file's check.
    /// Lane gate2: the earlier settle (about:blank + 2 GCs, no turn of the
    /// loop) read a page whose worker was still ending as a +1 leak - 515 of
    /// 631 handle-leak lines of a FULL bug-finding run were .any.js files.
    ///
    /// Before the loop, the closed page's workers that outlive it by design
    /// are ended, as Chromium's web-test harness ends a test's workers
    /// before its leak detector counts (content/web_test/browser/
    /// web_test_control_host.cc OnTestFinished, chromium/src
    /// 1fc0d8a8496083c28bf3116fba4600c14226591d; Blink's own detector,
    /// third_party/blink/renderer/controller/blink_leak_detector.cc
    /// PerformLeakDetection, refuses to count while any worker thread runs):
    /// - its service workers, which live on for their idle timeout (30 s):
    ///   "Terminate Service Worker" for every one the Browser is starting or
    ///   running (dom.service_worker_clients.terminateRunning; the harness's
    ///   ClearAllServiceWorkersForTest -> StopWorker), their registrations
    ///   kept - the runner ends its Browser after a file that left one;
    /// - its shared workers in their extended lifetime (10 s): closed now,
    ///   their timers cleared (SharedWorkerManager.closeOrphansNow; the
    ///   harness's TerminateAllSharedWorkers).
    /// The back/forward cache needs no flush (the harness's
    /// BackForwardCache::Flush): closeOldWindows' closes evict their
    /// popups' pages, Browser.navigate evicts every page before it unloads
    /// the file's, and the host's own page is never kept - lane hsettle1's
    /// probe read 0 kept pages at every reading. `kept_pages` says so per
    /// file. Bug-finding run only: the runner calls this under
    /// `comptime !wpt_options.production`.
    pub fn settleForHandleGate(self: *WptBrowser, target_agents: ?u64) Settle {
        var out: Settle = .{ .settled = false, .rounds = 0, .pending_work = false, .extra_agents = 0 };
        self.closeOldWindows();
        self.browser.navigateWithOptions("about:blank", .window, .{ .skip_load = true }) catch return out;
        _ = dom.service_worker_clients.terminateRunning(self.browser.scope);
        if (self.browser.scope.existing(html.worker_host.SharedWorkerManager)) |shared| _ = shared.closeOrphansNow();
        const page = self.browser.current_context orelse return out;
        const window = page.window_instance orelse return out;
        const agent = window.ctx.agent orelse return out;
        while (out.rounds < settle_max_rounds) : (out.rounds += 1) {
            engine.requestGarbageCollection(agent);
            self.browser.agent_host.deferred_teardown.drainAll();
            out.pending_work = if (self.browser.event_loop) |loop| loop.hasPendingWork() else false;
            const agents = counter("live_agents") orelse 0;
            out.extra_agents = if (target_agents) |t| agents -| t else 0;
            if (!out.pending_work and out.extra_agents == 0) {
                out.settled = true;
                break;
            }
            _ = self.browser.runEventLoopBlocking(25) catch {};
        }
        // What the end released: weak callbacks, finalizers, second-pass
        // wrappers.
        var pass: usize = 0;
        while (pass < 2) : (pass += 1) {
            engine.requestGarbageCollection(agent);
            self.browser.agent_host.deferred_teardown.drainAll();
        }
        // Every page the cache holds, those whose eviction is queued too.
        if (self.browser.scope.existing(browser_mod.back_forward_cache.BackForwardCache)) |cache| out.kept_pages = cache.entries.items.len;
        return out;
    }

    /// One of the engine's diagnostic counters, or null when it gives none.
    pub fn counter(name: []const u8) ?u64 {
        if (engine.capabilities.diagnostic_counters == .unsupported) return null;
        var buffer: [4096]u8 = undefined;
        var fixed = std.heap.FixedBufferAllocator.init(&buffer);
        const counters = engine.diagnosticCounters(fixed.allocator()) catch return null;
        for (counters) |c| {
            if (std.mem.eql(u8, c.name, name)) return if (c.value < 0) 0 else @intCast(c.value);
        }
        return null;
    }

    /// Cleanup
    pub fn deinit(self: *WptBrowser) void {
        // Before the agent goes: the thread holds its address.
        _ = self.endScriptDeadline();
        self.script_deadline.stop();

        // Pending testdriver commands give their promises back while the
        // engine is still up.
        self.client.destroy();

        if (self.test_wait_js) |js| self.allocator.free(js);
        if (self.resume_js) |js| self.allocator.free(js);
        self.allocator.free(self.wpt_root);
        self.browser.deinit();
        self.allocator.destroy(self);
    }

    /// wptrunner's test-wait.js, as its crashtest executor formats it
    /// (`f.read() % {"classname": "test-wait"}`). OWNED.
    fn loadTestWait(self: *WptBrowser) ![]const u8 {
        const source = try self.loadWptScript("tools/wptrunner/wptrunner/executors/test-wait.js");
        defer self.allocator.free(source);
        return std.mem.replaceOwned(u8, self.allocator, source, "%(classname)s", "test-wait");
    }

    /// Load a script from WPT root
    fn loadWptScript(self: *WptBrowser, relative_path: []const u8) ![]const u8 {
        const full_path = try std.fs.path.join(self.allocator, &.{ self.wpt_root, relative_path });
        defer self.allocator.free(full_path);

        // Use cwd-relative open since wpt_root may not be absolute
        const io = host.io();
        const script_file = host.cwd().openFile(io, full_path, .{}) catch |err| {
            log.warn("failed to open WPT script {s}: {}", .{ full_path, err });
            return err;
        };
        defer script_file.close(io);

        const stat = try script_file.stat(io);
        const content = try self.allocator.alloc(u8, stat.size);
        errdefer self.allocator.free(content);

        const bytes_read = try script_file.readPositionalAll(io, content, 0);
        if (bytes_read != stat.size) {
            return error.IncompleteRead;
        }

        return content;
    }

    /// wptrunner's `close_old_windows` (tools/wptrunner/wptrunner/executors/
    /// executorwebdriver.py), which `do_testharness` runs before each test:
    /// every window but the runner's own is closed with WebDriver's Close
    /// Window - HTML "close a top-level traversable" - so no window an earlier
    /// file opened lives into the next. Here the runner's window is the
    /// Browser's page, which the next file's navigate replaces; every other
    /// open top-level traversable - a popup a file opened (window.open, a
    /// link's or form's target) and left open - is closed through the
    /// Browser's close, the console's `:close`: beforeunload, unload, its
    /// documents destroyed and its browsing context closed
    /// (dom.auxiliary_navigables.definitelyClose).
    ///
    /// Before it a popup a file left open lived on into every later file of
    /// its runner (lane locks1, 2026-11-17: since nav4b2 a restored popup
    /// kept a shared worker's owner active, so web-locks/bfcache/contention's
    /// shared-worker variants failed after held.tentative in one runner).
    /// A closing popup's handlers run script, which may open another: up to
    /// a few passes, and one still open after them is named, as wptrunner
    /// raises for "the window remained open after sending the window close
    /// command".
    fn closeOldWindows(self: *WptBrowser) void {
        var ids: [64]u64 = undefined;
        var pass: usize = 0;
        while (pass < 4) : (pass += 1) {
            const host_id = self.browser.hostTraversableId();
            const count = self.browser.traversableIds(&ids);
            var closed: usize = 0;
            for (ids[0..@min(count, ids.len)]) |id| {
                if (host_id != null and id == host_id.?) continue;
                self.browser.closeTraversable(id) catch |err| switch (err) {
                    // Closed meanwhile (an opener's unload closed it).
                    error.NoSuchTraversable => continue,
                    else => {
                        log.warn("could not close the window of traversable {d} a previous file left open: {}", .{ id, err });
                        continue;
                    },
                };
                closed += 1;
            }
            if (closed == 0) return;
        }
        const host_id = self.browser.hostTraversableId();
        const left = self.browser.traversableIds(&ids);
        for (ids[0..@min(left, ids.len)]) |id| {
            if (host_id != null and id == host_id.?) continue;
            log.warn("the window of traversable {d} remained open after closing every window a previous file left", .{id});
        }
    }

    /// Run an HTML test via HTTP navigation
    ///
    /// Navigates to the test URL, fetches via HTTP, parses HTML, and executes scripts.
    /// This mimics real browser behavior where all content is fetched over the network.
    pub fn runHTMLTest(
        self: *WptBrowser,
        test_path: []const u8,
        test_url: []const u8,
        timeout_ms: u64,
        context_type: browser_mod.ContextType,
    ) !test_harness.TestResult {
        // The run's ceiling counts from its start, as wptrunner's per-URL
        // timeout does: the navigation, the parse and every script the parser
        // runs are inside it, and script still running past it is aborted
        // (script_deadline.zig). The wait for completion ends at the same
        // moment, so a slow load no longer buys a second full budget.
        const deadline = clock.monotonicMillis() + @as(i64, @intCast(timeout_ms));
        self.armScriptDeadline(deadline);
        defer _ = self.endScriptDeadline();

        // Phase clocks. `waitForCompletion` measures itself, but on a page of
        // synchronous subtests it starts after the work is already done, so on
        // its own it makes the most expensive files look free. Timing the two
        // phases ahead of it is what makes the per-file cost add up.
        // 0.15's std.time.Timer.start() could fail, so this was `catch null` and the
        // helpers below take a *?Timer. clock.Timer.start() is infallible, so the
        // optional is now explicit rather than incidental.
        var phase: ?clock.Timer = clock.Timer.start();

        // No window an earlier file opened is still open (wptrunner's
        // close_old_windows), before anything else of this file's start: a
        // closing popup's unload handlers run script.
        self.closeOldWindows();

        // Each test file starts with an empty cookie jar, no permission
        // override and an empty clipboard, as runTest's do.
        self.browser.cookie_jar.clear();
        resetPermissions(self.browser.scope);
        emptyClipboard(self.browser.scope);

        // A fresh top-level traversable for the file, on its initial
        // about:blank (HTML "create a new top-level traversable"), loaded
        // below by navigating it to the test URL - as wptrunner opens each
        // test in a browser's window.
        try self.browser.navigateWithOptions(test_url, context_type, .{
            .skip_load = true,
        });
        // Whatever testdriver actions the test left pending end with it,
        // before its page does.
        defer self.client.endTest();

        // Get the context
        const ctx = self.browser.current_context orelse return error.NoContext;

        // The fresh realm holds nothing of the previous file's harness. The
        // page's own includes load this one, over HTTP. The page's
        // document gets a Window of its
        // own when its navigation commits ("create and initialize a
        // Document object" step 7: the initial about:blank's origin is
        // opaque), so nothing put in the initial about:blank's realm would
        // reach the page - no browser keeps it either.
        try self.checkFreshRealm(ctx);

        const nav_ms = lapMs(&phase);

        // The page's load: HTML "navigate" of the traversable to the test
        // URL with user involvement "browser UI" - the fetch, the commit and
        // the parse, with its scripts, as the navigation's tasks, waited for
        // within the run's ceiling. Every script the page includes is
        // fetched from `wpt serve` - testharness.js, and at
        // /resources/testharnessreport.js the runner's own report, which the
        // server serves in place of the stock one (wpt_server.zig), as
        // wptrunner's server serves its own (environment.py, get_routes).
        const left_ms: u64 = @intCast(@max(1, deadline - clock.monotonicMillis()));
        ctx.loadPageWithOptions(.{ .timeout_ms = left_ms }) catch |err| {
            // The page's script reached its memory limit: its Browser has
            // crashed (`ensureNotCrashed`).
            try self.ensureNotCrashed();
            // A load its ceiling aborted, or one still in flight when the
            // ceiling came, is a run that timed out: the wait below lets the
            // harness report what ran. Any other failure is the page's.
            if (!self.script_deadline.abortedThisRun() and err != error.NavigationTimedOut) {
                var result = try test_harness.TestResult.init(self.allocator, test_path);
                result.status = .@"error";
                result.message = try std.fmt.allocPrint(self.allocator, "Page load error: {}", .{err});
                result.nav_ms = nav_ms;
                result.load_ms = lapMs(&phase);
                return result;
            }
        };

        // A page whose parse reaches no testharnessreport.js include gets no
        // harness hook and no results: it ends at the run's ceiling as
        // TIMEOUT, as it does in every browser under wptrunner (whose server
        // serves the report only at that include, and whose `wpt lint`
        // rejects a testharness page without it: MISSING-TESTHARNESSREPORT).
        // The runner used to install its hook after such a page's load
        // (`installHarnessLate`), a path no browser has (the user,
        // 2026-11-09).

        try self.ensureNotCrashed();
        const load_ms = lapMs(&phase);

        // testdriver's local end takes the test from here, as wptrunner's
        // executor does once WebDriver's navigate has returned: the test's
        // window is its current one, its actions released.
        self.beginTestDriver(deadline, test_url, self.resume_js orelse "");

        // Run event loop until test completes or timeout
        var result = try self.waitForCompletion(ctx, deadline, timeout_ms, test_path);
        result.nav_ms = nav_ms;
        result.load_ms = load_ms;

        self.tests_run += 1;
        return result;
    }

    /// Run a WPT crashtest (docs/writing-tests/crashtest.md): the file passes
    /// when its page loads and finishes without the process crashing - a
    /// crash is the supervisor's CRASH, as for any file - and TIMEOUT when it
    /// has not finished by the run's ceiling.
    ///
    /// What "finishes" means is wptrunner's own: its crashtest executor
    /// (tools/wptrunner/wptrunner/executors/executorwebdriver.py
    /// `WebDriverCrashtestExecutor.do_crashtest`) navigates to the file, which
    /// WebDriver ends at the page's load (page load strategy "normal"), then
    /// runs executors/test-wait.js with the class name "test-wait" as an
    /// asynchronous script: after `document.fonts.ready` and two animation
    /// frames it waits, while the root element has that class, for it to go
    /// (dispatching a `TestRendered` event first), and then calls back
    /// "complete". The runner reads that script from the WPT checkout
    /// (`test_wait_js`) rather than keeping a copy of its steps.
    pub fn runCrashtest(
        self: *WptBrowser,
        test_path: []const u8,
        test_url: []const u8,
        timeout_ms: u64,
    ) !test_harness.TestResult {
        const deadline = clock.monotonicMillis() + @as(i64, @intCast(timeout_ms));
        self.armScriptDeadline(deadline);
        defer _ = self.endScriptDeadline();
        var phase: ?clock.Timer = clock.Timer.start();

        self.closeOldWindows();
        self.browser.cookie_jar.clear();
        resetPermissions(self.browser.scope);
        emptyClipboard(self.browser.scope);
        try self.browser.navigateWithOptions(test_url, .window, .{ .skip_load = true });
        defer self.client.endTest();
        const ctx = self.browser.current_context orelse return error.NoContext;

        const nav_ms = lapMs(&phase);

        const left_ms: u64 = @intCast(@max(1, deadline - clock.monotonicMillis()));
        ctx.loadPageWithOptions(.{ .timeout_ms = left_ms }) catch |err| {
            try self.ensureNotCrashed();
            if (!self.script_deadline.abortedThisRun() and err != error.NavigationTimedOut) {
                var result = try test_harness.TestResult.init(self.allocator, test_path);
                result.status = .@"error";
                result.message = try std.fmt.allocPrint(self.allocator, "Page load error: {}", .{err});
                result.nav_ms = nav_ms;
                result.load_ms = lapMs(&phase);
                return result;
            }
        };

        // WebDriver "navigate to" returns once the document's readiness is
        // "complete" (the load event has fired).
        var loaded: PageLoaded = .{ .ctx = ctx };
        if (!PageLoaded.met(&loaded) and clock.monotonicMillis() < deadline) {
            _ = self.browser.spinEventLoopUntil(.{ .context = &loaded, .met = PageLoaded.met }, @intCast(@max(1, deadline - clock.monotonicMillis()))) catch null;
        }
        try self.ensureNotCrashed();
        const load_ms = lapMs(&phase);
        var result = try test_harness.TestResult.init(self.allocator, test_path);
        errdefer result.deinit(self.allocator);
        result.nav_ms = nav_ms;
        result.load_ms = load_ms;
        result.crashtest = true;

        // If the navigation or readyState wait already consumed the run's
        // ceiling, return TIMEOUT directly without running test-wait.js.
        if (self.script_deadline.abortedThisRun() or clock.monotonicMillis() >= deadline) {
            result.status = .timeout;
            result.message = try std.fmt.allocPrint(self.allocator, "Crashtest did not finish (load, then test-wait) within {}ms", .{timeout_ms});
            self.tests_run += 1;
            return result;
        }

        // wptrunner's crashtest executor: testdriver.run(url, wait_script) -
        // test-wait.js is the loop's resume script (Execute Async Script in
        // the test window), which answers "complete" once the page is done,
        // and the page's testdriver actions on the way.
        const wait_body = self.test_wait_js orelse return error.TestWaitScriptNotFound;
        self.beginTestDriver(deadline, test_url, wait_body);
        const start_time = clock.monotonicMillis();
        while (!self.script_deadline.abortedThisRun()) {
            if (self.client.completed) {
                result.duration_ms = @intCast(clock.monotonicMillis() - start_time);
                self.tests_run += 1;
                return result;
            }
            const now = clock.monotonicMillis();
            if (now >= deadline) break;
            self.turn(@min(@as(u64, @intCast(deadline - now)), 50));
        }
        result.status = .timeout;
        result.message = try std.fmt.allocPrint(self.allocator, "Crashtest did not finish (load, then test-wait) within {}ms", .{timeout_ms});
        result.duration_ms = @intCast(clock.monotonicMillis() - start_time);
        self.tests_run += 1;
        return result;
    }

    /// What `runCrashtest` waits for before test-wait.js: no top-level
    /// navigation is in flight (e.g. an onerror handler calling window.stop()
    /// and location.href='about:blank') and the page's document is "complete",
    /// or the page has none.
    const PageLoaded = struct {
        ctx: *Context,

        fn met(opaque_self: *anyopaque) bool {
            const self: *PageLoaded = @ptrCast(@alignCast(opaque_self));
            if (self.ctx.traversable) |record| {
                if (dom.top_level_traversables.isNavigating(record)) return false;
            }
            const document = self.ctx.document_instance orelse return true;
            const state = interfaces.Document.get_readyState(document) catch return true;
            return state == ._complete_;
        }
    };

    /// Milliseconds since the timer was last lapped, and reset it.
    ///
    /// Null timers report zero rather than failing the run: losing a phase
    /// breakdown is not worth losing a test result over.
    fn lapMs(timer: *?clock.Timer) u64 {
        // Capture by pointer: `timer.* orelse ...` would lap a copy and the
        // next phase would be measured from the wrong origin.
        if (timer.*) |*t| return t.lap() / std.time.ns_per_ms;
        return 0;
    }

    /// No state of a previous file's harness in the fresh realm: a leak is
    /// logged.
    fn checkFreshRealm(self: *WptBrowser, ctx: *Context) !void {
        const leak_check =
            \\(function() {
            \\  var leaks = [];
            \\  if (typeof window.__wpt_complete !== 'undefined') leaks.push('__wpt_complete=' + window.__wpt_complete);
            \\  if (typeof window.__wpt_results !== 'undefined') leaks.push('__wpt_results exists');
            \\  if (typeof test === 'function') leaks.push('test() already defined');
            \\  if (typeof Tests !== 'undefined') leaks.push('Tests object exists');
            \\  if (leaks.length > 0) {
            \\    console.log('[LEAK DETECTED] Previous test state found: ' + leaks.join(', '));
            \\    return 'LEAKED: ' + leaks.join(', ');
            \\  }
            \\  return 'CLEAN';
            \\})();
        ;
        const leak_str = ctx.evaluateScriptToString(leak_check, self.allocator) catch |err| {
            log.warn("loadTestHarness: leak check error: {}", .{err});
            return err;
        };
        defer self.allocator.free(leak_str);
        // Only print if there's a leak
        if (!std.mem.eql(u8, leak_str, "CLEAN")) {
            log.warn("loadTestHarness: state leak detected: {s}", .{leak_str});
        }
    }

    /// script_deadline's abort: HTML "abort a running script" in the page's
    /// agent. Runs on the deadline's thread.
    fn abortAgentScript(target: ?*anyopaque) void {
        if (comptime engine.capabilities.script_abort == .unsupported) return;
        const agent: *engine.Agent = @ptrCast(@alignCast(target orelse return));
        engine.abortRunningScript(agent);
    }

    /// Watch the run whose ceiling is `deadline_ms`: script still running past
    /// it is aborted (script_deadline.zig).
    fn armScriptDeadline(self: *WptBrowser, deadline_ms: i64) void {
        if (comptime engine.capabilities.script_abort == .unsupported) return;
        const agent = self.browser.agent orelse return;
        self.script_deadline.arm(agent, deadline_ms);
    }

    /// Stop watching the run. If its script was aborted, the agent runs script
    /// again from here (engine.resumeScripts) - for the harness's report, and
    /// for the next run. Whether it was aborted.
    fn endScriptDeadline(self: *WptBrowser) bool {
        if (comptime engine.capabilities.script_abort == .unsupported) return false;
        const aborts = self.script_deadline.disarm();
        if (aborts == 0) return false;
        if (self.browser.agent) |agent| engine.resumeScripts(agent);
        return true;
    }

    /// testdriver's local end starts the test in the host page's window, to
    /// end by `deadline`, reading the page's messages with `resume_source`.
    /// The resume script's argument is the test's URL without its server, as
    /// wptrunner's executor passes it (executors/base.py strip_server).
    fn beginTestDriver(self: *WptBrowser, deadline: i64, test_url: []const u8, resume_source: []const u8) void {
        const window = self.browser.hostTraversableId() orelse return;
        self.client.beginTest(window, stripServer(test_url), resume_source, deadline);
    }

    /// strip_server: the URL's path, query and fragment.
    fn stripServer(url: []const u8) []const u8 {
        const scheme = std.mem.indexOf(u8, url, "://") orelse return url;
        const path = std.mem.indexOfScalarPos(u8, url, scheme + 3, '/') orelse return "/";
        return url[path..];
    }

    /// The automation's permission reset before a test: every override a
    /// set_permission made is dropped, and every status it changed told so.
    /// wptrunner's Chrome executor sends CDP Browser.resetPermissions before
    /// every test (ChromeDriverTestharnessProtocolPart.reset_browser_state,
    /// tools/wptrunner/wptrunner/executors/executorchrome.py), which Chromium
    /// implements as PermissionControllerImpl::ResetPermissionOverrides. One
    /// Browser serves every file of a runner process, so without it an
    /// override outlived the file that set it (permissions/event-model.
    /// https.html leaves geolocation "granted": a later permissions-cg.https.
    /// html in the process heard no change and timed out). As the CDP command
    /// answers once the overrides are gone, this does not wait for the
    /// notifications, which go to the documents of the test that ended.
    pub fn resetPermissions(scope: *runtime.BrowserScope) void {
        const store = scope.existing(@import("permissions").BrowserStore) orelse return;
        const batch = store.resetOverrides() catch |err| {
            log.warn("the permission overrides were not reset: {}", .{err});
            return;
        };
        batch.release();
    }

    /// Turn the event loop for at most `wait_ms` - waking as soon as the page
    /// has sent a testdriver action - then run the actions it sent, from
    /// outside any task, as a WebDriver client's commands reach a browser.
    fn turn(self: *WptBrowser, wait_ms: u64) void {
        // runEventLoopBlocking's turns: at least one, then on while the loop
        // has work - and no further once the page has sent an action.
        const Goal = struct {
            client: *testdriver_client.Client,
            browser: *Browser,
            turns: u32 = 0,

            fn met(context: *anyopaque) bool {
                const goal: *@This() = @ptrCast(@alignCast(context));
                if (testdriver_client.Client.hasWork(goal.client)) return true;
                defer goal.turns += 1;
                if (goal.turns == 0) return false;
                const loop = goal.browser.event_loop orelse return true;
                return !loop.hasPendingWork();
            }
        };
        var goal: Goal = .{ .client = self.client, .browser = self.browser };
        _ = self.browser.spinEventLoopUntil(.{ .context = &goal, .met = Goal.met }, wait_ms) catch {
            _ = self.browser.runEventLoopBlocking(wait_ms) catch {};
        };
        self.client.pump();
    }

    /// The page's script reached its memory limit and its Browser crashed
    /// (Browser.crashed; GH #418): the file ends with error.RendererCrashed,
    /// which unwinds out of this child - its Browser ended by the child's
    /// own defers, so the bug-finding run still checks its teardown - and
    /// the supervisor journals the file CRASH and restarts the child, as
    /// wptrunner restarts a browser whose renderer crashed. Before GH #418
    /// the process aborted here; the file's status is the same.
    fn ensureNotCrashed(self: *WptBrowser) error{RendererCrashed}!void {
        const reason = self.browser.crashed() orelse return;
        switch (reason) {
            .out_of_memory => log.warn("the page crashed: out of memory (its script reached the JavaScript memory limit)", .{}),
        }
        return error.RendererCrashed;
    }

    /// A run whose script was aborted at its ceiling reached that ceiling: it
    /// is TIMEOUT, whatever the harness made of the abort (an aborted script
    /// can reach it as an uncaught error, which it reports as ERROR). The
    /// subtests it reported stay.
    fn markAborted(self: *WptBrowser, result: *test_harness.TestResult, timeout_ms: u64) !void {
        result.status = .timeout;
        if (result.message) |old| self.allocator.free(old);
        result.message = try std.fmt.allocPrint(self.allocator, "Test timed out after {}ms; script still running at the ceiling was aborted", .{timeout_ms});
    }

    /// How long `waitForCompletion` waits, past the ceiling, for a harness told
    /// to time out to report.
    const timeout_grace_ms: i64 = 2_000;

    /// Wait for test completion with proper blocking.
    ///
    /// This uses the new blocking event loop to efficiently wait for test completion.
    /// The test signals completion by setting `window.__wpt_complete = true`.
    ///
    /// @param ctx The browser context
    /// @param timeout_ms Maximum time to wait for completion
    /// @param test_path Test path for error reporting
    /// @return TestResult with test results or timeout status
    fn waitForCompletion(self: *WptBrowser, ctx: *Context, deadline: i64, timeout_ms: u64, test_path: []const u8) !test_harness.TestResult {
        const start_time = clock.monotonicMillis();
        // The run is armed from its start (runHTMLTest); nothing more of it
        // completes normally once its script has been aborted.
        defer _ = self.endScriptDeadline();

        // Polling interval for completion check
        // With proper blocking, we can use a longer interval while still being responsive
        // to timer events (blocking wakes on timer fire)
        const check_interval_ms: u64 = 50;

        while (true) {
            const now = clock.monotonicMillis();
            if (now >= deadline) break;
            if (self.script_deadline.abortedThisRun()) break;

            // Calculate how long to block
            const remaining: u64 = @intCast(deadline - now);
            const wait_time = @min(remaining, check_interval_ms);

            // Turn the event loop - timer callbacks, I/O, the page's tasks -
            // and run the testdriver actions the page sent.
            self.turn(wait_time);
            try self.ensureNotCrashed();

            // Check if test is complete
            if (self.isComplete(ctx)) {
                const aborted = self.endScriptDeadline();
                var result = try self.collectResults(ctx, start_time, test_path);
                if (aborted) try self.markAborted(&result, timeout_ms);
                return result;
            }
        }

        // The ceiling. A file under an explicit timeout has no harness timer
        // of its own, and `timeout()` is how the harness learns its budget is
        // spent: it completes, reporting every subtest that ran and the rest
        // as TIMEOUT or NOTRUN. A file on the harness's own timer ignores the
        // call. The grace is for completion callbacks queued behind it, and it
        // is bounded the same way: script still running past it is aborted.
        const aborted = self.endScriptDeadline();
        const grace_deadline = clock.monotonicMillis() + timeout_grace_ms;
        self.armScriptDeadline(grace_deadline);
        ctx.runScript("if (typeof timeout === 'function') timeout();") catch {};
        while (true) {
            if (self.isComplete(ctx)) {
                const aborted_in_grace = self.endScriptDeadline();
                var result = try self.collectResults(ctx, start_time, test_path);
                if (aborted or aborted_in_grace) try self.markAborted(&result, timeout_ms);
                return result;
            }
            const now = clock.monotonicMillis();
            if (now >= grace_deadline or self.script_deadline.abortedThisRun()) break;
            self.turn(@min(@as(u64, @intCast(grace_deadline - now)), check_interval_ms));
            try self.ensureNotCrashed();
        }
        _ = self.endScriptDeadline();

        // Timeout
        const duration = @as(u64, @intCast(clock.monotonicMillis() - start_time));
        var result = try test_harness.TestResult.init(self.allocator, test_path);
        result.status = .timeout;
        result.message = try std.fmt.allocPrint(self.allocator, "Test timed out after {}ms", .{timeout_ms});
        result.duration_ms = duration;
        return result;
    }

    /// Whether the harness has completed: `window.__wpt_complete` is true
    /// (the boolean, nothing merely truthy).
    fn isComplete(self: *WptBrowser, ctx: *Context) bool {
        const answer = ctx.evaluateScriptToString("window.__wpt_complete === true", self.allocator) catch return false;
        defer self.allocator.free(answer);
        return std.mem.eql(u8, answer, "true");
    }

    /// Collect test results from window.__wpt_results
    fn collectResults(self: *WptBrowser, ctx: *Context, start_time: i64, test_path: []const u8) !test_harness.TestResult {
        const duration = @as(u64, @intCast(clock.monotonicMillis() - start_time));

        // Get results JSON - "=" and the JSON text, or "" when there is
        // none to stringify (JSON.stringify(undefined) is undefined).
        const json_script =
            \\(function () { var s = JSON.stringify(window.__wpt_results); return typeof s === 'string' ? '=' + s : ''; })()
        ;
        const json_result = ctx.evaluateScriptToString(json_script, self.allocator) catch {
            var result = try test_harness.TestResult.init(self.allocator, test_path);
            result.status = .@"error";
            result.message = try self.allocator.dupe(u8, "Failed to collect test results");
            result.duration_ms = duration;
            return result;
        };

        defer self.allocator.free(json_result);
        if (json_result.len > 0) return try self.parseTestResults(json_result[1..], duration, test_path);

        var result = try test_harness.TestResult.init(self.allocator, test_path);
        result.status = .@"error";
        result.message = try self.allocator.dupe(u8, "No test results available");
        result.duration_ms = duration;
        return result;
    }

    /// Parse JSON test results into TestResult struct
    fn parseTestResults(self: *WptBrowser, json_str: []const u8, duration: u64, test_path: []const u8) !test_harness.TestResult {
        // Parse JSON
        const parsed = std.json.parseFromSlice(std.json.Value, self.allocator, json_str, .{}) catch {
            var result = try test_harness.TestResult.init(self.allocator, test_path);
            result.status = .@"error";
            result.message = try self.allocator.dupe(u8, "Failed to parse test results JSON");
            result.duration_ms = duration;
            return result;
        };
        defer parsed.deinit();

        const root = parsed.value;
        if (root != .object) {
            var result = try test_harness.TestResult.init(self.allocator, test_path);
            result.status = .@"error";
            result.message = try self.allocator.dupe(u8, "Invalid test results format");
            result.duration_ms = duration;
            return result;
        }

        // Get harness status
        const status_num = if (root.object.get("status")) |s| switch (s) {
            .integer => @as(i64, s.integer),
            .float => @as(i64, @intFromFloat(s.float)),
            else => 2, // Error
        } else 2;

        const harness_status: test_harness.HarnessStatus = switch (status_num) {
            0 => .ok,
            1 => .@"error",
            2 => .timeout,
            else => .@"error",
        };

        // Get message
        const message = if (root.object.get("message")) |m| switch (m) {
            .string => try self.allocator.dupe(u8, m.string),
            else => null,
        } else null;

        // Get subtests (Zig 0.15 ArrayList is unmanaged by default)
        // Note: We don't defer deinit here because ownership transfers to result
        var subtests: std.ArrayList(test_harness.SubtestResult) = .empty;
        errdefer subtests.deinit(self.allocator);

        if (root.object.get("tests")) |tests| {
            if (tests == .array) {
                for (tests.array.items) |test_item| {
                    if (test_item == .object) {
                        const name = if (test_item.object.get("name")) |n| switch (n) {
                            .string => try self.allocator.dupe(u8, n.string),
                            else => try self.allocator.dupe(u8, "<unknown>"),
                        } else try self.allocator.dupe(u8, "<unknown>");

                        const test_status_num = if (test_item.object.get("status")) |s| switch (s) {
                            .integer => @as(i64, s.integer),
                            .float => @as(i64, @intFromFloat(s.float)),
                            else => 2,
                        } else 2;

                        const test_status: test_harness.TestStatus = switch (test_status_num) {
                            0 => .pass,
                            1 => .fail,
                            2 => .timeout,
                            3 => .notrun,
                            else => .fail,
                        };

                        const test_message = if (test_item.object.get("message")) |m| switch (m) {
                            .string => try self.allocator.dupe(u8, m.string),
                            else => null,
                        } else null;

                        try subtests.append(self.allocator, .{
                            .name = name,
                            .status = test_status,
                            .message = test_message,
                        });
                    }
                }
            }
        }

        var result = try test_harness.TestResult.init(self.allocator, test_path);
        result.status = harness_status;
        result.message = message;
        result.subtests = subtests;
        result.duration_ms = duration;
        return result;
    }

    /// Build test URL from path.
    ///
    /// Scheme and port follow the `.h2.` and `.https.` markers in the
    /// filename (`wpt_server.testOriginFor`), the same way
    /// `wpt_server.buildTestUrl` does - a TLS test fetched over plain HTTP
    /// gets whatever the server chooses to serve on :8000, which is not the
    /// test.
    fn buildTestUrl(self: *WptBrowser, test_path: []const u8) ![]const u8 {
        return std.fmt.allocPrint(self.allocator, "{s}/{s}", .{ wpt_server.testOriginFor(test_path), test_path });
    }
};

/// Each file starts with its Browser's clipboard empty (lane clip1, [ruling
/// clip1-5]): one Browser serves every file of a runner process, so what a
/// file copied was still there for the next one, and
/// clipboard-apis/permissions/readText-denied passed or failed by the files
/// before it. Chromium's web-test runner clears its clipboard after every
/// test (content/web_test/browser/web_test_control_host.cc
/// WebTestControlHost::ResetBrowserAfterWebTest -> ResetMockClipboardHosts,
/// beside ResetPermissions); this empties it through the platform protocol,
/// as an embedder would (writeClipboard with no items).
fn emptyClipboard(scope: *runtime.BrowserScope) void {
    if (!html.execcommand.clipboard_platform.emptyClipboard(scope)) log.debug("the clipboard was not emptied", .{});
}
