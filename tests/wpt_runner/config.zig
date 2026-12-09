//! WPT Runner Configuration
//!
//! Defines test categories, exclusion patterns, and runtime settings for
//! the WPT test runner.
//!
//! ## In-Scope Categories
//!
//! These are the WHATWG/W3C spec categories we implement and test:
//! - url/ - URL Standard
//! - urlpattern/ - URLPattern Standard
//! - encoding/ - Encoding Standard
//! - console/ - Console Standard
//! - mimesniff/ - MIME Sniffing Standard
//! - streams/ - Streams Standard
//! - fetch/ - Fetch Standard
//! - xhr/ - XMLHttpRequest Standard
//! - dom/ - DOM Standard
//! - html/ - HTML Standard (non-rendering only)
//! - cookiestore/ - Cookie Store API
//! - webidl/, custom-elements/, websockets/, navigation-api/
//! - tier 1 (2026-10-01): shadow-dom/, IndexedDB/, WebCryptoAPI/, webstorage/,
//!   domxpath/, domparsing/, selection/, cookies/, wasm/, FileAPI/, workers/
//! - tier 2 (2026-10-01): referrer-policy/, content-security-policy/,
//!   mixed-content/, cors/, subresource-integrity/, trusted-types/,
//!   sanitizer-api/, upgrade-insecure-requests/, service-workers/,
//!   user-timing/, resource-timing/, navigation-timing/,
//!   performance-timeline/, hr-time/, beacon/, eventsource/, webmessaging/,
//!   web-locks/, compression/, permissions/
//! - approved expansion (2026-10-22): accname/, html-aam/, wai-aria/,
//!   mathml/, css/, editing/, quirks/
//! - lane a11y1's accessibility files (2026-11-24): core-aam/, dpub-aam/,
//!   graphics-aria/, svg-aam/
//!
//! `in_scope_categories` below is the list; keep it in step with the INCLUDE
//! table of tools/wpt_subset.py, which writes the 0.1 worklist. Categories
//! enable directory discovery; the worklist defines the approved file subset.
//!
//! ## Out-of-Scope Categories
//!
//! These require rendering or browser-specific features:
//! - layout and paint tests (CSS syntax, values and CSSOM are in scope)
//! - 2dcontext/ - Canvas 2D (require graphics)
//! - webgl/ - WebGL (require graphics)

const std = @import("std");

/// Test timeout configuration
pub const Timeout = enum {
    /// Normal timeout: 10 seconds
    normal,
    /// Long timeout: 60 seconds (for complex async tests)
    long,

    pub fn toMillis(self: Timeout) u64 {
        return switch (self) {
            .normal => 10_000,
            .long => 60_000,
        };
    }

    /// Whether the runner, not testharness.js, times this file out - by
    /// `setup({explicit_timeout: true})`, and a call to the harness's
    /// `timeout()` at the runner's ceiling.
    ///
    /// testharness.js arms its own timeout from `<meta name="timeout">`,
    /// found in `WindowTestEnvironment.test_timeout()` by walking
    /// `document.getElementsByTagName("meta")`. The runner installs
    /// testharness.js before the page is fetched - `loadTestHarness`, then
    /// `loadPageWithOptions` - so that walk sees an empty document and always
    /// arms `settings.harness_timeout.normal`, 10s. A `long` file ran under a
    /// 60s ceiling and a 10s harness timer, and the harness won.
    ///
    /// `setup({timeout_multiplier: 6})` put the two clocks back in step, and
    /// broke every file that waits with `step_timeout`: testharness scales
    /// those waits by the same multiplier, so a file's own 6s of settling
    /// became 36s. `the-script-element/moving-between-documents/` waits
    /// `step_timeout(2000)` and `step_timeout(4000)` after loading two slow
    /// frames, and once those frames loaded for real it ran past its ceiling
    /// in every file.
    ///
    /// An explicit timeout is what WPT's own runner uses for every file: the
    /// harness never ends the file itself, `step_timeout` stays real time,
    /// and the runner's ceiling - the one clock - ends it through `timeout()`,
    /// so the harness still reports every subtest that ran.
    pub fn explicitTimeout(self: Timeout) bool {
        return switch (self) {
            .normal => false,
            .long => true,
        };
    }
};

/// `Timeout.explicitTimeout` for a budget already flattened to milliseconds:
/// the harness keeps its own timer only while that fits inside the budget.
pub fn explicitTimeoutForMillis(millis: u64) bool {
    return millis > Timeout.normal.toMillis();
}

/// Test file type determined by extension
pub const FileType = enum {
    /// HTML test document
    html,
    /// XML test document (XHTML, SVG, or generic XML); MIME selects the parser.
    xml,
    /// Multi-context JavaScript test (window + worker)
    any_js,
    /// Window-only JavaScript test
    window_js,
    /// Worker-only JavaScript test
    worker_js,
    /// Unknown/unsupported file type
    unknown,

    pub fn fromPath(path: []const u8) FileType {
        if (std.mem.endsWith(u8, path, ".any.js")) return .any_js;
        if (std.mem.endsWith(u8, path, ".window.js")) return .window_js;
        if (std.mem.endsWith(u8, path, ".worker.js")) return .worker_js;
        if (std.mem.endsWith(u8, path, ".html") or std.mem.endsWith(u8, path, ".htm")) return .html;
        for ([_][]const u8{ ".xhtml", ".xht", ".svg", ".xml" }) |extension| {
            if (std.mem.endsWith(u8, path, extension)) return .xml;
        }
        return .unknown;
    }
};

/// Test category configuration
pub const TestCategory = struct {
    /// Directory name in WPT tree
    name: []const u8,
    /// Whether this category is enabled for testing
    enabled: bool = true,
    /// Description of what this category tests
    description: []const u8 = "",
};

/// In-scope test categories
/// These match the WHATWG/W3C specs implemented in this project.
///
/// This list, `exclusion_patterns` and `anchored_exclusions` below define the
/// runner's own scope.
/// `--full-corpus` bypasses both (selection.Scope.full_corpus): a wpt.fyi
/// upload reports every testharness test, not just the ones Crane targets.
pub const in_scope_categories: []const TestCategory = &.{
    .{ .name = "url", .description = "URL Standard" },
    .{ .name = "urlpattern", .description = "URLPattern Standard" },
    .{ .name = "encoding", .description = "Encoding Standard" },
    .{ .name = "console", .description = "Console Standard" },
    .{ .name = "mimesniff", .description = "MIME Sniffing Standard" },
    .{ .name = "streams", .description = "Streams Standard" },
    .{ .name = "fetch", .description = "Fetch Standard" },
    .{ .name = "xhr", .description = "XMLHttpRequest Standard" },
    .{ .name = "dom", .description = "DOM Standard" },
    .{ .name = "html", .description = "HTML Standard (non-rendering)" },
    .{ .name = "fullscreen", .description = "Fullscreen API" },
    // Lane tpw (the integrator, 2026-11-22): in the worklist under the scope line (tools/wpt_subset.py).
    .{ .name = "page-visibility", .description = "Page Visibility (HTML 6.2)" },
    .{ .name = "screen-orientation", .description = "Screen Orientation API" },
    .{ .name = "resize-observer", .description = "Resize Observer" },
    .{ .name = "intersection-observer", .description = "Intersection Observer (non-geometry API)" },
    // Lane icon2 (main's ruling icon2-1): in the worklist under the scope line (tools/wpt_subset.py).
    .{ .name = "forced-colors-mode", .description = "CSS Color Adjustment 1 forced colors mode (computed values)" },
    .{ .name = "ecmascript", .description = "ECMA-262/402 cases WPT reports (locale-compat, regexp-lookbehind)" },
    .{ .name = "cookiestore", .description = "Cookie Store API" },
    .{ .name = "webidl", .description = "WebIDL bindings" },
    // The three below were in the 0.1 worklist (tools/wpt_subset.py) but not
    // here, so `wpt_runner websockets/` reported "No tests found" and exited 0
    // while 781 worklist files - 18% of the corpus - were invisible to any
    // directory run. Only --from-file reached them. Keep this list and the
    // worklist's INCLUDE table in step.
    .{ .name = "custom-elements", .description = "Custom Elements (HTML)" },
    .{ .name = "websockets", .description = "WebSockets (HTML), via libcurl" },
    .{ .name = "navigation-api", .description = "Navigation API (HTML)" },
    // Tier 1 of the 0.1 scope (the user, 2026-10-01): the core headless APIs
    // real apps and agents use.
    .{ .name = "shadow-dom", .description = "DOM Standard shadow trees, slots, retargeting" },
    .{ .name = "IndexedDB", .description = "IndexedDB" },
    .{ .name = "WebCryptoAPI", .description = "Web Crypto" },
    .{ .name = "webauthn", .description = "Web Authentication, virtual authenticators" },
    .{ .name = "webstorage", .description = "localStorage / sessionStorage" },
    .{ .name = "domxpath", .description = "document.evaluate / XPath" },
    .{ .name = "domparsing", .description = "DOMParser, XMLSerializer, innerHTML" },
    .{ .name = "selection", .description = "Selection API" },
    .{ .name = "cookies", .description = "HTTP cookies, via libcurl" },
    .{ .name = "wasm", .description = "WebAssembly JS and Web APIs" },
    .{ .name = "FileAPI", .description = "Blob, File, FileReader, blob URLs" },
    .{ .name = "workers", .description = "Dedicated and shared workers" },
    // Tier 2 (the user, 2026-10-01): security, performance timing, service
    // workers.
    .{ .name = "referrer-policy", .description = "Referrer Policy" },
    .{ .name = "content-security-policy", .description = "Content Security Policy" },
    .{ .name = "mixed-content", .description = "Mixed Content" },
    .{ .name = "cors", .description = "CORS" },
    .{ .name = "subresource-integrity", .description = "Subresource Integrity" },
    .{ .name = "trusted-types", .description = "Trusted Types" },
    .{ .name = "sanitizer-api", .description = "HTML Sanitizer API" },
    .{ .name = "upgrade-insecure-requests", .description = "Upgrade Insecure Requests" },
    .{ .name = "service-workers", .description = "Service Workers and the Cache API" },
    .{ .name = "user-timing", .description = "User Timing" },
    .{ .name = "resource-timing", .description = "Resource Timing" },
    .{ .name = "navigation-timing", .description = "Navigation Timing" },
    .{ .name = "performance-timeline", .description = "Performance Timeline" },
    .{ .name = "long-animation-frame", .description = "Long Animation Frames" },
    .{ .name = "event-timing", .description = "Event Timing" },
    .{ .name = "hr-time", .description = "High Resolution Time" },
    .{ .name = "beacon", .description = "Beacon" },
    .{ .name = "eventsource", .description = "Server-Sent Events" },
    .{ .name = "webmessaging", .description = "MessageChannel, BroadcastChannel, postMessage" },
    .{ .name = "web-locks", .description = "Web Locks" },
    .{ .name = "compression", .description = "Compression Streams" },
    .{ .name = "permissions", .description = "Permissions API" },
    .{ .name = "geolocation", .description = "W3C Geolocation API" },
    // Lane clip1 (GitHub #125, [ruling clip1-1]): the Clipboard API and events.
    .{ .name = "clipboard-apis", .description = "Clipboard API and events" },
    // The user, 2026-10-29: Web Animations joins the 0.1 worklist.
    .{ .name = "web-animations", .description = "Web Animations" },
    // Approved worklist expansion (the user, 2026-10-22). These categories
    // must also be discoverable without --from-file; the worklist carries
    // their per-file scope, including the approved mixed geometry cases.
    .{ .name = "accname", .description = "Accessible name computation" },
    .{ .name = "html-aam", .description = "HTML accessibility mappings" },
    .{ .name = "wai-aria", .description = "ARIA reflection and semantics" },
    .{ .name = "mathml", .description = "MathML DOM integration and focus" },
    .{ .name = "css", .description = "CSS syntax, selectors, values and CSSOM" },
    .{ .name = "editing", .description = "Editing commands and DOM mutations" },
    .{ .name = "quirks", .description = "Quirks parsing and DOM behavior" },
    // The integrator, 2026-11-23 (lane vtt1): WebVTT's API and parsing joins the worklist.
    .{ .name = "webvtt", .description = "WebVTT: VTTCue, VTTRegion, file and cue text parsing" },
    // The integrator, 2026-11-24 7:27 AM ET (lane a11y1's survey): the
    // computed role and label files outside accname/, html-aam/ and
    // wai-aria/ (tools/wpt_subset.py names each file).
    .{ .name = "core-aam", .description = "Core accessibility mappings: computed roles in context" },
    .{ .name = "dpub-aam", .description = "DPUB-ARIA computed roles" },
    .{ .name = "graphics-aria", .description = "WAI-ARIA Graphics computed roles" },
    .{ .name = "svg-aam", .description = "SVG accessible names and computed roles" },
    // The integrator, 2026-11-25 7:41 PM ET (lane xfo1): HTML 7.7 X-Frame-Options.
    .{ .name = "x-frame-options", .description = "X-Frame-Options framing control (HTML 7.7)" },
    // Crane's own tests (GH #240, the integrator 2026-12-09 [ruling cwl1-1]):
    // every file under crane/ that WPT's manifest rules make a testharness
    // test or a crashtest, taken from the committed tree by tools/wpt_subset.py
    // (`crane_test_exclusions` below are the exception).
    .{ .name = "crane", .description = "Crane's own tests (tests/wpt/crane/)" },
};

/// Crane test files that WPT's rules make tests but that are not tests of
/// Crane, so the worklist leaves them out (tools/wpt_subset.py
/// CRANE_EXCLUDE says the same): crane/harness-overhead/ is 200 copies of an
/// empty test that measure what a runner costs per file, run on their own in
/// Crane and in a browser by the reference run (its README: "they are not WPT
/// tests and never join the worklist"; [ruling cwl1-1]).
pub const crane_test_exclusions = [_][]const u8{"crane/harness-overhead/"};

/// Exclusion patterns for paths that shouldn't be tested
/// These are tests that require rendering, graphics, or other unsupported features
pub const exclusion_patterns: []const []const u8 = &.{
    // HTML rendering tests
    "html/rendering/",
    "html/canvas/",
    "html/webappapis/animation-frames/",
    // Visual/interactive tests
    "/visual/",
    // WPT's own infrastructure/ tests: `anchored_exclusions` below, matched
    // at the start of the path only.
    // Print tests
    "/print/",
    // Tentative/experimental tests (proposed features not yet in specs)
    "/tentative/",
    ".tentative.",

    // ==========================================================================
    // WPT Infrastructure Test Exclusions
    // These patterns exclude tests that require protocols/infrastructure beyond
    // the current WPT runner capabilities. Applies when running infrastructure/
    // ==========================================================================

    // WebDriver BiDi protocol tests (12 failures)
    // BiDi requires WebSocket-based bidirectional browser automation protocol
    // (~5000+ LOC) for features like real-time subscriptions, emulation, bluetooth.
    // Spec: https://w3c.github.io/webdriver-bidi/
    //
    // Anchored where BiDi lives. The bare `bidi/` this used to be also hid
    // selection/bidi/ - the same substring flaw as `browsers/` below.
    "infrastructure/testdriver/bidi/",
    "webdriver/bidi/",

    // HTTP/3 (QUIC) / WebTransport tests (2 failures)
    // Requires curl built with HTTP/3 support (ngtcp2+nghttp3 or quiche)
    // and wpt serve configured with H3 endpoint.
    // curl_ffi.zig has CURL_HTTP_VERSION_3 ready for future enablement.
    "-h3.",
    "webtransport-h3",

    // WPT's own browser-driver test (1 failure)
    // infrastructure/browsers/ exercises geckodriver/chromedriver launching,
    // which is browser automation rather than a web platform API.
    //
    // Anchored at `infrastructure/`. These patterns are matched with `indexOf`,
    // so the bare `browsers/` this used to be was a substring rule that also
    // matched all 701 `html/browsers/` sources - the entire browsing-contexts
    // corpus, silently, while `isInScope` looked right because `html` matched.
    "infrastructure/browsers/",

    // Proxy Auto-Config (PAC) tests (1 failure)
    // PAC requires: PAC file fetching, JS evaluation per-request, proxy routing.
    // Significant infrastructure (~500-1000 LOC) for non-web-platform feature.
    "server/test-pac",

    // File upload tests (1 failure)
    // Requires server-side Python execution for form POST handling.
    // The WPT server needs to execute .py files, not just serve them.
    "testdriver/file_upload",

    // Media autoplay tests (2 failures)
    // Requires actual HTMLMediaElement implementation with play/pause state.
    // Our polyfill doesn't fully intercept the native element behavior.
    "assumptions/allowed-to-play",

    // ==========================================================================
    // WPT Infrastructure Helper Files (not standalone tests)
    // These are loaded by parent tests with specific parameters (uuid, etc.)
    // ==========================================================================

    // Channel test helpers - loaded via window.open/iframe with ?uuid= parameter
    "channels/child_message.html",
    "channels/child_script.html",
    "channels/serialize_child.html",
};

/// Exclusions matched as a leading path, "dir/..." or "/dir/...", never as a
/// substring: WPT's own infrastructure/ tests (the harness's, not a web
/// platform feature; out of regular runs, as a full-corpus run reports them).
/// It was the substring `/infrastructure/`, which hid all of
/// html/infrastructure/ - HTML's common infrastructure chapter - and missed
/// infrastructure/ itself, whose relative paths have no leading slash. And
/// `crane_test_exclusions`, so a directory run of crane/ runs what the
/// worklist lists.
pub const anchored_exclusions: []const []const u8 = &([_][]const u8{
    "infrastructure/",
} ++ crane_test_exclusions);

/// Check if a path matches any exclusion pattern
pub fn isExcluded(path: []const u8) bool {
    const rel = if (path.len > 0 and path[0] == '/') path[1..] else path;
    for (anchored_exclusions) |prefix| {
        if (std.mem.startsWith(u8, rel, prefix)) return true;
    }
    for (exclusion_patterns) |pattern| {
        if (std.mem.indexOf(u8, path, pattern) != null) {
            return true;
        }
    }
    return false;
}

/// Path shapes that are usually not tests: support files, manual tests,
/// reftest references.
///
/// For the legacy filesystem walk (`--legacy-scan`) ONLY, which has nothing
/// else to tell a test from a helper. Everything else selects from
/// MANIFEST.json, which says what each file is, so these guesses must not
/// filter it: `-ref.html` hid custom-elements/state/custom-state-set-strong-ref.html,
/// a testharness test in the 0.1 worklist, from every directory run. Against
/// the manifest's testharness sources the others match nothing.
pub const non_test_patterns: []const []const u8 = &.{
    // Manual tests
    "-manual.html",
    "-manual.htm",
    // Support files (not tests themselves)
    "/support/",
    "/resources/",
    "/.well-known/",
    // Reference files (reftests' visual comparison)
    "-ref.html",
    "-ref.htm",
};

/// Whether the legacy scan should skip `path` as a non-test (`non_test_patterns`).
pub fn isNonTestFile(path: []const u8) bool {
    for (non_test_patterns) |pattern| {
        if (std.mem.indexOf(u8, path, pattern) != null) return true;
    }
    return false;
}

/// Worklist prefixes that hold crashtests only, outside every in-scope
/// category (tools/wpt_subset.py CRASHTEST_INCLUDE_EXTRA): the worklist runs
/// them by its `--from-file`, and a directory run never takes them -
/// accessibility/'s testharness files are not in scope (the a11y suites are
/// accname/, html-aam/ and the others above), only its crashtests/, the 59
/// accessibility-tree crashtests the 0.1 worklist holds (lane gate2,
/// 2026-11-27; the integrator: "OK if it is for crashtests only").
pub const crashtest_only_prefixes = [_][]const u8{"accessibility/crashtests/"};

/// Check if a path is in an in-scope category
///
/// Accepts both "dom/nodes/foo.html" and "/dom/nodes/foo.html". The category
/// must match a whole leading path segment: "dom" matches "dom/nodes/foo.html"
/// but not "domparsing/foo.html".
pub fn isInScope(path: []const u8) bool {
    const rel = if (path.len > 0 and path[0] == '/') path[1..] else path;

    for (in_scope_categories) |cat| {
        if (!cat.enabled) continue;
        if (rel.len > cat.name.len and
            std.mem.startsWith(u8, rel, cat.name) and
            rel[cat.name.len] == '/')
        {
            return !isExcluded(path);
        }
    }
    return false;
}

/// WPT runner configuration
pub const WptConfig = struct {
    /// Path to WPT root directory (usually tests/wpt/)
    wpt_root: []const u8 = "tests/wpt",
    /// Output directory for results
    output_dir: []const u8 = "wpt-results",
    /// Output filename
    output_file: []const u8 = "wptreport.json",
    /// Default timeout for tests
    default_timeout: Timeout = .normal,
    /// Number of parallel test runners (0 = auto based on CPU count)
    parallel: u32 = 0,
    /// Verbose output (show each test as it runs)
    verbose: bool = false,
    /// Directory filters (empty = all in-scope)
    filters: []const []const u8 = &.{},

    /// Get the full output path
    pub fn getOutputPath(self: WptConfig, allocator: std.mem.Allocator) ![]const u8 {
        return std.fs.path.join(allocator, &.{ self.output_dir, self.output_file });
    }
};

/// Default configuration
pub const default_config = WptConfig{};

test "FileType.fromPath" {
    const testing = std.testing;

    try testing.expectEqual(FileType.any_js, FileType.fromPath("url/url-constructor.any.js"));
    try testing.expectEqual(FileType.window_js, FileType.fromPath("dom/event.window.js"));
    try testing.expectEqual(FileType.worker_js, FileType.fromPath("streams/byte-stream.worker.js"));
    try testing.expectEqual(FileType.html, FileType.fromPath("html/test.html"));
    try testing.expectEqual(FileType.unknown, FileType.fromPath("readme.md"));
}

test "XML document extensions are executable test formats" {
    for ([_][]const u8{ "test.xhtml", "test.xht", "test.svg", "test.xml" }) |path| {
        try std.testing.expect(FileType.fromPath(path) != .unknown);
    }
}

test "isExcluded" {
    const testing = std.testing;

    try testing.expect(isExcluded("html/rendering/foo.html"));
    try testing.expect(isExcluded("html/canvas/test.html"));
    try testing.expect(!isExcluded("url/url-constructor.any.js"));
    try testing.expect(!isExcluded("dom/events/Event.html"));
}

test "media elements, video, audio and WebVTT are in scope" {
    const testing = std.testing;
    // The worklist and a directory run agree (lanes vtt1 2026-11-23, media1 2026-11-25).
    try testing.expect(isInScope("html/semantics/embedded-content/media-elements/track/track-element/track-change-event.html"));
    try testing.expect(isInScope("html/semantics/embedded-content/media-elements/networkState_initial.html"));
    try testing.expect(isInScope("webvtt/api/VTTCue/constructor.html"));
    try testing.expect(isInScope("webvtt/parsing/file-parsing/tests/arrows.html"));
    try testing.expect(isInScope("html/semantics/embedded-content/the-video-element/video-tabindex.html"));
    try testing.expect(isInScope("html/semantics/embedded-content/the-audio-element/audio_constructor.html"));
}

test "isNonTestFile: the legacy scan's guesses at what is not a test" {
    const testing = std.testing;

    try testing.expect(isNonTestFile("url/support/helper.js"));
    try testing.expect(isNonTestFile("url/resources/helper.any.js"));
    try testing.expect(isNonTestFile("test-manual.html"));
    try testing.expect(isNonTestFile("dom/nodes/Node-cloneNode-ref.html"));
    try testing.expect(!isNonTestFile("dom/events/Event.html"));
}

test "a testharness test whose name looks like a reference is in scope" {
    const testing = std.testing;

    // MANIFEST.json says what a file is, and it lists this one as testharness.
    // The '-ref.html' guess, meant for reftest references during the legacy
    // filesystem walk, kept it out of every directory run of custom-elements/
    // although the 0.1 worklist names it. The guesses no longer apply to what
    // the manifest selected (`isNonTestFile` is the legacy scan's alone).
    try testing.expect(isInScope("custom-elements/state/custom-state-set-strong-ref.html"));
    try testing.expect(!isExcluded("custom-elements/state/custom-state-set-strong-ref.html"));
}

test "the bidi/ exclusion names WebDriver BiDi, not selection/bidi" {
    const testing = std.testing;

    // The same flaw as the bare `browsers/` rule below: the WebDriver BiDi rule
    // was the bare substring `bidi/`, which also hid selection/bidi/ (three
    // testharness sources, in scope). It names where BiDi lives instead.
    try testing.expect(isInScope("selection/bidi/modify-extend-by-character.html"));
    try testing.expect(isInScope("selection/bidi/modify-move-by-character.html"));
    try testing.expect(isExcluded("infrastructure/testdriver/bidi/subscription.html"));
    try testing.expect(isExcluded("webdriver/bidi/session/new.py"));
}

test "the infrastructure/ exclusion is WPT's own top-level directory, not html/infrastructure/" {
    const testing = std.testing;

    // The same substring flaw as `bidi/` and `browsers/`: the rule was
    // `/infrastructure/`, matched anywhere, so it hid all of
    // html/infrastructure/ (HTML's common infrastructure: urls/,
    // safe-passing-of-structured-data/, common-dom-interfaces/ - 69 sources)
    // and not WPT's own infrastructure/, whose paths start with it.
    try testing.expect(!isExcluded("html/infrastructure/urls/resolving-urls/query-encoding/utf-8.html"));
    try testing.expect(!isExcluded("/html/infrastructure/safe-passing-of-structured-data/shared-array-buffers/window-simple-success.https.html"));
    try testing.expect(isInScope("html/infrastructure/common-dom-interfaces/collections/htmlallcollection.html"));
    try testing.expect(isExcluded("infrastructure/assumptions/ahem.html"));
    try testing.expect(isExcluded("/infrastructure/server/title.any.js"));
}

test "only a budget beyond the harness default takes an explicit timeout" {
    const testing = std.testing;

    // testharness.js arms `settings.harness_timeout.normal` by itself - the
    // same 10s this enum calls `normal` - so a normal file keeps it.
    try testing.expect(!Timeout.normal.explicitTimeout());
    // A long file cannot: that timer would end it at 10s of its 60s.
    try testing.expect(Timeout.long.explicitTimeout());
}

test "the millisecond form agrees with the enum form" {
    const testing = std.testing;

    try testing.expectEqual(
        Timeout.normal.explicitTimeout(),
        explicitTimeoutForMillis(Timeout.normal.toMillis()),
    );
    try testing.expectEqual(
        Timeout.long.explicitTimeout(),
        explicitTimeoutForMillis(Timeout.long.toMillis()),
    );

    // At or below the harness default, the harness's own timer fits inside
    // the runner's ceiling; one millisecond past it, it would not.
    try testing.expect(!explicitTimeoutForMillis(0));
    try testing.expect(!explicitTimeoutForMillis(9_999));
    try testing.expect(explicitTimeoutForMillis(Timeout.normal.toMillis() + 1));
}

test "every timeout either is the harness default or takes an explicit timeout" {
    const testing = std.testing;

    // Pins the relationship rather than the two known cases: a third Timeout
    // added later that keeps the harness's timer must be exactly its 10s, or
    // the harness and the runner end the file at different times again.
    const harness_default = Timeout.normal.toMillis();
    inline for (@typeInfo(Timeout).@"enum".field_values) |field_value| {
        const t: Timeout = @fromBackingInt(@intCast(field_value));
        if (!t.explicitTimeout()) try testing.expectEqual(harness_default, t.toMillis());
    }
}

test "the browsers/ exclusion names infrastructure, not html/browsers" {
    const testing = std.testing;

    // `isExcluded` matches with `indexOf`, so every entry in
    // `exclusion_patterns` is a substring rule over the whole path. The rule
    // that meant to drop WPT's own `infrastructure/browsers/` driver test was
    // written as the bare `browsers/`, and that substring also occurs in all
    // 701 `html/browsers/` sources - browsing contexts, window.open, history,
    // location, origin. The entire browsing-contexts corpus was out of scope
    // and `wpt_runner html/browsers/...` reported "Found 0 test files", while
    // `isInScope` still looked right because the `html` category matched.
    try testing.expect(isInScope("html/browsers/windows/browsing-context-window.html"));
    try testing.expect(isInScope("html/browsers/history/the-location-interface/location_hash.html"));
    try testing.expect(isInScope("html/browsers/the-window-object/open-close/open-features-tokenization.html"));
    try testing.expect(isInScope("html/browsers/browsing-the-web/navigating-across-documents/003.html"));
    try testing.expect(isInScope("html/browsers/origin/cross-origin-objects/cross-origin-objects.html"));

    // The one source the rule was written for stays excluded.
    try testing.expect(isExcluded("infrastructure/browsers/browser-test.html"));
    try testing.expect(!isInScope("infrastructure/browsers/browser-test.html"));
}

test "isInScope" {
    const testing = std.testing;

    try testing.expect(isInScope("url/url-constructor.any.js"));
    try testing.expect(isInScope("urlpattern/urlpattern.any.js"));
    try testing.expect(isInScope("encoding/textdecoder.any.js"));
    try testing.expect(isInScope("dom/events/Event.html"));
    try testing.expect(isInScope("cookiestore/cookieStore_get_set_basic.https.any.js"));
    try testing.expect(isInScope("css/selectors/test.html"));
    try testing.expect(!isInScope("webgl/test.html"));
    try testing.expect(!isInScope("html/rendering/test.html"));
}

test "every tier 1 and tier 2 suite of the 0.1 worklist is in scope" {
    const testing = std.testing;

    // The 0.1 worklist grew by these suites (tools/wpt_subset.py, 2026-10-01).
    // A worklist run (--from-file) does not ask isInScope, but a directory run
    // does: without them, `wpt_runner shadow-dom/` ran nothing.
    const one_path_per_suite = [_][]const u8{
        // Tier 1
        "shadow-dom/Document-prototype-adoptNode.html",
        "IndexedDB/abort-in-initial-upgradeneeded.any.js",
        "WebCryptoAPI/algorithm-discards-context.https.window.js",
        "webstorage/defineProperty.window.js",
        "domxpath/booleans.html",
        "domparsing/Comment-serialization-double-hyphen.html",
        "selection/Document-open.html",
        "cookies/attributes/attributes-ctl.sub.html",
        "wasm/core/address.wast.js.html",
        "FileAPI/Blob-methods-from-detached-frame.html",
        "workers/SharedWorker-MessageEvent-source.any.js",
        // Tier 2
        "referrer-policy/4K+1/gen/top.http-rp/no-referrer-when-downgrade/a-tag.http.html",
        "content-security-policy/base-uri/base-uri-allow-leading-zero-port.sub.html",
        "mixed-content/blob.https.sub.html",
        "cors/304.htm",
        "subresource-integrity/integrity-policy/parsing.html",
        "trusted-types/DOMParser-parseFromString-regression.html",
        "sanitizer-api/html5lib-basics.html",
        "upgrade-insecure-requests/gen/iframe-blank-inherit.meta/unset/fetch.https.html",
        "service-workers/cache-storage/cache-abort.https.any.js",
        "user-timing/buffered-flag.any.js",
        "resource-timing/304-response-recorded.html",
        "navigation-timing/buffered-flag.window.js",
        "performance-timeline/buffered-does-not-sync-invoke.html",
        "hr-time/basic.any.js",
        "beacon/beacon-basic.https.window.js",
        "eventsource/dedicated-worker/eventsource-close.htm",
        "webmessaging/Channel_postMessage_Blob.any.js",
        "web-locks/acquire.https.any.js",
        "compression/compression-bad-chunks.any.js",
        "permissions/all-permissions.html",
    };
    for (one_path_per_suite) |path| {
        testing.expect(isInScope(path)) catch |err| {
            std.debug.print("not in scope: {s}\n", .{path});
            return err;
        };
    }
}

test "isInScope matches whole path segments, not prefixes" {
    const testing = std.testing;

    // Several WPT top-level directories share a prefix with an in-scope
    // category. Matching on the prefix alone pulls them into the corpus and
    // inflates the denominator.
    try testing.expect(!isInScope("encoding-detection/bug-1547595.html"));
    try testing.expect(!isInScope("permissions-policy/payment-default-feature-policy.https.sub.html"));
    try testing.expect(!isInScope("permissions-request/navigator-permissions-request.https.html"));
    try testing.expect(!isInScope("permissions-revoke/permissions-revoke-camera.https.html"));
    try testing.expect(!isInScope("html-aam-extra/roles.html"));
    try testing.expect(!isInScope("html-longdesc/link-image.html"));
    try testing.expect(!isInScope("html-media-capture/capture_reflect.html"));

    // The genuine categories still match, in both URL forms.
    try testing.expect(isInScope("dom/nodes/Node-appendChild.html"));
    try testing.expect(isInScope("/dom/nodes/Node-appendChild.html"));
    try testing.expect(isInScope("encoding/textdecoder-fatal.any.js"));
    try testing.expect(isInScope("/html/dom/aria-attribute-reflection.html"));
    try testing.expect(isInScope("html-aam/accname-computation-by-element/button.html"));

    // urlpattern is in scope in its own right, not because it starts with url.
    try testing.expect(isInScope("urlpattern/urlpattern.any.js"));
}

test "the directory allowlist matches every directory in the generated worklist" {
    const testing = std.testing;
    const worklist = try std.Io.Dir.cwd().readFileAlloc(
        testing.io,
        "tests/wpt_0_1_worklist.txt",
        testing.allocator,
        .limited(16 << 20),
    );
    defer testing.allocator.free(worklist);

    // --from-file bypasses isInScope. A newly approved suite must also be
    // reachable by directory, so compare the real generated worklist with
    // the allowlist in both directions. Per-file exclusions remain separate.
    var seen = @as([in_scope_categories.len]bool, @splat(false));
    var paths: usize = 0;
    var lines = std.mem.splitScalar(u8, worklist, '\n');
    while (lines.next()) |line| {
        const path = std.mem.trim(u8, line, " \t\r");
        if (path.len == 0 or path[0] == '#') continue;
        const slash = std.mem.indexOfScalar(u8, path, '/') orelse return error.InvalidWorklistPath;
        const directory = path[0..slash];
        var allowed = false;
        for (crashtest_only_prefixes) |prefix| {
            if (std.mem.startsWith(u8, path, prefix)) allowed = true;
        }
        for (in_scope_categories, 0..) |category, i| {
            if (category.enabled and std.mem.eql(u8, directory, category.name)) {
                seen[i] = true;
                allowed = true;
                break;
            }
        }
        if (!allowed) std.debug.print("worklist directory not allowed: {s}\n", .{directory});
        try testing.expect(allowed);
        paths += 1;
    }
    try testing.expect(paths > 0);
    for (in_scope_categories, seen) |category, present| {
        if (!category.enabled) continue;
        if (!present) std.debug.print("allowed directory absent from worklist: {s}\n", .{category.name});
        try testing.expect(present);
    }
}

// ---------------------------------------------------------------------------
// Crane's own tests in the worklist (GH #240, [rulings cwl1-1, cwl1-2]).
//
// tools/wpt_subset.py lists every committed file under crane/ that WPT's
// manifest code (tools/manifest/sourcefile.py) makes a testharness test or a
// crashtest. These two tests hold the worklist to the same rule with
// manifest.zig's port of that code: no helper listed, and - on a tree that is
// a checkout of the WPT submodule, where crane/ is exactly the committed
// files - no test left out.

const wpt_manifest = @import("manifest.zig");

const worklist_path = "tests/wpt_0_1_worklist.txt";
const wpt_root = "tests/wpt";

fn isCraneExclusion(path: []const u8) bool {
    for (crane_test_exclusions) |prefix| if (std.mem.startsWith(u8, path, prefix)) return true;
    return false;
}

/// The bytes sourceType reads: a markup file's, nothing for the rest.
fn readForType(arena: std.mem.Allocator, io: std.Io, path: []const u8) ![]const u8 {
    const filename = std.fs.path.basename(path);
    for ([_][]const u8{ ".html", ".htm", ".xhtml", ".xht", ".xml", ".svg" }) |ext| {
        if (std.mem.endsWith(u8, filename, ext)) {
            const full = try std.fs.path.join(arena, &.{ wpt_root, path });
            return std.Io.Dir.cwd().readFileAlloc(io, full, arena, .limited(64 << 20));
        }
    }
    return "";
}

fn hasWptTree(io: std.Io) bool {
    std.Io.Dir.cwd().access(io, wpt_root ++ "/resources/testharness.js", .{}) catch return false;
    return true;
}

test "every Crane test the worklist lists is a test by WPT's rules, and no helper" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    if (!hasWptTree(testing.io)) {
        std.debug.print("crane worklist test: no WPT tree at {s}: skipped\n", .{wpt_root});
        return error.SkipZigTest;
    }
    const worklist = try std.Io.Dir.cwd().readFileAlloc(testing.io, worklist_path, arena, .limited(16 << 20));
    var listed: usize = 0;
    var bad: usize = 0;
    var lines = std.mem.splitScalar(u8, worklist, '\n');
    while (lines.next()) |line| {
        const path = std.mem.trim(u8, line, " \t\r");
        if (!std.mem.startsWith(u8, path, "crane/")) continue;
        listed += 1;
        if (isCraneExclusion(path)) {
            std.debug.print("the worklist lists {s}, which crane_test_exclusions leaves out\n", .{path});
            bad += 1;
            continue;
        }
        const contents = readForType(arena, testing.io, path) catch |err| {
            std.debug.print("the worklist lists {s}, which cannot be read: {t} (renamed or deleted? regenerate with tools/wpt_subset.py)\n", .{ path, err });
            bad += 1;
            continue;
        };
        const kind = try wpt_manifest.sourceTypeOfFile(arena, path, contents);
        if (!kind.isWorklistTest()) {
            std.debug.print("the worklist lists {s}, which WPT's rules make {t}, not a test\n", .{ path, kind });
            bad += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), bad);
    // The worklist holds Crane's tests at all (the allowlist test checks it too).
    try testing.expect(listed > 0);
}

test "a checked-out WPT tree's every Crane test is in the worklist" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const io = testing.io;
    // Only a checkout of the submodule holds exactly the committed crane/:
    // CI's (actions/checkout with submodules: recursive) and a clone's, whose
    // tests/wpt/.git is the gitfile a submodule gets. A pool host's one live
    // tree, which every mirror links, is a clone of the fork of its own (its
    // .git a directory) into which lanes' uncommitted Crane tests are synced,
    // and the additive sync keeps renamed ones: there the worklist cannot be
    // judged complete.
    const git = std.Io.Dir.cwd().statFile(io, wpt_root ++ "/.git", .{}) catch null;
    if (git == null or git.?.kind != .file) {
        std.debug.print("crane worklist completeness: {s} is not a submodule checkout (no .git file; a shared tree holds other lanes' uncommitted Crane tests): skipped\n", .{wpt_root});
        return error.SkipZigTest;
    }
    const worklist = try std.Io.Dir.cwd().readFileAlloc(io, worklist_path, arena, .limited(16 << 20));
    var in_worklist: std.StringHashMapUnmanaged(void) = .empty;
    var lines = std.mem.splitScalar(u8, worklist, '\n');
    while (lines.next()) |line| try in_worklist.put(arena, std.mem.trim(u8, line, " \t\r"), {});

    var dir = try std.Io.Dir.cwd().openDir(io, wpt_root ++ "/crane", .{ .iterate = true });
    defer dir.close(io);
    var walker = try dir.walk(arena);
    defer walker.deinit();
    var tests: usize = 0;
    var missing: usize = 0;
    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        const path = try std.fmt.allocPrint(arena, "crane/{s}", .{entry.path});
        std.mem.replaceScalar(u8, path, '\\', '/');
        if (isCraneExclusion(path)) continue;
        const kind = try wpt_manifest.sourceTypeOfFile(arena, path, try readForType(arena, io, path));
        if (!kind.isWorklistTest()) continue;
        tests += 1;
        if (!in_worklist.contains(path)) {
            std.debug.print("{s} is a Crane test the worklist does not list: commit it to the WPT fork, then regenerate with `python3 tools/wpt_subset.py`\n", .{path});
            missing += 1;
        }
    }
    try testing.expectEqual(@as(usize, 0), missing);
    try testing.expect(tests > 0);
}

test "Crane's tests are in scope, its harness-overhead fixture is not" {
    const testing = std.testing;
    try testing.expect(isInScope("crane/script-fetch-cookies.html"));
    try testing.expect(isInScope("/crane/ws3-flag.https.any.js"));
    try testing.expect(!isInScope("crane/harness-overhead/t001.html"));
    try testing.expect(isExcluded("crane/harness-overhead/t200.html"));
    // A name that only starts like it is another directory.
    try testing.expect(!isInScope("cranes/x.html"));
}
