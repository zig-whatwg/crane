//! A BrowserHost on the local site (site.zig), driven as an embedder drives
//! one - the C API, WebDriver, CDP: the address bar's navigation
//! (BrowserHost.navigate, user involvement "browser UI"), the reload button
//! (BrowserHost.reload), and an evaluation in the tab whose promise is
//! awaited (BrowserHost.evaluate, BiDi script.evaluate awaitPromise; CDP
//! Runtime.evaluate's). The tests that drove the retired console's `.open`
//! and its awaited input reach the page this way (lane norepl1, GitHub
//! #549).
const std = @import("std");
const give_up = @import("give_up");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const BrowserHost = browser_mod.BrowserHost;
const Site = @import("site.zig").Site;

/// How long a navigation or an evaluation is waited for before the test
/// gives up: a hang turned into a failure, never a claim about a duration.
const give_up_ms: u64 = 60_000;

pub const SiteHost = struct {
    site: *Site,
    host: *BrowserHost,
    /// The Browser's first tab.
    tab: Browser.TabId,

    pub fn start() !SiteHost {
        const site = try Site.start(testing.allocator);
        errdefer site.stop();
        const host = try BrowserHost.start(testing.allocator, .{});
        errdefer host.stop();
        const tabs = try host.listTabs(testing.allocator);
        defer Browser.freeTabs(testing.allocator, tabs);
        return .{ .site = site, .host = host, .tab = tabs[0].id };
    }

    pub fn stop(self: *SiteHost) void {
        self.host.stop();
        self.site.stop();
    }

    /// The site's URL for `path`, OWNED (testing.allocator).
    pub fn url(self: *const SiteHost, path: []const u8) ![]u8 {
        return self.site.url(testing.allocator, path);
    }

    /// The address bar's navigation of the tab to the site's `path`, waited
    /// for until the new document has loaded.
    pub fn open(self: *SiteHost, path: []const u8) !void {
        const target = try self.url(path);
        defer testing.allocator.free(target);
        const now = try self.host.navigate(testing.allocator, self.tab, target, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up_ms) });
        testing.allocator.free(now);
    }

    /// The reload button, waited for until the page has loaded again.
    pub fn reload(self: *SiteHost) !void {
        const now = try self.host.reload(testing.allocator, self.tab, .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up_ms) });
        testing.allocator.free(now);
    }

    /// `source` evaluated in the tab, its promise awaited: the value's BiDi
    /// RemoteValue JSON, OWNED (testing.allocator). What it threw fails the
    /// test, printed.
    pub fn evaluate(self: *SiteHost, source: []const u8) ![]u8 {
        const result = try self.host.evaluate(testing.allocator, self.tab, source, .{ .await_promise = true }, give_up.hostCall(give_up_ms));
        if (result.kind != .success) {
            std.debug.print("{s} threw: {s}\n", .{ source, result.json });
            result.deinit(testing.allocator);
            return error.TestEvaluationThrew;
        }
        return result.json;
    }

    /// Expect `source` to evaluate to the string `expected`.
    pub fn expectString(self: *SiteHost, source: []const u8, expected: []const u8) !void {
        const json = try self.evaluate(source);
        defer testing.allocator.free(json);
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, json, .{});
        defer parsed.deinit();
        const value = if (parsed.value == .object) parsed.value.object.get("value") else null;
        if (value == null or value.? != .string) {
            std.debug.print("{s} is no string: {s}\n", .{ source, json });
            return error.TestNotAString;
        }
        try testing.expectEqualStrings(expected, value.?.string);
    }
};
