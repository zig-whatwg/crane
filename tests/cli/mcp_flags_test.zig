//! Lane mcpflags1: chrome-devtools-mcp v1.13.0's server flags on Crane's one
//! command line (tools/browser_cli.zig), for both front ends and both MCP
//! transports (--mcp, --mcp-port): every name camelCase AND kebab-case, as
//! yargs takes them (yargs 18.2.0's camel-case-expansion), and a boolean as
//! yargs-parser 22 reads one (build/lib/yargs-parser.js): `--name`,
//! `--name=<v>` (true only for the string "true", processValue), `--name
//! true|false` (the next argument is taken only when it is one of those two
//! words), and `--no-<name>` (boolean-negation). The flag list, the field
//! map and the rulings: tmp/plans/mcp3-m2-flags.md; main's rulings 10:50 AM
//! ET 2026-11-28 for the flags that list does not place.

const std = @import("std");
const testing = std.testing;
const crane = @import("crane");
const cli = crane.browser_cli;
const devtools = @import("devtools");

const BoolFlag = struct {
    camel: []const u8,
    kebab: []const u8,
    field: []const u8,
    default: bool,
};

/// chrome-devtools-mcp's boolean server flags and the Options field each
/// sets (src/config/mcp-options.ts, category-options.ts).
const bool_flags = [_]BoolFlag{
    .{ .camel = "categoryExperimentalThirdParty", .kebab = "category-experimental-third-party", .field = "category_experimental_third_party", .default = false },
    .{ .camel = "experimentalVision", .kebab = "experimental-vision", .field = "experimental_vision", .default = false },
    .{ .camel = "sourceMaps", .kebab = "source-maps", .field = "source_maps", .default = true },
    .{ .camel = "javascriptEvaluation", .kebab = "javascript-evaluation", .field = "javascript_evaluation", .default = true },
    .{ .camel = "fileNavigations", .kebab = "file-navigations", .field = "file_navigations", .default = true },
    .{ .camel = "redactNetworkHeaders", .kebab = "redact-network-headers", .field = "redact_network_headers", .default = false },
    .{ .camel = "pageIdRouting", .kebab = "page-id-routing", .field = "page_id_routing", .default = true },
    .{ .camel = "memoryDebugging", .kebab = "memory-debugging", .field = "memory_debugging", .default = false },
    .{ .camel = "experimentalMemory", .kebab = "experimental-memory", .field = "memory_debugging", .default = false },
    .{ .camel = "categoryNetworkMocks", .kebab = "category-network-mocks", .field = "category_network_mocks", .default = false },
    .{ .camel = "slim", .kebab = "slim", .field = "slim", .default = false },
    .{ .camel = "allowUnrestrictedPaths", .kebab = "allow-unrestricted-paths", .field = "allow_unrestricted_paths", .default = false },
    .{ .camel = "isolated", .kebab = "isolated", .field = "isolated", .default = false },
    .{ .camel = "acceptInsecureCerts", .kebab = "accept-insecure-certs", .field = "accept_insecure_certs", .default = false },
    // Lane mcp4 (queue 51): configure_webauthn's category.
    .{ .camel = "categoryWebauthn", .kebab = "category-webauthn", .field = "category_webauthn", .default = false },
    // Lane mcp4 batch E1: structuredContent on tool results.
    .{ .camel = "experimentalStructuredContent", .kebab = "experimental-structured-content", .field = "experimental_structured_content", .default = false },
};

/// The default-on tool categories (category-options.ts: every category
/// without offByDefault), each `--category<Name>` / `--no-category-<name>`.
const category_flags = [_]BoolFlag{
    .{ .camel = "categoryInput", .kebab = "category-input", .field = "input", .default = true },
    .{ .camel = "categoryNavigation", .kebab = "category-navigation", .field = "navigation", .default = true },
    .{ .camel = "categoryEmulation", .kebab = "category-emulation", .field = "emulation", .default = true },
    .{ .camel = "categoryPerformance", .kebab = "category-performance", .field = "performance", .default = true },
    .{ .camel = "categoryNetwork", .kebab = "category-network", .field = "network", .default = true },
    .{ .camel = "categoryDebugging", .kebab = "category-debugging", .field = "debugging", .default = true },
    .{ .camel = "categoryMemory", .kebab = "category-memory", .field = "memory", .default = true },
};

fn parseBoth(args: []const []const u8) ![2]cli.Options {
    var bad: []const u8 = "";
    const as_cli = cli.parse(.crane, args, &bad) catch |err| {
        std.log.err("crane {s}: {t} at {s}", .{ args[0], err, bad });
        return err;
    };
    const as_console = cli.parse(.repl, args, &bad) catch |err| {
        std.log.err("repl {s}: {t} at {s}", .{ args[0], err, bad });
        return err;
    };
    return .{ as_cli, as_console };
}

fn expectEvery(comptime field: []const u8, comptime nested: bool, args: []const []const u8, expected: bool) !void {
    for (try parseBoth(args)) |opts| {
        const value = if (nested) @field(opts.categories, field) else @field(opts, field);
        if (value != expected) {
            std.log.err("{s} ({d} args): {s} = {}, expected {}", .{ args[0], args.len, field, value, expected });
            return error.TestUnexpectedResult;
        }
        // A separate true/false is the flag's, not the URL.
        try testing.expect(!opts.url_provided);
    }
}

fn expectBooleanForms(comptime flag: BoolFlag, comptime nested: bool) !void {
    // Untouched: the default.
    for (try parseBoth(&.{})) |opts| {
        const value = if (nested) @field(opts.categories, flag.field) else @field(opts, flag.field);
        try testing.expectEqual(flag.default, value);
    }
    inline for (.{ flag.camel, flag.kebab }) |name| {
        try expectEvery(flag.field, nested, &.{"--" ++ name}, true);
        try expectEvery(flag.field, nested, &.{"--" ++ name ++ "=true"}, true);
        try expectEvery(flag.field, nested, &.{"--" ++ name ++ "=false"}, false);
        // processValue: any string but "true" is false.
        try expectEvery(flag.field, nested, &.{"--" ++ name ++ "=0"}, false);
        try expectEvery(flag.field, nested, &.{"--no-" ++ name}, false);
        try expectEvery(flag.field, nested, &.{ "--" ++ name, "false" }, false);
        try expectEvery(flag.field, nested, &.{ "--" ++ name, "true" }, true);
        // The last one given wins (setArg overwrites).
        try expectEvery(flag.field, nested, &.{ "--no-" ++ name, "--" ++ name }, true);
    }
}

test "MCP server flags: camelCase and kebab-case; bare, =true, =false, a separate true/false, --no-<name>" {
    inline for (bool_flags) |flag| try expectBooleanForms(flag, false);
}

test "MCP category flags: --no-category-<name> for every default-on category, both spellings" {
    inline for (category_flags) |flag| try expectBooleanForms(flag, true);
}

test "a boolean flag followed by a URL keeps the URL (only true/false are taken as its value)" {
    for (try parseBoth(&.{ "--slim", "https://example.com/" })) |opts| {
        try testing.expect(opts.slim);
        try testing.expectEqualStrings("https://example.com/", opts.url);
    }
}

test "--maxNavigationSaved=<n> takes 1..25, both spellings, = and a separate value" {
    for (try parseBoth(&.{})) |opts| try testing.expectEqual(@as(u32, 3), opts.max_navigation_saved);
    for (try parseBoth(&.{"--maxNavigationSaved=2"})) |opts| try testing.expectEqual(@as(u32, 2), opts.max_navigation_saved);
    for (try parseBoth(&.{ "--max-navigation-saved", "25" })) |opts| try testing.expectEqual(@as(u32, 25), opts.max_navigation_saved);
    for (try parseBoth(&.{"--max-navigation-saved=1"})) |opts| try testing.expectEqual(@as(u32, 1), opts.max_navigation_saved);
    // yargs' number type: "2.0" is the integer 2.
    for (try parseBoth(&.{ "--maxNavigationSaved", "2.0" })) |opts| try testing.expectEqual(@as(u32, 2), opts.max_navigation_saved);
}

test "--maxNavigationSaved outside 1..25 is refused with chrome-devtools-mcp's text" {
    const cases = [_]struct { arg: []const u8, shown: []const u8 }{
        .{ .arg = "0", .shown = "0" },
        .{ .arg = "26", .shown = "26" },
        .{ .arg = "-1", .shown = "-1" },
        .{ .arg = "2.5", .shown = "2.5" },
        .{ .arg = "abc", .shown = "NaN" },
    };
    for (cases) |case| {
        inline for (.{ cli.Mode.crane, cli.Mode.repl }) |mode| {
            var bad: []const u8 = "";
            try testing.expectError(error.InvalidMaxNavigationSaved, cli.parse(mode, &.{ "--maxNavigationSaved", case.arg }, &bad));
            try testing.expectEqualStrings(case.arg, bad);
            const joined = try std.fmt.allocPrint(testing.allocator, "--max-navigation-saved={s}", .{case.arg});
            defer testing.allocator.free(joined);
            try testing.expectError(error.InvalidMaxNavigationSaved, cli.parse(mode, &.{joined}, &bad));
            try testing.expectEqualStrings(case.arg, bad);

            var out: std.Io.Writer.Allocating = .init(testing.allocator);
            defer out.deinit();
            try cli.writeOptionsError(&out.writer, "crane", error.InvalidMaxNavigationSaved, bad, "");
            const expected = try std.fmt.allocPrint(testing.allocator, "crane: Invalid maxNavigationSaved {s}. Expected an integer between 1 and 25.\n", .{case.shown});
            defer testing.allocator.free(expected);
            try testing.expectEqualStrings(expected, out.written());
        }
    }
}

/// Every refused spelling of `camel` / `kebab`: bare, =<v>, a separate
/// value, --no-<name>.
fn expectRefused(name: []const u8, reason_part: []const u8) !void {
    const a = testing.allocator;
    const forms = [_][]const u8{ "--{s}", "--{s}=true", "--{s}=x", "--no-{s}" };
    inline for (forms) |form| {
        const arg = try std.fmt.allocPrint(a, form, .{name});
        defer a.free(arg);
        try expectRefusedIn(.crane, arg, reason_part);
        try expectRefusedIn(.repl, arg, reason_part);
    }
}

fn expectRefusedIn(mode: cli.Mode, arg: []const u8, reason_part: []const u8) !void {
    var bad: []const u8 = "";
    if (cli.parse(mode, &.{arg}, &bad)) |_| {
        std.log.err("{s} was accepted", .{arg});
        return error.TestUnexpectedResult;
    } else |err| {
        try testing.expectEqual(error.RefusedOption, err);
        try testing.expectEqualStrings(arg, bad);
        var out: std.Io.Writer.Allocating = .init(testing.allocator);
        defer out.deinit();
        try cli.writeOptionsError(&out.writer, "repl", err, bad, "");
        if (!std.mem.startsWith(u8, out.written(), "repl: ") or
            std.mem.indexOf(u8, out.written(), arg) == null or
            std.mem.indexOf(u8, out.written(), "not supported") == null or
            std.mem.indexOf(u8, out.written(), reason_part) == null)
        {
            std.log.err("{s}: {s}", .{ arg, out.written() });
            return error.TestUnexpectedResult;
        }
    }
}

test "refused by name, every spelling: features Crane does not implement yet" {
    const pending = [_][2][]const u8{
        .{ "categoryExperimentalWebmcp", "category-experimental-webmcp" },
        .{ "experimentalToonFormat", "experimental-toon-format" },
        .{ "experimentalDataFormat", "experimental-data-format" },
        .{ "experimentalInteropTools", "experimental-interop-tools" },
        .{ "experimentalIncludeAllPages", "experimental-include-all-pages" },
        .{ "screencastFps", "screencast-fps" },
        .{ "experimentalScreencastFps", "experimental-screencast-fps" },
        .{ "config", "config" },
        .{ "watchConfig", "watch-config" },
        .{ "logFile", "log-file" },
    };
    for (pending) |names| for (names) |name| try expectRefused(name, "not implement");
}

test "refused by name, every spelling: what has no meaning for a headless engine" {
    const not_applicable = [_][2][]const u8{
        .{ "categoryExtensions", "extension" },
        .{ "category-extensions", "extension" },
        .{ "categoryPwa", "Progressive Web App" },
        .{ "category-pwa", "Progressive Web App" },
        .{ "experimentalDevtools", "DevTools" },
        .{ "experimental-devtools", "DevTools" },
        .{ "devtoolsComments", "DevTools" },
        .{ "devtools-comments", "DevTools" },
        .{ "experimentalScreencast", "ffmpeg" },
        .{ "experimental-screencast", "ffmpeg" },
        .{ "experimentalFfmpegPath", "ffmpeg" },
        .{ "experimental-ffmpeg-path", "ffmpeg" },
        .{ "clearcutEndpoint", "usage statistics" },
        .{ "clearcut-endpoint", "usage statistics" },
        .{ "clearcutForceFlushIntervalMs", "usage statistics" },
        .{ "clearcut-force-flush-interval-ms", "usage statistics" },
        .{ "clearcutIncludePidHeader", "usage statistics" },
        .{ "clearcut-include-pid-header", "usage statistics" },
        .{ "viaCli", "chrome-devtools CLI" },
        .{ "via-cli", "chrome-devtools CLI" },
    };
    for (not_applicable) |entry| try expectRefused(entry[0], entry[1]);
}

test "refused by name: the external-browser flags, chrome-devtools-mcp's added ones included" {
    const external = [_][]const u8{
        "--wsHeaders={\"a\":\"b\"}",
        "--ws-headers=x",
        "--chromeArg=--no-sandbox",
        "--chrome-arg=--no-sandbox",
        "--ignoreDefaultChromeArg=--disable-extensions",
        "--ignore-default-chrome-arg=--disable-extensions",
        "--executablePath",
        "--executable-path=/x",
        "--browserUrl",
        "--browser-url=http://127.0.0.1:9222",
        "--ws-endpoint=ws://x",
        "--auto-connect",
        "-e",
        "-u",
        "-w",
    };
    for (external) |arg| {
        inline for (.{ cli.Mode.crane, cli.Mode.repl }) |mode| {
            var bad: []const u8 = "";
            try testing.expectError(error.RefusedOption, cli.parse(mode, &.{arg}, &bad));
            try testing.expectEqualStrings(arg, bad);
            var out: std.Io.Writer.Allocating = .init(testing.allocator);
            defer out.deinit();
            try cli.writeOptionsError(&out.writer, "crane", error.RefusedOption, bad, "");
            try testing.expect(std.mem.indexOf(u8, out.written(), "it does not launch or attach to an external browser") != null);
        }
    }
}

test "--no-usage-statistics and --no-performance-crux are accepted as no-ops; their enabling forms are refused (main 5:46 PM ET 2026-11-27)" {
    const accepted = [_][]const []const u8{
        &.{"--no-usage-statistics"},
        &.{"--no-usageStatistics"},
        &.{"--usageStatistics=false"},
        &.{"--usage-statistics=false"},
        &.{ "--usageStatistics", "false" },
        &.{"--no-performance-crux"},
        &.{"--no-performanceCrux"},
        &.{"--performanceCrux=false"},
        &.{"--performance-crux=false"},
        &.{ "--performance-crux", "false" },
    };
    for (accepted) |args| _ = try parseBoth(args);
    const refused = [_][]const u8{ "--usageStatistics", "--usage-statistics", "--usageStatistics=true", "--performanceCrux", "--performance-crux=true" };
    for (refused) |arg| {
        var bad: []const u8 = "";
        try testing.expectError(error.RefusedOption, cli.parse(.repl, &.{arg}, &bad));
        var out: std.Io.Writer.Allocating = .init(testing.allocator);
        defer out.deinit();
        try cli.writeOptionsError(&out.writer, "repl", error.RefusedOption, bad, "");
        try testing.expect(std.mem.indexOf(u8, out.written(), "not supported") != null);
    }
}

test "--proxyServer is Chrome's --proxy-server (chrome-devtools-mcp passes it to the browser it launches)" {
    for (try parseBoth(&.{"--proxyServer=http://p:1"})) |opts| try testing.expectEqualStrings("http://p:1", opts.proxy_server.?);
    for (try parseBoth(&.{ "--proxyServer", "http://p:2" })) |opts| try testing.expectEqualStrings("http://p:2", opts.proxy_server.?);
}

test "the MCP flags reach devtools.mcp.server.Options, the one both servers (stdio, HTTP) take" {
    if (!devtools.enabled) return error.SkipZigTest;
    for (try parseBoth(&.{
        "--categoryExperimentalThirdParty",
        "--experimental-vision",
        "--no-source-maps",
        "--javascriptEvaluation=false",
        "--no-file-navigations",
        "--maxNavigationSaved=7",
        "--redact-network-headers",
        "--no-page-id-routing",
        "--no-category-emulation",
        "--categoryMemory=false",
        "--experimentalMemory",
        "--mcp",
    })) |opts| {
        const o: devtools.mcp.server.Options = opts.mcpOptions();
        try testing.expect(o.category_experimental_third_party);
        try testing.expect(o.experimental_vision);
        try testing.expect(!o.source_maps);
        try testing.expect(!o.javascript_evaluation);
        try testing.expect(!o.file_navigations);
        try testing.expectEqual(@as(u32, 7), o.max_navigation_saved);
        try testing.expect(o.redact_network_headers);
        try testing.expect(!o.page_id_routing);
        try testing.expect(!o.categories.emulation);
        try testing.expect(!o.categories.memory);
        try testing.expect(o.categories.input and o.categories.navigation and o.categories.performance and o.categories.network and o.categories.debugging);
        try testing.expect(o.memory_debugging);
        try testing.expect(!o.category_experimental_webmcp);
    }
}

// Lane mcp4: take_screenshot's four tool options (src/config/tool-options.ts
// at b1e35e3ab). They shape a capture, which needs a renderer, except
// --screenshotFormat's default, which take_screenshot's listed schema
// shows (src/tools/screenshot.ts); all four are taken and checked, so a
// configuration copied from chrome-devtools-mcp starts.

test "--screenshotFormat takes jpeg, png or webp; both spellings, = and a separate value" {
    for (try parseBoth(&.{})) |opts| try testing.expect(opts.screenshot_format == null);
    for (try parseBoth(&.{"--screenshotFormat=jpeg"})) |opts| try testing.expectEqualStrings("jpeg", opts.screenshot_format.?);
    for (try parseBoth(&.{ "--screenshot-format", "webp" })) |opts| try testing.expectEqualStrings("webp", opts.screenshot_format.?);
    for (try parseBoth(&.{"--screenshot-format=png"})) |opts| try testing.expectEqualStrings("png", opts.screenshot_format.?);
    // yargs' choices check: anything else is refused with its text.
    inline for (.{ cli.Mode.crane, cli.Mode.repl }) |mode| {
        var bad: []const u8 = "";
        try testing.expectError(error.InvalidScreenshotFormat, cli.parse(mode, &.{"--screenshotFormat=gif"}, &bad));
        try testing.expectEqualStrings("gif", bad);
        var out: std.Io.Writer.Allocating = .init(testing.allocator);
        defer out.deinit();
        try cli.writeOptionsError(&out.writer, "crane", error.InvalidScreenshotFormat, bad, "");
        try testing.expectEqualStrings("crane: Invalid values:\n  Argument: screenshotFormat, Given: \"gif\", Choices: \"jpeg\", \"png\", \"webp\"\n", out.written());
    }
}

test "--screenshotQuality takes an integer 0..100, --screenshotMaxWidth/Height a positive integer, with tool-options.ts's texts" {
    for (try parseBoth(&.{ "--screenshotQuality=0", "--screenshot-max-width", "800", "--screenshotMaxHeight=600" })) |opts| {
        try testing.expectEqual(@as(?u32, 0), opts.screenshot_quality);
        try testing.expectEqual(@as(?u32, 800), opts.screenshot_max_width);
        try testing.expectEqual(@as(?u32, 600), opts.screenshot_max_height);
    }
    for (try parseBoth(&.{ "--screenshot-quality", "100", "--screenshot-max-height=1" })) |opts| {
        try testing.expectEqual(@as(?u32, 100), opts.screenshot_quality);
        try testing.expectEqual(@as(?u32, null), opts.screenshot_max_width);
        try testing.expectEqual(@as(?u32, 1), opts.screenshot_max_height);
    }
    const Refused = struct { flag: []const u8, value: []const u8, err: cli.OptionsError, message: []const u8 };
    const refused = [_]Refused{
        .{ .flag = "--screenshotQuality", .value = "101", .err = error.InvalidScreenshotQuality, .message = "Invalid screenshotQuality 101. Expected an integer between 0 and 100." },
        .{ .flag = "--screenshot-quality", .value = "-1", .err = error.InvalidScreenshotQuality, .message = "Invalid screenshotQuality -1. Expected an integer between 0 and 100." },
        .{ .flag = "--screenshotQuality", .value = "2.5", .err = error.InvalidScreenshotQuality, .message = "Invalid screenshotQuality 2.5. Expected an integer between 0 and 100." },
        .{ .flag = "--screenshotQuality", .value = "abc", .err = error.InvalidScreenshotQuality, .message = "Invalid screenshotQuality NaN. Expected an integer between 0 and 100." },
        .{ .flag = "--screenshotMaxWidth", .value = "0", .err = error.InvalidScreenshotMaxWidth, .message = "Invalid screenshotMaxWidth 0. Expected a positive integer." },
        .{ .flag = "--screenshot-max-width", .value = "1.5", .err = error.InvalidScreenshotMaxWidth, .message = "Invalid screenshotMaxWidth 1.5. Expected a positive integer." },
        .{ .flag = "--screenshotMaxHeight", .value = "-3", .err = error.InvalidScreenshotMaxHeight, .message = "Invalid screenshotMaxHeight -3. Expected a positive integer." },
        .{ .flag = "--screenshot-max-height", .value = "x", .err = error.InvalidScreenshotMaxHeight, .message = "Invalid screenshotMaxHeight NaN. Expected a positive integer." },
    };
    for (refused) |case| {
        inline for (.{ cli.Mode.crane, cli.Mode.repl }) |mode| {
            var bad: []const u8 = "";
            try testing.expectError(case.err, cli.parse(mode, &.{ case.flag, case.value }, &bad));
            try testing.expectEqualStrings(case.value, bad);
            var out: std.Io.Writer.Allocating = .init(testing.allocator);
            defer out.deinit();
            try cli.writeOptionsError(&out.writer, "repl", case.err, bad, "");
            const expected = try std.fmt.allocPrint(testing.allocator, "repl: {s}\n", .{case.message});
            defer testing.allocator.free(expected);
            try testing.expectEqualStrings(expected, out.written());
        }
    }
}

test "--categoryWebauthn and the screenshot options reach devtools.mcp.server.Options" {
    if (!devtools.enabled) return error.SkipZigTest;
    for (try parseBoth(&.{ "--categoryWebauthn", "--screenshotFormat=webp", "--screenshotQuality=50", "--screenshotMaxWidth=800", "--screenshotMaxHeight=600", "--mcp" })) |opts| {
        const o: devtools.mcp.server.Options = opts.mcpOptions();
        try testing.expect(o.category_webauthn);
        try testing.expect(!o.experimental_structured_content);
        try testing.expectEqualStrings("webp", o.screenshot_format.?);
        try testing.expectEqual(@as(?u32, 50), o.screenshot_quality);
        try testing.expectEqual(@as(?u32, 800), o.screenshot_max_width);
        try testing.expectEqual(@as(?u32, 600), o.screenshot_max_height);
    }
}

test "--experimentalStructuredContent reaches devtools.mcp.server.Options (lane mcp4 batch E1)" {
    if (!devtools.enabled) return error.SkipZigTest;
    for (try parseBoth(&.{ "--experimental-structured-content", "--mcp" })) |opts| {
        const o: devtools.mcp.server.Options = opts.mcpOptions();
        try testing.expect(o.experimental_structured_content);
    }
}

// Lane mcp4 F2 ([ruling mcp4-20]): --blockedUrlPattern and --allowedUrlPattern
// (chrome-devtools-mcp v1.13.0 src/config/puppeteer-options.ts): yargs
// string arrays - repeatable, each taking the arguments that follow it up
// to the next flag - checked by validateUrlPatterns (src/utils/url.ts) and
// CONFLICTING_ARGS (src/config/mcp-options.ts). The texts are the
// reference's own, probed on chat.local 12:52 PM ET 2026-12-02
// (wpt-results/lanes/mcp4/evidence/f2-probe-cli-ref.jsonl).

fn urlPatternError(args: []const []const u8) ![]u8 {
    var bad: []const u8 = "";
    const options = try cli.parse(.crane, args, &bad);
    var out: std.Io.Writer.Allocating = .init(testing.allocator);
    errdefer out.deinit();
    if (!try cli.writeUrlPatternError(testing.allocator, &out.writer, "crane", &options)) {
        out.deinit();
        return testing.allocator.dupe(u8, "");
    }
    return out.toOwnedSlice();
}

fn expectUrlPatternError(args: []const []const u8, expected: []const u8) !void {
    const got = try urlPatternError(args);
    defer testing.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

test "--blockedUrlPattern and --allowedUrlPattern: repeatable arrays in both spellings, reaching devtools.mcp.server.Options" {
    if (!devtools.enabled) return error.SkipZigTest;
    for (try parseBoth(&.{ "--blockedUrlPattern", "https://a.test/*", "https://b.test/*", "--blocked-url-pattern=https://c.test/*", "--mcp" })) |opts| {
        const o: devtools.mcp.server.Options = opts.mcpOptions();
        try testing.expectEqual(@as(usize, 3), o.blocked_url_patterns.?.len);
        try testing.expectEqualStrings("https://b.test/*", o.blocked_url_patterns.?[1]);
        try testing.expectEqualStrings("https://c.test/*", o.blocked_url_patterns.?[2]);
        try testing.expect(o.allowed_url_patterns == null);
    }
    for (try parseBoth(&.{ "--allowed-url-pattern", "https://a.test/*", "--allowedUrlPattern=https://d.test/*" })) |opts| {
        const o: devtools.mcp.server.Options = opts.mcpOptions();
        try testing.expectEqual(@as(usize, 2), o.allowed_url_patterns.?.len);
    }
    // A bare --blockedUrlPattern is no list (its coerce: undefined).
    for (try parseBoth(&.{ "--blockedUrlPattern", "--mcp" })) |opts| try testing.expect(opts.mcpOptions().blocked_url_patterns == null);
}

test "--blockedUrlPattern and --allowedUrlPattern: the reference's refusals, word for word" {
    if (!devtools.enabled) return error.SkipZigTest;
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "*://127.0.0.*/*" }, "crane: Invalid --blockedUrlPattern \"*://127.0.0.*/*\": a partial IPv4 wildcard is not enforced on redirects or subresources. Use an exact IPv4 address or a \"*\" wildcard instead.\n");
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "https://h.test/(a|b)" }, "crane: Invalid --blockedUrlPattern \"https://h.test/(a|b)\": a regexp group is not enforced on redirects or subresources. Use an exact value or a \"*\" wildcard instead.\n");
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "*://127.0.0.1::port/*" }, "crane: Invalid --blockedUrlPattern \"*://127.0.0.1::port/*\": a \":name\" named group is not enforced on redirects or subresources. Use an exact value or a \"*\" wildcard instead.\n");
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "http://[" }, "crane: Invalid --blockedUrlPattern \"http://[\": Failed to construct URLPattern\n");
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "/relative/*" }, "crane: Invalid --blockedUrlPattern \"/relative/*\": Failed to construct URLPattern\n");
    try expectUrlPatternError(&.{"--allowedUrlPattern"}, "crane: Invalid --allowedUrlPattern: at least one pattern is required.\n");
    try expectUrlPatternError(&.{ "--allowedUrlPattern", "" }, "crane: Invalid --allowedUrlPattern \"\": Failed to construct URLPattern\n");
    try expectUrlPatternError(&.{ "--allowedUrlPattern", "https://ok.test/*", "--allowedUrlPattern", "*://*.0.0.1/*" }, "crane: Invalid --allowedUrlPattern \"*://*.0.0.1/*\": a partial IPv4 wildcard is not enforced on redirects or subresources. Use an exact IPv4 address or a \"*\" wildcard instead.\n");
    try expectUrlPatternError(&.{ "--blocked-url-pattern", "*://127.0.0.*/*" }, "crane: Invalid --blockedUrlPattern \"*://127.0.0.*/*\": a partial IPv4 wildcard is not enforced on redirects or subresources. Use an exact IPv4 address or a \"*\" wildcard instead.\n");
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "https://a.test/*", "--allowedUrlPattern", "https://b.test/*" }, "crane: Arguments blockedUrlPattern and allowedUrlPattern are mutually exclusive\n");
    // Accepted: nothing written.
    try expectUrlPatternError(&.{ "--blockedUrlPattern", "https://a.test/*" }, "");
    try expectUrlPatternError(&.{"--blockedUrlPattern"}, "");
}
