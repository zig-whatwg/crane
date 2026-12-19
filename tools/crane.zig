//! Crane headless browser CLI (`crane`).
//!
//! Default behavior (`crane` or `crane [url]`):
//! - Runs as a headless browser daemon with a single shared `BrowserHost`.
//! - Starts BOTH Chrome DevTools Protocol (`127.0.0.1:9222`, overridable via
//!   `--remote-debugging-port=<n|0|off>`) AND Streamable HTTP MCP
//!   (`127.0.0.1:9223`, overridable via `--mcp-port=<n|0|off>`) sharing the
//!   same `Browser` and `devtools.Server`.
//! - Prints a structured startup banner (version, commit SHA, CDP WebSocket
//!   URL, MCP endpoint URL, 256-bit Bearer token, and TLS SHA-256 fingerprint
//!   when TLS is enabled).
//! - Opens `[url]` (default `about:blank`) and streams live structured logs of
//!   navigations, `console.*` messages, uncaught JS exceptions, unhandled
//!   promise rejections, and tab lifecycle events until `Ctrl-C` (`SIGINT` /
//!   `SIGTERM`) or `Browser.close` shuts everything down cleanly with 0 leaks.
//!
//! Alternate transport modes:
//! - `--mcp`: Chrome DevTools MCP over stdin/stdout (no banner/logs on stdout).
//! - `--remote-debugging-pipe`: CDP over inherited descriptors 3 (in) and 4 (out).

const std = @import("std");
const engine = @import("engine");
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const developer_console = Browser.developer_console;
const host_events = browser_mod.host_events;
const devtools = @import("devtools");
const platform = @import("platform");
const crash_handler = @import("crash_handler");
const crane_options = @import("crane_options");
const crane_channel = @import("crane_channel");
/// crane's command line (pub: tests/cli reads it, and its first window).
pub const browser_cli = @import("browser_cli");

/// No debug log spam in user-facing output; no 256 KiB thread-local signal
/// stack (main attaches the platform alternate signal stack instead so every
/// thread stays within the thread-local size budget).
pub const std_options: std.Options = .{
    .log_level = .warn,
    .signal_stack_size = null,
};

const cli_log = std.log.scoped(.crane);

/// The release channel this binary was built for (-Dchannel; a nightly is
/// `crane-nightly`, installed beside a release: tools/crane_channel.zig).
pub const channel: crane_channel.Channel = crane_channel.Channel.fromName(crane_options.channel) orelse
    @compileError("crane_options.channel names no channel: " ++ crane_options.channel);

pub const build_info: crash_handler.BuildInfo = .{
    .name = channel.binaryName(),
    .version = crane_options.version,
    .git_sha = crane_options.git_sha,
};

pub const panic = crash_handler.PanicHandler(build_info);

pub const debug = struct {
    pub const handleSegfault = crash_handler.handleSegfault;
};

// ============================================================================
// Command-line options
// ============================================================================

/// The command line (tools/browser_cli.zig): crane's default listeners
/// (CDP 9222, MCP 9223 - none for a Chrome launcher's command line) and
/// every switch.
pub const Options = browser_cli.Options;
pub const OptionsError = browser_cli.OptionsError;
pub const default_cdp_port = browser_cli.default_cdp_port;
pub const default_mcp_port = browser_cli.default_mcp_port;
pub const max_filesystem_roots = browser_cli.max_filesystem_roots;

/// Parse CLI arguments (excluding argv[0]). All slices borrow from `args`.
pub fn parseOptions(args: []const []const u8, bad: *[]const u8) OptionsError!Options {
    return browser_cli.parse(args, bad);
}

pub const usage =
    \\usage: crane [url] [options]
    \\       crane --html-dump=<formats> [url...] [options]
    \\
    \\Run Crane as a headless browser daemon with CDP and Streamable HTTP MCP
    \\enabled on a shared Browser instance. Streams live navigation, console, and
    \\error logs until Ctrl-C (SIGINT/SIGTERM) shuts down cleanly.
    \\
    \\Default servers:
    \\  --remote-debugging-port=<n|off>  CDP WebSocket/HTTP port (default: 9222;
    \\                                   0 = ephemeral port; off/none = disabled)
    \\  --mcp-port=<n|off>               Streamable HTTP MCP port (default: 9223;
    \\                                   0 = ephemeral port; off/none = disabled;
    \\                                   none for a Chrome launcher's command
    \\                                   line: remote debugging, no --mcp switch)
    \\  --mcp-host=<addr>                Bind host for HTTP MCP (default: 127.0.0.1;
    \\                                   non-loopback requires TLS)
    \\  --mcp-tls                        Require TLS on loopback too (ephemeral cert)
    \\  --mcp-cert=<pem>                 Host TLS certificate PEM for HTTP MCP
    \\  --mcp-key=<pem>                  Host TLS private key PEM for HTTP MCP
    \\  --mcp-token-file=<path>          Keep the HTTP MCP bearer token in this file
    \\                                   across restarts (made, owner-only, when
    \\                                   missing); or set CRANE_MCP_TOKEN
    \\  --remote-allow-origins=<list>    Comma-separated allowed origins, or *
    \\
    \\Alternate transport modes:
    \\  --mcp                            Serve MCP over stdin/stdout (no stdout logs)
    \\  --remote-debugging-pipe          Serve CDP over inherited FDs 3 (in) / 4 (out)
    \\
    \\MCP tool & filesystem options:
    \\  --workspace=<dir>                Allowed directory for MCP file tools
    \\                                   (repeatable; also --filesystem-root,
    \\                                   --filesystemRoot)
    \\  --allow-unrestricted-paths       Disable MCP path checks when no roots set
    \\  --memory-debugging               Enable MCP heap snapshot analysis tools
    \\  --category-network-mocks         Enable MCP network mocking tools
    \\  --slim                           Expose only the slim MCP tool set
    \\  --categoryExperimentalThirdParty Enable the page's third-party developer tools
    \\  --experimentalVision             Enable coordinate tools (click_at)
    \\  --no-category-<name>             Disable a tool category: input, navigation,
    \\                                   emulation, performance, network, debugging,
    \\                                   memory, content (Crane's get_page_markdown)
    \\  --no-javascript-evaluation       Disable evaluate_script, set_logpoints,
    \\                                   initScript and javascript:/data: navigations
    \\  --no-file-navigations            Refuse file: URL navigations
    \\  --no-page-id-routing             Page tools act on the selected page (no pageId)
    \\  --no-source-maps                 Do not apply source maps to stack traces
    \\  --maxNavigationSaved=<1-25>      Navigations whose requests and console
    \\                                   messages a page keeps (default: 3)
    \\  --redactNetworkHeaders           Redact sensitive network header values
    \\  --blockedUrlPattern <p>...       Block the URLs these URL patterns match
    \\  --allowedUrlPattern <p>...       Allow only the URLs these patterns match
    \\                                   (repeatable; one list or the other);
    \\                                   pages' and their workers' requests alike
    \\  (chrome-devtools-mcp's names, camelCase or kebab-case; a boolean also as
    \\  --<name>=true|false and --no-<name>)
    \\
    \\Dump the page and exit (the HTML engine's dumps; no listeners; several URLs each in
    \\a tab of their own):
    \\  --html-dump=<formats>            html, markdown and/or links (JSON lines: every
    \\                                   link and the page's crawl signals), comma-
    \\                                   separated, in order, from one page load
    \\  --dump-dom                       Chrome's spelling of --html-dump=html
    \\  --html-dump-selector=<css>       Only the first element the selector matches
    \\  --html-dump-max-bytes=<n>        Cut each dump at about n bytes, then [truncated]
    \\  --html-markdown-mode=raw|fit     fit also drops page chrome (nav, footers, asides)
    \\  --html-markdown-links=inline|references|none
    \\  --html-markdown-images=keep|alt|none
    \\  --html-markdown-front-matter     A YAML header: title, url, canonical, lang,
    \\                                   description
    \\  --html-with-frames               Frames' documents too: inline in the Markdown
    \\                                   (under a heading naming their URL), their links
    \\  --html-markdown-alternate        Print the page's own Markdown version (<link
    \\                                   rel=alternate type=text/markdown>) as served,
    \\                                   when it loads as text/markdown or text/plain
    \\  --html-markdown-negotiate        Ask each page's navigation for Markdown first
    \\                                   (Accept: text/markdown, ...); print a
    \\                                   text/markdown answer as served
    \\  --wait-until=load|domcontentloaded|networkidle
    \\                                   What each page waits for before its dump
    \\                                   (default load; networkidle: none of its
    \\                                   fetches in flight for 500 ms)
    \\  --wait-selector=<css>            And until an element matches
    \\  --timeout=<ms>                   Give up waiting and dump what is there
    \\                                   (default 30000)
    \\  --json                           One JSON object per URL: url, status, error,
    \\                                   timed_out, the page's crawl signals, each dump
    \\  --fail-on-http-error             Exit 1 when a page's status is 400 or above
    \\                                   (it is still dumped)
    \\
    \\Browser & network options:
    \\  --user-data-dir=<dir>            Profile directory (also --userDataDir)
    \\  --isolated                       In-memory Browser without a profile dir
    \\  --renderer-process-limit=<n>     Run a context's tabs on up to n threads (default:
    \\                                   Chrome's figure for this machine, at most
    \\                                   max(4, its logical processors))
    \\  --viewport=<WxH>                 Initial viewport in CSS px (e.g. 1280x720)
    \\  --accept-insecure-certs          Skip TLS certificate verification
    \\  --ca-bundle=<pem>                Additional trusted CA bundle PEM
    \\  --user-agent=<s>                 Override User-Agent string
    \\  --proxy=system|direct|<url>      Proxy mode (default: system)
    \\  --proxy-server=<rules>           Chrome proxy rules
    \\  --proxy-bypass-list=<rules>      Chrome proxy bypass rules
    \\  --no-startup-window              Do not navigate the initial tab on startup
    \\  --disable-back-forward-cache     Keep no page in the back/forward cache (a
    \\                                   traversal back loads the page again)
    \\  --enable-test-utils              Expose the TestUtils namespace (TestUtils.gc()) to
    \\                                   pages and workers, for running tests; off by default
    \\  --headless[=new|old]             Accepted (Crane is always headless)
    \\  --check-leaks                    Use leak-checking allocator and report at exit
    \\  --version, -v                    Print version and commit SHA
    \\  --help, -h                       Show this help message
    \\
;

// ============================================================================
// Startup banner & live structured event formatting
// ============================================================================

pub const BannerInfo = struct {
    channel: crane_channel.Channel = .release,
    version: []const u8,
    git_sha: []const u8,
    cdp_url: ?[]const u8 = null,
    mcp_scheme: []const u8 = "http",
    mcp_host: []const u8 = "127.0.0.1",
    mcp_port: ?u16 = null,
    mcp_bearer_token: ?[]const u8 = null,
    /// Where the token came from: printed only when it is this start's own.
    mcp_token_source: browser_cli.McpTokenSource = .per_start,
    mcp_token_file: ?[]const u8 = null,
    mcp_cert_fingerprint: ?[]const u8 = null,
};

pub fn writeStartupBanner(writer: *std.Io.Writer, info: BannerInfo) std.Io.Writer.Error!void {
    try info.channel.writeVersionLine(writer, info.version, info.git_sha);
    if (info.cdp_url) |url| {
        try writer.print("DevTools listening on {s}\n", .{url});
    }
    if (info.mcp_port) |port| {
        try writer.print("MCP listening on {s}://{s}:{d}/mcp\n", .{ info.mcp_scheme, info.mcp_host, port });
        if (info.mcp_bearer_token) |token| {
            try browser_cli.writeMcpTokenLine(writer, token, info.mcp_token_source, info.mcp_token_file);
        }
        if (info.mcp_cert_fingerprint) |fp| {
            try writer.print("MCP TLS SHA-256 fingerprint: {s}\n", .{fp});
        }
    }
    try writer.writeAll("Press Ctrl-C to stop.\n");
}

pub fn formatConsoleMessage(
    writer: *std.Io.Writer,
    kind: developer_console.Kind,
    level: developer_console.Level,
    source_prefix: []const u8,
    text: []const u8,
    location: developer_console.Location,
) std.Io.Writer.Error!void {
    switch (kind) {
        .console => {
            try writer.print("{s}[console.{s}] {s}\n", .{ source_prefix, @tagName(level), text });
        },
        .exception => {
            try writer.print("{s}[exception] {s}\n", .{ source_prefix, text });
            if (location.url.len > 0) {
                try writer.print("    at {s}:{d}:{d}\n", .{ location.url, location.line, location.column });
            }
        },
        .rejection => {
            try writer.print("{s}[rejection] {s}\n", .{ source_prefix, text });
            if (location.url.len > 0) {
                try writer.print("    at {s}:{d}:{d}\n", .{ location.url, location.line, location.column });
            }
        },
    }
}

pub fn formatNavigationEvent(
    writer: *std.Io.Writer,
    tab_prefix: []const u8,
    milestone: *const host_events.Milestone,
    status: u16,
) std.Io.Writer.Error!void {
    switch (milestone.event) {
        .started => |s| {
            try writer.print("{s}Navigating to {s}\n", .{ tab_prefix, s.url });
        },
        .ready_to_commit => |r| {
            if (r.outcome == .network_error) {
                try writer.print("{s}Navigation failed for {s}: {s}\n", .{ tab_prefix, r.url, r.error_text });
            }
        },
        .committed => |c| {
            if (c.kind == .initialization) return;
            if (status != 0) {
                try writer.print("{s}Navigated to {s} ({d})\n", .{ tab_prefix, c.url, status });
            } else {
                try writer.print("{s}Navigated to {s}\n", .{ tab_prefix, c.url });
            }
        },
        .same_document => |sd| {
            try writer.print("{s}Navigated to {s} (same-document)\n", .{ tab_prefix, sd.url });
        },
        .aborted => |a| {
            if (a.reason != .superseded) {
                try writer.print("{s}Navigation aborted ({s})\n", .{ tab_prefix, @tagName(a.reason) });
            }
        },
        else => {},
    }
}

// ============================================================================
// Live Event Logger (thread-safe across main, browser, and worker threads)
// ============================================================================

pub const Logger = struct {
    allocator: std.mem.Allocator,
    out: *std.Io.Writer,
    mutex: std.Io.Mutex = .init,
    browser: ?*Browser = null,
    attached: bool = false,
    nav_statuses: [16]NavStatus = @splat(.{}),
    nav_status_next: usize = 0,

    const NavStatus = struct {
        navigation_id: u64 = 0,
        status: u16 = 0,
    };

    pub fn init(allocator: std.mem.Allocator, out: *std.Io.Writer) Logger {
        return .{ .allocator = allocator, .out = out };
    }

    pub fn attach(self: *Logger, host: *BrowserHost) !void {
        const AttachCtx = struct {
            logger: *Logger,
            err: ?anyerror = null,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                c.logger.browser = b;
                b.attachDeveloperConsole(.{ .context = c.logger, .report = reportConsole }) catch |e| {
                    c.err = e;
                    return;
                };
                b.addListener(.{ .context = c.logger, .on_event = onHostEvent }) catch |e| {
                    b.detachDeveloperConsole();
                    c.err = e;
                    return;
                };
                c.logger.attached = true;
            }
        };
        var ctx: AttachCtx = .{ .logger = self };
        try host.call(&ctx, AttachCtx.run);
        if (ctx.err) |e| return e;
    }

    pub fn detach(self: *Logger, host: *BrowserHost) void {
        if (!self.attached) return;
        const DetachCtx = struct {
            logger: *Logger,
            fn run(ctx: ?*anyopaque, b: *Browser) void {
                const c: *@This() = @ptrCast(@alignCast(ctx.?));
                b.removeListener(.{ .context = c.logger, .on_event = onHostEvent });
                b.detachDeveloperConsole();
                c.logger.browser = null;
                c.logger.attached = false;
            }
        };
        var ctx: DetachCtx = .{ .logger = self };
        host.call(&ctx, DetachCtx.run) catch {};
    }

    pub fn emit(self: *Logger, bytes: []const u8) void {
        if (bytes.len == 0) return;
        std.Io.Threaded.mutexLockUncancelable(&self.mutex);
        defer std.Io.Threaded.mutexUnlock(&self.mutex);
        self.out.writeAll(bytes) catch {};
        self.out.flush() catch {};
    }

    pub fn logLine(self: *Logger, comptime fmt: []const u8, args: anytype) void {
        const text = std.fmt.allocPrint(self.allocator, fmt, args) catch return;
        defer self.allocator.free(text);
        self.emit(text);
    }

    fn recordNavStatus(self: *Logger, navigation_id: u64, status: u16) void {
        if (navigation_id == 0) return;
        for (&self.nav_statuses) |*entry| {
            if (entry.navigation_id == navigation_id) {
                entry.status = status;
                return;
            }
        }
        self.nav_statuses[self.nav_status_next] = .{ .navigation_id = navigation_id, .status = status };
        self.nav_status_next = (self.nav_status_next + 1) % self.nav_statuses.len;
    }

    fn lookupNavStatus(self: *const Logger, navigation_id: u64) u16 {
        if (navigation_id == 0) return 0;
        for (self.nav_statuses) |entry| {
            if (entry.navigation_id == navigation_id) return entry.status;
        }
        return 0;
    }

    fn reportConsole(context: *anyopaque, message: *const developer_console.Message) void {
        const self: *Logger = @ptrCast(@alignCast(context));
        var prefix_buf: std.Io.Writer.Allocating = .init(self.allocator);
        defer prefix_buf.deinit();
        self.writeRealmPrefix(&prefix_buf.writer, message.realm) catch {};

        var line: std.Io.Writer.Allocating = .init(self.allocator);
        defer line.deinit();
        formatConsoleMessage(
            &line.writer,
            message.kind,
            message.level,
            prefix_buf.written(),
            message.text,
            message.location,
        ) catch return;
        self.emit(line.written());
    }

    fn writeRealmPrefix(self: *Logger, out: *std.Io.Writer, source_realm: engine.Context) !void {
        if (source_realm.isWindow()) {
            const b = self.browser orelse return;
            const source = b.realmSource(source_realm) orelse return;
            const several = b.traversableCount() > 1;
            if (!source.frame and !several) return;
            try out.writeByte('[');
            if (several) {
                const idx = b.traversableIndex(source.traversable) orelse 0;
                try out.print("tab {d}", .{idx + 1});
                if (source.frame) try out.writeByte(' ');
            }
            if (source.frame) try out.print("frame {s}", .{source_realm.documentUrl() orelse ""});
            try out.writeAll("] ");
            return;
        }
        const kind = if (source_realm.isWorker()) "worker" else "worklet";
        try out.print("[{s} {s}] ", .{ kind, source_realm.documentUrl() orelse "" });
    }

    fn onHostEvent(context: *anyopaque, event: *const host_events.Event) void {
        const self: *Logger = @ptrCast(@alignCast(context));
        var line: std.Io.Writer.Allocating = .init(self.allocator);
        defer line.deinit();

        switch (event.*) {
            .navigation => |milestone| {
                if (milestone.event == .ready_to_commit) {
                    self.recordNavStatus(milestone.navigation_id, milestone.event.ready_to_commit.status);
                }
                var tab_buf: [48]u8 = undefined;
                const tab_prefix = self.tabPrefix(milestone.navigable_id, &tab_buf);
                const status = self.lookupNavStatus(milestone.navigation_id);
                formatNavigationEvent(&line.writer, tab_prefix, milestone, status) catch return;
            },
            .tab_created => |created| {
                if (created.made_by == .page) {
                    line.writer.print("Opened tab {d} ({s})\n", .{ created.tab, created.url }) catch return;
                }
            },
            .tab_destroyed => |destroyed| {
                line.writer.print("Closed tab {d}\n", .{destroyed.tab}) catch return;
            },
            else => return,
        }
        self.emit(line.written());
    }

    fn tabPrefix(self: *Logger, navigable_id: u64, buf: []u8) []const u8 {
        const b = self.browser orelse return "";
        if (b.traversableCount() <= 1) return "";
        const idx = b.traversableIndex(navigable_id) orelse return "";
        return std.fmt.bufPrint(buf, "[tab {d}] ", .{idx + 1}) catch "";
    }
};

// ============================================================================
// Signal wake pipe (async-signal-safe SIGINT / SIGTERM shutdown)
// ============================================================================

// SIGINT and SIGTERM are the process's; their handler can reach only a
// global, and writes this pipe (an async-signal-safe write(2)) to wake the
// daemon's main thread.
// process-wide: the process's signals' wake pipe; set and cleared by serveDaemon on the main thread around its wait (atomic).
var signal_wake_fd: std.atomic.Value(i32) = .init(-1);
// Which of those signals ended the daemon, for its last line.
// process-wide: the process's last signal; atomic store in the handler, load on the main thread.
var shutdown_signal: std.atomic.Value(i32) = .init(0);

fn daemonSignalHandler(sig: std.posix.SIG) callconv(.c) void {
    shutdown_signal.store(@intCast(@backingInt(sig)), .release);
    const fd = signal_wake_fd.load(.acquire);
    if (fd >= 0) {
        const byte = [1]u8{1};
        _ = std.c.write(fd, &byte, 1);
    }
}

/// After a listener's port was taken (error.Busy): another daemon - a
/// release `crane` and a `crane-nightly` default to the same ports - holds
/// it.
fn writePortInUseHint(err_out: *std.Io.Writer, flag: []const u8, port: ?u16) std.Io.Writer.Error!void {
    try err_out.print("crane: port {?d} is in use (another crane or crane-nightly?): pass {s}=0 for any free port, or another port\n", .{ port, flag });
}

/// Default daemon mode: shared `BrowserHost` + optional CDP TCP/pipe + optional
/// Streamable HTTP MCP + live structured logs until `SIGINT`/`SIGTERM` or
/// `Browser.close`.
fn serveDaemon(allocator: std.mem.Allocator, options: Options, mcp_token: browser_cli.McpToken, err_out: *std.Io.Writer) !u8 {
    if ((options.mcp_cert != null) != (options.mcp_key != null)) {
        try err_out.print("crane: --mcp-cert and --mcp-key must both be given\n", .{});
        try err_out.flush();
        return 2;
    }

    const cert_pem: []u8 = if (options.mcp_cert) |p| (platform.readFile(allocator, platform.Str.from(p), 1 << 20) catch |err| {
        try err_out.print("crane: --mcp-cert={s}: {t}\n", .{ p, err });
        try err_out.flush();
        return 1;
    }) else try allocator.alloc(u8, 0);
    defer allocator.free(cert_pem);

    const key_pem: []u8 = if (options.mcp_key) |p| (platform.readFile(allocator, platform.Str.from(p), 1 << 20) catch |err| {
        try err_out.print("crane: --mcp-key={s}: {t}\n", .{ p, err });
        try err_out.flush();
        return 1;
    }) else try allocator.alloc(u8, 0);
    defer allocator.free(key_pem);

    var proxy_rules = try browser_cli.chromeProxyRules(allocator, options);
    defer if (proxy_rules) |*rules| rules.deinit();
    // The default context's Profile (--renderer-process-limit): let go
    // after the server and the Browser below have stopped.
    const default_profile = try browser_cli.defaultProfile(allocator, options);
    defer if (default_profile) |p| p.release();
    const config = browser_cli.browserConfigWith(options, if (proxy_rules) |*rules| rules else null, default_profile);

    // Async-signal-safe wake pipe for SIGINT, SIGTERM, and Browser.close.
    var wake_pipe: [2]std.posix.fd_t = .{ -1, -1 };
    if (std.c.pipe(&wake_pipe) != 0) {
        try err_out.print("crane: could not create shutdown wake pipe\n", .{});
        try err_out.flush();
        return 1;
    }
    defer {
        for (wake_pipe) |fd| if (fd >= 0) {
            _ = std.c.close(fd);
        };
    }

    shutdown_signal.store(0, .release);
    signal_wake_fd.store(wake_pipe[1], .release);
    defer signal_wake_fd.store(-1, .release);

    var old_int: std.posix.Sigaction = undefined;
    var old_term: std.posix.Sigaction = undefined;
    const sig_act: std.posix.Sigaction = .{
        .handler = .{ .handler = daemonSignalHandler },
        .mask = std.posix.sigemptyset(),
        .flags = 0,
    };
    std.posix.sigaction(.INT, &sig_act, &old_int);
    std.posix.sigaction(.TERM, &sig_act, &old_term);
    defer {
        std.posix.sigaction(.INT, &old_int, null);
        std.posix.sigaction(.TERM, &old_term, null);
    }

    const host = BrowserHost.start(allocator, config) catch |err| {
        try err_out.print("crane: the browser could not start: {t}\n", .{err});
        try err_out.flush();
        return 1;
    };
    defer host.stop();
    // The crash log entry's Context line (queue 270): how this process was
    // started - the CLI (which serves CDP and MCP on its default ports), or
    // asked for MCP or CDP by name - and its open tabs.
    crash_handler.setEntry(if (options.mcp_port_explicit and options.mcp_port != null) .mcp else if (options.remote_debugging_pipe or options.remote_debugging_port_explicit) .cdp else .cli);
    browser_cli.countTabsOf(host);

    var logger = Logger.init(allocator, err_out);

    const CloseCtx = struct {
        write_fd: std.posix.fd_t,
        fn onClose(ctx: ?*anyopaque) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            const byte = [1]u8{2};
            _ = std.c.write(self.write_fd, &byte, 1);
        }
    };
    var close_ctx: CloseCtx = .{ .write_fd = wake_pipe[1] };

    var origins_buffer: [32][]const u8 = undefined;
    const origins = browser_cli.allowedOrigins(options, &origins_buffer);

    var cdp_url_buf: [160]u8 = undefined;
    var banner: BannerInfo = .{
        .channel = channel,
        .version = build_info.version,
        .git_sha = build_info.git_sha,
        .mcp_host = options.mcp_host,
    };

    var dt_server_opt: if (devtools.enabled) ?*devtools.Server else void = if (devtools.enabled) null else {};
    defer if (comptime devtools.enabled) {
        if (dt_server_opt) |s| s.stop();
    };

    var http_srv_opt: if (devtools.enabled) ?*devtools.mcp.http.HttpServer else void = if (devtools.enabled) null else {};
    defer if (comptime devtools.enabled) {
        if (http_srv_opt) |h| h.stop();
    };

    if (comptime devtools.enabled) {
        const need_devtools = options.remote_debugging_port != null or
            options.remote_debugging_pipe or
            options.mcp_port != null;
        if (need_devtools) {
            const dt_server = devtools.Server.start(allocator, .{
                .port = options.remote_debugging_port,
                .pipe = if (options.remote_debugging_pipe) .{} else null,
                .allowed_origins = origins,
                .user_data_dir = options.user_data_dir,
                .user_agent = options.user_agent orelse "",
                .default_host = host,
                .context_config = config,
                .default_profile = default_profile,
                .renderer_limit = options.renderer_process_limit,
                .on_close = .{ .context = &close_ctx, .run = CloseCtx.onClose },
            }) catch |err| {
                try err_out.print("crane: remote debugging could not start: {t}\n", .{err});
                if (err == error.Busy) try writePortInUseHint(err_out, "--remote-debugging-port", options.remote_debugging_port);
                try err_out.flush();
                return 1;
            };
            dt_server_opt = dt_server;
            if (options.remote_debugging_port != null) {
                banner.cdp_url = dt_server.browserUrl(&cdp_url_buf);
            }

            if (options.mcp_port) |mcp_port| {
                const http_srv = devtools.mcp.http.HttpServer.start(allocator, dt_server, .{
                    .host = options.mcp_host,
                    .port = mcp_port,
                    .tls = if (options.mcp_tls) .required else .auto,
                    .cert_pem = cert_pem,
                    .key_pem = key_pem,
                    .allowed_origins = origins,
                    .mcp = options.mcpOptions(),
                    .bearer_token = mcp_token.token,
                }) catch |err| {
                    try err_out.print("crane: MCP HTTP server could not start: {t}\n", .{err});
                    if (err == error.Busy) try writePortInUseHint(err_out, "--mcp-port", mcp_port);
                    try err_out.flush();
                    return 1;
                };
                http_srv_opt = http_srv;
                banner.mcp_scheme = if (http_srv.isTls()) "https" else "http";
                banner.mcp_port = http_srv.boundPort();
                banner.mcp_bearer_token = http_srv.bearerToken();
                banner.mcp_token_source = mcp_token.source;
                banner.mcp_token_file = mcp_token.file;
                banner.mcp_cert_fingerprint = http_srv.certFingerprint();
            }
        }
    }

    // Print the startup banner cleanly before attaching live event logs and
    // opening the initial URL so callers reading stderr see endpoints first.
    if (!options.remote_debugging_pipe or banner.cdp_url != null or banner.mcp_port != null) {
        var banner_buf: std.Io.Writer.Allocating = .init(allocator);
        defer banner_buf.deinit();
        try writeStartupBanner(&banner_buf.writer, banner);
        logger.emit(banner_buf.written());
    }

    try logger.attach(host);
    defer logger.detach(host);

    browser_cli.openFirstWindow(host, options) catch {
        logger.logLine("crane: failed to open {s}\n", .{options.url});
        return 1;
    };

    // Block until SIGINT, SIGTERM, or Browser.close wakes the pipe.
    while (true) {
        if (shutdown_signal.load(.acquire) != 0) break;
        var byte: [1]u8 = undefined;
        const n = std.c.read(wake_pipe[0], &byte, 1);
        if (n > 0) break;
        if (n == 0) break;
        if (shutdown_signal.load(.acquire) != 0) break;
    }

    const sig_num = shutdown_signal.load(.acquire);
    if (sig_num == @backingInt(std.posix.SIG.INT)) {
        logger.emit("Received SIGINT, shutting down...\n");
    } else if (sig_num == @backingInt(std.posix.SIG.TERM)) {
        logger.emit("Received SIGTERM, shutting down...\n");
    } else {
        logger.emit("Browser closed, shutting down...\n");
    }

    var servers: Servers = if (comptime devtools.enabled) .{
        .mcp = http_srv_opt,
        .devtools = dt_server_opt,
        .announce_cdp = options.remote_debugging_port != null or options.remote_debugging_pipe,
    } else .{};
    if (comptime devtools.enabled) {
        http_srv_opt = null;
        dt_server_opt = null;
    }
    stopServing(&logger, host, &servers);
    // The rest of the end is the defers': the logger lets go of the
    // Browser, then the Browser stops.
    return 0;
}

/// The servers a daemon runs beside its Browser; null, one not running.
pub const Servers = if (devtools.enabled) struct {
    mcp: ?*devtools.mcp.http.HttpServer = null,
    devtools: ?*devtools.Server = null,
    /// Its stop is announced: the DevTools server serves CDP (a port or the
    /// pipe), not only MCP's link.
    announce_cdp: bool = false,
} else struct {};

/// The daemon's end, once SIGINT, SIGTERM or Browser.close woke it, up to
/// its Browser's. First every page ends - its Browser's and every Browser
/// the DevTools server made (BrowserHost.endPages, Server.endPages: each
/// agent killed, each Browser ended without a word) - as a browser ends its
/// content processes at shutdown and never waits for their script:
/// headless Chrome's SIGINT handler destroys its browser contexts
/// (headless_browser_main_parts_posix.cc BrowserShutdownHandler ->
/// HeadlessBrowserImpl::Shutdown) and each renderer process is terminated
/// (child_process_launcher.cc ~ChildProcessLauncher ->
/// ForceNormalProcessTerminationSync; chromium 354778f756b8); Gecko cancels
/// content script first (ContentParent::SignalImpendingShutdownToContentJS)
/// and kills a child only after 20 s; WebKit's WebContent process exits
/// from its connection's queue when the UI process goes (WebProcess.cpp
/// callExit). BrowserHost.endPages says why Crane, a thread per Browser,
/// takes Gecko's way. Then the MCP
/// server stops, then the DevTools server - each taken out of `servers` -
/// none of them waiting on a page any more. Then its caller lets the logger
/// go of the Browser (Logger.detach) and stops the Browser
/// (BrowserHost.stop), which return at once too. Under a page that
/// saturated its Browser's thread this took 16-42 s, each stop command
/// queued behind the page's tasks (GH #161).
pub fn stopServing(logger: *Logger, host: *BrowserHost, servers: *Servers) void {
    host.endPages();
    if (comptime devtools.enabled) {
        if (servers.devtools) |s| s.endPages();
    }
    if (comptime devtools.enabled) {
        if (servers.mcp) |h| {
            h.stop();
            servers.mcp = null;
            logger.emit("MCP server stopped\n");
        }
        if (servers.devtools) |s| {
            s.stop();
            servers.devtools = null;
            if (servers.announce_cdp) logger.emit("CDP server stopped\n");
        }
    }
}

// ============================================================================
// The crash log (GitHub #113)
// ============================================================================

/// This channel's crash log (browser_cli.crashLogPath: the file every crane
/// of the channel appends to; macOS ~/Library/Logs/Crane or
/// Crane Nightly; elsewhere $XDG_STATE_HOME/crane or crane-nightly, else
/// ~/.local/state/...). OWNED; null where the OS gives no log directory.
pub fn crashLogPath(allocator: std.mem.Allocator, for_channel: crane_channel.Channel) !?[]u8 {
    return browser_cli.crashLogPath(allocator, logDirectoryName(for_channel));
}

/// The platform's names of a channel's log directory.
fn logDirectoryName(for_channel: crane_channel.Channel) platform.DataDirectoryName {
    const name = for_channel.dataDirectoryName();
    return .{ .display = name.display, .id = name.id };
}

/// `--smoke-crash=merged-checks` (queue 270): three of Zig's integer
/// overflow checks in one function (200 + 30 + 30 + 30 in a u8), the second
/// of which fails. In ReleaseSafe
/// LLVM tail-merges a function's identical panic calls, so the crash's frame
/// is one call standing for every check that branches to it, its DWARF line
/// often 0 (codeberg.org/ziglang/zig/issues/37915): what `crane_release
/// panic-sites <tag> <target> <offset>` lists the candidate checks of, from
/// the frame's module offset a crash report carries.
noinline fn smokeMergedChecks(values: [4]u8) u8 {
    var sum: u8 = values[0];
    sum += values[1];
    sum += values[2];
    sum += values[3];
    return sum;
}

pub fn main(init: std.process.Init) !u8 {
    _ = platform.attachSignalStack();
    crash_handler.installSignalHandlers(build_info);
    platform.initializeBeforeThreadCreation();
    engine.initializeBeforeThreadCreation();

    const io = init.io;
    var stderr_buffer: [1024]u8 = undefined;
    var stderr = std.Io.File.stderr().writerStreaming(io, &stderr_buffer);
    const err_out = &stderr.interface;

    var stdout_buffer: [1024]u8 = undefined;
    var stdout = std.Io.File.stdout().writerStreaming(io, &stdout_buffer);
    const std_out = &stdout.interface;

    const args = try init.minimal.args.toSlice(init.arena.allocator());
    crash_handler.recordCommandLine(args);
    const rest = try init.arena.allocator().alloc([]const u8, if (args.len > 0) args.len - 1 else 0);
    for (rest, 0..) |*arg, i| arg.* = args[i + 1];

    // Opt-in crash reports (GitHub #129): this build's DSN, channel and
    // environment, for the setting, the reporter and the command.
    const reports: browser_cli.CrashReports = .{
        .dsn = crane_options.crash_report_dsn,
        .channel = @tagName(channel),
        .client = build_info.name ++ "/" ++ build_info.version,
        .environ = init.environ_map,
        .io = io,
    };
    // `crane crash-reports on|off|status|show`.
    if (rest.len > 0 and std.mem.eql(u8, rest[0], "crash-reports")) {
        const code = try browser_cli.crashReportsCommand(init.arena.allocator(), std_out, err_out, "crane", logDirectoryName(channel), reports, rest[1..]);
        try std_out.flush();
        try err_out.flush();
        return code;
    }

    var bad: []const u8 = "";
    const options = parseOptions(rest, &bad) catch |err| {
        try browser_cli.writeOptionsError(err_out, "crane", err, bad, usage);
        try err_out.flush();
        return 2;
    };
    // --blockedUrlPattern / --allowedUrlPattern's own checks (each builds
    // a URLPattern).
    if (try browser_cli.writeUrlPatternError(init.arena.allocator(), err_out, "crane", &options)) {
        try err_out.flush();
        return 2;
    }

    // The crash log (browser_cli.setUpCrashLog).
    // The crash reporter's process (started by a crash, or by a start that
    // found a crash still pending): it sends and exits, before anything else
    // starts - and before the log is armed, so it never starts itself.
    if (options.send_crash_report) return browser_cli.runCrashReporter(init.arena.allocator(), logDirectoryName(channel), reports);

    browser_cli.setUpCrashLog(init.arena.allocator(), logDirectoryName(channel), reports);

    if (options.smoke_crash) {
        @panic("crane --smoke-crash test panic");
    }
    if (options.smoke_crash_merged) {
        // Values the optimizer cannot see: a volatile read.
        var buffer: [4]u8 = .{ 200, 30, 30, 30 };
        const values: *volatile [4]u8 = &buffer;
        _ = smokeMergedChecks(values.*);
    }

    if (options.version) {
        try channel.writeVersionLine(std_out, build_info.version, build_info.git_sha);
        try std_out.flush();
        return 0;
    }

    if (options.help) {
        try std_out.writeAll(usage);
        try std_out.flush();
        return 0;
    }

    if (!devtools.enabled) {
        if (options.mcp) {
            try err_out.print("crane: --mcp: {s}\n", .{devtools.unavailable_message});
            try err_out.flush();
            return 2;
        }
        if (options.remote_debugging_pipe) {
            try err_out.print("crane: --remote-debugging-pipe: {s}\n", .{devtools.unavailable_message});
            try err_out.flush();
            return 2;
        }
        if (options.remote_debugging_port_explicit and options.remote_debugging_port != null) {
            try err_out.print("crane: --remote-debugging-port: {s}\n", .{devtools.unavailable_message});
            try err_out.flush();
            return 2;
        }
        if (options.mcp_port_explicit and options.mcp_port != null) {
            try err_out.print("crane: --mcp-port: {s}\n", .{devtools.unavailable_message});
            try err_out.flush();
            return 2;
        }
    }

    var leak_check: std.heap.DebugAllocator(.{ .stack_trace_frames = 0, .safety = true }) = .init;
    var leak_trace: std.heap.DebugAllocator(.{ .stack_trace_frames = 6, .safety = true }) = .init;
    const traces = if (init.environ_map.get("CRANE_LEAK_TRACES")) |v| v.len != 0 and v[0] != '0' else false;
    const allocator: std.mem.Allocator = if (!options.check_leaks)
        std.heap.c_allocator
    else if (traces)
        leak_trace.allocator()
    else
        leak_check.allocator();
    defer if (options.check_leaks) {
        const leaked = if (traces) leak_trace.deinit() == .leak else leak_check.deinit() == .leak;
        err_out.print("crane: --check-leaks: {s}\n", .{if (leaked) "leaks reported above" else "no leaks"}) catch {};
        err_out.flush() catch {};
    };

    // The snapshot built into this executable (browser process.zig
    // `own_snapshot`, GitHub #211), so a copied, moved or linked binary
    // starts with it - never a file found beside it or in the current
    // directory, which may be any build's. A build that carries none says
    // why when the process starts.
    var process = try browser_mod.Process.init(.{});
    defer process.deinit();

    // --html-dump / --dump-dom (GitHub #465): load the URL, print the
    // document in each format, exit - as Chrome's headless --dump-dom does.
    if (options.dumping()) {
        crash_handler.setEntry(.cli);
        return browser_cli.runDump(allocator, "crane", options, std_out, err_out);
    }

    // The HTTP MCP server's token: CRANE_MCP_TOKEN, --mcp-token-file, or a
    // fresh one per start (GitHub #110). Stdio MCP (--mcp) has no HTTP
    // server, so it takes no token.
    var token_problem: browser_cli.McpTokenProblem = .{};
    var mcp_token = browser_cli.resolveMcpToken(
        allocator,
        options,
        init.environ_map.get(browser_cli.mcp_token_variable),
        devtools.enabled and !options.mcp and options.mcp_port != null,
        &token_problem,
    ) catch |err| {
        try browser_cli.writeMcpTokenError(err_out, "crane", err, options, token_problem);
        try err_out.flush();
        return browser_cli.mcpTokenExitCode(err);
    };
    defer mcp_token.deinit(allocator);

    if (options.mcp) {
        return browser_cli.serveMcpStdio(allocator, "crane", options, err_out);
    }
    return serveDaemon(allocator, options, mcp_token, err_out);
}
