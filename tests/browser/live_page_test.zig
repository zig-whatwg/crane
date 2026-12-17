//! A Browser on a live page of the local site (site.zig): the browser's own
//! navigations - the address bar (Browser.navigateInPlace), the back and
//! forward buttons (Browser.traverseHistoryByDelta) - and the ones a page
//! makes itself (a link, a form, history.back(), window.open()).
//!
//! These drove the retired console's dot commands until lane norepl1
//! (GitHub #549); the navigation facts they held are kept here, at the
//! Browser. What the console printed of a navigation - "Navigated to <url>
//! (<status>)" for a redirect and a 404, "(same-document)" - is crane's
//! log now (tests/cli/norepl1_page_output_test.zig). The reload button is
//! loadpath1_browser_reload_test.zig's; tabs the host opens are
//! cdph_host_tabs_test.zig's.
const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const Browser = browser_mod.Browser;
const Site = @import("site.zig").Site;

/// How long the loop is run for a page's change before the test gives up:
/// a hang turned into a failure, never a claim about a duration.
const give_up_ms: u64 = 60_000;

/// A Browser on the local site. Not moved once made.
const Fixture = struct {
    site: *Site,
    browser: *Browser,

    fn init(self: *Fixture) !void {
        self.site = try Site.start(testing.allocator);
        errdefer self.site.stop();
        self.browser = try Browser.init(testing.allocator, .{ .snapshot_path = "" });
    }

    fn deinit(self: *Fixture) void {
        self.browser.deinit();
        self.site.stop();
    }

    /// The site's URL for `path`. OWNED (testing.allocator).
    fn url(self: *Fixture, path: []const u8) ![]u8 {
        return self.site.url(testing.allocator, path);
    }

    /// `script` evaluated in the page the Browser shows, as a string. OWNED.
    fn evaluate(self: *Fixture, script: []const u8) ![]u8 {
        const ctx = self.browser.current_context orelse return error.NoContext;
        return ctx.evaluateScriptToString(script, testing.allocator);
    }

    fn expectEval(self: *Fixture, script: []const u8, expected: []const u8) !void {
        const got = try self.evaluate(script);
        defer testing.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    fn run(self: *Fixture, script: []const u8) !void {
        const ctx = self.browser.current_context orelse return error.NoContext;
        try ctx.runScript(script);
    }

    /// Run the loop until `script` evaluates to `expected` in the page the
    /// Browser shows.
    fn waitFor(self: *Fixture, script: []const u8, expected: []const u8) !void {
        const Goal = struct {
            fixture: *Fixture,
            script: []const u8,
            expected: []const u8,
            fn met(context: *anyopaque) bool {
                const goal: *@This() = @ptrCast(@alignCast(context));
                const got = goal.fixture.evaluate(goal.script) catch return false;
                defer testing.allocator.free(got);
                return std.mem.eql(u8, got, goal.expected);
            }
        };
        var goal: Goal = .{ .fixture = self, .script = script, .expected = expected };
        const outcome = try self.browser.spinEventLoopUntil(.{ .context = &goal, .met = Goal.met }, give_up_ms);
        if (outcome != .met) {
            const got = self.evaluate(script) catch try testing.allocator.dupe(u8, "(no page)");
            defer testing.allocator.free(got);
            std.debug.print("{s} never evaluated to {s}; it is {s}\n", .{ script, expected, got });
            return error.TestNeverMet;
        }
    }

    /// The address bar's navigation to the site's `path`, run until the new
    /// document has loaded.
    fn open(self: *Fixture, path: []const u8) !void {
        const target = try self.url(path);
        defer testing.allocator.free(target);
        try self.browser.navigateInPlace(target);
        const loaded = try std.fmt.allocPrint(testing.allocator, "{s} complete", .{target});
        defer testing.allocator.free(loaded);
        try self.waitFor("document.URL + ' ' + document.readyState", loaded);
    }
};

test "the back and forward buttons traverse the tab's session history; at its ends there is nothing to traverse to" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.open("/b.html");
    const tab = f.browser.hostTraversableId() orelse return error.NoTraversable;
    try testing.expect(try f.browser.traverseHistoryByDelta(tab, -1));
    try f.waitFor("document.title", "A");
    try testing.expect(try f.browser.traverseHistoryByDelta(tab, 1));
    try f.waitFor("document.title", "B");
    // No next entry: nothing is queued, and the page stays.
    try testing.expect(!try f.browser.traverseHistoryByDelta(tab, 1));
    try f.expectEval("document.title", "B");
}

test "a link's click, a form's submit and history.back() navigate the tab" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.run("document.getElementById('link').click()");
    try f.waitFor("document.title", "B");

    try f.run("history.back()");
    try f.waitFor("document.title", "A");

    try f.run("document.getElementById('form').submit()");
    try f.waitFor("document.title", "submitted");
    try f.expectEval("document.getElementById('posted').textContent", "q=hello");
}

test "the URL a page-started navigation goes to is readable while it is under way" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    const b = try f.url("/b.html");
    defer testing.allocator.free(b);
    const tab = f.browser.hostTraversableId().?;
    try testing.expect(f.browser.traversableState(tab).?.navigating_to == null);

    const script = try std.fmt.allocPrint(testing.allocator, "location.href = '{s}'; 'started'", .{b});
    defer testing.allocator.free(script);
    const started = try f.evaluate(script);
    defer testing.allocator.free(started);
    const state = f.browser.traversableState(tab).?;
    try testing.expect(state.navigating);
    try testing.expectEqualStrings(b, state.navigating_to orelse return error.TestNoNavigationUrl);
}

test "the address bar's navigation to a fragment of the page changes the URL in the same document" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.run("window.marker = 1");
    const target = try f.url("/a.html#part");
    defer testing.allocator.free(target);
    try f.browser.navigateInPlace(target);
    try f.waitFor("location.hash", "#part");
    // The same Window: what the page had is still there.
    try f.expectEval("String(window.marker)", "1");
}

test "window.open's popup is a top-level traversable of its own: made by the page, its opener the tab that opened it" {
    var f: Fixture = undefined;
    try f.init();
    defer f.deinit();
    try f.open("/a.html");
    try f.run("window.open('/popup.html')");
    const Goal = struct {
        browser: *Browser,
        fn met(context: *anyopaque) bool {
            const goal: *@This() = @ptrCast(@alignCast(context));
            const list = goal.browser.traversables(testing.allocator) catch return false;
            defer Browser.freeTraversables(testing.allocator, list);
            return list.len == 2 and std.mem.eql(u8, list[1].title, "Popup");
        }
    };
    var goal: Goal = .{ .browser = f.browser };
    try testing.expectEqual(Browser.SpinOutcome.met, try f.browser.spinEventLoopUntil(.{ .context = &goal, .met = Goal.met }, give_up_ms));
    const list = try f.browser.traversables(testing.allocator);
    defer Browser.freeTraversables(testing.allocator, list);
    try testing.expectEqualStrings("A", list[0].title);
    try testing.expectEqual(browser_mod.host_events.MadeBy.page, list[1].made_by);
    try testing.expectEqual(@as(?u64, list[0].id), list[1].opener);
    try testing.expect(list[0].made_by != .page);
}
