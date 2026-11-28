//! The command line of Crane's two front ends - the shipped CLI
//! (tools/crane.zig) and the browser console (tools/repl.zig) - and what
//! both do with it before their own work: ONE parser, one first window, one
//! Browser configuration, one stdio MCP server. Both are the headless
//! browser (AGENTS.md "No invented paths": the repl IS the browser, and so is
//! the CLI), so a switch means the same in either, read by the same code;
//! until lane rel2 each kept its own copy of all of it and they had drifted
//! (the CLI took `--proxy <url>`, the console only `--proxy=<url>`; the CLI's
//! first window navigated to an explicit about:blank, the console's did not).
//!
//! What a front end adds is its own (`Mode`): the CLI's default listeners
//! (CDP on 9222, MCP on 9223), --version and --smoke-crash; the console's
//! --timeout, --wait-for-navigation, --profile and --memory-map. Every other
//! switch is Chrome's (--remote-debugging-*, --user-data-dir, --proxy-server,
//! --headless, --no-startup-window, ...), chrome-devtools-mcp's (--slim,
//! --categoryNetworkMocks, --memoryDebugging, --workspace, ...: camelCase and
//! kebab-case, as its yargs parser takes them) or Crane's (--mcp, --mcp-port,
//! --user-agent, --ca-bundle, --check-leaks, ...), and both front ends take
//! all of them.

const std = @import("std");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserConfig = browser_mod.BrowserConfig;
const devtools = @import("devtools");

/// Which front end is parsing: its defaults and its own switches.
pub const Mode = enum { crane, repl };

pub const default_cdp_port: u16 = 9222;
pub const default_mcp_port: u16 = 9223;
/// How long the console waits for a load or an evaluation (`--timeout`).
pub const default_timeout_ms: u64 = 30_000;
/// How many --workspace directories are taken.
pub const max_filesystem_roots = 16;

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
    /// chrome-devtools-mcp's `--filesystemRoot` / `--workspace` (repeatable;
    /// also `--filesystem-root`): the directories MCP tools may read and
    /// write. None: the OS temp directory (devtools.mcp.paths).
    filesystem_roots: [max_filesystem_roots][]const u8 = undefined,
    filesystem_root_count: usize = 0,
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

    // The CLI's own (Mode.crane).
    /// `--version`, `-v`.
    version: bool = false,
    /// `--smoke-crash`: an intentional panic, to see the crash banner.
    smoke_crash: bool = false,

    // The console's own (Mode.repl).
    /// `--timeout=<ms>`: how long a load or an evaluation is waited for.
    timeout_ms: u64 = default_timeout_ms,
    /// `--wait-for-navigation`: on a terminal too, an input that leaves the
    /// tab navigating holds the next prompt until it settles.
    wait_for_navigation: bool = false,
    /// `--profile=<dir>`, which the console refuses.
    profile: ?[]const u8 = null,
    /// `--memory-map`: the per-interface byte table and the 4-partition heap
    /// summary, printed before exiting.
    memory_map: bool = false,

    pub const Viewport = struct { width: i32, height: i32 };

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
};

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
};

pub const OptionsError = error{
    UnknownOption,
    MissingValue,
    InvalidTimeout,
    TooManyArguments,
    InvalidPort,
    InvalidViewport,
    RefusedOption,
    /// `--maxNavigationSaved` outside 1..25; `bad` is its value.
    InvalidMaxNavigationSaved,
};

/// What a front end prints for a command line `parse` refused, then the
/// front end's `usage` (none for a refused flag).
pub fn writeOptionsError(w: *std.Io.Writer, program: []const u8, err: OptionsError, bad: []const u8, usage: []const u8) std.Io.Writer.Error!void {
    switch (err) {
        error.RefusedOption => return w.print("{s}: {s}: not supported (Crane's MCP server runs in-process; it does not launch or attach to an external browser)\n", .{ program, bad }),
        error.InvalidMaxNavigationSaved => return w.print("{s}: Invalid maxNavigationSaved {s}. Expected an integer between 1 and 25.\n", .{ program, bad }),
        else => {},
    }
    try w.print("{s}: {s}: {s}\n{s}", .{ program, bad, switch (err) {
        error.UnknownOption => "unknown option",
        error.MissingValue => "needs a value",
        error.TooManyArguments => "only one URL is opened",
        error.InvalidPort => "not a port number (expected 0-65535 or off/none)",
        error.InvalidViewport => "expected <width>x<height> with positive integers",
        error.InvalidTimeout => "not a number of milliseconds",
        error.RefusedOption, error.InvalidMaxNavigationSaved => unreachable,
    }, usage });
}

/// The MCP root flags' names (chrome-devtools-mcp's yargs option
/// `filesystemRoot`, alias `workspace`, and the kebab-case spelling).
const filesystem_root_flags = [_][]const u8{ "--filesystem-root", "--filesystemRoot", "--workspace" };

/// chrome-devtools-mcp's external-browser flags, which mean nothing to a
/// server in the browser's own process: refused by name
/// (tmp/plans/mcp1-design.md 2.2).
const refused_flags = [_][]const u8{
    "--executablePath",
    "--executable-path",
    "--browserUrl",
    "--browser-url",
    "--wsEndpoint",
    "--ws-endpoint",
    "--autoConnect",
    "--auto-connect",
    "--channel",
};

fn isRefusedFlag(arg: []const u8) bool {
    for (refused_flags) |flag| {
        if (std.mem.eql(u8, arg, flag) or valueOf(arg, flag) != null) return true;
    }
    return false;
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
/// switch is given. Then a switch Crane does not know is accepted and
/// ignored, as Chrome ignores one it does not know (base::CommandLine keeps
/// every switch; nothing reads it); an MCP command line is a person's or an
/// agent's configuration, where an unknown switch is a mistake to report.
fn isChromeLaunch(args: []const []const u8) bool {
    var cdp = false;
    var mcp = false;
    for (args) |arg| {
        if (std.mem.eql(u8, arg, "--remote-debugging-pipe")) cdp = true;
        if (valueOf(arg, "--remote-debugging-port")) |v| {
            if (!std.ascii.eqlIgnoreCase(v, "off") and !std.ascii.eqlIgnoreCase(v, "none")) cdp = true;
        }
        if (std.mem.eql(u8, arg, "--mcp") or std.mem.eql(u8, arg, "--mcp-port") or valueOf(arg, "--mcp-port") != null) mcp = true;
    }
    return cdp and !mcp;
}

/// The options `args` (without the program name) ask `mode`'s front end
/// for. Every slice is borrowed from `args`; `bad` is set to the argument a
/// failure is about.
pub fn parse(mode: Mode, args: []const []const u8, bad: *[]const u8) OptionsError!Options {
    var options: Options = .{};
    if (mode == .crane) {
        options.remote_debugging_port = default_cdp_port;
        options.mcp_port = default_mcp_port;
    }
    const chrome_mode = isChromeLaunch(args);
    var index: usize = 0;
    while (index < args.len) : (index += 1) {
        const arg = args[index];
        bad.* = arg;
        if (isRefusedFlag(arg)) return error.RefusedOption;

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
        if (try takeFlagValue(args, &index, "--proxy-server")) |value| {
            options.proxy_server = value;
            continue;
        }
        if (try takeFlagValue(args, &index, "--proxy-bypass-list")) |value| {
            options.proxy_bypass_list = value;
            continue;
        }
        if (mode == .repl) {
            if (valueOf(arg, "--timeout")) |value| {
                options.timeout_ms = std.fmt.parseUnsigned(u64, value, 10) catch return error.InvalidTimeout;
                continue;
            }
            if (valueOf(arg, "--profile")) |value| {
                if (value.len == 0) return error.MissingValue;
                options.profile = value;
                continue;
            }
            if (std.mem.eql(u8, arg, "--wait-for-navigation")) {
                options.wait_for_navigation = true;
                continue;
            }
            if (std.mem.eql(u8, arg, "--memory-map")) {
                options.memory_map = true;
                continue;
            }
        }
        if (mode == .crane) {
            if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-v") or std.mem.eql(u8, arg, "-V")) {
                options.version = true;
                continue;
            }
            if (std.mem.eql(u8, arg, "--smoke-crash")) {
                options.smoke_crash = true;
                continue;
            }
        }

        if (std.mem.eql(u8, arg, "--mcp")) {
            options.mcp = true;
        } else if (std.mem.eql(u8, arg, "--remote-debugging-pipe")) {
            options.remote_debugging_pipe = true;
        } else if (std.mem.eql(u8, arg, "--mcp-tls")) {
            options.mcp_tls = true;
        } else if (std.mem.eql(u8, arg, "--isolated")) {
            options.isolated = true;
        } else if (std.mem.eql(u8, arg, "--allow-unrestricted-paths") or std.mem.eql(u8, arg, "--allowUnrestrictedPaths")) {
            options.allow_unrestricted_paths = true;
        } else if (std.mem.eql(u8, arg, "--memory-debugging") or std.mem.eql(u8, arg, "--memoryDebugging")) {
            options.memory_debugging = true;
        } else if (std.mem.eql(u8, arg, "--category-network-mocks") or std.mem.eql(u8, arg, "--categoryNetworkMocks")) {
            options.category_network_mocks = true;
        } else if (std.mem.eql(u8, arg, "--slim")) {
            options.slim = true;
        } else if (std.mem.eql(u8, arg, "--accept-insecure-certs") or std.mem.eql(u8, arg, "--acceptInsecureCerts")) {
            options.accept_insecure_certs = true;
        } else if (valueOf(arg, "--acceptInsecureCerts")) |value| {
            options.accept_insecure_certs = !std.mem.eql(u8, value, "false") and !std.mem.eql(u8, value, "0");
        } else if (std.mem.eql(u8, arg, "--headless") or valueOf(arg, "--headless") != null) {
            options.headless = true;
        } else if (std.mem.eql(u8, arg, "--no-startup-window")) {
            options.no_startup_window = true;
        } else if (std.mem.eql(u8, arg, "--check-leaks")) {
            options.check_leaks = true;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            options.help = true;
        } else if (std.mem.startsWith(u8, arg, "-")) {
            if (chrome_mode) continue;
            return error.UnknownOption;
        } else {
            if (options.url_provided) return error.TooManyArguments;
            options.url_provided = true;
            options.url = arg;
        }
    }
    // Stdio MCP and the CDP pipe have no TCP listener of their own: the CLI's
    // default ports apply only when neither is asked for, unless a port is.
    if (options.mcp or options.remote_debugging_pipe) {
        if (!options.remote_debugging_port_explicit) options.remote_debugging_port = null;
        if (!options.mcp_port_explicit) options.mcp_port = null;
    }
    return options;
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
/// D6, the user 2026-11-21) unless --isolated forces an in-memory one. Its
/// general memory is the Browser's heap (`.crane`, allocator hardening batch
/// B), never the embedder option `.host`: the front ends are the browser.
pub fn browserConfig(options: Options, rules: ?*ProxyRules) BrowserConfig {
    var config: BrowserConfig = .{
        .ca_bundle_path = options.ca_bundle,
        .user_agent = options.user_agent,
        .proxy = if (rules) |r| .{ .rules = r } else options.proxy,
        .accept_insecure_certs = options.accept_insecure_certs,
    };
    if (comptime @hasField(BrowserConfig, "profile_dir")) config.profile_dir = if (options.isolated) null else options.user_data_dir;
    std.debug.assert(config.general_memory == .crane);
    return config;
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
    const config = browserConfig(options, if (proxy_rules) |*rules| rules else null);
    const host = browser_mod.BrowserHost.start(allocator, config) catch |err| {
        try err_out.print("{s}: the browser could not start: {t}\n", .{ program, err });
        try err_out.flush();
        return 1;
    };
    defer host.stop();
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
