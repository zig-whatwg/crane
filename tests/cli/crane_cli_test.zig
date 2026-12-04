const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");
const cli_fixtures = @import("cli_fixtures");
const Channel = @import("crane_channel").Channel;
const developer_console = browser_mod.Browser.developer_console;

test "crane CLI: default options enable both CDP (9222) and MCP (9223)" {
    var bad: []const u8 = "";
    const opts = try crane.parseOptions(&.{}, &bad);

    try testing.expectEqualStrings("about:blank", opts.url);
    try testing.expect(!opts.url_provided);
    try testing.expectEqual(@as(?u16, 9222), opts.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 9223), opts.mcp_port);
    try testing.expectEqualStrings("127.0.0.1", opts.mcp_host);
    try testing.expect(!opts.mcp);
    try testing.expect(!opts.remote_debugging_pipe);
    try testing.expect(!opts.version);
    try testing.expect(!opts.help);
}

test "crane CLI: URL positional argument and port overrides (0, explicit, off, none)" {
    var bad: []const u8 = "";
    const opts1 = try crane.parseOptions(&.{
        "--remote-debugging-port=0",
        "--mcp-port=0",
        "https://example.com/page",
    }, &bad);
    try testing.expectEqual(@as(?u16, 0), opts1.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 0), opts1.mcp_port);
    try testing.expectEqualStrings("https://example.com/page", opts1.url);
    try testing.expect(opts1.url_provided);

    const opts2 = try crane.parseOptions(&.{
        "--remote-debugging-port=off",
        "--mcp-port=none",
    }, &bad);
    try testing.expectEqual(@as(?u16, null), opts2.remote_debugging_port);
    try testing.expectEqual(@as(?u16, null), opts2.mcp_port);

    const opts3 = try crane.parseOptions(&.{
        "--remote-debugging-port",
        "9333",
        "--mcp-port",
        "9444",
    }, &bad);
    try testing.expectEqual(@as(?u16, 9333), opts3.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 9444), opts3.mcp_port);
}

test "crane CLI: --mcp stdio mode disables default TCP ports unless explicitly requested" {
    var bad: []const u8 = "";
    const opts = try crane.parseOptions(&.{"--mcp"}, &bad);
    try testing.expect(opts.mcp);
    try testing.expectEqual(@as(?u16, null), opts.remote_debugging_port);
    try testing.expectEqual(@as(?u16, null), opts.mcp_port);
}

test "crane CLI: --remote-debugging-pipe disables default TCP ports unless explicitly requested" {
    var bad: []const u8 = "";
    const opts = try crane.parseOptions(&.{"--remote-debugging-pipe"}, &bad);
    try testing.expect(opts.remote_debugging_pipe);
    try testing.expectEqual(@as(?u16, null), opts.remote_debugging_port);
    try testing.expectEqual(@as(?u16, null), opts.mcp_port);
}

test "crane CLI: parses all MCP, CDP, and browser flags (kebab and camelCase)" {
    var bad: []const u8 = "";
    const opts = try crane.parseOptions(&.{
        "--remote-allow-origins=http://localhost:3000,*",
        "--mcp-host=0.0.0.0",
        "--mcp-tls",
        "--mcp-cert=/tmp/cert.pem",
        "--mcp-key=/tmp/key.pem",
        "--workspace=/tmp/w1",
        "--filesystem-root=/tmp/w2",
        "--filesystemRoot",
        "/tmp/w3",
        "--allow-unrestricted-paths",
        "--memory-debugging",
        "--category-network-mocks",
        "--slim",
        "--user-data-dir=/tmp/profile",
        "--isolated",
        "--viewport=1280x720",
        "--accept-insecure-certs",
        "--headless=new",
        "--user-agent=CraneTest/0.1",
        "--ca-bundle=/tmp/ca.pem",
        "--proxy=direct",
        "--no-startup-window",
        "--version",
        "--help",
        "--smoke-crash",
    }, &bad);

    try testing.expectEqualStrings("http://localhost:3000,*", opts.remote_allow_origins.?);
    try testing.expectEqualStrings("0.0.0.0", opts.mcp_host);
    try testing.expect(opts.mcp_tls);
    try testing.expectEqualStrings("/tmp/cert.pem", opts.mcp_cert.?);
    try testing.expectEqualStrings("/tmp/key.pem", opts.mcp_key.?);
    try testing.expectEqual(@as(usize, 3), opts.filesystem_root_count);
    try testing.expectEqualStrings("/tmp/w1", opts.filesystem_roots[0]);
    try testing.expectEqualStrings("/tmp/w2", opts.filesystem_roots[1]);
    try testing.expectEqualStrings("/tmp/w3", opts.filesystem_roots[2]);
    try testing.expect(opts.allow_unrestricted_paths);
    try testing.expect(opts.memory_debugging);
    try testing.expect(opts.category_network_mocks);
    try testing.expect(opts.slim);
    try testing.expectEqualStrings("/tmp/profile", opts.user_data_dir.?);
    try testing.expect(opts.isolated);
    try testing.expectEqual(@as(i32, 1280), opts.viewport.?.width);
    try testing.expectEqual(@as(i32, 720), opts.viewport.?.height);
    try testing.expect(opts.accept_insecure_certs);
    try testing.expect(opts.headless);
    try testing.expectEqualStrings("CraneTest/0.1", opts.user_agent.?);
    try testing.expectEqualStrings("/tmp/ca.pem", opts.ca_bundle.?);
    try testing.expect(opts.proxy == .direct);
    try testing.expect(opts.no_startup_window);
    try testing.expect(opts.version);
    try testing.expect(opts.help);
    try testing.expect(opts.smoke_crash);

    // CamelCase aliases
    const opts_camel = try crane.parseOptions(&.{
        "--allowUnrestrictedPaths",
        "--memoryDebugging",
        "--categoryNetworkMocks",
        "--userDataDir=/tmp/p2",
        "--acceptInsecureCerts",
        "--viewport",
        "800X600",
    }, &bad);
    try testing.expect(opts_camel.allow_unrestricted_paths);
    try testing.expect(opts_camel.memory_debugging);
    try testing.expect(opts_camel.category_network_mocks);
    try testing.expectEqualStrings("/tmp/p2", opts_camel.user_data_dir.?);
    try testing.expect(opts_camel.accept_insecure_certs);
    try testing.expectEqual(@as(i32, 800), opts_camel.viewport.?.width);
    try testing.expectEqual(@as(i32, 600), opts_camel.viewport.?.height);
}

test "crane CLI: rejects unknown flags, invalid ports, invalid viewports, extra URLs, and refused flags" {
    var bad: []const u8 = "";

    try testing.expectError(error.UnknownOption, crane.parseOptions(&.{"--not-a-flag"}, &bad));
    try testing.expectEqualStrings("--not-a-flag", bad);

    try testing.expectError(error.InvalidPort, crane.parseOptions(&.{"--remote-debugging-port=abc"}, &bad));
    try testing.expectError(error.InvalidPort, crane.parseOptions(&.{"--mcp-port=99999"}, &bad));
    try testing.expectError(error.InvalidViewport, crane.parseOptions(&.{"--viewport=wide"}, &bad));
    try testing.expectError(error.InvalidViewport, crane.parseOptions(&.{"--viewport=0x600"}, &bad));
    try testing.expectError(error.TooManyArguments, crane.parseOptions(&.{ "https://a.test", "https://b.test" }, &bad));

    const refused = [_][]const u8{
        "--executablePath=/usr/bin/chrome",
        "--browserUrl=http://127.0.0.1:9222",
        "--wsEndpoint=ws://127.0.0.1:9222/devtools/browser/1",
        "--autoConnect",
        "--channel=canary",
    };
    for (refused) |flag| {
        try testing.expectError(error.RefusedOption, crane.parseOptions(&.{flag}, &bad));
        try testing.expectEqualStrings(flag, bad);
    }
}

test "crane CLI: startup banner includes version, SHA, CDP URL, MCP URL, bearer token, and TLS fingerprint" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();

    try crane.writeStartupBanner(&out.writer, .{
        .version = "0.1.0",
        .git_sha = "8e14eb4dc",
        .cdp_url = "ws://127.0.0.1:9222/devtools/browser/abc",
        .mcp_scheme = "https",
        .mcp_host = "127.0.0.1",
        .mcp_port = 9223,
        .mcp_bearer_token = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
        .mcp_cert_fingerprint = "AA:BB:CC:DD",
    });

    const text = out.written();
    try testing.expect(std.mem.indexOf(u8, text, "crane 0.1.0 (8e14eb4dc)") != null);
    try testing.expect(std.mem.indexOf(u8, text, "DevTools listening on ws://127.0.0.1:9222/devtools/browser/abc") != null);
    try testing.expect(std.mem.indexOf(u8, text, "MCP listening on https://127.0.0.1:9223/mcp") != null);
    try testing.expect(std.mem.indexOf(u8, text, "MCP bearer token: 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef") != null);
    try testing.expect(std.mem.indexOf(u8, text, "MCP TLS SHA-256 fingerprint: AA:BB:CC:DD") != null);
}

test "crane CLI: formats console, exception, rejection, and navigation events" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();

    try crane.formatConsoleMessage(&out.writer, .console, .log, "", "ran 42", .{});
    try crane.formatConsoleMessage(&out.writer, .console, .warn, "[tab 2] ", "careful", .{});
    try crane.formatConsoleMessage(&out.writer, .exception, .@"error", "", "Uncaught Error: boom", .{ .url = "https://example.com/app.js", .line = 12, .column = 4 });
    try crane.formatConsoleMessage(&out.writer, .rejection, .@"error", "", "Uncaught (in promise) nope", .{});

    const started: browser_mod.host_events.Milestone = .{
        .navigable_id = 1,
        .navigation_id = 1,
        .event = .{ .started = .{ .url = "https://example.com/", .initiator = .browser_ui } },
    };
    try crane.formatNavigationEvent(&out.writer, "", &started, 0);

    var dummy_doc: u8 = 0;
    const committed: browser_mod.host_events.Milestone = .{
        .navigable_id = 1,
        .navigation_id = 1,
        .event = .{ .committed = .{
            .url = "https://example.com/",
            .document = .{ .document = &dummy_doc, .generation = 1 },
            .mime_type = "text/html",
            .kind = .regular,
        } },
    };
    try crane.formatNavigationEvent(&out.writer, "", &committed, 200);

    const text = out.written();
    try testing.expect(std.mem.indexOf(u8, text, "[console.log] ran 42\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "[tab 2] [console.warn] careful\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "[exception] Uncaught Error: boom\n    at https://example.com/app.js:12:4\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "[rejection] Uncaught (in promise) nope\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "Navigating to https://example.com/\n") != null);
    try testing.expect(std.mem.indexOf(u8, text, "Navigated to https://example.com/ (200)\n") != null);
}

test "crane CLI: live Logger captures navigations and console.log from a real BrowserHost with 0 leaks" {
    const host = try browser_mod.BrowserHost.start(testing.allocator, .{});
    defer host.stop();

    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();

    var logger = crane.Logger.init(testing.allocator, &out.writer);
    try logger.attach(host);
    defer logger.detach(host);

    const Nav = struct {
        url: []const u8,
        err: ?anyerror = null,
        fn run(ctx: ?*anyopaque, b: *browser_mod.Browser) void {
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            const id = b.hostTraversableId() orelse return;
            b.navigateTraversable(id, self.url) catch |e| {
                self.err = e;
            };
        }
    };
    var nav: Nav = .{ .url = "data:text/html,<script>console.log('ran', 6*7);</script>" };
    try host.call(&nav, Nav.run);
    if (nav.err) |e| return e;

    // Wait briefly until the page finishes loading and console.log is logged.
    const deadline_ms: u64 = 5_000;
    const start_ns = @import("platform").monotonicNow().ns;
    while (true) {
        const has_log = blk: {
            std.Io.Threaded.mutexLockUncancelable(&logger.mutex);
            defer std.Io.Threaded.mutexUnlock(&logger.mutex);
            break :blk std.mem.indexOf(u8, out.written(), "[console.log] ran 42") != null and
                std.mem.indexOf(u8, out.written(), "Navigated to data:text/html,") != null;
        };
        if (has_log) break;
        const elapsed_ms = (@import("platform").monotonicNow().ns -| start_ns) / std.time.ns_per_ms;
        if (elapsed_ms >= deadline_ms) break;
        try testing.io.sleep(.fromMilliseconds(10), .awake);
    }

    std.Io.Threaded.mutexLockUncancelable(&logger.mutex);
    const logged = try testing.allocator.dupe(u8, out.written());
    std.Io.Threaded.mutexUnlock(&logger.mutex);
    defer testing.allocator.free(logged);

    try testing.expect(std.mem.indexOf(u8, logged, "Navigating to data:text/html,") != null);
    try testing.expect(std.mem.indexOf(u8, logged, "[console.log] ran 42") != null);
    try testing.expect(std.mem.indexOf(u8, logged, "Navigated to data:text/html,") != null);
}

test "crane CLI: CDP and HTTP MCP servers share one BrowserHost and devtools.Server cleanly with 0 leaks" {
    if (!devtools.enabled) return error.SkipZigTest;

    const host = try browser_mod.BrowserHost.start(testing.allocator, .{});
    defer host.stop();

    const dt_server = try devtools.Server.start(testing.allocator, .{
        .port = 0,
        .default_host = host,
    });
    defer dt_server.stop();

    const http_srv = try devtools.mcp.http.HttpServer.start(testing.allocator, dt_server, .{
        .host = "127.0.0.1",
        .port = 0,
    });
    defer http_srv.stop();

    try testing.expect(dt_server.port > 0);
    try testing.expect(http_srv.boundPort() > 0);
    try testing.expect(dt_server.port != http_srv.boundPort());
    try testing.expectEqual(@as(usize, 64), http_srv.bearerToken().len);
}

test "the CLI and the console read every shared switch the same way: one parser, two modes" {
    const cli = crane.browser_cli;
    var bad: []const u8 = "";
    const args = [_][]const u8{
        "--user-agent",              "Agent/2",
        "--proxy",                   "http://127.0.0.1:3128",
        "--proxy-server=http://p:1", "--ca-bundle",
        "/tmp/ca.pem",               "--viewport=640x480",
        "--isolated",                "--slim",
        "--workspace",               "/tmp/w",
        "https://example.com/",
    };
    const as_cli = try cli.parse(.crane, &args, &bad);
    const as_console = try cli.parse(.repl, &args, &bad);
    try testing.expectEqualStrings(as_cli.user_agent.?, as_console.user_agent.?);
    try testing.expectEqualStrings("Agent/2", as_console.user_agent.?);
    try testing.expectEqualStrings("http://127.0.0.1:3128", as_console.proxy.manual.http.?);
    try testing.expectEqualStrings(as_cli.proxy_server.?, as_console.proxy_server.?);
    try testing.expectEqualStrings("/tmp/ca.pem", as_console.ca_bundle.?);
    try testing.expectEqual(as_cli.viewport.?.width, as_console.viewport.?.width);
    try testing.expect(as_cli.isolated and as_console.isolated and as_cli.slim and as_console.slim);
    try testing.expectEqualStrings("/tmp/w", as_console.filesystem_roots[0]);
    try testing.expectEqualStrings(as_cli.url, as_console.url);
    // What differs is the mode's own: the CLI's default listeners.
    try testing.expectEqual(@as(?u16, 9222), as_cli.remote_debugging_port);
    try testing.expectEqual(@as(?u16, 9223), as_cli.mcp_port);
    try testing.expectEqual(@as(?u16, null), as_console.remote_debugging_port);
    try testing.expectEqual(@as(?u16, null), as_console.mcp_port);
    // And each mode's own switches: --timeout is the console's, --version the CLI's.
    try testing.expectEqual(@as(u64, 500), (try cli.parse(.repl, &.{"--timeout=500"}, &bad)).timeout_ms);
    try testing.expectError(error.UnknownOption, cli.parse(.crane, &.{"--timeout=500"}, &bad));
    try testing.expect((try cli.parse(.crane, &.{"--version"}, &bad)).version);
    try testing.expectError(error.UnknownOption, cli.parse(.repl, &.{"--version"}, &bad));
    // --smoke-crash is both front ends': each keeps a crash log (lane cli2).
    try testing.expect((try cli.parse(.crane, &.{"--smoke-crash"}, &bad)).smoke_crash);
    try testing.expect((try cli.parse(.repl, &.{"--smoke-crash"}, &bad)).smoke_crash);
}

test "the first window opens only a URL other than about:blank, in both front ends" {
    var bad: []const u8 = "";
    // A Chrome launcher's about:blank is the initial page, not a navigation
    // (tools/browser_cli.zig openFirstWindow): the flag says a URL was given,
    // the URL says nothing need load.
    const blank = try crane.parseOptions(&.{"about:blank"}, &bad);
    try testing.expect(blank.url_provided);
    try testing.expectEqualStrings("about:blank", blank.url);
}

test "crane CLI: the version line and the startup banner name the channel's binary" {
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    defer out.deinit();
    try crane.writeStartupBanner(&out.writer, .{ .channel = .nightly, .version = "2026-12-03", .git_sha = "abc123def" });
    try testing.expectStringStartsWith(out.written(), "crane-nightly 2026-12-03 (abc123def)\n");
    out.clearRetainingCapacity();
    try crane.writeStartupBanner(&out.writer, .{ .version = "0.1.0", .git_sha = "abc123def" });
    try testing.expectStringStartsWith(out.written(), "crane 0.1.0 (abc123def)\n");
    out.clearRetainingCapacity();
    try Channel.nightly.writeVersionLine(&out.writer, "2026-12-03", "abc123def");
    try testing.expectEqualStrings("crane-nightly 2026-12-03 (abc123def)\n", out.written());
    // The binary this test is linked into was built for the default channel.
    try testing.expectEqual(Channel.release, crane.channel);
}

test "crane CLI: each channel names its own binary, share/ directory and profile directory" {
    try testing.expectEqualStrings("crane", Channel.release.binaryName());
    try testing.expectEqualStrings("crane-nightly", Channel.nightly.binaryName());
    try testing.expectEqualStrings("crane", Channel.release.shareDirName());
    try testing.expectEqualStrings("crane-nightly", Channel.nightly.shareDirName());
    try testing.expectEqual(Channel.nightly, Channel.fromName("nightly").?);
    try testing.expectEqual(Channel.release, Channel.fromName("release").?);
    try testing.expectEqual(@as(?Channel, null), Channel.fromName("canary"));
}

/// The platform's default profile root for `channel`, as a host would ask
/// for it (OWNED; null where the OS has none to give).
fn dataDirectory(channel: Channel) !?[]u8 {
    const name = channel.dataDirectoryName();
    return platform.defaultDataDirectory(testing.allocator, .{ .display = name.display, .id = name.id });
}

test "crane CLI: a nightly's default profile root is its own, never a release's (macOS Crane Nightly, XDG crane-nightly)" {
    const release = (try dataDirectory(.release)) orelse return error.SkipZigTest;
    defer testing.allocator.free(release);
    const nightly = (try dataDirectory(.nightly)).?;
    defer testing.allocator.free(nightly);
    try testing.expect(!std.mem.eql(u8, release, nightly));
    // Neither is inside the other: a nightly never opens or migrates a
    // release profile, nor the reverse.
    try testing.expect(!std.mem.startsWith(u8, nightly, release) or nightly[release.len] != '/');
    switch (@import("builtin").os.tag) {
        .macos => {
            try testing.expectStringEndsWith(release, "/Library/Application Support/Crane");
            try testing.expectStringEndsWith(nightly, "/Library/Application Support/Crane Nightly");
        },
        else => {
            try testing.expectEqualStrings("crane", std.fs.path.basename(release));
            try testing.expectEqualStrings("crane-nightly", std.fs.path.basename(nightly));
            try testing.expectEqualStrings(std.fs.path.dirname(release).?, std.fs.path.dirname(nightly).?);
        },
    }
}

test "crane CLI: each channel keeps one crash log of its own (macOS ~/Library/Logs/Crane[ Nightly]/crashes.log, XDG state crane[-nightly]/crashes.log)" {
    const release = (try crane.crashLogPath(testing.allocator, .release)) orelse return error.SkipZigTest;
    defer testing.allocator.free(release);
    const nightly = (try crane.crashLogPath(testing.allocator, .nightly)).?;
    defer testing.allocator.free(nightly);
    try testing.expect(!std.mem.eql(u8, release, nightly));
    switch (@import("builtin").os.tag) {
        .macos => {
            try testing.expectStringEndsWith(release, "/Library/Logs/Crane/crashes.log");
            try testing.expectStringEndsWith(nightly, "/Library/Logs/Crane Nightly/crashes.log");
        },
        else => {
            try testing.expectStringEndsWith(release, "/crane/crashes.log");
            try testing.expectStringEndsWith(nightly, "/crane-nightly/crashes.log");
            // Logs are state, not data: never in the profile root's directory.
            const data = (try dataDirectory(.release)).?;
            defer testing.allocator.free(data);
            try testing.expect(!std.mem.startsWith(u8, release, data));
        },
    }
}

/// Run the channel fixture - a binary that prints what crane_channel's
/// snapshot lookup finds for the running executable - through `argv0`.
fn lookUp(a: std.mem.Allocator, argv0: []const u8, channel: Channel) ![]const u8 {
    const result = try std.process.run(a, testing.io, .{ .argv = &.{ argv0, @tagName(channel) } });
    switch (result.term) {
        .exited => |code| if (code != 0) {
            std.debug.print("channel fixture exited {d}: {s}\n", .{ code, result.stderr });
            return error.FixtureFailed;
        },
        else => return error.FixtureFailed,
    }
    return std.mem.trimEnd(u8, result.stdout, "\n");
}

test "crane CLI: run through a symlink on PATH, the snapshot is found beside the real binary or in its ../share/<channel>/" {
    const io = testing.io;
    var arena: std.heap.ArenaAllocator = .init(testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    // <tmp>/prefix/bin/crane-nightly, the binary; <tmp>/path/crane-nightly,
    // a link to it in another directory, as an install links it onto PATH.
    try tmp.dir.createDirPath(io, "prefix/bin");
    try tmp.dir.createDirPath(io, "path");
    const base = try tmp.dir.realPathFileAlloc(io, ".", a);
    const real = try std.fs.path.join(a, &.{ base, "prefix", "bin", "crane-nightly" });
    try std.Io.Dir.cwd().copyFile(cli_fixtures.channel_fixture, std.Io.Dir.cwd(), real, io, .{});
    {
        var f = try std.Io.Dir.cwd().openFile(io, real, .{});
        defer f.close(io);
        try f.setPermissions(io, .fromMode(0o755));
    }
    const link = try std.fs.path.join(a, &.{ base, "path", "crane-nightly" });
    try std.Io.Dir.cwd().symLink(io, real, link, .{});

    // Nothing installed yet: neither channel finds a snapshot.
    try testing.expectEqualStrings("none", try lookUp(a, link, .nightly));
    try testing.expectEqualStrings("none", try lookUp(a, link, .release));

    // A shared prefix's share/<channel>/ holds each channel's own snapshot.
    try tmp.dir.createDirPath(io, "prefix/share/crane-nightly");
    try tmp.dir.writeFile(io, .{ .sub_path = "prefix/share/crane-nightly/whatwg_snapshot.bin", .data = "n" });
    const bin = try std.fs.path.join(a, &.{ base, "prefix", "bin" });
    try testing.expectEqualStrings(try std.fs.path.join(a, &.{ bin, "..", "share", "crane-nightly", "whatwg_snapshot.bin" }), try lookUp(a, link, .nightly));
    // A release never reads the nightly's.
    try testing.expectEqualStrings("none", try lookUp(a, link, .release));
    try tmp.dir.createDirPath(io, "prefix/share/crane");
    try tmp.dir.writeFile(io, .{ .sub_path = "prefix/share/crane/whatwg_snapshot.bin", .data = "r" });
    try testing.expectEqualStrings(try std.fs.path.join(a, &.{ bin, "..", "share", "crane", "whatwg_snapshot.bin" }), try lookUp(a, link, .release));

    // Beside the binary (an extracted archive) comes first, for either channel.
    try tmp.dir.writeFile(io, .{ .sub_path = "prefix/bin/whatwg_snapshot.bin", .data = "b" });
    const beside = try std.fs.path.join(a, &.{ bin, "whatwg_snapshot.bin" });
    try testing.expectEqualStrings(beside, try lookUp(a, link, .nightly));
    try testing.expectEqualStrings(beside, try lookUp(a, link, .release));
    // And the binary run by its own path finds the same.
    try testing.expectEqualStrings(beside, try lookUp(a, real, .nightly));
}
