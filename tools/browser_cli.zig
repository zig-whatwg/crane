//! crane's command line (tools/crane.zig) and what crane does with it
//! before its own work: the parser, the first window, the Browser's
//! configuration, the stdio MCP server and the HTML engine's dumps. crane is
//! the headless browser (AGENTS.md "No invented paths"), so a switch means
//! here what it means to the browser it comes from. (The browser console
//! shared this file with the CLI, a `Mode` of the parser each, until lane
//! norepl1 retired it: GitHub #549. Lane rel2 had made their two copies of
//! it one, after they drifted.)
//!
//! crane's own defaults are its listeners - CDP on 9222, MCP on 9223 - and a
//! Chrome launcher's command line has no MCP listener (`isChromeLaunch`).
//! Every switch is Chrome's (--remote-debugging-*, --user-data-dir,
//! --proxy-server, --headless, --no-startup-window, ...),
//! chrome-devtools-mcp's (--slim, --categoryNetworkMocks, --memoryDebugging,
//! --workspace, ...: camelCase and kebab-case, as its yargs parser takes
//! them) or Crane's (--mcp, --mcp-port, --user-agent, --ca-bundle,
//! --check-leaks, --version, the dumps', ...).

const std = @import("std");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserConfig = browser_mod.BrowserConfig;
const devtools = @import("devtools");

pub const default_cdp_port: u16 = 9222;
pub const default_mcp_port: u16 = 9223;
/// How long a dump waits for its pages (`--timeout`).
pub const default_timeout_ms: u64 = 30_000;
/// How many --workspace directories are taken.
pub const max_filesystem_roots = 16;
/// How many patterns each of --blockedUrlPattern and --allowedUrlPattern
/// takes.
pub const max_url_patterns = 64;

pub const Options = struct {
    /// The first tab's URL.
    url: []const u8 = "about:blank",
    /// A positional URL was given.
    url_provided: bool = false,

    // The Browser (BrowserConfig).
    /// The User-Agent header and navigator.userAgent.
    user_agent: ?[]const u8 = null,
    /// Where requests go: system (the environment's http_proxy, https_proxy,
    /// no_proxy), direct, or one proxy for every scheme.
    proxy: BrowserConfig.Proxy = .system,
    /// Chrome's `--proxy-server=<rules>` (switches::kProxyServer): Chrome's
    /// proxy rules (ProxyRules::ParseFromString) for every request, over
    /// `--proxy`. Playwright's launch-level proxy passes it.
    proxy_server: ?[]const u8 = null,
    /// Chrome's `--proxy-bypass-list=<rules>` (switches::kProxyBypassList).
    proxy_bypass_list: ?[]const u8 = null,
    /// TLS certificates are not verified (WebDriver's acceptInsecureCerts).
    accept_insecure_certs: bool = false,
    /// A PEM bundle of certificate authorities trusted besides the system's.
    ca_bundle: ?[]const u8 = null,
    /// Chrome's `--user-data-dir=<dir>`: the Browser's profile directory
    /// (BrowserConfig.profile_dir, decision D6), where DevToolsActivePort is
    /// written too.
    user_data_dir: ?[]const u8 = null,
    /// chrome-devtools-mcp's `--isolated`: a profile-less in-memory Browser.
    isolated: bool = false,
    /// chrome-devtools-mcp's `--viewport=<WxH>`: the first window's size.
    viewport: ?Viewport = null,
    /// Chrome's `--no-startup-window` (switches::kNoStartupWindow): no first
    /// tab; a client makes the tabs it wants (Playwright passes it for a
    /// launch that is not persistent, playwright-core chromium.ts).
    no_startup_window: bool = false,
    /// Chrome's `--headless[=new|old]`: Crane always is.
    headless: bool = false,
    /// Chrome's `--disable-back-forward-cache` (content_switches.cc
    /// kDisableBackForwardCache, GitHub #591): every Browser the command line
    /// makes keeps no page in its back/forward cache
    /// (BrowserConfig.back_forward_cache_size 0) - the default one and each
    /// browser context's, which CDP and MCP make from the same config. A page
    /// left is destroyed, a traversal back loads it again, and its not
    /// restored reasons say "masked", as Chrome reports
    /// kBackForwardCacheDisabledByCommandLine. Chrome reads it process-wide
    /// (content_navigation_policy.cc IsBackForwardCacheDisabledByCommandLine);
    /// Playwright launches Chrome with it.
    disable_back_forward_cache: bool = false,
    /// `--enable-test-utils` (GitHub #601): every Browser the command line
    /// makes exposes the testing APIs - the TestUtils Standard's TestUtils
    /// namespace, TestUtils.gc() - which a shipping configuration must not
    /// (the Standard's section 3), so they are off without it
    /// (BrowserConfig.enable_test_utils): the default Browser, each renderer
    /// of its context and their Profile (`defaultProfile`), and each browser
    /// context's, which CDP and MCP make from the same config. For running
    /// tests (web-platform-tests), as Chrome's WPT runs pass
    /// --js-flags=--expose-gc and Firefox's set dom.testing.testutils.enabled.
    enable_test_utils: bool = false,
    /// A leak-checking allocator (std's DebugAllocator; per-allocation stack
    /// traces with CRANE_LEAK_TRACES=1) instead of libc malloc; what leaked
    /// is reported at exit.
    check_leaks: bool = false,
    help: bool = false,

    // Chrome DevTools Protocol.
    /// Chrome's `--remote-debugging-port=<n>` (0: any free port; off/none:
    /// no listener).
    remote_debugging_port: ?u16 = null,
    remote_debugging_port_explicit: bool = false,
    /// Chrome's `--remote-debugging-pipe`: CDP on the inherited descriptors
    /// 3 (read) and 4 (write), NUL-delimited (decision D8).
    remote_debugging_pipe: bool = false,
    /// Chrome's `--remote-allow-origins=<a,b>` (or `*`).
    remote_allow_origins: ?[]const u8 = null,
    /// Chrome's `--renderer-process-limit=<n>` (content_switches.cc
    /// kRendererProcessLimit): how many renderers - Browsers on threads of
    /// their own sharing their context's Profile - a context's tabs may run
    /// on (lane conc1 B2, GH #208). Null: this machine's
    /// `RendererPool.defaultCap` (lane conc1 B6b); 1 keeps every tab of a
    /// context on one Browser, with no Profile.
    renderer_process_limit: ?u32 = null,

    // Model Context Protocol (Crane's built-in chrome-devtools-mcp tools).
    /// `--mcp`: MCP on stdin and stdout.
    mcp: bool = false,
    /// `--mcp-port=<n>` (0: any free port; off/none: no listener): MCP over
    /// Streamable HTTP on <mcp_host>:<n>/mcp.
    mcp_port: ?u16 = null,
    mcp_port_explicit: bool = false,
    /// `--mcp-host=<addr>` (non-loopback always requires TLS).
    mcp_host: []const u8 = "127.0.0.1",
    /// `--mcp-tls`: TLS on loopback too (an ephemeral self-signed cert unless
    /// --mcp-cert/--mcp-key give one).
    mcp_tls: bool = false,
    mcp_cert: ?[]const u8 = null,
    mcp_key: ?[]const u8 = null,
    /// `--mcp-token-file=<path>`: the HTTP MCP server's bearer token, kept
    /// across restarts (`resolveMcpToken`).
    mcp_token_file: ?[]const u8 = null,
    /// chrome-devtools-mcp's `--filesystemRoot` / `--workspace` (repeatable;
    /// also `--filesystem-root`): the directories MCP tools may read and
    /// write. None: the OS temp directory (devtools.mcp.paths).
    filesystem_roots: [max_filesystem_roots][]const u8 = undefined,
    filesystem_root_count: usize = 0,
    /// chrome-devtools-mcp's `--blockedUrlPattern` and `--allowedUrlPattern`
    /// (also kebab-case): yargs string arrays (src/config/
    /// puppeteer-options.ts), checked by writeUrlPatternError. Requests from
    /// workers are not covered yet (devtools.mcp.url_policy).
    blocked_url_patterns: [max_url_patterns][]const u8 = undefined,
    blocked_url_pattern_count: usize = 0,
    allowed_url_patterns: [max_url_patterns][]const u8 = undefined,
    allowed_url_pattern_count: usize = 0,
    /// `--allowedUrlPattern` was given, with or without patterns (an empty
    /// one is refused; an empty `--blockedUrlPattern` is no list).
    allowed_url_pattern_given: bool = false,
    /// chrome-devtools-mcp's `--allowUnrestrictedPaths`.
    allow_unrestricted_paths: bool = false,
    /// chrome-devtools-mcp's `--memoryDebugging`: the heap snapshot tools.
    memory_debugging: bool = false,
    /// chrome-devtools-mcp's `--categoryNetworkMocks`: the mocking tools.
    category_network_mocks: bool = false,
    /// chrome-devtools-mcp's `--slim`: the slim tool set.
    slim: bool = false,
    /// chrome-devtools-mcp's `--categoryExperimentalThirdParty`.
    category_experimental_third_party: bool = false,
    /// chrome-devtools-mcp's `--experimentalVision`.
    experimental_vision: bool = false,
    /// chrome-devtools-mcp's `--sourceMaps` (`--no-source-maps`).
    source_maps: bool = true,
    /// chrome-devtools-mcp's `--javascriptEvaluation`.
    javascript_evaluation: bool = true,
    /// chrome-devtools-mcp's `--fileNavigations`.
    file_navigations: bool = true,
    /// chrome-devtools-mcp's `--maxNavigationSaved=<n>` (1..25).
    max_navigation_saved: u32 = 3,
    /// chrome-devtools-mcp's `--redactNetworkHeaders`.
    redact_network_headers: bool = false,
    /// chrome-devtools-mcp's `--pageIdRouting`.
    page_id_routing: bool = true,
    /// chrome-devtools-mcp's default-on categories (`--no-category-<name>`).
    categories: Categories = .{},
    /// chrome-devtools-mcp's `--categoryWebauthn`.
    category_webauthn: bool = false,
    /// chrome-devtools-mcp's take_screenshot options (tool-options.ts).
    screenshot_format: ?[]const u8 = null,
    screenshot_quality: ?u32 = null,
    screenshot_max_width: ?u32 = null,
    screenshot_max_height: ?u32 = null,
    /// chrome-devtools-mcp's `--experimentalStructuredContent`.
    experimental_structured_content: bool = false,

    // crane's own.
    /// `--version`, `-v`.
    version: bool = false,

    /// `--smoke-crash`: an intentional panic, to see the crash banner and
    /// the crash log's entry (lane cli2).
    smoke_crash: bool = false,
    /// `--smoke-crash=merged-checks` (queue 270): a crash in Zig's own
    /// safety checks, several in one function, which ReleaseSafe merges into
    /// one panic call - what `crane_release panic-sites` takes apart, shown
    /// end to end through a crash report.
    smoke_crash_merged: bool = false,
    /// `--send-crash-report`: this process is the crash reporter (GitHub
    /// #129) - it sends the pending crash-log entries and exits. Started by
    /// the crash handler, or by a start that finds entries still pending;
    /// not a switch for people.
    send_crash_report: bool = false,

    /// `--timeout=<ms>`: how long a dump waits for its pages (a flag of the
    /// dump's run, `dump_run_flag`).
    timeout_ms: u64 = default_timeout_ms,

    // The HTML engine's dumps (GitHub #465): crane loads the URL,
    // print the document in each format asked for and exit (`runDump`).
    /// `--html-dump=<format>[,<format>]` (html, markdown, links) and Chrome's
    /// headless `--dump-dom` (html), in the order given.
    html_dump: [max_dump_formats]DumpFormat = undefined,
    html_dump_count: usize = 0,
    /// `--html-dump-selector=<css>`: dump only the first element it matches.
    html_dump_selector: ?[]const u8 = null,
    /// `--html-dump-max-bytes=<n>`: a soft cap on each dump.
    html_dump_max_bytes: ?usize = null,
    /// `--html-markdown-mode`, `--html-markdown-links`,
    /// `--html-markdown-images`, `--html-markdown-front-matter`.
    html_markdown: MarkdownOptions = .{},
    /// `--html-with-frames`: each frame's document in the dump (its content
    /// inline in the Markdown, its links in the links).
    html_with_frames: bool = false,
    /// `--html-markdown-alternate`: a page that links a Markdown version of
    /// itself (`<link rel="alternate" type="text/markdown">`) prints that
    /// file as served, instead of being converted (#465).
    html_markdown_alternate: bool = false,
    /// `--html-markdown-negotiate`: each page's navigation asks for Markdown
    /// first (`negotiate_accept`), and a text/markdown answer is printed as
    /// served (#465; off by default, so a run's navigation is exactly a
    /// browser's).
    html_markdown_negotiate: bool = false,

    // The dump's run (#465 "When the dump happens", "Several URLs and
    // machine output"): the navigation's flags, not the HTML engine's, so
    // they keep their own names - and each is refused without a dump.
    /// The positional URLs, in order: a dump loads each in a tab of its own
    /// (`url` is the first). Without a dump only one is taken.
    urls: [max_dump_urls][]const u8 = undefined,
    url_count: usize = 0,
    /// `--json`: one JSON object per URL, a line each.
    json: bool = false,
    /// `--fail-on-http-error`: a page whose status is 400 or above fails the
    /// run; it is still dumped.
    fail_on_http_error: bool = false,
    /// `--wait-until=load|domcontentloaded|networkidle`: what a page's dump
    /// waits for.
    wait_until: WaitUntil = .load,
    /// `--wait-selector=<css>`: and until an element matches.
    wait_selector: ?[]const u8 = null,
    /// The first of the run's flags given (the CLI's `--timeout` among
    /// them), which a command line without a dump is refused for.
    dump_run_flag: ?[]const u8 = null,

    pub const Viewport = struct { width: i32, height: i32 };

    /// Whether a dump is asked for: the run is `runDump`'s.
    pub fn dumping(self: *const Options) bool {
        return self.html_dump_count > 0;
    }

    /// The formats asked for, in order.
    pub fn dumpFormats(self: *const Options) []const DumpFormat {
        return self.html_dump[0..self.html_dump_count];
    }

    /// The URLs a dump loads, in order (none: the first window's
    /// about:blank).
    pub fn dumpUrls(self: *const Options) []const []const u8 {
        return self.urls[0..self.url_count];
    }

    /// Whether remote debugging is asked for: then Chrome's other switches
    /// are accepted and ignored, as a launcher passes many.
    pub fn remoteDebugging(self: *const Options) bool {
        return self.remote_debugging_port != null or self.remote_debugging_pipe;
    }

    /// The MCP server's options (devtools.mcp.server.Options) the command
    /// line asks for.
    pub fn mcpOptions(self: *const Options) McpOptions {
        return .{
            .filesystem_roots = if (self.filesystem_root_count > 0) self.filesystem_roots[0..self.filesystem_root_count] else null,
            .allow_unrestricted_paths = self.allow_unrestricted_paths,
            .memory_debugging = self.memory_debugging,
            .category_network_mocks = self.category_network_mocks,
            .slim = self.slim,
            .category_experimental_third_party = self.category_experimental_third_party,
            .experimental_vision = self.experimental_vision,
            .source_maps = self.source_maps,
            .javascript_evaluation = self.javascript_evaluation,
            .file_navigations = self.file_navigations,
            .max_navigation_saved = self.max_navigation_saved,
            .redact_network_headers = self.redact_network_headers,
            .page_id_routing = self.page_id_routing,
            .categories = self.categories,
            .category_webauthn = self.category_webauthn,
            .screenshot_format = self.screenshot_format,
            .screenshot_quality = self.screenshot_quality,
            .screenshot_max_width = self.screenshot_max_width,
            .screenshot_max_height = self.screenshot_max_height,
            .experimental_structured_content = self.experimental_structured_content,
            .blocked_url_patterns = if (self.blocked_url_pattern_count > 0) self.blocked_url_patterns[0..self.blocked_url_pattern_count] else null,
            .allowed_url_patterns = if (self.allowed_url_pattern_count > 0) self.allowed_url_patterns[0..self.allowed_url_pattern_count] else null,
        };
    }
};

/// The default-on tool categories, as devtools.mcp.server takes them.
pub const Categories = if (devtools.enabled) devtools.mcp.tools.Categories else struct {
    input: bool = true,
    navigation: bool = true,
    emulation: bool = true,
    performance: bool = true,
    network: bool = true,
    debugging: bool = true,
    memory: bool = true,
    content: bool = true,
};

/// A format the HTML engine dumps (browser.page_dump: html, markdown).
pub const DumpFormat = browser_mod.page_dump.Format;
/// The Markdown dump's options (#465's --html-markdown-*).
pub const MarkdownOptions = browser_mod.page_dump.MarkdownOptions;
/// How many formats one run dumps.
pub const max_dump_formats = 4;
/// How many URLs one dump run loads.
pub const max_dump_urls = 64;

/// `--html-markdown-negotiate`'s Accept, on each page's navigation request
/// alone (#465: "`Accept: text/markdown` ahead of `text/html`"): Markdown
/// first, then what a browser's navigation asks for.
pub const negotiate_accept = "text/markdown, text/html;q=0.9, application/xhtml+xml;q=0.9, */*;q=0.8";

/// What a dump waits for before it reads a page (#465 "When the dump
/// happens"; Puppeteer's page.goto waitUntil names them): its document's
/// load event, as Chrome's --dump-dom waits - HTML "the end" step 9 - its
/// DOMContentLoaded (step 6), or its network idleness: none of the
/// document's fetches in flight for 500 ms, the engine's network_idle
/// milestone (html.navigation.idleness, Blink's IdlenessDetector; GitHub
/// #529), Puppeteer's networkidle0 - content a page fetches after its load.
pub const WaitUntil = enum { load, domcontentloaded, networkidle };

/// devtools.mcp.server's options, as both servers (stdio, HTTP) take them.
const McpOptions = if (devtools.enabled) devtools.mcp.server.Options else struct {
    filesystem_roots: ?[]const []const u8 = null,
    allow_unrestricted_paths: bool = false,
    memory_debugging: bool = false,
    category_network_mocks: bool = false,
    slim: bool = false,
    category_experimental_third_party: bool = false,
    experimental_vision: bool = false,
    source_maps: bool = true,
    javascript_evaluation: bool = true,
    file_navigations: bool = true,
    max_navigation_saved: u32 = 3,
    redact_network_headers: bool = false,
    page_id_routing: bool = true,
    categories: Categories = .{},
    category_webauthn: bool = false,
    screenshot_format: ?[]const u8 = null,
    screenshot_quality: ?u32 = null,
    screenshot_max_width: ?u32 = null,
    screenshot_max_height: ?u32 = null,
    experimental_structured_content: bool = false,
    blocked_url_patterns: ?[]const []const u8 = null,
    allowed_url_patterns: ?[]const []const u8 = null,
};

pub const OptionsError = error{
    UnknownOption,
    MissingValue,
    InvalidTimeout,
    TooManyArguments,
    InvalidPort,
    InvalidViewport,
    /// `--renderer-process-limit` not a whole number from 1.
    InvalidRendererLimit,
    RefusedOption,
    /// `--maxNavigationSaved` outside 1..25; `bad` is its value.
    InvalidMaxNavigationSaved,
    /// take_screenshot's options (tool-options.ts); `bad` is the value.
    InvalidScreenshotFormat,
    InvalidScreenshotQuality,
    InvalidScreenshotMaxWidth,
    InvalidScreenshotMaxHeight,
    /// `--html-dump` names no format the HTML engine dumps; `bad` is it.
    InvalidHtmlDump,
    /// `--html-dump-max-bytes` is not a whole number from 1.
    InvalidMaxBytes,
    /// `--html-markdown-mode|links|images` is not one of the option's values.
    InvalidMarkdownMode,
    InvalidMarkdownLinks,
    InvalidMarkdownImages,
    /// A flag of the dump's run (`--json`, `--wait-until`, ...) without
    /// `--html-dump`; `bad` is the flag.
    NeedsHtmlDump,
    /// `--wait-until` is not load, domcontentloaded or networkidle; `bad`
    /// is its value.
    InvalidWaitUntil,
};

/// What crane prints for a command line `parse` refused, then its `usage`
/// (none for a refused flag).
/// --blockedUrlPattern / --allowedUrlPattern's checks, after `parse` (they
/// build URLPatterns, which needs an allocator): the reference's refusal
/// written to `w` and true, or false when the patterns are accepted.
/// chrome-devtools-mcp v1.13.0 (src/config/puppeteer-options.ts) runs each
/// option's coerce in the options' order - blockedUrlPattern, then
/// allowedUrlPattern, whose empty list is refused - each pattern through
/// validateUrlPatterns (devtools.mcp.url_policy), and then yargs'
/// conflicts check (CONFLICTING_ARGS, src/config/mcp-options.ts). The texts
/// are the reference's, probed (wpt-results/lanes/mcp4/evidence/
/// f2-probe-cli-ref.jsonl), after "<program>: ".
pub fn writeUrlPatternError(allocator: std.mem.Allocator, w: *std.Io.Writer, program: []const u8, options: *const Options) !bool {
    if (!devtools.enabled) return false;
    const lists = [_]struct { flag: []const u8, patterns: []const []const u8 }{
        .{ .flag = "--blockedUrlPattern", .patterns = options.blocked_url_patterns[0..options.blocked_url_pattern_count] },
        .{ .flag = "--allowedUrlPattern", .patterns = options.allowed_url_patterns[0..options.allowed_url_pattern_count] },
    };
    for (lists, 0..) |list, i| {
        if (i == 1 and options.allowed_url_pattern_given and list.patterns.len == 0) {
            try w.print("{s}: Invalid --allowedUrlPattern: at least one pattern is required.\n", .{program});
            return true;
        }
        for (list.patterns) |raw| {
            var arena_state = std.heap.ArenaAllocator.init(allocator);
            defer arena_state.deinit();
            if (try devtools.mcp.url_policy.invalidReason(arena_state.allocator(), raw)) |reason| {
                try w.print("{s}: Invalid {s} \"{s}\": {s}\n", .{ program, list.flag, raw, reason });
                return true;
            }
        }
    }
    if (options.blocked_url_pattern_count > 0 and options.allowed_url_pattern_count > 0) {
        try w.print("{s}: Arguments blockedUrlPattern and allowedUrlPattern are mutually exclusive\n", .{program});
        return true;
    }
    return false;
}

/// A yargs string array at `args[index.*]` (any of `names`): `--name=<v>`
/// is one value; a bare `--name` takes every argument after it up to the
/// next one starting with "-" (yargs-parser's eatArray), maybe none.
/// Appends to `list`; true when the flag was there.
fn takeArrayFlag(args: []const []const u8, index: *usize, names: []const []const u8, list: *[max_url_patterns][]const u8, count: *usize) OptionsError!bool {
    const arg = args[index.*];
    for (names) |name| {
        if (valueOf(arg, name)) |value| {
            if (count.* == max_url_patterns) return error.TooManyArguments;
            list[count.*] = value;
            count.* += 1;
            return true;
        }
        if (std.mem.eql(u8, arg, name)) {
            while (index.* + 1 < args.len and !std.mem.startsWith(u8, args[index.* + 1], "-")) {
                index.* += 1;
                if (count.* == max_url_patterns) return error.TooManyArguments;
                list[count.*] = args[index.*];
                count.* += 1;
            }
            return true;
        }
    }
    return false;
}

pub fn writeOptionsError(w: *std.Io.Writer, program: []const u8, err: OptionsError, bad: []const u8, usage: []const u8) std.Io.Writer.Error!void {
    switch (err) {
        error.RefusedOption => return w.print("{s}: {s}: not supported ({s})\n", .{ program, bad, refusalReason(bad) orelse external_browser }),
        // The option's coerce (src/config/mcp-options.ts): "Invalid
        // maxNavigationSaved ${value}. Expected an integer between 1 and
        // ${MAX_NAVIGATION_SAVED_LIMIT}.", the value as JavaScript prints it.
        error.InvalidMaxNavigationSaved => {
            try w.print("{s}: Invalid maxNavigationSaved ", .{program});
            try writeJsNumber(w, jsNumber(bad));
            return w.print(". Expected an integer between 1 and {d}.\n", .{max_navigation_saved_limit});
        },
        // take_screenshot's options (src/config/tool-options.ts): yargs'
        // choices check (yargs 18.2.0 lib/validation.js validChoices:
        // "Invalid values:", then "Argument: %s, Given: %s, Choices: %s"
        // with each value JSON-quoted), and each number option's coerce.
        error.InvalidScreenshotFormat => {
            try w.print("{s}: Invalid values:\n  Argument: screenshotFormat, Given: {f}, Choices: ", .{ program, std.json.fmt(bad, .{}) });
            for (screenshot_formats, 0..) |format, i| try w.print("{s}\"{s}\"", .{ if (i == 0) "" else ", ", format });
            return w.writeAll("\n");
        },
        error.InvalidScreenshotQuality => {
            try w.print("{s}: Invalid screenshotQuality ", .{program});
            try writeJsNumber(w, jsNumber(bad));
            return w.writeAll(". Expected an integer between 0 and 100.\n");
        },
        error.InvalidScreenshotMaxWidth, error.InvalidScreenshotMaxHeight => {
            try w.print("{s}: Invalid {s} ", .{ program, if (err == error.InvalidScreenshotMaxWidth) "screenshotMaxWidth" else "screenshotMaxHeight" });
            try writeJsNumber(w, jsNumber(bad));
            return w.writeAll(". Expected a positive integer.\n");
        },
        else => {},
    }
    try w.print("{s}: {s}: {s}\n{s}", .{
        program, bad,
        switch (err) {
            error.UnknownOption => "unknown option",
            error.MissingValue => "needs a value",
            error.TooManyArguments => "only one URL is opened",
            error.InvalidPort => "not a port number (expected 0-65535 or off/none)",
            error.InvalidViewport => "expected <width>x<height> with positive integers",
            error.InvalidRendererLimit => "not a number of renderers (expected a whole number from 1)",
            error.InvalidTimeout => "not a number of milliseconds",
            error.InvalidHtmlDump => "not a dump format (expected html, markdown or links, comma-separated)",
            error.InvalidMaxBytes => "not a number of bytes (expected a whole number from 1)",
            error.InvalidMarkdownMode => "expected raw or fit",
            error.InvalidMarkdownLinks => "expected inline, references or none",
            error.InvalidMarkdownImages => "expected keep, alt or none",
            error.NeedsHtmlDump => "needs --html-dump (or --dump-dom)",
            error.InvalidWaitUntil => "expected load, domcontentloaded or networkidle",
            error.RefusedOption, error.InvalidMaxNavigationSaved, error.InvalidScreenshotFormat, error.InvalidScreenshotQuality, error.InvalidScreenshotMaxWidth, error.InvalidScreenshotMaxHeight => unreachable,
        },
        usage,
    });
}

/// The MCP root flags' names (chrome-devtools-mcp's yargs option
/// `filesystemRoot`, alias `workspace`, and the kebab-case spelling).
const filesystem_root_flags = [_][]const u8{ "--filesystem-root", "--filesystemRoot", "--workspace" };

// chrome-devtools-mcp v1.13.0's server flags (src/config/mcp-options.ts,
// category-options.ts, browser-options.ts, puppeteer-options.ts,
// tool-options.ts at b1e35e3ab), read as its yargs 18.2.0 reads them: every
// name in camelCase and kebab-case (camel-case-expansion), and a boolean as
// yargs-parser 22 reads one (build/lib/yargs-parser.js): `--name` is true;
// `--name=<v>` is true only for the string "true" (processValue:
// `val = val === 'true'`); `--name true|false` takes the next argument only
// when it is one of those two words (/^(true|false)$/); `--no-<name>` is
// false (boolean-negation, negation-prefix "no-"). The last one given wins.
// Where each goes: tmp/plans/mcp3-m2-flags.md, and main's rulings 10:50 AM
// ET 2026-11-28 for the flags that list does not place.

/// A boolean server flag: its spellings (without `--`) and the Options
/// field it sets.
const BoolFlag = struct {
    names: []const []const u8,
    field: []const u8,
};

const bool_flags = [_]BoolFlag{
    .{ .names = &.{ "categoryExperimentalThirdParty", "category-experimental-third-party" }, .field = "category_experimental_third_party" },
    .{ .names = &.{ "experimentalVision", "experimental-vision" }, .field = "experimental_vision" },
    .{ .names = &.{ "sourceMaps", "source-maps" }, .field = "source_maps" },
    .{ .names = &.{ "javascriptEvaluation", "javascript-evaluation" }, .field = "javascript_evaluation" },
    .{ .names = &.{ "fileNavigations", "file-navigations" }, .field = "file_navigations" },
    .{ .names = &.{ "redactNetworkHeaders", "redact-network-headers" }, .field = "redact_network_headers" },
    .{ .names = &.{ "pageIdRouting", "page-id-routing" }, .field = "page_id_routing" },
    // memoryDebugging's alias experimentalMemory.
    .{ .names = &.{ "memoryDebugging", "memory-debugging", "experimentalMemory", "experimental-memory" }, .field = "memory_debugging" },
    .{ .names = &.{ "categoryNetworkMocks", "category-network-mocks" }, .field = "category_network_mocks" },
    .{ .names = &.{"slim"}, .field = "slim" },
    .{ .names = &.{ "allowUnrestrictedPaths", "allow-unrestricted-paths" }, .field = "allow_unrestricted_paths" },
    .{ .names = &.{"isolated"}, .field = "isolated" },
    .{ .names = &.{ "acceptInsecureCerts", "accept-insecure-certs" }, .field = "accept_insecure_certs" },
    // configure_webauthn's category (category-options.ts, offByDefault).
    .{ .names = &.{ "categoryWebauthn", "category-webauthn" }, .field = "category_webauthn" },
    // structuredContent on tool results (mcp-options.ts; default false).
    .{ .names = &.{ "experimentalStructuredContent", "experimental-structured-content" }, .field = "experimental_structured_content" },
};

/// The default-on tool categories (category-options.ts: each ToolCategory
/// without offByDefault is `--category<Name>`, default true), each setting
/// one field of `Categories`.
const category_flags = [_]BoolFlag{
    .{ .names = &.{ "categoryInput", "category-input" }, .field = "input" },
    .{ .names = &.{ "categoryNavigation", "category-navigation" }, .field = "navigation" },
    .{ .names = &.{ "categoryEmulation", "category-emulation" }, .field = "emulation" },
    .{ .names = &.{ "categoryPerformance", "category-performance" }, .field = "performance" },
    .{ .names = &.{ "categoryNetwork", "category-network" }, .field = "network" },
    .{ .names = &.{ "categoryDebugging", "category-debugging" }, .field = "debugging" },
    .{ .names = &.{ "categoryMemory", "category-memory" }, .field = "memory" },
    // Crane's own category (GitHub #465, [ruling md1-1]): get_page_markdown.
    .{ .names = &.{ "categoryContent", "category-content" }, .field = "content" },
};

/// The boolean flag `names` spell at `args[index.*]`, as yargs-parser
/// reads it; moves `index` past a separate true/false.
fn takeBool(args: []const []const u8, index: *usize, comptime names: []const []const u8) ?bool {
    const arg = args[index.*];
    inline for (names) |name| {
        if (std.mem.eql(u8, arg, "--" ++ name)) {
            if (index.* + 1 < args.len) {
                const next = args[index.* + 1];
                if (std.mem.eql(u8, next, "true") or std.mem.eql(u8, next, "false")) {
                    index.* += 1;
                    return std.mem.eql(u8, next, "true");
                }
            }
            return true;
        }
        if (valueOf(arg, "--" ++ name)) |value| return std.mem.eql(u8, value, "true");
        if (std.mem.eql(u8, arg, "--no-" ++ name)) return false;
    }
    return null;
}

/// Why a flag is refused by name.
const Refusal = struct {
    /// Its spellings, without `--` (a one-letter one is a yargs short alias,
    /// `-<letter>`).
    names: []const []const u8,
    reason: []const u8,
};

const external_browser = "Crane's MCP server runs in-process; it does not launch or attach to an external browser";
const not_implemented = "Crane's MCP server does not implement it yet";

/// The flags refused by name, in every spelling (`--name`, `--name=<v>`,
/// `--no-name`): an unknown flag is a mistake to report, and these are
/// known ones Crane does not take.
const refusals = [_]Refusal{
    // The external-browser flags (tmp/plans/mcp1-design.md 2.2): a server in
    // the browser's own process launches and attaches to nothing.
    .{ .names = &.{ "executablePath", "executable-path", "e" }, .reason = external_browser },
    .{ .names = &.{ "browserUrl", "browser-url", "u" }, .reason = external_browser },
    .{ .names = &.{ "wsEndpoint", "ws-endpoint", "w" }, .reason = external_browser },
    .{ .names = &.{ "wsHeaders", "ws-headers" }, .reason = external_browser },
    .{ .names = &.{ "autoConnect", "auto-connect" }, .reason = external_browser },
    .{ .names = &.{"channel"}, .reason = external_browser },
    .{ .names = &.{ "chromeArg", "chrome-arg" }, .reason = external_browser },
    .{ .names = &.{ "ignoreDefaultChromeArg", "ignore-default-chrome-arg" }, .reason = external_browser },
    // Features Crane's server does not have yet (main, 2026-11-28 10:50 AM
    // ET: WebMCP until lane webmcp1, the rest queued as follow-ups; the URL
    // patterns wait for queue 112, CDP's URLPattern network rules, [ruling
    // mcp4-2]).
    .{ .names = &.{ "categoryExperimentalWebmcp", "category-experimental-webmcp" }, .reason = "Crane's MCP server does not implement WebMCP yet" },
    .{ .names = &.{ "experimentalToonFormat", "experimental-toon-format" }, .reason = not_implemented },
    .{ .names = &.{ "experimentalDataFormat", "experimental-data-format" }, .reason = not_implemented },
    .{ .names = &.{ "experimentalInteropTools", "experimental-interop-tools" }, .reason = not_implemented },
    .{ .names = &.{ "experimentalIncludeAllPages", "experimental-include-all-pages" }, .reason = not_implemented },
    .{ .names = &.{ "screencastFps", "screencast-fps", "experimentalScreencastFps", "experimental-screencast-fps" }, .reason = not_implemented },
    .{ .names = &.{"config"}, .reason = not_implemented },
    .{ .names = &.{ "watchConfig", "watch-config" }, .reason = not_implemented },
    .{ .names = &.{ "logFile", "log-file" }, .reason = not_implemented },
    // What has no meaning for a headless engine.
    .{ .names = &.{ "categoryExtensions", "category-extensions" }, .reason = "a headless engine has no Chrome extensions, so Crane has no extension tools" },
    .{ .names = &.{ "categoryPwa", "category-pwa" }, .reason = "a headless engine installs no Progressive Web Apps, so Crane has no PWA tools" },
    .{ .names = &.{ "experimentalDevtools", "experimental-devtools" }, .reason = "Crane has no DevTools front end whose targets could be automated" },
    .{ .names = &.{ "devtoolsComments", "devtools-comments" }, .reason = "chrome-devtools-mcp's internal DevTools comments tools; Crane has no DevTools front end" },
    .{ .names = &.{ "experimentalScreencast", "experimental-screencast", "experimentalFfmpegPath", "experimental-ffmpeg-path" }, .reason = "chrome-devtools-mcp's legacy ffmpeg screencast recorder; Crane never runs ffmpeg" },
    .{ .names = &.{ "clearcutEndpoint", "clearcut-endpoint", "clearcutForceFlushIntervalMs", "clearcut-force-flush-interval-ms", "clearcutIncludePidHeader", "clearcut-include-pid-header" }, .reason = "chrome-devtools-mcp's usage statistics (Clearcut); Crane sends none" },
    .{ .names = &.{ "viaCli", "via-cli" }, .reason = "set by the chrome-devtools CLI for its usage statistics; Crane sends none" },
    .{ .names = &.{ "usageStatistics", "usage-statistics" }, .reason = "Crane sends no usage statistics; --no-usage-statistics is accepted" },
    .{ .names = &.{ "performanceCrux", "performance-crux" }, .reason = "Crane sends no trace URLs to the CrUX API; --no-performance-crux is accepted" },
};

/// The flags whose false forms are accepted and do nothing (main's ruling,
/// 5:46 PM ET 2026-11-27): Crane never sends usage statistics nor CrUX
/// requests, so a configuration copied from chrome-devtools-mcp works; the
/// enabling forms stay refused.
const no_op_when_false = [_][]const []const u8{
    &.{ "usageStatistics", "usage-statistics" },
    &.{ "performanceCrux", "performance-crux" },
};

/// Whether `arg` spells one of `names` in any form (`--name`,
/// `--name=<v>`, `--no-name`; `-x` / `-x=<v>` for a one-letter alias).
fn spells(arg: []const u8, comptime names: []const []const u8) bool {
    inline for (names) |name| {
        const prefix = if (name.len == 1) "-" else "--";
        if (std.mem.eql(u8, arg, prefix ++ name) or valueOf(arg, prefix ++ name) != null) return true;
        if (name.len > 1 and std.mem.eql(u8, arg, "--no-" ++ name)) return true;
    }
    return false;
}

/// Why `arg` is refused by name, if it is.
pub fn refusalReason(arg: []const u8) ?[]const u8 {
    inline for (refusals) |refusal| {
        if (spells(arg, refusal.names)) return refusal.reason;
    }
    return null;
}

/// `--maxNavigationSaved`'s value as yargs' number type and the option's
/// coerce take it (src/config/mcp-options.ts: an integer in 1..25), or null.
fn maxNavigationSaved(text: []const u8) ?u32 {
    const value = jsNumber(text) orelse return null;
    if (value != @floor(value) or value <= 0 or value > max_navigation_saved_limit) return null;
    return @intFromFloat(value);
}

/// MAX_NAVIGATION_SAVED_LIMIT (src/config/mcp-options.ts).
const max_navigation_saved_limit = 25;

/// --screenshotFormat's choices (src/config/tool-options.ts).
const screenshot_formats = [_][]const u8{ "jpeg", "png", "webp" };

/// A take_screenshot number option as yargs' number type and its coerce
/// take it: an integer in `min`..`max` (tool-options.ts:
/// `Number.isInteger(value)` and the range), or null.
fn screenshotInteger(text: []const u8, min: u32, max: u32) ?u32 {
    const value = jsNumber(text) orelse return null;
    if (value != @floor(value) or std.math.isInf(value)) return null;
    if (value < @as(f64, @floatFromInt(min)) or value > @as(f64, @floatFromInt(max))) return null;
    return @intFromFloat(value);
}

/// ECMAScript's ToNumber of a string (StringToNumber, ECMA-262 7.1.4.1.1:
/// StringNumericLiteral), which yargs' number type applies (`Number(value)`);
/// null for NaN.
fn jsNumber(raw: []const u8) ?f64 {
    const text = std.mem.trim(u8, raw, " \t\n\r\x0b\x0c");
    if (text.len == 0) return 0;
    // NonDecimalIntegerLiteral: 0x, 0o, 0b, unsigned.
    if (text.len > 2 and text[0] == '0') {
        const base: ?u8 = switch (text[1]) {
            'x', 'X' => 16,
            'o', 'O' => 8,
            'b', 'B' => 2,
            else => null,
        };
        if (base) |b| {
            const n = std.fmt.parseUnsigned(u128, text[2..], b) catch return null;
            if (std.mem.indexOfScalar(u8, text[2..], '_') != null) return null;
            return @floatFromInt(n);
        }
    }
    // StrDecimalLiteral: [+-] (Infinity | digits [. digits] | . digits) [e [+-] digits].
    var i: usize = 0;
    var negative = false;
    if (text[0] == '+' or text[0] == '-') {
        negative = text[0] == '-';
        i = 1;
    }
    if (std.mem.eql(u8, text[i..], "Infinity")) return if (negative) -std.math.inf(f64) else std.math.inf(f64);
    const digits_start = i;
    var int_digits: usize = 0;
    while (i < text.len and std.ascii.isDigit(text[i])) : (i += 1) int_digits += 1;
    var frac_digits: usize = 0;
    if (i < text.len and text[i] == '.') {
        i += 1;
        while (i < text.len and std.ascii.isDigit(text[i])) : (i += 1) frac_digits += 1;
    }
    if (int_digits + frac_digits == 0) return null;
    if (i < text.len and (text[i] == 'e' or text[i] == 'E')) {
        i += 1;
        if (i < text.len and (text[i] == '+' or text[i] == '-')) i += 1;
        var exp_digits: usize = 0;
        while (i < text.len and std.ascii.isDigit(text[i])) : (i += 1) exp_digits += 1;
        if (exp_digits == 0) return null;
    }
    if (i != text.len) return null;
    const value = std.fmt.parseFloat(f64, text[digits_start..]) catch return null;
    return if (negative) -value else value;
}

/// `value` as ECMAScript's Number::toString writes it, for the values the
/// refusal shows (an integer, a short fraction, NaN, Infinity).
fn writeJsNumber(w: *std.Io.Writer, value: ?f64) std.Io.Writer.Error!void {
    const v = value orelse return w.writeAll("NaN");
    if (std.math.isInf(v)) return w.writeAll(if (v < 0) "-Infinity" else "Infinity");
    if (v == @floor(v) and @abs(v) < 1e21) return w.print("{d}", .{@as(i128, @intFromFloat(v))});
    return w.print("{d}", .{v});
}

/// `arg`'s value when it is `<name>=<value>`.
pub fn valueOf(arg: []const u8, name: []const u8) ?[]const u8 {
    if (!std.mem.startsWith(u8, arg, name)) return null;
    if (arg.len == name.len or arg[name.len] != '=') return null;
    return arg[name.len + 1 ..];
}

/// `<flag>=<value>` or `<flag> <value>` at `args[index.*]` (yargs and
/// Chrome's launchers write both); moves `index` past a separate value.
fn takeFlagValue(args: []const []const u8, index: *usize, flag: []const u8) OptionsError!?[]const u8 {
    const arg = args[index.*];
    if (valueOf(arg, flag)) |value| {
        if (value.len == 0) return error.MissingValue;
        return value;
    }
    if (std.mem.eql(u8, arg, flag)) {
        index.* += 1;
        if (index.* >= args.len) return error.MissingValue;
        if (args[index.*].len == 0) return error.MissingValue;
        return args[index.*];
    }
    return null;
}

/// A port, or none for `off` / `none`.
fn parsePort(text: []const u8) OptionsError!?u16 {
    if (std.ascii.eqlIgnoreCase(text, "off") or std.ascii.eqlIgnoreCase(text, "none")) return null;
    return std.fmt.parseUnsigned(u16, text, 10) catch return error.InvalidPort;
}

fn parseViewport(text: []const u8) OptionsError!Options.Viewport {
    const sep = std.mem.indexOfAny(u8, text, "xX") orelse return error.InvalidViewport;
    const w = std.fmt.parseUnsigned(i32, text[0..sep], 10) catch return error.InvalidViewport;
    const h = std.fmt.parseUnsigned(i32, text[sep + 1 ..], 10) catch return error.InvalidViewport;
    if (w <= 0 or h <= 0) return error.InvalidViewport;
    return .{ .width = w, .height = h };
}

/// Whether `args` is a Chrome launcher's command line (Puppeteer,
/// Playwright, chromedriver): remote debugging is asked for and no MCP
/// switch (`--mcp`, or any `--mcp-*`) is given. Then a switch Crane does not
/// know is accepted and ignored, as Chrome ignores one it does not know
/// (base::CommandLine keeps every switch; nothing reads it), and crane opens
/// no MCP listener, as Chrome has none ([ruling norepl1-1] Q2): two cranes
/// a test runner launches side by side never contend for 9223. An MCP
/// command line is a person's or an agent's configuration, where an unknown
/// switch is a mistake to report.
fn isChromeLaunch(args: []const []const u8) bool {
    var cdp = false;
    var mcp = false;
    for (args) |arg| {
        if (std.mem.eql(u8, arg, "--remote-debugging-pipe")) cdp = true;
        if (valueOf(arg, "--remote-debugging-port")) |v| {
            if (!std.ascii.eqlIgnoreCase(v, "off") and !std.ascii.eqlIgnoreCase(v, "none")) cdp = true;
        }
        if (std.mem.eql(u8, arg, "--mcp") or std.mem.startsWith(u8, arg, "--mcp-")) mcp = true;
    }
    return cdp and !mcp;
}

/// The options `args` (without the program name) ask crane for. Every
/// slice is borrowed from `args`; `bad` is set to the argument a failure is
/// about.
pub fn parse(args: []const []const u8, bad: *[]const u8) OptionsError!Options {
    var options: Options = .{};
    options.remote_debugging_port = default_cdp_port;
    options.mcp_port = default_mcp_port;
    const chrome_mode = isChromeLaunch(args);
    var index: usize = 0;
    while (index < args.len) : (index += 1) {
        const arg = args[index];
        bad.* = arg;
        // --no-usage-statistics, --no-performance-crux and their false
        // forms: accepted, nothing to do.
        const no_op = inline for (no_op_when_false) |names| {
            if (takeBool(args, &index, names)) |on| {
                if (on) return error.RefusedOption;
                break true;
            }
        } else false;
        if (no_op) continue;
        if (refusalReason(arg)) |reason| {
            // A Chrome launcher's command line starts no MCP server, so an
            // MCP flag on it is ignored with the switches Crane does not
            // know (Chrome's own --log-file among them); the external-browser
            // flags are refused there too.
            if (chrome_mode and !std.mem.eql(u8, reason, external_browser)) continue;
            return error.RefusedOption;
        }

        // A boolean server flag (yargs-parser's forms).
        const boolean = inline for (bool_flags) |flag| {
            if (takeBool(args, &index, flag.names)) |on| {
                @field(options, flag.field) = on;
                break true;
            }
        } else false;
        if (boolean) continue;
        const category = inline for (category_flags) |flag| {
            if (takeBool(args, &index, flag.names)) |on| {
                @field(options.categories, flag.field) = on;
                break true;
            }
        } else false;
        if (category) continue;
        if (try takeFlagValue(args, &index, "--maxNavigationSaved") orelse try takeFlagValue(args, &index, "--max-navigation-saved")) |value| {
            bad.* = value;
            options.max_navigation_saved = maxNavigationSaved(value) orelse return error.InvalidMaxNavigationSaved;
            continue;
        }

        if (try takeFlagValue(args, &index, "--screenshotFormat") orelse try takeFlagValue(args, &index, "--screenshot-format")) |value| {
            bad.* = value;
            for (screenshot_formats) |format| {
                if (std.mem.eql(u8, value, format)) break;
            } else return error.InvalidScreenshotFormat;
            options.screenshot_format = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--screenshotQuality") orelse try takeFlagValue(args, &index, "--screenshot-quality")) |value| {
            bad.* = value;
            options.screenshot_quality = screenshotInteger(value, 0, 100) orelse return error.InvalidScreenshotQuality;
            continue;
        }
        if (try takeFlagValue(args, &index, "--screenshotMaxWidth") orelse try takeFlagValue(args, &index, "--screenshot-max-width")) |value| {
            bad.* = value;
            options.screenshot_max_width = screenshotInteger(value, 1, std.math.maxInt(u32)) orelse return error.InvalidScreenshotMaxWidth;
            continue;
        }
        if (try takeFlagValue(args, &index, "--screenshotMaxHeight") orelse try takeFlagValue(args, &index, "--screenshot-max-height")) |value| {
            bad.* = value;
            options.screenshot_max_height = screenshotInteger(value, 1, std.math.maxInt(u32)) orelse return error.InvalidScreenshotMaxHeight;
            continue;
        }

        if (try takeArrayFlag(args, &index, &.{ "--blockedUrlPattern", "--blocked-url-pattern" }, &options.blocked_url_patterns, &options.blocked_url_pattern_count)) continue;
        if (try takeArrayFlag(args, &index, &.{ "--allowedUrlPattern", "--allowed-url-pattern" }, &options.allowed_url_patterns, &options.allowed_url_pattern_count)) {
            options.allowed_url_pattern_given = true;
            continue;
        }

        const root: ?[]const u8 = for (filesystem_root_flags) |flag| {
            if (try takeFlagValue(args, &index, flag)) |value| break value;
        } else null;
        if (root) |dir| {
            if (options.filesystem_root_count == max_filesystem_roots) return error.TooManyArguments;
            options.filesystem_roots[options.filesystem_root_count] = dir;
            options.filesystem_root_count += 1;
            continue;
        }
        if (try takeFlagValue(args, &index, "--remote-debugging-port")) |value| {
            options.remote_debugging_port = try parsePort(value);
            options.remote_debugging_port_explicit = true;
            continue;
        }
        if (try takeFlagValue(args, &index, "--renderer-process-limit")) |value| {
            const limit = std.fmt.parseUnsigned(u32, value, 10) catch return error.InvalidRendererLimit;
            if (limit == 0) return error.InvalidRendererLimit;
            options.renderer_process_limit = limit;
            continue;
        }
        if (try takeFlagValue(args, &index, "--mcp-port")) |value| {
            options.mcp_port = try parsePort(value);
            options.mcp_port_explicit = true;
            continue;
        }
        if (try takeFlagValue(args, &index, "--mcp-host")) |value| {
            options.mcp_host = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--mcp-cert")) |value| {
            options.mcp_cert = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--mcp-key")) |value| {
            options.mcp_key = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--mcp-token-file")) |value| {
            options.mcp_token_file = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--remote-allow-origins")) |value| {
            options.remote_allow_origins = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--viewport")) |value| {
            options.viewport = try parseViewport(value);
            continue;
        }
        if (try takeFlagValue(args, &index, "--userDataDir") orelse try takeFlagValue(args, &index, "--user-data-dir")) |value| {
            options.user_data_dir = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--ca-bundle")) |value| {
            options.ca_bundle = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--user-agent")) |value| {
            options.user_agent = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--proxy")) |value| {
            options.proxy = if (std.mem.eql(u8, value, "system"))
                .system
            else if (std.mem.eql(u8, value, "direct"))
                .direct
            else
                .{ .manual = .{ .http = value, .https = value } };
            continue;
        }
        // chrome-devtools-mcp's --proxyServer is the --proxy-server it
        // passes to the Chrome it launches (src/browser.ts).
        if (try takeFlagValue(args, &index, "--proxy-server") orelse try takeFlagValue(args, &index, "--proxyServer")) |value| {
            options.proxy_server = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--proxy-bypass-list")) |value| {
            options.proxy_bypass_list = value;
            continue;
        }
        // A dump's wait (#465: "give up and dump what is there").
        if (valueOf(arg, "--timeout")) |value| {
            options.timeout_ms = std.fmt.parseUnsigned(u64, value, 10) catch return error.InvalidTimeout;
            if (options.dump_run_flag == null) options.dump_run_flag = arg;
            continue;
        }
        if (try takeDumpFlag(args, &index, &options, bad)) continue;
        if (try takeDumpRunFlag(args, &index, &options, bad)) continue;
        if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-v") or std.mem.eql(u8, arg, "-V")) {
            options.version = true;
            continue;
        }
        if (std.mem.eql(u8, arg, "--smoke-crash")) {
            options.smoke_crash = true;
            continue;
        }
        if (std.mem.eql(u8, arg, "--smoke-crash=merged-checks")) {
            options.smoke_crash_merged = true;
            continue;
        }
        if (std.mem.eql(u8, arg, crash_report.reporter_switch)) {
            options.send_crash_report = true;
            continue;
        }

        if (std.mem.eql(u8, arg, "--mcp")) {
            options.mcp = true;
        } else if (std.mem.eql(u8, arg, "--remote-debugging-pipe")) {
            options.remote_debugging_pipe = true;
        } else if (std.mem.eql(u8, arg, "--mcp-tls")) {
            options.mcp_tls = true;
        } else if (std.mem.eql(u8, arg, "--headless") or valueOf(arg, "--headless") != null) {
            options.headless = true;
        } else if (std.mem.eql(u8, arg, "--no-startup-window")) {
            options.no_startup_window = true;
        } else if (std.mem.eql(u8, arg, "--disable-back-forward-cache") or valueOf(arg, "--disable-back-forward-cache") != null) {
            // A switch Chrome reads by its presence (base::CommandLine
            // HasSwitch), whatever value it is given.
            options.disable_back_forward_cache = true;
        } else if (std.mem.eql(u8, arg, "--enable-test-utils")) {
            options.enable_test_utils = true;
        } else if (std.mem.eql(u8, arg, "--check-leaks")) {
            options.check_leaks = true;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            options.help = true;
        } else if (std.mem.startsWith(u8, arg, "-")) {
            if (chrome_mode) continue;
            return error.UnknownOption;
        } else {
            if (options.url_count == max_dump_urls) return error.TooManyArguments;
            if (options.url_count == 0) {
                options.url_provided = true;
                options.url = arg;
            }
            options.urls[options.url_count] = arg;
            options.url_count += 1;
        }
    }
    // Several URLs, and the run's flags, are a dump's.
    if (!options.dumping()) {
        if (options.url_count > 1) {
            bad.* = options.urls[1];
            return error.TooManyArguments;
        }
        if (options.dump_run_flag) |flag| {
            bad.* = flag;
            return error.NeedsHtmlDump;
        }
    }
    // A Chrome launcher's command line is Chrome's, and Chrome has no MCP
    // listener ([ruling norepl1-1] Q2; `isChromeLaunch`). It names no MCP
    // switch, so no MCP port was asked for.
    if (chrome_mode) options.mcp_port = null;
    // Stdio MCP and the CDP pipe have no TCP listener of their own: crane's
    // default ports apply only when neither is asked for, unless a port is.
    // A dump loads, prints and exits, as Chrome's --dump-dom does: no
    // listener unless one is asked for by its port.
    if (options.mcp or options.remote_debugging_pipe or options.dumping()) {
        if (!options.remote_debugging_port_explicit) options.remote_debugging_port = null;
        if (!options.mcp_port_explicit) options.mcp_port = null;
    }
    return options;
}

/// #465's dump flags at `args[index.*]`, every one `--name=<v>` or `--name
/// <v>` (the boolean `--html-markdown-front-matter` alone): true when one
/// was taken.
fn takeDumpFlag(args: []const []const u8, index: *usize, options: *Options, bad: *[]const u8) OptionsError!bool {
    const arg = args[index.*];
    if (std.mem.eql(u8, arg, "--dump-dom")) {
        try addDumpFormat(options, .html);
        return true;
    }
    if (std.mem.eql(u8, arg, "--html-markdown-front-matter")) {
        options.html_markdown.front_matter = true;
        return true;
    }
    if (std.mem.eql(u8, arg, "--html-with-frames")) {
        options.html_with_frames = true;
        return true;
    }
    if (std.mem.eql(u8, arg, "--html-markdown-alternate")) {
        options.html_markdown_alternate = true;
        return true;
    }
    if (std.mem.eql(u8, arg, "--html-markdown-negotiate")) {
        options.html_markdown_negotiate = true;
        return true;
    }
    if (try takeFlagValue(args, index, "--html-dump")) |value| {
        bad.* = value;
        var names = std.mem.splitScalar(u8, value, ',');
        while (names.next()) |name| {
            const format = std.meta.stringToEnum(DumpFormat, std.mem.trim(u8, name, " ")) orelse return error.InvalidHtmlDump;
            try addDumpFormat(options, format);
        }
        return true;
    }
    if (try takeFlagValue(args, index, "--html-dump-selector")) |value| {
        options.html_dump_selector = value;
        return true;
    }
    if (try takeFlagValue(args, index, "--html-dump-max-bytes")) |value| {
        bad.* = value;
        const n = std.fmt.parseUnsigned(usize, value, 10) catch return error.InvalidMaxBytes;
        if (n == 0) return error.InvalidMaxBytes;
        options.html_dump_max_bytes = n;
        return true;
    }
    if (try takeFlagValue(args, index, "--html-markdown-mode")) |value| {
        bad.* = value;
        options.html_markdown.mode = std.meta.stringToEnum(@TypeOf(options.html_markdown.mode), value) orelse return error.InvalidMarkdownMode;
        return true;
    }
    if (try takeFlagValue(args, index, "--html-markdown-links")) |value| {
        bad.* = value;
        options.html_markdown.links = std.meta.stringToEnum(@TypeOf(options.html_markdown.links), value) orelse return error.InvalidMarkdownLinks;
        return true;
    }
    if (try takeFlagValue(args, index, "--html-markdown-images")) |value| {
        bad.* = value;
        options.html_markdown.images = std.meta.stringToEnum(@TypeOf(options.html_markdown.images), value) orelse return error.InvalidMarkdownImages;
        return true;
    }
    return false;
}

/// The dump run's flags at `args[index.*]` (#465 "When the dump happens",
/// "Several URLs and machine output"): `--json`, `--fail-on-http-error`,
/// `--wait-until=<v>` and `--wait-selector=<css>` (each value also as the
/// next argument). True when one was taken; the first is noted for the
/// refusal of a command line with no dump.
fn takeDumpRunFlag(args: []const []const u8, index: *usize, options: *Options, bad: *[]const u8) OptionsError!bool {
    const arg = args[index.*];
    const taken = taken: {
        if (std.mem.eql(u8, arg, "--json")) {
            options.json = true;
            break :taken true;
        }
        if (std.mem.eql(u8, arg, "--fail-on-http-error")) {
            options.fail_on_http_error = true;
            break :taken true;
        }
        if (try takeFlagValue(args, index, "--wait-until")) |value| {
            bad.* = value;
            options.wait_until = std.meta.stringToEnum(WaitUntil, value) orelse return error.InvalidWaitUntil;
            break :taken true;
        }
        if (try takeFlagValue(args, index, "--wait-selector")) |value| {
            options.wait_selector = value;
            break :taken true;
        }
        break :taken false;
    };
    if (taken and options.dump_run_flag == null) options.dump_run_flag = arg;
    return taken;
}

/// One more format to dump; a format already asked for is dumped once.
fn addDumpFormat(options: *Options, format: DumpFormat) OptionsError!void {
    for (options.dumpFormats()) |f| if (f == format) return;
    if (options.html_dump_count == max_dump_formats) return error.TooManyArguments;
    options.html_dump[options.html_dump_count] = format;
    options.html_dump_count += 1;
}

// ============================================================================
// The HTTP MCP server's bearer token (GitHub #110)
// ============================================================================

/// The environment variable that sets the HTTP MCP server's bearer token.
pub const mcp_token_variable = "CRANE_MCP_TOKEN";
/// A host's token is at least this long: 32 characters of a 64-symbol
/// alphabet are 192 bits, 32 hex digits 128 (the generated token is 256).
pub const min_mcp_token_len = 32;
pub const max_mcp_token_len = 512;

/// Whether `token` may be a bearer token: `min_mcp_token_len` to
/// `max_mcp_token_len` characters of RFC 6750 2.1's b64token - ALPHA, DIGIT,
/// "-", ".", "_", "~", "+", "/", then any "=" padding - so it travels in an
/// Authorization header unchanged.
pub fn isValidMcpToken(token: []const u8) bool {
    if (token.len < min_mcp_token_len or token.len > max_mcp_token_len) return false;
    var padding = false;
    for (token) |c| {
        if (c == '=') {
            padding = true;
            continue;
        }
        if (padding) return false;
        const ok = std.ascii.isAlphanumeric(c) or c == '-' or c == '.' or c == '_' or c == '~' or c == '+' or c == '/';
        if (!ok) return false;
    }
    return token[0] != '=';
}

/// Where the HTTP MCP server's token came from, for the startup banner.
pub const McpTokenSource = enum {
    /// None given: the server makes a fresh one each start (printed).
    per_start,
    /// `CRANE_MCP_TOKEN`.
    variable,
    /// `--mcp-token-file`, which held one.
    file_read,
    /// `--mcp-token-file`, which did not exist: a new one written there.
    file_created,
};

/// The token crane hands the HTTP MCP server.
pub const McpToken = struct {
    /// OWNED; null: the server's own fresh one.
    token: ?[]u8 = null,
    source: McpTokenSource = .per_start,
    /// The token file (borrowed from the options).
    file: ?[]const u8 = null,

    pub fn deinit(self: *McpToken, allocator: std.mem.Allocator) void {
        if (self.token) |t| {
            std.crypto.secureZero(u8, t);
            allocator.free(t);
        }
        self.token = null;
    }
};

pub const McpTokenError = error{
    /// Both `--mcp-token-file` and `CRANE_MCP_TOKEN`.
    McpTokenTwice,
    /// `--mcp-token-file` with no HTTP MCP server to use it.
    McpTokenFileUnused,
    /// `CRANE_MCP_TOKEN` is not a token `isValidMcpToken` accepts.
    InvalidMcpTokenVariable,
    /// The token file's content is not a token `isValidMcpToken` accepts.
    InvalidMcpTokenFile,
    /// The token file may be read or written by other users, or is not
    /// this user's (`McpTokenProblem.refusal`).
    McpTokenFileShared,
    /// The token file could not be read or written
    /// (`McpTokenProblem.platform_error`).
    McpTokenFileFailed,
    OutOfMemory,
};

/// What `writeMcpTokenError` says about a failure beyond its name.
pub const McpTokenProblem = struct {
    refusal: ?@import("platform").PrivateFileRefusal = null,
    platform_error: ?anyerror = null,
};

/// The token for the HTTP MCP server: `CRANE_MCP_TOKEN` (`variable`, its
/// value or null), or `--mcp-token-file` - read when the file exists (it
/// must be this user's alone: platform.readFilePrivate), else a new
/// 256-bit token (64 hex digits) written there, readable and writable by its
/// owner only (platform.writeFilePrivate; its directory must exist) - or,
/// with neither, none: the server's fresh one per start, as before. The
/// file's trailing whitespace is not part of the token. `http`: whether this
/// command line serves MCP over HTTP; the flag without it is an error, the
/// variable without it is ignored (it may be set for every program).
/// Never puts a token in an error.
pub fn resolveMcpToken(allocator: std.mem.Allocator, options: Options, variable: ?[]const u8, http: bool, problem: *McpTokenProblem) McpTokenError!McpToken {
    const platform = @import("platform");
    problem.* = .{};
    if (options.mcp_token_file != null and variable != null) return error.McpTokenTwice;
    if (options.mcp_token_file != null and !http) return error.McpTokenFileUnused;
    if (!http) return .{};
    if (variable) |value| {
        if (!isValidMcpToken(value)) return error.InvalidMcpTokenVariable;
        return .{ .token = try allocator.dupe(u8, value), .source = .variable };
    }
    const path = options.mcp_token_file orelse return .{};
    const read = platform.readFilePrivate(allocator, platform.Str.from(path), max_mcp_token_len + 64) catch |err| switch (err) {
        error.NotFound => {
            var random: [32]u8 = undefined;
            platform.fillRandom(&random);
            defer std.crypto.secureZero(u8, &random);
            var hex = std.fmt.bytesToHex(random, .lower);
            defer std.crypto.secureZero(u8, &hex);
            var line: [hex.len + 1]u8 = undefined;
            @memcpy(line[0..hex.len], &hex);
            line[hex.len] = '\n';
            defer std.crypto.secureZero(u8, &line);
            platform.writeFilePrivate(platform.Str.from(path), platform.Bytes.from(&line)) catch |write_err| {
                problem.platform_error = write_err;
                return error.McpTokenFileFailed;
            };
            return .{ .token = try allocator.dupe(u8, &hex), .source = .file_created, .file = path };
        },
        error.OutOfMemory => return error.OutOfMemory,
        else => {
            problem.platform_error = err;
            return error.McpTokenFileFailed;
        },
    };
    switch (read) {
        .refused => |refusal| {
            problem.refusal = refusal;
            return error.McpTokenFileShared;
        },
        .bytes => |bytes| {
            defer {
                std.crypto.secureZero(u8, bytes);
                allocator.free(bytes);
            }
            const token = std.mem.trimEnd(u8, bytes, " \t\r\n");
            if (!isValidMcpToken(token)) return error.InvalidMcpTokenFile;
            return .{ .token = try allocator.dupe(u8, token), .source = .file_read, .file = path };
        },
    }
}

/// What crane prints for a `resolveMcpToken` failure. No token, read
/// or given, is ever printed.
pub fn writeMcpTokenError(w: *std.Io.Writer, program: []const u8, err: McpTokenError, options: Options, problem: McpTokenProblem) std.Io.Writer.Error!void {
    const path = options.mcp_token_file orelse "";
    switch (err) {
        error.McpTokenTwice => try w.print("{s}: --mcp-token-file and {s} both set the MCP bearer token: use one\n", .{ program, mcp_token_variable }),
        error.McpTokenFileUnused => try w.print("{s}: --mcp-token-file: no HTTP MCP server to use it (it needs --mcp-port; MCP over stdio takes no token)\n", .{program}),
        error.InvalidMcpTokenVariable => try w.print("{s}: {s}: not a usable token: {d} to {d} characters of A-Z a-z 0-9 - . _ ~ + / (then = padding)\n", .{ program, mcp_token_variable, min_mcp_token_len, max_mcp_token_len }),
        error.InvalidMcpTokenFile => try w.print("{s}: --mcp-token-file={s}: not a usable token: {d} to {d} characters of A-Z a-z 0-9 - . _ ~ + / (then = padding); delete the file for a new one\n", .{ program, path, min_mcp_token_len, max_mcp_token_len }),
        error.McpTokenFileShared => {
            const refusal = problem.refusal orelse @import("platform").PrivateFileRefusal{ .permissions = 0, .other_owner = false };
            if (refusal.other_owner) {
                try w.print("{s}: --mcp-token-file={s}: refused: another user owns it\n", .{ program, path });
            } else {
                try w.print("{s}: --mcp-token-file={s}: refused: other users may read or write it (mode {o:0>4}); run chmod 600 on it\n", .{ program, path, refusal.permissions });
            }
        },
        error.McpTokenFileFailed => try w.print("{s}: --mcp-token-file={s}: {s}\n", .{ program, path, if (problem.platform_error) |e| @errorName(e) else "failed" }),
        error.OutOfMemory => try w.print("{s}: out of memory\n", .{program}),
    }
}

/// A command line `resolveMcpToken` refused exits with this: 2 for a
/// command line that cannot work, 1 for a file that would not do.
pub fn mcpTokenExitCode(err: McpTokenError) u8 {
    return switch (err) {
        error.McpTokenTwice, error.McpTokenFileUnused, error.InvalidMcpTokenVariable => 2,
        else => 1,
    };
}

/// The startup banner's token line: the token itself only when it is this
/// start's own; a token from the file or the environment is never printed.
pub fn writeMcpTokenLine(w: *std.Io.Writer, server_token: []const u8, source: McpTokenSource, file: ?[]const u8) std.Io.Writer.Error!void {
    switch (source) {
        .per_start => try w.print("MCP bearer token: {s}\n", .{server_token}),
        .variable => try w.print("MCP bearer token: from {s}\n", .{mcp_token_variable}),
        .file_read => try w.print("MCP bearer token: read from {s}\n", .{file orelse ""}),
        .file_created => try w.print("MCP bearer token: new, written to {s}\n", .{file orelse ""}),
    }
}

// ============================================================================
// The crash log (GitHub #113)
// ============================================================================

const crash_handler = @import("crash_handler");
/// Opt-in crash reports (GitHub #129).
pub const crash_report = @import("crash_report");
const crash_log = std.log.scoped(.crash_log);

/// What crane knows about crash reports (crash_report.Front).
pub const CrashReports = crash_report.Front;

/// The crash log of the release channel whose directories are named
/// `names`: `crashes.log` in the platform's log directory for them (macOS
/// ~/Library/Logs/Crane or Crane Nightly; elsewhere $XDG_STATE_HOME/crane or
/// crane-nightly, else ~/.local/state/...). One file per channel, which
/// every crane of the channel appends to: each entry's header line names the
/// binary that crashed. OWNED; null where the OS gives no log directory.
pub fn crashLogPath(allocator: std.mem.Allocator, names: @import("platform").DataDirectoryName) !?[]u8 {
    const platform = @import("platform");
    const dir = (try platform.defaultLogDirectory(allocator, names)) orelse return null;
    defer allocator.free(dir);
    return try std.fs.path.join(allocator, &.{ dir, crash_handler.log_file_name });
}

/// At crane's start, before anything can crash for a reason of its
/// own: choose the channel's crash log, make its directory, hand its path to
/// the crash handler, and trim the file when it has grown past its cap (the
/// handler only appends). Everything the handler will need is ready here -
/// it opens a path it already holds. A failure leaves the log off and never
/// stops the start. crane (tools/crane.zig) calls it, after installing the
/// crash handler.
///
/// Then the crash reports (GitHub #129): when the user opted in and the
/// build has a DSN, arm the crash handler's reporter - this binary with
/// `--send-crash-report`, its environment an allowlist
/// (crash_report.reporter_environment) - and, when an earlier crash is still
/// pending (its reporter could not start, or could not reach the server),
/// start the reporter now, detached: the start's only part in sending.
pub fn setUpCrashLog(allocator: std.mem.Allocator, names: @import("platform").DataDirectoryName, reports: CrashReports) void {
    const platform = @import("platform");
    const path = (crashLogPath(allocator, names) catch return) orelse return;
    defer allocator.free(path);
    const dir = std.fs.path.dirname(path) orelse return;
    platform.makeDirectoryPath(platform.Str.from(dir)) catch |err| {
        crash_log.warn("no crash log: {s}: {t}", .{ dir, err });
        return;
    };
    if (!crash_handler.setCrashLog(path)) return;
    trimCrashLog(allocator, path);
    crash_report.armAtStart(allocator, dir, reports);
}

/// The crash handler's open-tab count (the Context line's `tabs`, queue
/// 270, [ruling infra1-8]) follows `b`'s tabs: the tabs open now, then each
/// `tab_created` and `tab_destroyed` it tells its host. The count is the
/// crash handler's own (process-wide): a crash never reads the Browser,
/// which may be gone. On the Browser's own thread.
pub fn countTabs(b: *browser_mod.Browser) void {
    crash_handler.setOpenTabs(@intCast(@min(b.known_tabs.items.len, std.math.maxInt(u32))));
    b.addListener(.{ .context = @ptrCast(@constCast(&tab_counter_tag)), .on_event = onTabEvent }) catch {};
}

/// `countTabs` for a Browser on a thread of its own (BrowserHost).
pub fn countTabsOf(host: anytype) void {
    const Run = struct {
        fn run(_: ?*anyopaque, b: *browser_mod.Browser) void {
            countTabs(b);
        }
    };
    host.call(null, Run.run) catch {};
}

/// The tab counter's listener identity (its state is the crash handler's).
const tab_counter_tag: u8 = 0;

fn onTabEvent(_: *anyopaque, event: *const browser_mod.host_events.Event) void {
    switch (event.*) {
        .tab_created => crash_handler.tabOpened(),
        .tab_destroyed => crash_handler.tabClosed(),
        else => {},
    }
}

/// The reporter process (`--send-crash-report`): send what is pending, if
/// crash reports are (still) on, and exit. It prints nothing - its stdout
/// and stderr are /dev/null - and its status is 0 unless nothing could be
/// tried.
pub fn runCrashReporter(allocator: std.mem.Allocator, names: @import("platform").DataDirectoryName, reports: CrashReports) u8 {
    const path = (crashLogPath(allocator, names) catch return 1) orelse return 1;
    defer allocator.free(path);
    return crash_report.runReporter(allocator, std.fs.path.dirname(path) orelse return 1, reports);
}

/// `crane crash-reports on|off|status|show`: turn the opt-in crash reports
/// on or off (the settings file, for every channel), say what applies and
/// why, or print exactly what would be sent - the pending entries, else the
/// newest one.
pub fn crashReportsCommand(allocator: std.mem.Allocator, out: *std.Io.Writer, err_out: *std.Io.Writer, program: []const u8, names: @import("platform").DataDirectoryName, reports: CrashReports, args: []const []const u8) !u8 {
    const platform = @import("platform");
    const verb = if (args.len == 1) args[0] else {
        try err_out.print("usage: {s} crash-reports on|off|status|show\n", .{program});
        return 2;
    };
    if (std.mem.eql(u8, verb, "on") or std.mem.eql(u8, verb, "off")) {
        const on = std.mem.eql(u8, verb, "on");
        const path = crash_report.writeSetting(allocator, on) catch |err| {
            try err_out.print("{s}: crash-reports: the settings file could not be written: {t}\n", .{ program, err });
            return 1;
        };
        defer allocator.free(path);
        try out.print("crash reports turned {s} (in {s}, for every channel)\n", .{ verb, path });
        const now = reports.decision(allocator);
        if (on and now != .on) try out.print("note: they stay {s}\n", .{now.text()});
        return 0;
    }
    const log_path = try crashLogPath(allocator, names);
    defer if (log_path) |p| allocator.free(p);
    if (std.mem.eql(u8, verb, "status")) {
        try out.print("crash reports: {s}\n", .{reports.decision(allocator).text()});
        const settings = try crash_report.settingsPath(allocator);
        defer if (settings) |p| allocator.free(p);
        if (settings) |p| try out.print("settings file: {s}\n", .{p});
        if (log_path) |p| try out.print("crash log: {s}\n", .{p});
        return 0;
    }
    if (std.mem.eql(u8, verb, "show")) {
        const p = log_path orelse {
            try out.writeAll("no crash log on this system\n");
            return 0;
        };
        const dir = std.fs.path.dirname(p).?;
        const log = platform.readFile(allocator, platform.Str.from(p), 64 << 20) catch {
            try out.writeAll("no crash has been recorded\n");
            return 0;
        };
        defer allocator.free(log);
        var keys = try pendingKeys(allocator, dir);
        defer keys.deinit(allocator);
        const dsn = reports.sendsTo();
        const shown_dsn = if (dsn.len != 0) dsn else "https://key@example.invalid/0";
        if (keys.keys.len == 0) {
            const newest = crash_report.newestEntry(log) orelse {
                try out.writeAll("no crash has been recorded\n");
                return 0;
            };
            try out.writeAll("nothing is pending; the newest crash would be sent as:\n");
            try showOne(allocator, out, newest, shown_dsn, reports);
            return 0;
        }
        for (keys.keys) |key| {
            const entry = crash_report.findEntry(log, key) orelse continue;
            try out.print("pending ({s}):\n", .{key});
            try showOne(allocator, out, entry, shown_dsn, reports);
        }
        return 0;
    }
    try err_out.print("usage: {s} crash-reports on|off|status|show\n", .{program});
    return 2;
}

fn showOne(allocator: std.mem.Allocator, out: *std.Io.Writer, entry: []const u8, dsn: []const u8, reports: CrashReports) !void {
    var prepared = crash_report.prepare(allocator, entry, dsn, reports.channel, reports.client) catch |err| {
        try out.print("  (this entry cannot be read, and is never sent: {t})\n", .{err});
        return;
    };
    defer prepared.deinit(allocator);
    try out.print("POST {s}\n{s}\n", .{ prepared.url, prepared.body });
}

const PendingKeys = struct {
    pending: []u8,
    keys: []const []const u8,

    fn deinit(self: *PendingKeys, allocator: std.mem.Allocator) void {
        allocator.free(self.keys);
        allocator.free(self.pending);
    }
};

/// The pending keys of the log in `dir` not yet sent.
fn pendingKeys(allocator: std.mem.Allocator, dir: []const u8) !PendingKeys {
    const platform = @import("platform");
    const pending_path = try std.fs.path.join(allocator, &.{ dir, crash_report.pending_file_name });
    defer allocator.free(pending_path);
    const sent_path = try std.fs.path.join(allocator, &.{ dir, crash_report.sent_file_name });
    defer allocator.free(sent_path);
    const pending = platform.readFile(allocator, platform.Str.from(pending_path), 1 << 20) catch try allocator.dupe(u8, "");
    errdefer allocator.free(pending);
    const sent = platform.readFile(allocator, platform.Str.from(sent_path), 1 << 20) catch try allocator.dupe(u8, "");
    defer allocator.free(sent);
    return .{ .pending = pending, .keys = try crash_report.unsentKeys(allocator, pending, sent) };
}

/// Rewrite the crash log with its newest entries when it is over
/// crash_handler.log_size_cap (crash_handler.trimLog). In place, so it
/// stays its owner's alone.
fn trimCrashLog(allocator: std.mem.Allocator, path: []const u8) void {
    const platform = @import("platform");
    const info = platform.fileInfo(platform.Str.from(path)) catch return;
    if (info.size <= crash_handler.log_size_cap) return;
    // A log far past its cap (not one this handler wrote) is not read whole.
    const limit = 64 * crash_handler.log_size_cap;
    const bytes = platform.readFile(allocator, platform.Str.from(path), limit) catch {
        platform.writeFilePrivate(platform.Str.from(path), platform.Bytes.from("")) catch {};
        return;
    };
    defer allocator.free(bytes);
    const kept = crash_handler.trimLog(bytes, crash_handler.log_keep_bytes);
    platform.writeFilePrivate(platform.Str.from(path), platform.Bytes.from(kept)) catch |err| {
        crash_log.warn("the crash log {s} could not be trimmed: {t}", .{ path, err });
    };
}

/// fetch.network.NetworkContext.ProxyRules, as BrowserConfig names it.
pub const ProxyRules = @typeInfo(@FieldType(BrowserConfig.Proxy, "rules")).pointer.child;

/// Chrome's `--proxy-server` and `--proxy-bypass-list`, parsed as Chrome
/// parses them (fetch/network/proxy_rules.zig); null without
/// --proxy-server. OWNED: `deinit`.
pub fn chromeProxyRules(allocator: std.mem.Allocator, options: Options) !?ProxyRules {
    const server = options.proxy_server orelse return null;
    return try ProxyRules.parse(allocator, server, options.proxy_bypass_list orelse "");
}

/// The Browser the command line asks for. `rules`, from chromeProxyRules,
/// outlives the Browser: --proxy-server is the Browser's proxy, and every
/// context a CDP client makes (Chrome's off-the-record profiles take the
/// command line's proxy). --user-data-dir is its profile directory (decision
/// D6, the user 2026-11-21) unless --isolated forces an in-memory one.
/// --disable-back-forward-cache keeps no page in its back/forward cache;
/// --enable-test-utils exposes the TestUtils namespace (GitHub #601). Its
/// general memory is the Browser's heap (`.crane`, allocator hardening batch
/// B), never the embedder option `.host`: crane is the browser.
pub fn browserConfig(options: Options, rules: ?*ProxyRules) BrowserConfig {
    return browserConfigWith(options, rules, null);
}

/// `browserConfig` for a default Browser made with `profile`
/// (`defaultProfile`): the Profile the default context's renderers share.
pub fn browserConfigWith(options: Options, rules: ?*ProxyRules, profile: ?*browser_mod.Profile) BrowserConfig {
    var config: BrowserConfig = .{
        .ca_bundle_path = options.ca_bundle,
        .user_agent = options.user_agent,
        .proxy = if (rules) |r| .{ .rules = r } else options.proxy,
        .accept_insecure_certs = options.accept_insecure_certs,
        .profile = profile,
        .enable_test_utils = options.enable_test_utils,
    };
    if (comptime @hasField(BrowserConfig, "profile_dir")) config.profile_dir = if (options.isolated) null else options.user_data_dir;
    if (options.disable_back_forward_cache) config.back_forward_cache_size = 0;
    std.debug.assert(config.general_memory == .crane);
    return config;
}

/// The default context's Profile (lane conc1 B2, GH #208): made when the
/// renderer limit lets the default context run more than one renderer - by
/// default (`RendererPool.defaultCap`, lane conc1 B6b), unless
/// --renderer-process-limit=1 - with the profile directory in use (--user-data-dir, not
/// --isolated), which is then the Profile's, its lock, stores and timers
/// shared by every renderer of the context (lane conc1 B5c-1); null
/// otherwise, and the default Browser is made as before, alone in its
/// context. OWNED by the caller, who lets it go (`release`) after the
/// Browser and the server that use it have stopped.
pub fn defaultProfile(allocator: std.mem.Allocator, options: Options) !?*browser_mod.Profile {
    if (browser_mod.RendererPool.limitOf(options.renderer_process_limit) <= 1) return null;
    const profile_dir = if (options.isolated) null else options.user_data_dir;
    return try browser_mod.Profile.create(allocator, .{ .profile_dir = profile_dir, .enable_test_utils = options.enable_test_utils });
}

/// The origins --remote-allow-origins lists (comma-separated), at most 32.
pub fn allowedOrigins(options: Options, out: *[32][]const u8) []const []const u8 {
    const list = options.remote_allow_origins orelse return out[0..0];
    var count: usize = 0;
    var it = std.mem.tokenizeScalar(u8, list, ',');
    while (it.next()) |origin| {
        if (count == out.len) break;
        out[count] = std.mem.trim(u8, origin, " ");
        count += 1;
    }
    return out[0..count];
}

/// The first window, before any server starts: a client finds it as an
/// existing target, as it finds Chrome's first window - the Browser's own
/// first page, the one page there is, navigated (as the browser's UI
/// navigates) to the command line's URL. Headless Chrome starts with that
/// one window; a tab opened beside it was a second page no browser has
/// (lane mcp1's differential pass, main 2:44 PM ET 2026-11-23). Its initial
/// about:blank is the page when no other URL is given (Chrome opens
/// about:blank when none is). --no-startup-window: none (Chrome starts with
/// no browser window; the client's Target.createTarget makes the first tab).
pub fn openFirstWindow(host: *browser_mod.BrowserHost, options: Options) !void {
    if (options.no_startup_window) return;
    const need_nav = !std.mem.eql(u8, options.url, "about:blank");
    if (!need_nav and options.viewport == null) return;
    const FirstWindow = struct {
        url: []const u8,
        need_nav: bool,
        viewport: ?Options.Viewport,
        failed: bool = false,
        fn run(context: ?*anyopaque, b: *Browser) void {
            const self: *@This() = @ptrCast(@alignCast(context.?));
            const id = b.hostTraversableId() orelse {
                self.failed = true;
                return;
            };
            if (self.viewport) |vp| {
                browser_mod.viewport.setWindowBounds(b.scope, id, .{ .width = vp.width, .height = vp.height }) catch {};
            }
            if (self.need_nav) {
                b.navigateTraversable(id, self.url) catch {
                    self.failed = true;
                };
            }
        }
    };
    var first: FirstWindow = .{ .url = options.url, .need_nav = need_nav, .viewport = options.viewport };
    host.call(&first, FirstWindow.run) catch return error.FirstWindow;
    if (first.failed) return error.FirstWindow;
}

// ============================================================================
// The HTML engine's dumps (GitHub #465)
// ============================================================================

/// One URL of a dump run (#465 "Several URLs in one run, each loaded in its
/// own tab"): its tab, and what its navigation and the wait said.
const DumpPage = struct {
    /// As given on the command line. BORROWED from the options.
    requested: []const u8,
    /// Its tab; null when none was opened (a string that is no URL).
    tab: ?u64 = null,
    /// A failure with a name of its own, before or without a navigation.
    failure: ?[]const u8 = null,
    /// The navigation's answer, as the tab's host events tell it
    /// (html.navigation.observer ready_to_commit): a network error (with
    /// its error text, OWNED), no document (a 204 or 205, a download) - the
    /// navigation ended without one of its own - or aborted.
    network_error: bool = false,
    error_text: ?[]u8 = null,
    no_document: bool = false,
    aborted: bool = false,
    /// The tab's document fired DOMContentLoaded since its navigation
    /// committed.
    dom_content_loaded: bool = false,
    /// The tab's document's network went idle since its navigation
    /// committed (the network_idle milestone).
    network_idle: bool = false,
    /// LoadGoal's: the document its navigation leaves, and whether the
    /// navigation has been seen under way.
    generation: u64 = 0,
    seen_navigating: bool = false,
    /// It loads a URL (about:blank is the tab's own initial document: no
    /// navigation, nothing to wait for).
    navigates: bool = true,
    /// `--wait-selector` does not parse.
    selector_invalid: bool = false,
    timed_out: bool = false,
    /// A text/markdown answer's text, as served, which the CLI prints: its
    /// text document's text (text/markdown is a text document, GitHub #527
    /// [ruling text1-1]), read once the page is ready - or, for one HTML
    /// hands to external software (an attachment: no document), its body
    /// from ready_to_commit, the CLI being that software ([ruling md1-11];
    /// `handed_off`). OWNED.
    served_markdown: ?[]u8 = null,
    /// The navigation committed a text/markdown text document, whose text
    /// becomes `served_markdown` once the page is ready.
    markdown_document: bool = false,
    /// `served_markdown` came through the hand-off: the page has no
    /// document of its own for this answer.
    handed_off: bool = false,
    /// The Markdown printed for the page in place of its conversion
    /// (`--html-markdown-alternate`), and where it came from. OWNED.
    markdown: ?[]u8 = null,
    markdown_source: MarkdownSource = .converted,
    /// The navigation's answer, as ready_to_commit told it: its status and
    /// URL (OWNED) - a text/markdown answer handed off to external software
    /// has no document of its own to read them from.
    ready_status: u16 = 0,
    ready_url: ?[]u8 = null,

    const MarkdownSource = enum { converted, alternate, negotiated };

    fn deinit(self: *DumpPage, allocator: std.mem.Allocator) void {
        if (self.error_text) |text| allocator.free(text);
        self.error_text = null;
        if (self.served_markdown) |text| allocator.free(text);
        self.served_markdown = null;
        if (self.markdown) |text| allocator.free(text);
        self.markdown = null;
        if (self.ready_url) |url| allocator.free(url);
        self.ready_url = null;
    }

    /// The navigation failed: the name `--json` gives it, as CDP's
    /// Page.navigate names it (errorText: the network error's, or
    /// net::ERR_ABORTED for a navigation that ended with no document).
    fn failed(self: *const DumpPage) ?[]const u8 {
        if (self.failure) |name| return name;
        if (self.handed_off) return null;
        if (self.network_error) return self.error_text orelse "net::ERR_FAILED";
        if (self.no_document or self.aborted) return "net::ERR_ABORTED";
        return null;
    }
};

/// What a dump run follows of its Browser: each page's tab's navigation
/// milestones, as a host hears them (host_events), and when every page is
/// ready (the spin's goal).
const DumpRun = struct {
    allocator: std.mem.Allocator,
    browser: *Browser,
    options: *const Options,
    pages: []DumpPage,

    fn listener(self: *DumpRun) browser_mod.host_events.Listener {
        return .{ .context = self, .on_event = onEvent };
    }

    fn pageOf(self: *DumpRun, navigable: u64) ?*DumpPage {
        for (self.pages) |*page| if (page.tab == navigable) return page;
        return null;
    }

    /// A host event: only records (host_events: a listener runs no script).
    fn onEvent(context: *anyopaque, event: *const browser_mod.host_events.Event) void {
        const self: *DumpRun = @ptrCast(@alignCast(context));
        const milestone = switch (event.*) {
            .navigation => |m| m,
            else => return,
        };
        const page = self.pageOf(milestone.navigable_id) orelse return;
        switch (milestone.event) {
            .ready_to_commit => |answer| {
                // The navigation was under way, however few turns it took.
                page.seen_navigating = true;
                page.ready_status = answer.status;
                if (page.ready_url) |old| self.allocator.free(old);
                page.ready_url = self.allocator.dupe(u8, answer.url) catch null;
                page.network_error = answer.outcome == .network_error;
                page.no_document = answer.outcome == .no_document or answer.outcome == .download;
                if (page.error_text) |old| self.allocator.free(old);
                page.error_text = null;
                if (page.network_error and answer.error_text.len > 0) page.error_text = self.allocator.dupe(u8, answer.error_text) catch null;
                // A text/markdown answer is a text document (#527), whose
                // text is read once the page is ready; one HTML hands to
                // external software (an attachment) reaches the CLI - that
                // software - here, its body as served.
                if (page.served_markdown) |old| self.allocator.free(old);
                page.served_markdown = null;
                page.markdown_document = answer.outcome == .document and isMarkdownType(answer.mime_type);
                page.handed_off = false;
                if (answer.outcome == .download and isMarkdownType(answer.mime_type)) {
                    page.served_markdown = self.allocator.dupe(u8, answer.body) catch null;
                    page.handed_off = page.served_markdown != null;
                }
            },
            .committed => if (milestone.navigation_id != 0) {
                page.dom_content_loaded = false;
                page.network_idle = false;
                page.aborted = false;
            },
            .dom_content_loaded => page.dom_content_loaded = true,
            .network_idle => page.network_idle = true,
            .aborted => page.aborted = true,
            else => {},
        }
    }

    /// Whether `page` can be dumped: its navigation has settled (LoadGoal's
    /// steps: seen under way, no longer) and what `--wait-until` waits for
    /// has happened - or the navigation ended without a document of its
    /// own, or failed - and `--wait-selector` matches.
    fn ready(self: *DumpRun, page: *DumpPage) bool {
        const tab = page.tab orelse return true;
        if (page.failure != null or self.browser.crashed() != null) return true;
        const state = self.browser.traversableState(tab) orelse return true;
        if (page.navigates) {
            if (state.navigating or state.document_generation != page.generation) page.seen_navigating = true;
            if (!page.seen_navigating or state.navigating) return false;
        }
        if (page.failed() != null or page.handed_off) return true;
        const reached = switch (self.options.wait_until) {
            .load => state.loaded,
            .domcontentloaded => page.dom_content_loaded or state.loaded,
            // The tab's document's network_idle (Puppeteer's networkidle0
            // waits for its frame's "networkidle" lifecycle event). A
            // document's detector starts at its DOMContentLoaded; one that
            // had none - the tab's about:blank - starts it now that it has
            // loaded, as a page's wait for network idleness does in Blink
            // (LocalFrame::RequestNetworkIdleCallback ->
            // IdlenessDetector::StartIfNeeded).
            .networkidle => page.network_idle or idle: {
                if (state.loaded) self.browser.requestNetworkIdle(tab);
                break :idle false;
            },
        };
        if (!reached) return false;
        const selector = self.options.wait_selector orelse return true;
        return browser_mod.page_dump.matchesSelector(self.browser, tab, selector) catch |err| {
            if (err == error.InvalidSelector) page.selector_invalid = true;
            return true;
        };
    }

    fn met(context: *anyopaque) bool {
        const self: *DumpRun = @ptrCast(@alignCast(context));
        var all = true;
        for (self.pages) |*page| {
            if (!self.ready(page)) all = false;
        }
        return all;
    }
};

/// `--html-dump` (and `--dump-dom`): each URL - none: the first window's
/// about:blank - loads in a tab of its own through the browser UI's
/// navigation (#465 "Several URLs in one run, each loaded in its own tab"):
/// the first in the first window, as crane opens its first page,
/// each other in a tab the host opens (Browser.createTab, the path CDP's
/// Target.createTarget takes), all at once. The run waits until every page
/// is ready (`--wait-until`: its load event, as Chrome's --dump-dom waits,
/// its DOMContentLoaded, or its network idleness; then `--wait-selector`),
/// at most `--timeout`
/// (30 s by default) - after which it dumps what is there and says so -
/// then writes each page's document in each format asked for, in order:
/// the HTML engine's dump (browser.page_dump), never crane's own.
///
/// Without `--json`, several formats or several URLs head each dump with a
/// line `<!-- crane html-dump: <format>[ <url>] -->` (an HTML comment, which
/// a reader of either format never sees). With `--json`, each URL is one
/// JSON object on a line of its own: `url` (after redirects), `requested_url`,
/// `status` (0 when none), `error` (null, or the failure's name: the network
/// error's text, net::ERR_ABORTED for a navigation that ended with no
/// document of its own, net::ERR_INVALID_URL for a string that is no URL,
/// or a dump's), `timed_out`, the page's crawl signals (the links dump's
/// page record: canonical, robots, x_robots_tag, lang), then `html`,
/// `markdown` (a string each) and `links` (an array of the link records)
/// as asked, `truncated`, and `fit_fell_back_to_raw` when fit mode did.
/// A failed page is named on `err_out` (with `--json`, in its object) and
/// not dumped; the others still are. Fit mode that fell back to raw says so
/// on `err_out`.
///
/// 0; 1 when any page failed or the selector does not parse - or, with
/// `--fail-on-http-error`, any page's status is 400 or above (it is still
/// dumped, #465).
pub fn runDump(allocator: std.mem.Allocator, program: []const u8, options: Options, out: *std.Io.Writer, err_out: *std.Io.Writer) !u8 {
    var proxy_rules = try chromeProxyRules(allocator, options);
    defer if (proxy_rules) |*rules| rules.deinit();
    const default_profile = try defaultProfile(allocator, options);
    defer if (default_profile) |p| p.release();
    const config = browserConfigWith(options, if (proxy_rules) |*rules| rules else null, default_profile);
    const browser = Browser.init(allocator, config) catch |err| {
        try err_out.print("{s}: the browser could not start: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    defer browser.deinit();
    countTabs(browser);
    const first_tab = browser.hostTraversableId() orelse {
        try err_out.print("{s}: the first window could not open\n", .{program});
        try err_out.flush();
        return 1;
    };
    if (options.viewport) |vp| {
        browser_mod.viewport.setWindowBounds(browser.scope, first_tab, .{ .width = vp.width, .height = vp.height }) catch {};
    }

    const urls: []const []const u8 = if (options.url_count == 0) &.{"about:blank"} else options.dumpUrls();
    const pages = try allocator.alloc(DumpPage, urls.len);
    defer allocator.free(pages);
    for (pages, urls) |*page, url| page.* = .{ .requested = url };
    defer for (pages) |*page| page.deinit(allocator);
    var run: DumpRun = .{ .allocator = allocator, .browser = browser, .options = &options, .pages = pages };
    try browser.addListener(run.listener());
    defer browser.removeListener(run.listener());

    // Each page's tab and navigation - with --html-markdown-negotiate, its
    // request asking for Markdown first: that request alone, as an embedder
    // adds headers to one navigation (Browser.NavigateNavigableOptions
    // .request_headers).
    const formats = options.dumpFormats();
    const negotiate = options.html_markdown_negotiate and std.mem.indexOfScalar(DumpFormat, formats, .markdown) != null;
    const negotiate_headers = [_]Browser.RequestHeader{.{ .name = "Accept", .value = negotiate_accept }};
    const request_headers: []const Browser.RequestHeader = if (negotiate) &negotiate_headers else &.{};
    for (pages, 0..) |*page, i| {
        page.navigates = !std.mem.eql(u8, page.requested, "about:blank");
        if (i == 0) {
            page.tab = first_tab;
            if (!page.navigates) continue;
            if (browser.traversableState(first_tab)) |state| page.generation = state.document_generation;
            if (negotiate) {
                _ = browser.navigateNavigable(first_tab, page.requested, .{ .request_headers = request_headers }) catch |err| {
                    page.failure = if (err == error.InvalidUrl) "net::ERR_INVALID_URL" else @errorName(err);
                };
            } else {
                browser.navigateTraversable(first_tab, page.requested) catch |err| {
                    page.failure = if (err == error.InvalidUrl) "net::ERR_INVALID_URL" else @errorName(err);
                };
            }
            continue;
        }
        const tab = browser.createTab(.{ .url = page.requested, .request_headers = request_headers }) catch |err| {
            page.failure = if (err == error.InvalidUrl) "net::ERR_INVALID_URL" else @errorName(err);
            continue;
        };
        page.tab = tab;
        if (browser.traversableState(tab)) |state| page.generation = state.document_generation;
    }

    // The wait (#465 "When the dump happens").
    const outcome = browser.spinEventLoopUntil(.{ .context = &run, .met = DumpRun.met }, options.timeout_ms) catch |err| {
        try err_out.print("{s}: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    for (pages) |*page| if (page.selector_invalid) {
        try err_out.print("{s}: --wait-selector={s}: not a valid CSS selector\n", .{ program, options.wait_selector orelse "" });
        try err_out.flush();
        return 1;
    };
    if (outcome == .timed_out) for (pages) |*page| {
        if (run.ready(page)) continue;
        page.timed_out = true;
        // #465: give up waiting and dump what is there.
        try err_out.print("{s}: {s}: not ready after {d} ms; dumping what is there\n", .{ program, page.requested, options.timeout_ms });
    };
    const crashed = browser.crashed() != null;
    // A text/markdown answer that committed a text document: its text, the
    // body as served.
    for (pages) |*page| if (page.markdown_document and page.served_markdown == null and page.failed() == null) if (page.tab) |tab| {
        page.served_markdown = browser_mod.page_dump.plainText(browser, tab, allocator) catch null;
    };
    // A text/markdown answer to a page's own navigation: what was asked for.
    for (pages) |*page| if (page.served_markdown != null) {
        page.markdown_source = .negotiated;
    };
    if (options.html_markdown_alternate and !crashed and std.mem.indexOfScalar(DumpFormat, formats, .markdown) != null) {
        try loadMarkdownAlternates(allocator, browser, program, &options, pages, err_out);
    }

    var code: u8 = 0;
    for (pages) |*page| {
        if (crashed and page.failure == null) page.failure = "crashed";
        if (page.failed()) |name| {
            code = 1;
            if (options.json) {
                try writeJsonFailure(out, page, name);
            } else {
                try err_out.print("{s}: {s}: {s}\n", .{ program, page.requested, name });
            }
            continue;
        }
        const tab = page.tab.?;
        const status = if (page.handed_off) page.ready_status else browser.traversableStatus(tab);
        if (options.fail_on_http_error and status >= 400) {
            code = 1;
            try err_out.print("{s}: {s}: HTTP status {d}\n", .{ program, page.requested, status });
        }
        if (options.json) {
            if (!try writeJsonPage(allocator, browser, out, err_out, program, &options, page, status)) code = 1;
            continue;
        }
        for (formats) |format| {
            if (try noDocumentFor(err_out, program, page, format)) continue;
            var dump = pageDump(allocator, browser, &options, page, format) catch |err| {
                try writeDumpError(err_out, program, &options, page.requested, format, err);
                code = 1;
                break;
            };
            defer dump.deinit(allocator);
            if (urls.len > 1) {
                try out.print("<!-- crane html-dump: {t} {s} -->\n", .{ format, page.requested });
            } else if (formats.len > 1) {
                try out.print("<!-- crane html-dump: {t} -->\n", .{format});
            }
            try out.writeAll(dump.text);
            if (dump.fell_back_to_raw) try err_out.print("{s}: --html-markdown-mode=fit would remove most of the page's text; it is printed raw\n", .{program});
        }
    }
    try out.flush();
    try err_out.flush();
    return code;
}

/// Whether `mime_type` (a Content-Type value) is text/markdown: its
/// essence, ASCII case-insensitive.
fn isMarkdownType(mime_type: []const u8) bool {
    const essence = std.mem.trim(u8, mime_type[0 .. std.mem.indexOfScalar(u8, mime_type, ';') orelse mime_type.len], " \t");
    return std.ascii.eqlIgnoreCase(essence, "text/markdown");
}

/// `--html-markdown-alternate` (#465): each loaded page that links a
/// Markdown version of itself has it loaded in a tab the host opens, as a
/// crawler follows a link - all at once, at most `--timeout` - and printed
/// in place of the page's conversion when it comes back as text/markdown or
/// text/plain: its text document's text (text/markdown is one since GitHub
/// #527), or an attachment's body as served through HTML's hand-off to
/// external software. Anything else - or no such link -
/// leaves the page converted; stderr says so for a link that failed.
fn loadMarkdownAlternates(allocator: std.mem.Allocator, browser: *Browser, program: []const u8, options: *const Options, pages: []DumpPage, err_out: *std.Io.Writer) !void {
    const alternates = try allocator.alloc(DumpPage, pages.len);
    defer allocator.free(alternates);
    const urls = try allocator.alloc(?[]u8, pages.len);
    defer {
        for (urls) |url| if (url) |u| allocator.free(u);
        allocator.free(urls);
    }
    for (alternates, urls) |*alternate, *url| {
        alternate.* = .{ .requested = "", .failure = "none" };
        url.* = null;
    }
    defer for (alternates) |*alternate| alternate.deinit(allocator);
    var run: DumpRun = .{ .allocator = allocator, .browser = browser, .options = options, .pages = alternates };
    try browser.addListener(run.listener());
    defer browser.removeListener(run.listener());
    var any = false;
    for (pages, alternates, urls) |*page, *alternate, *url| {
        if (page.failed() != null or page.served_markdown != null) continue;
        const tab = page.tab orelse continue;
        url.* = browser_mod.page_dump.markdownAlternate(browser, tab, allocator) catch null;
        const link = url.* orelse continue;
        alternate.* = .{ .requested = link };
        alternate.tab = browser.createTab(.{ .url = link }) catch {
            alternate.failure = "net::ERR_INVALID_URL";
            continue;
        };
        if (browser.traversableState(alternate.tab.?)) |state| alternate.generation = state.document_generation;
        any = true;
    }
    if (!any) return;
    // The alternates wait for their load only: --wait-until and
    // --wait-selector are about the pages.
    var alternate_options = options.*;
    alternate_options.wait_until = .load;
    alternate_options.wait_selector = null;
    run.options = &alternate_options;
    _ = try browser.spinEventLoopUntil(.{ .context = &run, .met = DumpRun.met }, options.timeout_ms);
    for (pages, alternates) |*page, *alternate| {
        if (alternate.requested.len == 0) continue;
        defer if (alternate.tab) |tab| browser.closeTab(tab, .{}) catch {};
        const text: ?[]u8 = if (alternate.served_markdown) |served| text: {
            alternate.served_markdown = null;
            break :text served;
        } else if (alternate.failed() == null and alternate.tab != null)
            browser_mod.page_dump.plainText(browser, alternate.tab.?, allocator) catch null
        else
            null;
        if (text) |markdown| {
            page.markdown = markdown;
            page.markdown_source = .alternate;
        } else {
            try err_out.print("{s}: {s}: --html-markdown-alternate: {s} did not load as text/markdown or text/plain; the page is converted\n", .{ program, page.requested, alternate.requested });
        }
    }
}

/// The HTML engine's request for `format`, from the command line.
fn dumpRequest(options: *const Options, format: DumpFormat) browser_mod.page_dump.Request {
    return .{
        .format = format,
        .selector = options.html_dump_selector,
        .max_bytes = options.html_dump_max_bytes,
        .markdown = options.html_markdown,
        .with_frames = options.html_with_frames,
    };
}

/// A page whose text/markdown answer HTML handed to external software (an
/// attachment) has no HTML document for `format` (html, links): stderr says
/// so, and true. A text/markdown answer that committed a text document has
/// one, and is dumped as any document.
fn noDocumentFor(err_out: *std.Io.Writer, program: []const u8, page: *const DumpPage, format: DumpFormat) !bool {
    if (!page.handed_off or format == .markdown) return false;
    try err_out.print("{s}: {s}: the server answered text/markdown: no HTML document for --html-dump={t}\n", .{ program, page.requested, format });
    return true;
}

/// `page`'s dump in `format`: the HTML engine's, or for markdown the
/// Markdown served in its place (`--html-markdown-alternate`, a negotiated
/// answer), its byte cap applied as the engine applies it. OWNED by
/// `allocator`.
fn pageDump(allocator: std.mem.Allocator, browser: *Browser, options: *const Options, page: *const DumpPage, format: DumpFormat) !browser_mod.page_dump.Dump {
    if (format == .markdown) if (page.markdown orelse page.served_markdown) |served| {
        var dump: browser_mod.page_dump.Dump = .{ .text = try allocator.dupe(u8, served) };
        errdefer dump.deinit(allocator);
        if (options.html_dump_max_bytes) |max| if (try browser_mod.page_dump.truncate(allocator, dump.text, max, true)) |cut| {
            allocator.free(dump.text);
            dump.text = cut;
            dump.truncated = true;
        };
        return dump;
    };
    return browser_mod.page_dump.dumpTraversable(browser, page.tab.?, allocator, dumpRequest(options, format));
}

/// The name `--json` gives a dump's own error (html.document_dump.Error).
fn dumpErrorName(err: anyerror) []const u8 {
    return switch (err) {
        error.NoMatch => "html-dump-selector: no element matches",
        error.InvalidSelector => "html-dump-selector: not a valid CSS selector",
        error.NoDocument => "no document",
        else => @errorName(err),
    };
}

fn writeDumpError(err_out: *std.Io.Writer, program: []const u8, options: *const Options, url: []const u8, format: DumpFormat, err: anyerror) !void {
    switch (err) {
        error.NoMatch => try err_out.print("{s}: --html-dump-selector={s}: no element matches\n", .{ program, options.html_dump_selector orelse "" }),
        error.InvalidSelector => try err_out.print("{s}: --html-dump-selector={s}: not a valid CSS selector\n", .{ program, options.html_dump_selector orelse "" }),
        error.NoDocument => try err_out.print("{s}: {s}: the page has no document\n", .{ program, url }),
        else => try err_out.print("{s}: --html-dump={t}: {t}\n", .{ program, format, err }),
    }
}

/// A failed page's `--json` object: its names, no dump.
fn writeJsonFailure(out: *std.Io.Writer, page: *const DumpPage, name: []const u8) !void {
    var s: std.json.Stringify = .{ .writer = out };
    try s.beginObject();
    try s.objectField("url");
    try s.write(page.requested);
    try s.objectField("requested_url");
    try s.write(page.requested);
    try s.objectField("status");
    try s.write(@as(u16, 0));
    try s.objectField("error");
    try s.write(name);
    try s.objectField("timed_out");
    try s.write(page.timed_out);
    try s.endObject();
    try out.writeByte('\n');
}

/// A loaded page's `--json` object (runDump's doc comment says what it
/// holds). False when one of its dumps failed: its error names it, and what
/// was dumped before stays.
fn writeJsonPage(allocator: std.mem.Allocator, browser: *Browser, out: *std.Io.Writer, err_out: *std.Io.Writer, program: []const u8, options: *const Options, page: *const DumpPage, status: u16) !bool {
    const tab = page.tab.?;
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const handed_off = page.handed_off;
    const final_url = if (handed_off)
        page.ready_url orelse page.requested
    else
        browser.traversableUrl(arena, tab) catch try arena.dupe(u8, page.requested);

    // Every format first, so that a failing one is the object's error.
    const formats = options.dumpFormats();
    var texts: [max_dump_formats]?[]const u8 = @splat(null);
    var truncated = false;
    var fell_back = false;
    var dump_error: ?[]const u8 = null;
    for (formats, 0..) |format, i| {
        if (try noDocumentFor(err_out, program, page, format)) continue;
        const dump = pageDump(arena, browser, options, page, format) catch |err| {
            dump_error = dumpErrorName(err);
            break;
        };
        texts[i] = dump.text;
        truncated = truncated or dump.truncated;
        fell_back = fell_back or dump.fell_back_to_raw;
    }
    if (fell_back) try err_out.print("{s}: {s}: --html-markdown-mode=fit would remove most of the page's text; it is printed raw\n", .{ program, page.requested });
    // The page's crawl signals, whatever the formats.
    const record_text = if (handed_off) null else browser_mod.page_dump.pageRecord(browser, tab, arena) catch null;
    const record: ?std.json.Value = if (record_text) |text| (std.json.parseFromSliceLeaky(std.json.Value, arena, text, .{}) catch null) else null;

    var s: std.json.Stringify = .{ .writer = out };
    try s.beginObject();
    try s.objectField("url");
    try s.write(final_url);
    try s.objectField("requested_url");
    try s.write(page.requested);
    try s.objectField("status");
    try s.write(status);
    try s.objectField("error");
    try s.write(dump_error);
    try s.objectField("timed_out");
    try s.write(page.timed_out);
    if (record) |value| if (value == .object) {
        var it = value.object.iterator();
        while (it.next()) |entry| {
            const name = entry.key_ptr.*;
            if (std.mem.eql(u8, name, "kind") or std.mem.eql(u8, name, "url") or std.mem.eql(u8, name, "status")) continue;
            try s.objectField(name);
            try s.write(entry.value_ptr.*);
        }
    };
    for (formats, 0..) |format, i| {
        const text = texts[i] orelse continue;
        switch (format) {
            .html, .markdown => {
                try s.objectField(@tagName(format));
                try s.write(text);
            },
            .links => {
                // The link records, as an array, without their kind; the
                // page record's fields are the object's own (above).
                try s.objectField("links");
                try s.beginArray();
                var lines = std.mem.splitScalar(u8, text, '\n');
                while (lines.next()) |line| {
                    if (line.len == 0) continue;
                    var parsed = std.json.parseFromSliceLeaky(std.json.Value, arena, line, .{}) catch continue;
                    if (parsed != .object) continue;
                    const kind = parsed.object.get("kind") orelse continue;
                    if (kind != .string or !std.mem.eql(u8, kind.string, "link")) continue;
                    _ = parsed.object.orderedRemove("kind");
                    try s.write(parsed);
                }
                try s.endArray();
            },
        }
    }
    if (std.mem.indexOfScalar(DumpFormat, formats, .markdown) != null) {
        try s.objectField("markdown_source");
        try s.write(@tagName(page.markdown_source));
    }
    if (formats.len > 0) {
        try s.objectField("truncated");
        try s.write(truncated);
    }
    if (fell_back) {
        try s.objectField("fit_fell_back_to_raw");
        try s.write(true);
    }
    try s.endObject();
    try out.writeByte('\n');
    return dump_error == null;
}

/// `--mcp`: Crane's own MCP server on stdin/stdout - what an agent's MCP
/// configuration starts instead of `npx chrome-devtools-mcp`
/// (tmp/plans/mcp1-design.md 2.2). The Browser runs on a thread of its own
/// with its first window; the devtools server runs beside it, the MCP server
/// being its in-process client (and, with --remote-debugging-port, CDP's
/// listener too); stdout carries MCP messages only - `program` prefixes what
/// goes to `err_out`. Input's end, an error or Browser.close ends it.
pub fn serveMcpStdio(allocator: std.mem.Allocator, program: []const u8, options: Options, err_out: *std.Io.Writer) !u8 {
    if (comptime !devtools.enabled) {
        try err_out.print("{s}: --mcp: {s}\n", .{ program, devtools.unavailable_message });
        try err_out.flush();
        return 2;
    }
    var proxy_rules = try chromeProxyRules(allocator, options);
    defer if (proxy_rules) |*rules| rules.deinit();
    // Let go after the server and the Browser below have stopped.
    const default_profile = try defaultProfile(allocator, options);
    defer if (default_profile) |p| p.release();
    const config = browserConfigWith(options, if (proxy_rules) |*rules| rules else null, default_profile);
    const host = browser_mod.BrowserHost.start(allocator, config) catch |err| {
        try err_out.print("{s}: the browser could not start: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    defer host.stop();
    crash_handler.setEntry(.mcp);
    countTabsOf(host);
    openFirstWindow(host, options) catch {
        try err_out.print("{s}: the first page could not open\n", .{program});
        try err_out.flush();
        return 1;
    };
    // stdin and stdout as the remote end reads --remote-debugging-pipe: a
    // reader thread waiting on stdin and a wake, so a shutdown ends a read
    // blocked on a client that keeps stdin open (devtools.mcp.server.Stdio;
    // its buffers are the allocator's). Its deinit, last of the defers,
    // joins the reader on every way out.
    const pipe = @import("platform").devtoolsOpenInheritedPipe(0, 1) catch |err| {
        try err_out.print("{s}: --mcp: stdin and stdout: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    const stdio = devtools.mcp.server.Stdio.start(allocator, pipe) catch |err| {
        try err_out.print("{s}: --mcp: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    defer stdio.deinit();
    var origins_buffer: [32][]const u8 = undefined;
    const server = devtools.Server.start(allocator, .{
        .port = options.remote_debugging_port,
        .allowed_origins = allowedOrigins(options, &origins_buffer),
        .user_data_dir = options.user_data_dir,
        .user_agent = options.user_agent orelse "",
        .default_host = host,
        .context_config = config,
        .default_profile = default_profile,
        .renderer_limit = options.renderer_process_limit,
        .on_close = stdio.closeCallback(),
    }) catch |err| {
        try err_out.print("{s}: the MCP server could not start: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    defer server.stop();
    devtools.mcp.server.serveStdio(allocator, server, stdio, options.mcpOptions()) catch |err| {
        try err_out.print("{s}: --mcp: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    return 0;
}
