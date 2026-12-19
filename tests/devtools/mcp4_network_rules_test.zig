//! Lane mcp4 batch F1 ([ruling mcp4-16]; queue 112, GH #35): CDP
//! Network.emulateNetworkConditionsByRule as Chrome 157 answers it
//! (content/browser/devtools/protocol/network_handler.cc
//! EmulateNetworkConditionsByRule; services/network/throttling/
//! throttling_controller.cc), measured by the raw-CDP probe
//! (tmp/probes/mcp4-netrules, Chrome for Testing 157 on chat.local, 2:14 AM
//! ET 2026-12-02):
//! - each rule's urlPattern is a URLPattern constructor string with no base
//!   URL and no regexp group (url_pattern::SimpleUrlPatternMatcher), else
//!   InvalidParams `Pattern "<p>" failed to parse as a URLPattern.`, and no
//!   rule of the call is installed;
//! - latency is not checked;
//! - a top-level `offline` replaces each rule's own flag and reaches no
//!   request no rule matches;
//! - a named group matches one path segment;
//! - Page.navigate to a URL an offline rule matches answers
//!   net::ERR_INTERNET_DISCONNECTED.

const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const replay = @import("cdpr_replay.zig");
const Site = replay.Site;
const cdp = @import("cdp_client.zig");
const browser_mod = @import("browser");
const devtools = @import("devtools");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = replay.LeakChecked;

const CdpPage = struct {
    host: *BrowserHost,
    tab: Browser.TabId,
    server: *devtools.Server,
    client: *cdp.Client,
    session: []u8,
    allocator: std.mem.Allocator,

    fn open(allocator: std.mem.Allocator, url: []const u8) !CdpPage {
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tab = try host.createTab(.{});
        const loaded = try host.navigate(allocator, tab, url, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
        allocator.free(loaded);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buf: [96]u8 = undefined;
        const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buf, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
        errdefer client.close();
        var targets = try client.call("Target.getTargets", "{}", "");
        defer targets.deinit();
        const infos = cdp.at(targets.value, "result.targetInfos").?.array.items;
        if (infos.len == 0) return error.NoTarget;
        var params_buf: [128]u8 = undefined;
        var attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buf, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(infos[infos.len - 1], "targetId").?}), "");
        defer attached.deinit();
        const session = try allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId").?);
        return .{ .host = host, .tab = tab, .server = server, .client = client, .session = session, .allocator = allocator };
    }

    fn close(self: *CdpPage) void {
        self.allocator.free(self.session);
        self.client.close();
        self.server.stop();
        self.host.stop();
    }

    /// The fetch of each path: its status, or "ERR".
    fn statuses(self: *CdpPage, paths: []const []const u8) ![]u8 {
        var list: std.ArrayList(u8) = .empty;
        defer list.deinit(self.allocator);
        for (paths, 0..) |p, i| {
            if (i > 0) try list.appendSlice(self.allocator, ",");
            const expr = try std.fmt.allocPrint(self.allocator, "fetch({f}).then(r => String(r.status), () => 'ERR')", .{std.json.fmt(p, .{})});
            defer self.allocator.free(expr);
            const params = try std.fmt.allocPrint(self.allocator, "{{\"expression\":{f},\"awaitPromise\":true,\"returnByValue\":true}}", .{std.json.fmt(expr, .{})});
            defer self.allocator.free(params);
            var resp = try self.client.call("Runtime.evaluate", params, self.session);
            defer resp.deinit();
            try list.appendSlice(self.allocator, cdp.stringAt(resp.value, "result.result.value") orelse "?");
        }
        return list.toOwnedSlice(self.allocator);
    }

    fn byRule(self: *CdpPage, params: []const u8) !std.json.Parsed(std.json.Value) {
        return self.client.call("Network.emulateNetworkConditionsByRule", params, self.session);
    }
};

fn expectStatuses(page: *CdpPage, paths: []const []const u8, expected: []const u8) !void {
    const got = try page.statuses(paths);
    defer page.allocator.free(got);
    try testing.expectEqualStrings(expected, got);
}

fn expectOk(page: *CdpPage, params: []const u8) !void {
    var r = try page.byRule(params);
    defer r.deinit();
    if (cdp.at(r.value, "error")) |e| {
        std.log.err("{s}: {f}", .{ params, std.json.fmt(e, .{}) });
        return error.TestUnexpectedResult;
    }
}

fn expectParseError(page: *CdpPage, params: []const u8, message: []const u8) !void {
    var r = try page.byRule(params);
    defer r.deinit();
    try testing.expectEqual(@as(i64, -32602), cdp.at(r.value, "error.code").?.integer);
    try testing.expectEqualStrings(message, cdp.stringAt(r.value, "error.message").?);
}

test "CDP emulateNetworkConditionsByRule: URLPattern rules, Chrome's parse error, the top-level offline and navigate's errorText" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    const site = try Site.start(allocator);
    defer site.stop();
    var url_buf: [128]u8 = undefined;
    const root_url = try site.url(&url_buf, "/");
    var origin_buf: [64]u8 = undefined;
    const origin = try site.url(&origin_buf, "");

    var page = try CdpPage.open(allocator, root_url);
    defer page.close();
    var r = try page.client.call("Network.enable", "{}", page.session);
    r.deinit();
    r = try page.client.call("Runtime.enable", "{}", page.session);
    r.deinit();

    // A relative pattern, a glob and a regexp group are no URLPattern of
    // Chrome's simple matcher.
    try expectParseError(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"/relative/*\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}", "Pattern \"/relative/*\" failed to parse as a URLPattern.");
    try expectParseError(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*data.json\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}", "Pattern \"*data.json\" failed to parse as a URLPattern.");
    try expectParseError(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/(a|b)\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}", "Pattern \"*://*:*/(a|b)\" failed to parse as a URLPattern.");

    // All or nothing: the valid first rule is not installed either.
    try expectParseError(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/data.json\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1},{\"urlPattern\":\"(\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}", "Pattern \"(\" failed to parse as a URLPattern.");
    try expectStatuses(&page, &.{"/data.json"}, "200");

    // No latency check.
    try expectOk(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"\",\"latency\":-1,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}");

    // A URLPattern rule.
    try expectOk(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/data.json\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}");
    try expectStatuses(&page, &.{ "/data.json", "/app.js" }, "ERR,200");

    // The top-level offline replaces each rule's flag, and only matched
    // requests are affected.
    try expectOk(&page, "{\"offline\":true,\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/app.js\",\"offline\":false,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}");
    try expectStatuses(&page, &.{ "/app.js", "/data.json" }, "ERR,200");
    try expectOk(&page, "{\"offline\":false,\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/app.js\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}");
    try expectStatuses(&page, &.{ "/app.js", "/data.json" }, "200,200");
    try expectOk(&page, "{\"offline\":true,\"matchedNetworkConditions\":[]}");
    try expectStatuses(&page, &.{"/data.json"}, "200");

    // A named group matches one path segment.
    const named = try std.fmt.allocPrint(allocator, "{{\"matchedNetworkConditions\":[{{\"urlPattern\":\"{s}/:seg\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}}]}}", .{origin});
    defer allocator.free(named);
    try expectOk(&page, named);
    try expectStatuses(&page, &.{ "/data.json", "/" }, "ERR,200");

    // Page.navigate to a URL an offline rule matches.
    try expectOk(&page, "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/gone*\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}");
    var nav_url_buf: [128]u8 = undefined;
    const nav_params = try std.fmt.allocPrint(allocator, "{{\"url\":\"{s}\"}}", .{try site.url(&nav_url_buf, "/gone/page")});
    defer allocator.free(nav_params);
    var nav = try page.client.call("Page.navigate", nav_params, page.session);
    defer nav.deinit();
    try testing.expectEqualStrings("net::ERR_INTERNET_DISCONNECTED", cdp.stringAt(nav.value, "result.errorText") orelse "(none)");
}

// Lane mcp4 F1-follow-up ([ruling mcp4-F1b]): rules a page session sets
// take effect only while its Network domain is enabled, and
// Network.disable clears them - Chrome 157 (raw-CDP probe
// tmp/probes/mcp4-workers/result-3.txt, "side" steps, 9:40 AM ET
// 2026-12-03): rules before enable, fetch 200; after Network.enable, without
// sending them again, ERR; after disable then enable, 200.
test "CDP emulateNetworkConditionsByRule: the rules apply only while Network is enabled, and Network.disable clears them" {
    var gpa = LeakChecked.init;
    defer testing.expectEqual(.ok, gpa.deinit()) catch {};
    const allocator = gpa.allocator();

    const site = try Site.start(allocator);
    defer site.stop();
    var url_buf: [128]u8 = undefined;
    const root_url = try site.url(&url_buf, "/");

    var page = try CdpPage.open(allocator, root_url);
    defer page.close();
    var r = try page.client.call("Runtime.enable", "{}", page.session);
    r.deinit();

    const rule = "{\"matchedNetworkConditions\":[{\"urlPattern\":\"*://*:*/data.json\",\"offline\":true,\"latency\":0,\"downloadThroughput\":-1,\"uploadThroughput\":-1}]}";
    try expectOk(&page, rule);
    try expectStatuses(&page, &.{"/data.json"}, "200");

    r = try page.client.call("Network.enable", "{}", page.session);
    r.deinit();
    try expectStatuses(&page, &.{ "/data.json", "/app.js" }, "ERR,200");

    r = try page.client.call("Network.disable", "{}", page.session);
    r.deinit();
    try expectStatuses(&page, &.{"/data.json"}, "200");
    r = try page.client.call("Network.enable", "{}", page.session);
    r.deinit();
    try expectStatuses(&page, &.{"/data.json"}, "200");

    // Set while enabled: at once.
    try expectOk(&page, rule);
    try expectStatuses(&page, &.{"/data.json"}, "ERR");
}
