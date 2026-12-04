//! Lane mcp4 batch F2 ([ruling mcp4-20]): chrome-devtools-mcp v1.13.0's
//! --blockedUrlPattern / --allowedUrlPattern on Crane's MCP server.
//! Enforcement is Puppeteer's (TargetManager #maybeSetupNetworkConditions,
//! bundled in out/Default/gen/src/third_party/index.js): every page session
//! gets Network.emulateNetworkConditionsByRule - a blocklist with the
//! top-level offline and each pattern offline, an allowlist with each
//! pattern online and a "" rule offline. The tools add their own checks:
//! emulate refuses to throttle while patterns are set (McpPage), and
//! loadResource refuses a blocked URL (McpContext, validateUrlNotBlocked).
//! Requests from workers are covered too: the server sends the same rules
//! to each worker target's session, as Puppeteer does, and the worker's own
//! requests follow them (lane cdpworker1 F3b, GH #87;
//! f3_mcp_worker_test.zig).

const std = @import("std");
const testing = std.testing;
const Harness = @import("mcp1_harness.zig").Harness;
const replay = @import("cdpr_replay.zig");
const Site = replay.Site;
const devtools = @import("devtools");
const url_policy = devtools.mcp.url_policy;

fn evaluate(h: *Harness, function: []const u8) ![]const u8 {
    const a = h.arena.allocator();
    const r = try h.tool("evaluate_script", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"function\":{f}}}", .{std.json.fmt(function, .{})}));
    return r.text;
}

fn fetchResult(h: *Harness, path: []const u8) ![]const u8 {
    const a = h.arena.allocator();
    return evaluate(h, try std.fmt.allocPrint(a, "async () => {{ try {{ return String((await fetch('{s}')).status); }} catch (e) {{ return 'ERR'; }} }}", .{path}));
}

fn expectFetch(h: *Harness, path: []const u8, value: []const u8) !void {
    const a = h.arena.allocator();
    const text = try fetchResult(h, path);
    const want = try std.fmt.allocPrint(a, "Script ran on page and returned:\n```json\n\"{s}\"\n```", .{value});
    testing.expectEqualStrings(want, text) catch |err| {
        std.log.err("fetch {s}", .{path});
        return err;
    };
}

fn navigateTo(h: *Harness, site: *const Site, path: []const u8) !void {
    const a = h.arena.allocator();
    var buf: [128]u8 = undefined;
    const r = try h.tool("navigate_page", try std.fmt.allocPrint(a, "{{\"pageId\":1,\"url\":\"{s}\"}}", .{try site.url(&buf, path)}));
    try testing.expect(!r.is_error);
}

test "--blockedUrlPattern: a blocked subresource fails, others load, emulate will not throttle, a blocked script source is refused" {
    var h: Harness = .{ .options = .{ .blocked_url_patterns = &.{ "*://*:*/data.json", "file:///*/mcp4-blocked/*" }, .allow_unrestricted_paths = true } };
    try h.start();
    defer h.stop();
    const site = try Site.start(h.gpa.allocator());
    defer site.stop();
    try navigateTo(&h, site, "/");

    try expectFetch(&h, "/data.json", "ERR");
    try expectFetch(&h, "/app.js", "200");

    const r = try h.tool("emulate", "{\"pageId\":1,\"networkConditions\":\"Slow 3G\"}");
    try testing.expect(r.is_error);
    try testing.expectEqualStrings("Error: Network throttling is not supported when network blocking (allowlist/blocklist) is configured.", r.text);
    // Emulating anything else is not refused.
    try testing.expect(!(try h.tool("emulate", "{\"pageId\":1,\"colorScheme\":\"dark\"}")).is_error);

    // McpContext.loadResource: validateUrlNotBlocked before the read (the
    // file need not exist), inside resolveScriptSource's message. The
    // directory is canonical (no symbolic link on its path - macOS's /tmp is
    // one), as the tool's path check makes every path.
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(testing.io, "mcp4-blocked");
    const dir = try tmp.dir.realPathFileAlloc(testing.io, "mcp4-blocked", h.arena.allocator());
    const source_url = try std.fmt.allocPrint(h.arena.allocator(), "file://{s}/source.js", .{dir});
    const blocked = try h.tool("evaluate_script", try std.fmt.allocPrint(h.arena.allocator(), "{{\"pageId\":1,\"sourcePath\":\"{s}\"}}", .{source_url}));
    try testing.expect(blocked.is_error);
    try testing.expectEqualStrings(try std.fmt.allocPrint(h.arena.allocator(), "Error: Unable to read script source from {s}: Blocked by blocklist: {s}", .{ source_url, source_url }), blocked.text);

    // Frame.goto refuses a URL the rules block, before navigating.
    var buf: [128]u8 = undefined;
    const to = try site.url(&buf, "/data.json");
    const nav = try h.tool("navigate_page", try std.fmt.allocPrint(h.arena.allocator(), "{{\"pageId\":1,\"url\":\"{s}\"}}", .{to}));
    try testing.expect(std.mem.indexOf(u8, nav.text, try std.fmt.allocPrint(h.arena.allocator(), "Unable to navigate in the selected page: Navigation to {s} is blocked by blocklist/allowlist rules.", .{to})) != null);
}

test "--allowedUrlPattern: only the listed URLs load" {
    var h: Harness = .{ .options = .{ .allowed_url_patterns = &.{ "*://*:*/", "*://*:*/app.js" } } };
    try h.start();
    defer h.stop();
    const site = try Site.start(h.gpa.allocator());
    defer site.stop();
    try navigateTo(&h, site, "/");

    try expectFetch(&h, "/app.js", "200");
    try expectFetch(&h, "/data.json", "ERR");
}

test "url_policy: Puppeteer's rules, isUrlAllowed and redactUrlForLogging" {
    const a = testing.allocator;
    var arena_state = std.heap.ArenaAllocator.init(a);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    var blocklist = try url_policy.Policy.init(a, &.{"https://blocked.test/*"}, null);
    defer blocklist.deinit();
    try testing.expectEqualStrings(
        "{\"offline\":true,\"matchedNetworkConditions\":[{\"urlPattern\":\"https://blocked.test/*\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}",
        (try blocklist.ruleParams(arena)).?,
    );
    try testing.expect(!try blocklist.isUrlAllowed(arena, "https://blocked.test/x"));
    try testing.expect(try blocklist.isUrlAllowed(arena, "https://ok.test/x"));
    try testing.expect(try blocklist.isUrlAllowed(arena, "about:blank"));
    try testing.expect(try blocklist.isUrlAllowed(arena, ""));

    var allowlist = try url_policy.Policy.init(a, null, &.{ "https://a.test/*", "https://b.test/*" });
    defer allowlist.deinit();
    try testing.expectEqualStrings(
        "{\"matchedNetworkConditions\":[{\"urlPattern\":\"https://a.test/*\",\"offline\":false,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1},{\"urlPattern\":\"https://b.test/*\",\"offline\":false,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1},{\"urlPattern\":\"\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}",
        (try allowlist.ruleParams(arena)).?,
    );
    try testing.expect(try allowlist.isUrlAllowed(arena, "https://b.test/y"));
    try testing.expect(!try allowlist.isUrlAllowed(arena, "https://c.test/"));

    var none = try url_policy.Policy.init(a, null, null);
    defer none.deinit();
    try testing.expect(try none.ruleParams(arena) == null);

    try testing.expectEqualStrings("https://h.test/p?REDACTED#f", try url_policy.redactUrlForLogging(arena, "https://user:pw@h.test/p?q=1#f"));
    try testing.expectEqualStrings("https://h.test/p#f", try url_policy.redactUrlForLogging(arena, "https://h.test/p#f"));
    try testing.expectEqualStrings("[REDACTED]", try url_policy.redactUrlForLogging(arena, "not a url"));
}
