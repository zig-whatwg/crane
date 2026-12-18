//! Page.getNavigationHistory's entry ids and transition types after each
//! kind of navigation, as Chrome lists them (GH #450, lane cdp450).
//!
//! Chrome for Testing 160.0.8195.19 (@5a8465c2f0d8), headless, driven over
//! raw CDP, each case in a tab of its own made by Target.createTarget
//! (wpt-results/lanes/cdp450/evidence/probe/probe.mjs -> chrome160.txt, and
//! chrome160-b.txt for popup, chrome160-d.txt for crash, chrome160-e.txt for
//! subframe and subframe-replace). Each step's history
//! prints as "current <index>" and one line per entry: "<eN> <transition>
//! <url> typed=<userTypedURL> title=<title>", the ids numbered by first
//! appearance within the case, the site's origin as {site}. This test runs
//! the same steps on the same pages against Crane and compares the record.
//!
//! What Chrome's lists come from (Chromium 5a8465c2f0d8):
//! - an entry's id is its NavigationEntryImpl's unique id
//!   (content/browser/renderer_host/navigation_entry_impl.cc,
//!   CreateUniqueEntryID), its transition the entry's core page transition
//!   (content/browser/devtools/protocol/page_handler.cc, GetNavigationHistory
//!   and TransitionTypeName);
//! - a tab Target.createTarget opens navigates as AUTO_TOPLEVEL
//!   (chrome/browser/devtools/chrome_devtools_manager_delegate.cc,
//!   ChromeDevToolsManagerDelegate::CreateNewTarget);
//! - a same-document replacement - history.replaceState, location.replace
//!   to a fragment - is an EXISTING_ENTRY navigation that reuses the last
//!   committed entry, its id and its transition kept
//!   (content/browser/renderer_host/navigation_controller_impl.cc,
//!   ClassifyNavigation and RendererDidNavigateToExistingEntry); a
//!   cross-document replacement is a new entry in its place;
//! - Page.reload marks the entry RELOAD (NavigationControllerImpl::Reload);
//!   a reload the page starts (location.reload(), history.go(0)) keeps it;
//! - Page.navigate's transitionType names the entry's transition, with
//!   address_bar a qualifier on LINK and other TYPED (PageHandler::Navigate).

const std = @import("std");
const testing = std.testing;
const browser = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const platform = @import("platform");
const site_mod = @import("cdp450_site.zig");

const Parsed = std.json.Parsed(std.json.Value);

const mb = 1024 * 1024;
/// The renderers' heap limit: the crash case's runaway reaches it quickly.
const memory_limit = 48 * mb;
/// The crash case's runaway, as a command in flight at the crash
/// (crash420_reload_after_crash_test.zig's).
const runaway_params = "{\"expression\":\"function step() { return Promise.resolve().then(step) } step(); 1; new Promise(() => {})\",\"awaitPromise\":true}";

/// How many times a step reads the history before it takes what it has
/// (each read 20 ms after the last): the give-up limit of a step whose
/// history never becomes Chrome's.
const history_reads = 150;
/// How many times a step that loads a document checks for it.
const load_checks = 500;

/// A default Browser, a server whose contexts run two renderers with the
/// small heap limit, and one client on the browser target (crash420's
/// fixture).
const Fixture = struct {
    allocator: std.mem.Allocator,
    profile: *browser.Profile,
    host: *browser.BrowserHost,
    server: *devtools.Server,
    client: *cdp.Client,

    fn start(allocator: std.mem.Allocator) !*Fixture {
        const self = try allocator.create(Fixture);
        errdefer allocator.destroy(self);
        const profile = try browser.Profile.create(allocator, .{});
        errdefer profile.release();
        const config: browser.BrowserConfig = .{ .profile = profile, .js_memory_limit = memory_limit };
        const host = try browser.BrowserHost.start(allocator, config);
        errdefer host.stop();
        var context_config = config;
        context_config.profile = null;
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host, .default_profile = profile, .renderer_limit = 2, .context_config = context_config });
        errdefer server.stop();
        var path_buffer: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
        const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
        errdefer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;
        self.* = .{ .allocator = allocator, .profile = profile, .host = host, .server = server, .client = client };
        return self;
    }

    fn stop(self: *Fixture) void {
        self.client.close();
        self.server.stop();
        self.host.stop();
        self.profile.release();
        self.allocator.destroy(self);
    }
};

/// One case's tab and its record, as probe.mjs's Tab keeps them.
const Probe = struct {
    arena: std.mem.Allocator,
    client: *cdp.Client,
    origin: []const u8,
    /// Chrome's record of the case, read a step at a time: how long a step
    /// waits for its history.
    expected: []const u8,
    cursor: usize = 0,
    target: []const u8 = "",
    session: []const u8 = "",
    /// Entry ids in the order first seen: an id prints as "e<index>".
    ids: std.ArrayList(i64) = .empty,
    /// The ids of the last history read, in list order.
    last_ids: std.ArrayList(i64) = .empty,
    record: std.ArrayList(u8) = .empty,

    fn line(self: *Probe, comptime format: []const u8, args: anytype) !void {
        if (self.record.items.len > 0) try self.record.append(self.arena, '\n');
        try self.record.print(self.arena, format, args);
    }

    /// `text` with the site's origin as {site}.
    fn site(self: *Probe, text: []const u8) ![]const u8 {
        return std.mem.replaceOwned(u8, self.arena, text, self.origin, "{site}");
    }

    /// `pattern` with {site} as the site's origin.
    fn url(self: *Probe, pattern: []const u8) ![]const u8 {
        return std.mem.replaceOwned(u8, self.arena, pattern, "{site}", self.origin);
    }

    /// Forget the events the calls queued: nothing here reads them but
    /// `waitTarget`, which reads them as they come.
    fn dropEvents(self: *Probe) void {
        for (self.client.queued.items) |text| self.client.allocator.free(text);
        self.client.queued.clearRetainingCapacity();
    }

    fn call(self: *Probe, method: []const u8, params: []const u8, session: []const u8) !Parsed {
        const answer = try self.client.call(method, params, session);
        self.dropEvents();
        return answer;
    }

    /// Target.createTarget with `params`, attached with a flat session,
    /// Page and Runtime enabled.
    fn open(self: *Probe, params: []const u8) !void {
        const made = try self.call("Target.createTarget", params, "");
        defer made.deinit();
        try self.attach(cdp.stringAt(made.value, "result.targetId") orelse return error.NoTarget);
    }

    fn attach(self: *Probe, target: []const u8) !void {
        self.target = try self.arena.dupe(u8, target);
        const params = try std.fmt.allocPrint(self.arena, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target});
        const attached = try self.call("Target.attachToTarget", params, "");
        defer attached.deinit();
        self.session = try self.arena.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached);
        (try self.call("Page.enable", "{}", self.session)).deinit();
        (try self.call("Runtime.enable", "{}", self.session)).deinit();
    }

    fn close(self: *Probe) void {
        const params = std.fmt.allocPrint(self.arena, "{{\"targetId\":\"{s}\"}}", .{self.target}) catch return;
        const closed = self.call("Target.closeTarget", params, "") catch return;
        closed.deinit();
    }

    /// `expression`'s value on the tab, as a string ("" for none).
    fn value(self: *Probe, expression: []const u8) ![]const u8 {
        const params = try std.fmt.allocPrint(self.arena, "{{\"expression\":{f},\"returnByValue\":true}}", .{std.json.fmt(expression, .{})});
        const answer = try self.call("Runtime.evaluate", params, self.session);
        defer answer.deinit();
        return self.arena.dupe(u8, cdp.stringAt(answer.value, "result.result.value") orelse "");
    }

    /// Wait until `expression` gives `expected`: at most `load_checks`
    /// checks. False when it never did.
    fn until(self: *Probe, expression: []const u8, expected: []const u8) !bool {
        for (0..load_checks) |_| {
            if (std.mem.eql(u8, try self.value(expression), expected)) return true;
            std.Io.sleep(std.testing.io, .fromMilliseconds(20), .awake) catch {};
        }
        return false;
    }

    /// Chrome's next block for step `what` ("-- <what>\n...", up to the
    /// next "-- " line), or null when the record has none.
    fn expectedBlock(self: *Probe, what: []const u8) ?[]const u8 {
        const header = std.fmt.allocPrint(self.arena, "-- {s}\n", .{what}) catch return null;
        const rest = self.expected[self.cursor..];
        const at = if (std.mem.startsWith(u8, rest, header)) 0 else (std.mem.indexOf(u8, rest, std.fmt.allocPrint(self.arena, "\n{s}", .{header}) catch return null) orelse return null) + 1;
        const start = self.cursor + at;
        const end = if (std.mem.indexOfPos(u8, self.expected, start + header.len, "\n-- ")) |e| e else self.expected.len;
        self.cursor = end;
        return self.expected[start..end];
    }

    /// Page.getNavigationHistory as the block for step `what`: read until it
    /// is Chrome's block, at most `history_reads` times, then kept.
    fn history(self: *Probe, what: []const u8) !void {
        const expected = self.expectedBlock(what);
        var text: []const u8 = "";
        var ids: std.ArrayList(i64) = .empty;
        for (0..history_reads) |_| {
            text = try self.read(what, &ids);
            if (expected == null) break;
            if (std.mem.eql(u8, text, expected.?)) break;
            std.Io.sleep(std.testing.io, .fromMilliseconds(20), .awake) catch {};
        }
        // The ids this block shows are now seen.
        for (ids.items) |id| {
            if (std.mem.indexOfScalar(i64, self.ids.items, id) == null) try self.ids.append(self.arena, id);
        }
        self.last_ids = ids;
        try self.line("{s}", .{text});
    }

    /// One read of the history, rendered as Chrome's block; `ids` gets its
    /// entries' ids. An id not seen before is labelled as if it were seen
    /// now.
    fn read(self: *Probe, what: []const u8, ids: *std.ArrayList(i64)) ![]const u8 {
        ids.clearRetainingCapacity();
        const answer = try self.call("Page.getNavigationHistory", "{}", self.session);
        defer answer.deinit();
        var out: std.Io.Writer.Allocating = .init(self.arena);
        try out.writer.print("-- {s}\n", .{what});
        if (cdp.at(answer.value, "error")) |e| {
            try out.writer.print("error {d} {s}", .{ (cdp.at(e, "code") orelse std.json.Value{ .integer = 0 }).integer, cdp.stringAt(e, "message") orelse "" });
            return out.written();
        }
        const result = cdp.at(answer.value, "result").?;
        var current = result.object.get("currentIndex").?.integer;
        var entries = result.object.get("entries").?.array.items;
        // Chrome's startup entry set apart (mcp1_history_test.zig
        // startupEntry; lesson testing-chromes-first-tab-has-navigated-its-
        // startup-url): a tab opened at about:blank has navigated it in
        // Chrome, which pushes the next navigation after it, where Firefox,
        // Safari, HTML and Crane replace the initial about:blank.
        if (entries.len > 1 and current != 0 and
            std.mem.eql(u8, cdp.stringAt(entries[0], "transitionType") orelse "", "auto_toplevel") and
            std.mem.eql(u8, cdp.stringAt(entries[0], "url") orelse "", "about:blank"))
        {
            entries = entries[1..];
            current -= 1;
        }
        try out.writer.print("current {d}", .{current});
        var fresh: usize = 0;
        for (entries) |entry| {
            const id = entry.object.get("id").?.integer;
            try ids.append(self.arena, id);
            const label = if (std.mem.indexOfScalar(i64, self.ids.items, id)) |i| i else blk: {
                fresh += 1;
                break :blk self.ids.items.len + fresh - 1;
            };
            try out.writer.print("\ne{d} {s} {s} typed={s} title={s}", .{
                label,
                cdp.stringAt(entry, "transitionType") orelse "?",
                try self.site(cdp.stringAt(entry, "url") orelse "?"),
                try self.site(cdp.stringAt(entry, "userTypedURL") orelse "?"),
                try self.site(cdp.stringAt(entry, "title") orelse "?"),
            });
        }
        return out.written();
    }

    /// The id of the last history's entry `index`.
    fn idAt(self: *Probe, index: usize) i64 {
        return self.last_ids.items[index];
    }

    const Wait = union(enum) {
        none,
        /// The step makes a new top-level document: wait for it to load.
        load,
        /// Wait until the expression gives the string.
        value: struct { []const u8, []const u8 },
    };

    /// One step: `method` with `params` ({site} for the origin) on the tab,
    /// its error recorded as probe.mjs records it, the wait, then the
    /// history.
    fn step(self: *Probe, what: []const u8, method: []const u8, params: []const u8, wait: Wait) !void {
        // The document the step leaves is marked, so the wait knows a new
        // one; a marked document the back/forward cache shows again drops
        // its mark at its pageshow (persisted) - since lane bfh1 (GitHub
        // #534) a tab the host made keeps its pages, as a popup does.
        if (wait == .load) (try self.call("Runtime.evaluate", "{\"expression\":\"window.__cdp450 = 1; addEventListener('pageshow', (e) => { if (e.persisted) delete window.__cdp450; })\"}", self.session)).deinit();
        const answer = try self.call(method, try self.url(params), self.session);
        defer answer.deinit();
        if (cdp.at(answer.value, "error")) |e| {
            try self.line("-- {s}: error {d} {s}", .{ what, (cdp.at(e, "code") orelse std.json.Value{ .integer = 0 }).integer, cdp.stringAt(e, "message") orelse "" });
        } else if (cdp.at(answer.value, "result.exceptionDetails")) |details| {
            try self.line("-- {s}: exception {s}", .{ what, cdp.stringAt(details, "exception.description") orelse cdp.stringAt(details, "text") orelse "?" });
        }
        switch (wait) {
            .none => {},
            .load => _ = try self.until("String(window.__cdp450 === undefined && document.readyState === 'complete')", "true"),
            .value => |v| _ = try self.until(v[0], v[1]),
        }
        try self.history(what);
    }

    /// `step` with a page script.
    fn run(self: *Probe, what: []const u8, expression: []const u8, wait: Wait) !void {
        const params = try std.fmt.allocPrint(self.arena, "{{\"expression\":{f}}}", .{std.json.fmt(expression, .{})});
        try self.step(what, "Runtime.evaluate", params, wait);
    }

    /// `step` with Page.navigate to `pattern` ({site}), with
    /// `transition_type` when given.
    fn navigate(self: *Probe, what: []const u8, pattern: []const u8, transition_type: ?[]const u8, wait: Wait) !void {
        const to = try self.url(pattern);
        const params = if (transition_type) |t|
            try std.fmt.allocPrint(self.arena, "{{\"url\":{f},\"transitionType\":\"{s}\"}}", .{ std.json.fmt(to, .{}), t })
        else
            try std.fmt.allocPrint(self.arena, "{{\"url\":{f}}}", .{std.json.fmt(to, .{})});
        try self.step(what, "Page.navigate", params, wait);
    }

    /// A tab made with Target.createTarget at `pattern` ({site}), its page
    /// loaded, then its history as step `what`.
    fn openAt(self: *Probe, pattern: []const u8, what: []const u8) !void {
        const to = try self.url(pattern);
        try self.open(try std.fmt.allocPrint(self.arena, "{{\"url\":{f}}}", .{std.json.fmt(to, .{})}));
        const loaded = try std.fmt.allocPrint(self.arena, "String(location.href === {f} && document.readyState === 'complete')", .{std.json.fmt(to, .{})});
        _ = try self.until(loaded, "true");
        try self.history(what);
    }
};

/// Where Crane's record differs from Chrome's by design: in case `case`,
/// Chrome's line `chrome` reads `crane` (each one present in Chrome's record).
///
/// F3 ([ruling bfh1-14], lane bfh1, GitHub #534): after a location.replace
/// replaced the entry the document two was left from, history.back() to its
/// other entry e1 shows the kept document again - HTML's "apply the history
/// step", as Firefox 162 does - whose title stays "two"; Chrome 160 (and
/// Chrome 157, "BrowsingInstanceNotSwapped") and Safari 27.3 load a new
/// document from two-r.html, titled "two-r" (lane bfh1's probe:
/// wpt-results/lanes/bfh1/evidence/cdp-restore-probe/result-entries-chrome-1.txt,
/// result-entries-webdriver-3.txt).
const crane_differs = [_]struct { case: []const u8, chrome: []const u8, crane: []const u8 }{
    .{ .case = "replaceState", .chrome = "e1 typed {site}/two-r.html typed={site}/two.html title=two-r", .crane = "e1 typed {site}/two-r.html typed={site}/two.html title=two" },
    .{ .case = "replaceState", .chrome = "e1 typed {site}/two-rr.html typed={site}/two.html title=two-r", .crane = "e1 typed {site}/two-rr.html typed={site}/two.html title=two" },
};

/// Chrome's record of case `name` with Crane's own lines (`crane_differs`)
/// in place of Chrome's.
fn craneRecord(arena: std.mem.Allocator, name: []const u8, chrome: []const u8) ![]const u8 {
    var record = chrome;
    for (crane_differs) |d| {
        if (!std.mem.eql(u8, d.case, name)) continue;
        if (std.mem.indexOf(u8, record, d.chrome) == null) return error.CraneDifferenceNotInChromeRecord;
        record = try std.mem.replaceOwned(u8, arena, record, d.chrome, d.crane);
    }
    return record;
}

/// Run case `name`: its steps (`steps`) against Crane, its record compared
/// with Chrome's (`chrome_160`), Crane's own lines in place (`crane_differs`).
fn runCase(name: []const u8, steps: *const fn (*Probe, *Fixture) anyerror!void) !void {
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    (try f.client.call("Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    var origin_buffer: [64]u8 = undefined;
    const chrome = for (chrome_160) |case| {
        if (std.mem.eql(u8, case[0], name)) break case[1];
    } else return error.NoChromeRecord;
    const expected = try craneRecord(arena, name, chrome);
    var probe: Probe = .{ .arena = arena, .client = f.client, .origin = try arena.dupe(u8, try site.origin(&origin_buffer)), .expected = expected };
    try steps(&probe, f);
    probe.close();
    try testing.expectEqualStrings(expected, probe.record.items);
}

test "createTarget with a URL: the tab's first entry is auto_toplevel, a Page.navigate after it typed" {
    try runCase("createTarget-url", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget {url: one}");
            try p.navigate("Page.navigate two", "{site}/two.html", null, .load);
        }
    }.steps);
}

test "createTarget at about:blank, and with an empty URL: the about:blank entry is auto_toplevel; the navigation after it is typed (Chrome's pushed startup entry set apart)" {
    try runCase("createTarget-blank", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.open("{\"url\":\"about:blank\"}");
            try p.history("createTarget {url: about:blank}");
            try p.navigate("Page.navigate one", "{site}/one.html", null, .load);
        }
    }.steps);
    try runCase("createTarget-empty", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.open("{\"url\":\"\"}");
            try p.history("createTarget {url: \"\"}");
            try p.navigate("Page.navigate one", "{site}/one.html", null, .load);
        }
    }.steps);
}

test "history.replaceState and a same-document location.replace keep the entry's id and transition; a cross-document location.replace is a new entry; Page.reload marks the entry reload" {
    try runCase("replaceState", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.run("replaceState on the first entry (url)", "history.replaceState(null, \"\", \"/one-r.html\")", .none);
            try p.navigate("Page.navigate two", "{site}/two.html", null, .load);
            try p.run("replaceState state only", "history.replaceState({ a: 1 }, \"\")", .none);
            try p.run("replaceState url", "history.replaceState(null, \"\", \"/two-r.html\")", .none);
            try p.run("pushState /p", "history.pushState(null, \"\", \"/p.html\")", .none);
            try p.run("replaceState on the pushed entry", "history.replaceState(null, \"\", \"/p-r.html\")", .none);
            try p.run("location.replace #frag (same-document replace)", "location.replace(\"#frag\")", .none);
            try p.run("location.replace three (cross-document replace)", try p.url("location.replace(\"{site}/three.html\")"), .load);
            try p.step("Page.reload", "Page.reload", "{}", .load);
            try p.run("replaceState after the reload", "history.replaceState(null, \"\", \"/three-r.html\")", .none);
            try p.run("history.back", "history.back()", .load);
            // F3 ([ruling bfh1-14]): the document two, kept when the
            // replace of its entry p-r.html#frag navigated it away, is shown
            // again at its other entry e1 - with e1's URL, not the one it was
            // left at ([ruling bfh1-15]; Firefox 162 keeps the left URL).
            try testing.expectEqualStrings("/two-r.html /two-r.html", try p.value("location.pathname + location.hash + ' ' + new URL(document.URL).pathname + new URL(document.URL).hash"));
            try p.run("replaceState after back", "history.replaceState(null, \"\", \"/two-rr.html\")", .none);
        }
    }.steps);
}

test "Page.navigate's transitionType names the entry's transition (address_bar a link, other typed), a subframe transitionType is refused for the main frame, and a browser-initiated fragment navigation is typed" {
    try runCase("navigate-transitionType", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.navigate("Page.navigate (no transitionType)", "{site}/n-none.html", null, .load);
            const types = [_][]const u8{ "link", "typed", "address_bar", "auto_bookmark", "auto_subframe", "manual_subframe", "generated", "auto_toplevel", "form_submit", "reload", "keyword", "keyword_generated", "other" };
            for (types) |t| {
                const what = try std.fmt.allocPrint(p.arena, "Page.navigate transitionType {s}", .{t});
                const to = try std.fmt.allocPrint(p.arena, "{{site}}/n-{s}.html", .{t});
                const subframe = std.mem.endsWith(u8, t, "_subframe");
                try p.navigate(what, to, t, if (subframe) .none else .load);
            }
            try p.navigate("Page.navigate same URL", "{site}/n-other.html", null, .load);
            try p.navigate("Page.navigate #frag (same-document)", "{site}/n-other.html#frag", null, .none);
            try p.navigate("Page.navigate #frag2 transitionType link", "{site}/n-other.html#frag2", "link", .none);
        }
    }.steps);
}

test "links a page clicks are link entries, same-document or not, with or without a user gesture" {
    try runCase("link", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/links.html", "createTarget links");
            try p.run("click a#frag (same-document)", "document.getElementById(\"frag\").click()", .none);
            try p.run("click a#doc (cross-document)", "document.getElementById(\"doc\").click()", .load);
            try p.navigate("Page.navigate links", "{site}/links.html", null, .load);
            try p.step("click a#doc with userGesture", "Runtime.evaluate", "{\"expression\":\"document.getElementById(\\\"doc\\\").click()\",\"userGesture\":true}", .load);
        }
    }.steps);
}

test "navigations a page's script makes are link entries; the reloads it makes keep the entry's transition; a cross-document location.replace is a new entry and Page.navigate to the same URL another, typed" {
    try runCase("script", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.run("location.assign two", "location.assign(\"/two.html\")", .load);
            try p.run("location.href = three", "location.href = \"/three.html\"", .load);
            try p.run("location.hash = y", "location.hash = \"y\"", .none);
            try p.run("history.pushState", "history.pushState(null, \"\", \"/pushed.html\")", .none);
            try p.run("location.reload()", "location.reload()", .load);
            try p.run("location.assign four", "location.assign(\"/four.html\")", .load);
            try p.run("history.go(0)", "history.go(0)", .load);
            try p.run("location.replace one (cross-document replace)", "location.replace(\"/one.html\")", .load);
            try p.navigate("Page.navigate same URL", "{site}/one.html", null, .load);
        }
    }.steps);
}

test "Page.reload marks the entry reload, the tab's first entry too; location.reload() keeps the entry's transition" {
    try runCase("reload", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.step("Page.reload (auto_toplevel entry)", "Page.reload", "{}", .load);
            try p.navigate("Page.navigate two", "{site}/two.html", null, .load);
            try p.step("Page.reload", "Page.reload", "{}", .load);
            try p.step("Page.reload ignoreCache", "Page.reload", "{\"ignoreCache\":true}", .load);
            try p.run("click-free link: location.href three", "location.href = \"/three.html\"", .load);
            try p.run("location.reload()", "location.reload()", .load);
            try p.run("history.back", "history.back()", .load);
        }
    }.steps);
}

test "back and forward, from the page or Page.navigateToHistoryEntry, change no entry's id or transition" {
    try runCase("back-forward", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.navigate("Page.navigate two", "{site}/two.html", null, .load);
            try p.navigate("Page.navigate three", "{site}/three.html", null, .load);
            try p.run("history.back", "history.back()", .load);
            const go = try std.fmt.allocPrint(p.arena, "{{\"entryId\":{d}}}", .{p.idAt(0)});
            try p.step("navigateToHistoryEntry e0", "Page.navigateToHistoryEntry", go, .load);
            try p.run("history.forward", "history.forward()", .load);
            try p.run("history.go(1)", "history.go(1)", .load);
            (try p.call("Runtime.evaluate", "{\"expression\":\"history.pushState(null, '', '/three-p.html')\"}", p.session)).deinit();
            _ = try p.until("location.pathname", "/three-p.html");
            try p.run("pushState then back (same-document)", "history.back()", .{ .value = .{ "location.pathname", "/three.html" } });
        }
    }.steps);
}

test "form submissions, GET and POST, are form_submit entries" {
    try runCase("form", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/form.html", "createTarget form");
            try p.run("submit GET form", "document.getElementById(\"get\").submit()", .load);
            try p.run("history.back", "history.back()", .load);
            try p.run("submit POST form", "document.getElementById(\"post\").submit()", .load);
            try p.run("history.back", "history.back()", .load);
            try p.run("requestSubmit GET form", "document.getElementById(\"get\").requestSubmit()", .load);
        }
    }.steps);
}

test "a frame's navigations - its own script's, its parent's, its src, a link it clicks - add entries that take the top-level entry's transition; its replaceState and a new frame's first load add none" {
    try runCase("subframe", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/frame.html", "createTarget frame (iframe child.html)");
            _ = try p.until("String(frames[0].document.readyState === 'complete' && frames[0].location.pathname === '/child.html')", "true");
            try p.run("child navigates itself (location.href, child script)", "frames[0].postMessage([\"href\", \"/child2.html\"], \"*\")", .{ .value = .{ "String(frames[0].location.pathname === '/child2.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.run("parent sets frames[0].location", "frames[0].location.href = \"/child3.html\"", .{ .value = .{ "String(frames[0].location.pathname === '/child3.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.run("iframe.src = child4", "document.getElementById(\"f\").src = \"/child4.html\"", .{ .value = .{ "String(frames[0].location.pathname === '/child4.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.navigate("Page.navigate frame?b (fresh child)", "{site}/frame.html?b", null, .load);
            _ = try p.until("String(frames[0].document.readyState === 'complete' && frames[0].location.pathname === '/child.html')", "true");
            try p.run("child pushState", "frames[0].postMessage([\"push\", \"/child-p.html\"], \"*\")", .{ .value = .{ "frames[0].location.pathname", "/child-p.html" } });
            try p.run("child replaceState", "frames[0].postMessage([\"replace\", \"/child-r.html\"], \"*\")", .{ .value = .{ "frames[0].location.pathname", "/child-r.html" } });
            try p.run("child clicks a link", "frames[0].postMessage([\"click\"], \"*\")", .{ .value = .{ "String(frames[0].location.pathname === '/child-link.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.run("new iframe appended (initial load)", "document.body.append(Object.assign(document.createElement(\"iframe\"), { src: \"/one.html\" }))", .{ .value = .{ "String(frames[1].location.pathname === '/one.html' && frames[1].document.readyState === 'complete')", "true" } });
            try p.run("history.back (top)", "history.back()", .{ .value = .{ "frames[0].location.pathname", "/child-r.html" } });
            try p.run("history.back (top) again", "history.back()", .{ .value = .{ "frames[0].location.pathname", "/child.html" } });
        }
    }.steps);
}

test "a frame's replacements - cross-document by its own script or its parent's, or to a fragment - keep the entry's id" {
    try runCase("subframe-replace", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/frame.html", "createTarget frame (iframe child.html)");
            _ = try p.until("String(frames[0].document.readyState === 'complete' && frames[0].location.pathname === '/child.html')", "true");
            try p.run("child navigates itself (push)", "frames[0].postMessage([\"href\", \"/child2.html\"], \"*\")", .{ .value = .{ "String(frames[0].location.pathname === '/child2.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.navigate("Page.navigate frame?b (fresh child)", "{site}/frame.html?b", null, .load);
            _ = try p.until("String(frames[0].document.readyState === 'complete' && frames[0].location.pathname === '/child.html')", "true");
            try p.run("child location.replace (cross-document, child script)", "frames[0].postMessage([\"lreplace\", \"/child-r2.html\"], \"*\")", .{ .value = .{ "String(frames[0].location.pathname === '/child-r2.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.run("parent frames[0].location.replace (cross-document)", "frames[0].location.replace(\"/child-r3.html\")", .{ .value = .{ "String(frames[0].location.pathname === '/child-r3.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.run("child navigates itself again (push)", "frames[0].location.href = \"/child.html\"", .{ .value = .{ "String(frames[0].location.pathname === '/child.html' && frames[0].document.readyState === 'complete')", "true" } });
            try p.run("child location.replace #x (same-document)", "frames[0].postMessage([\"lreplace\", \"#x\"], \"*\")", .{ .value = .{ "frames[0].location.hash", "#x" } });
            try p.run("child location.replace (cross-document) on its pushed entry", "frames[0].postMessage([\"lreplace\", \"/child-r4.html\"], \"*\")", .{ .value = .{ "String(frames[0].location.pathname === '/child-r4.html' && frames[0].document.readyState === 'complete')", "true" } });
        }
    }.steps);
}

test "a popup window.open makes is a link entry, a Page.navigate in it typed" {
    try runCase("popup", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            // The opener's own history is not part of the record.
            try p.open(try std.fmt.allocPrint(p.arena, "{{\"url\":\"{s}/one.html\"}}", .{p.origin}));
            _ = try p.until("document.title", "one");
            const opener = p.target;
            const before = try pageTargets(p);
            (try p.call("Runtime.evaluate", "{\"expression\":\"window.open('/two.html')\",\"userGesture\":true}", p.session)).deinit();
            // The popup: a page target that was not there before, looked
            // for at most `load_checks` times.
            const popup = for (0..load_checks) |_| {
                if (try newPageTarget(p, before)) |id| break id;
                std.Io.sleep(std.testing.io, .fromMilliseconds(20), .awake) catch {};
            } else {
                try p.line("no popup target", .{});
                return;
            };
            p.dropEvents();
            try p.attach(popup);
            _ = try p.until("String(location.pathname === '/two.html' && document.readyState === 'complete')", "true");
            try p.history("popup window.open(two)");
            try p.navigate("popup Page.navigate three", "{site}/three.html", null, .load);
            const params = try std.fmt.allocPrint(p.arena, "{{\"targetId\":\"{s}\"}}", .{opener});
            (try p.call("Target.closeTarget", params, "")).deinit();
        }
    }.steps);
}

test "a meta refresh before the load replaces the refreshing entry with a link entry" {
    try runCase("meta-refresh", struct {
        fn steps(p: *Probe, _: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.navigate("Page.navigate refresh (meta refresh 0 to two)", "{site}/refresh.html", null, .{ .value = .{ "String(location.pathname === '/two.html' && document.readyState === 'complete')", "true" } });
        }
    }.steps);
}

test "a crashed tab's history keeps the ids and transitions a replaceState left, and the tab revived by Page.reload keeps them, its current entry marked reload" {
    try runCase("crash", struct {
        fn steps(p: *Probe, f: *Fixture) !void {
            try p.openAt("{site}/one.html", "createTarget one");
            try p.navigate("Page.navigate two", "{site}/two.html", null, .load);
            // A URL the site titles as the document is ("two"): a back to it
            // reads the same title whether a back/forward cache kept the
            // document (Chrome) or not (Crane).
            try p.run("replaceState", "history.replaceState({ k: 1 }, \"\", \"/two.html?r=1\")", .none);
            try p.navigate("Page.navigate three", "{site}/three.html", null, .load);
            try p.run("history.back", "history.back()", .load);
            // The crash, read as the discoverers hear it (crash420's
            // Fixture.crash).
            _ = try sendOnly(f.client, "Runtime.evaluate", runaway_params, p.session);
            (try f.client.waitEvent("Inspector.targetCrashed")).deinit();
            while (true) {
                const event = try f.client.waitEvent("Target.targetCrashed");
                defer event.deinit();
                if (std.mem.eql(u8, cdp.stringAt(event.value, "params.targetId").?, p.target)) break;
            }
            p.dropEvents();
            try p.history("crashed");
            // Not `.load`: its marker would be a command the crashed tab holds
            // until the reload this step sends.
            try p.step("Page.reload (revive)", "Page.reload", "{}", .{ .value = .{ "String(location.pathname === '/two.html' && location.search === '?r=1' && document.readyState === 'complete')", "true" } });
            try p.run("history.forward", "history.forward()", .load);
        }
    }.steps);
}

/// The page targets' ids, in the arena.
fn pageTargets(p: *Probe) ![]const []const u8 {
    const listed = try p.call("Target.getTargets", "{}", "");
    defer listed.deinit();
    var ids: std.ArrayList([]const u8) = .empty;
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (!std.mem.eql(u8, cdp.stringAt(info, "type") orelse "", "page")) continue;
        try ids.append(p.arena, try p.arena.dupe(u8, cdp.stringAt(info, "targetId").?));
    }
    return ids.items;
}

/// A page target not among `known`, or null.
fn newPageTarget(p: *Probe, known: []const []const u8) !?[]const u8 {
    outer: for (try pageTargets(p)) |id| {
        for (known) |k| if (std.mem.eql(u8, k, id)) continue :outer;
        return id;
    }
    return null;
}

/// Send a command without waiting for its answer.
fn sendOnly(client: *cdp.Client, method: []const u8, params: []const u8, session: []const u8) !i64 {
    const id = client.next_id;
    client.next_id += 1;
    var message: std.ArrayList(u8) = .empty;
    defer message.deinit(testing.allocator);
    try message.print(testing.allocator, "{{\"id\":{d},\"method\":\"{s}\",\"params\":{s},\"sessionId\":\"{s}\"}}", .{ id, method, params, session });
    try client.sendText(message.items);
    return id;
}

/// Chrome for Testing 160.0.8195.19's record of each case (probe.mjs on
/// chat.local, 2026-12-14; chrome160.txt, the subframe and popup cases from
/// chrome160-b.txt for popup, chrome160-d.txt for crash, chrome160-e.txt for
/// subframe and subframe-replace), with two changes, each stated:
/// - createTarget-blank and createTarget-empty: Chrome's about:blank entry
///   set apart once a navigation pushed after it (`Probe.read`);
/// - navigate-transitionType: Chrome 160 answers Page.navigate with an
///   auto_subframe or manual_subframe transitionType at a main frame and
///   the navigation never commits; Chromium since 8c826ff54421 (2026-12-07,
///   "Reject subframe transitionType for main frames in Page.navigate";
///   page_handler.cc PageHandler::Navigate) refuses it -32602 "Subframe
///   transitionType cannot be used for a main frame", which Crane follows.
const chrome_160 = [_]struct { []const u8, []const u8 }{
    .{
        "createTarget-url",
        \\-- createTarget {url: one}
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate two
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
    },
    .{
        "createTarget-blank",
        \\-- createTarget {url: about:blank}
        \\current 0
        \\e0 auto_toplevel about:blank typed=about:blank title=
        \\-- Page.navigate one
        \\current 0
        \\e1 typed {site}/one.html typed={site}/one.html title=one
    },
    .{
        "createTarget-empty",
        \\-- createTarget {url: ""}
        \\current 0
        \\e0 auto_toplevel about:blank typed=about:blank title=
        \\-- Page.navigate one
        \\current 0
        \\e1 typed {site}/one.html typed={site}/one.html title=one
    },
    .{
        "replaceState",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- replaceState on the first entry (url)
        \\current 0
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\-- Page.navigate two
        \\current 1
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\-- replaceState state only
        \\current 1
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\-- replaceState url
        \\current 1
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\-- pushState /p
        \\current 2
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\e2 link {site}/p.html typed={site}/two.html title=two
        \\-- replaceState on the pushed entry
        \\current 2
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\e2 link {site}/p-r.html typed={site}/two.html title=two
        \\-- location.replace #frag (same-document replace)
        \\current 2
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\e2 link {site}/p-r.html#frag typed={site}/two.html title=two
        \\-- location.replace three (cross-document replace)
        \\current 2
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\e3 link {site}/three.html typed={site}/three.html title=three
        \\-- Page.reload
        \\current 2
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\e3 reload {site}/three.html typed={site}/three.html title=three
        \\-- replaceState after the reload
        \\current 2
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two
        \\e3 reload {site}/three-r.html typed={site}/three.html title=three
        \\-- history.back
        \\current 1
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-r.html typed={site}/two.html title=two-r
        \\e3 reload {site}/three-r.html typed={site}/three.html title=three
        \\-- replaceState after back
        \\current 1
        \\e0 auto_toplevel {site}/one-r.html typed={site}/one.html title=one
        \\e1 typed {site}/two-rr.html typed={site}/two.html title=two-r
        \\e3 reload {site}/three-r.html typed={site}/three.html title=three
    },
    .{
        "navigate-transitionType",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate (no transitionType)
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\-- Page.navigate transitionType link
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\-- Page.navigate transitionType typed
        \\current 3
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\-- Page.navigate transitionType address_bar
        \\current 4
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\-- Page.navigate transitionType auto_bookmark
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\-- Page.navigate transitionType auto_subframe: error -32602 Subframe transitionType cannot be used for a main frame
        \\-- Page.navigate transitionType auto_subframe
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\-- Page.navigate transitionType manual_subframe: error -32602 Subframe transitionType cannot be used for a main frame
        \\-- Page.navigate transitionType manual_subframe
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\-- Page.navigate transitionType generated
        \\current 6
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\-- Page.navigate transitionType auto_toplevel
        \\current 7
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\-- Page.navigate transitionType form_submit
        \\current 8
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\-- Page.navigate transitionType reload
        \\current 9
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\-- Page.navigate transitionType keyword
        \\current 10
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\e10 keyword {site}/n-keyword.html typed={site}/n-keyword.html title=n-keyword
        \\-- Page.navigate transitionType keyword_generated
        \\current 11
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\e10 keyword {site}/n-keyword.html typed={site}/n-keyword.html title=n-keyword
        \\e11 keyword_generated {site}/n-keyword_generated.html typed={site}/n-keyword_generated.html title=n-keyword_generated
        \\-- Page.navigate transitionType other
        \\current 12
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\e10 keyword {site}/n-keyword.html typed={site}/n-keyword.html title=n-keyword
        \\e11 keyword_generated {site}/n-keyword_generated.html typed={site}/n-keyword_generated.html title=n-keyword_generated
        \\e12 typed {site}/n-other.html typed={site}/n-other.html title=n-other
        \\-- Page.navigate same URL
        \\current 12
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\e10 keyword {site}/n-keyword.html typed={site}/n-keyword.html title=n-keyword
        \\e11 keyword_generated {site}/n-keyword_generated.html typed={site}/n-keyword_generated.html title=n-keyword_generated
        \\e13 typed {site}/n-other.html typed={site}/n-other.html title=n-other
        \\-- Page.navigate #frag (same-document)
        \\current 13
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\e10 keyword {site}/n-keyword.html typed={site}/n-keyword.html title=n-keyword
        \\e11 keyword_generated {site}/n-keyword_generated.html typed={site}/n-keyword_generated.html title=n-keyword_generated
        \\e13 typed {site}/n-other.html typed={site}/n-other.html title=n-other
        \\e14 typed {site}/n-other.html#frag typed={site}/n-other.html title=n-other
        \\-- Page.navigate #frag2 transitionType link
        \\current 14
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/n-none.html typed={site}/n-none.html title=n-none
        \\e2 link {site}/n-link.html typed={site}/n-link.html title=n-link
        \\e3 typed {site}/n-typed.html typed={site}/n-typed.html title=n-typed
        \\e4 link {site}/n-address_bar.html typed={site}/n-address_bar.html title=n-address_bar
        \\e5 auto_bookmark {site}/n-auto_bookmark.html typed={site}/n-auto_bookmark.html title=n-auto_bookmark
        \\e6 generated {site}/n-generated.html typed={site}/n-generated.html title=n-generated
        \\e7 auto_toplevel {site}/n-auto_toplevel.html typed={site}/n-auto_toplevel.html title=n-auto_toplevel
        \\e8 form_submit {site}/n-form_submit.html typed={site}/n-form_submit.html title=n-form_submit
        \\e9 reload {site}/n-reload.html typed={site}/n-reload.html title=n-reload
        \\e10 keyword {site}/n-keyword.html typed={site}/n-keyword.html title=n-keyword
        \\e11 keyword_generated {site}/n-keyword_generated.html typed={site}/n-keyword_generated.html title=n-keyword_generated
        \\e13 typed {site}/n-other.html typed={site}/n-other.html title=n-other
        \\e14 typed {site}/n-other.html#frag typed={site}/n-other.html title=n-other
        \\e15 link {site}/n-other.html#frag2 typed={site}/n-other.html title=n-other
    },
    .{
        "link",
        \\-- createTarget links
        \\current 0
        \\e0 auto_toplevel {site}/links.html typed={site}/links.html title=links
        \\-- click a#frag (same-document)
        \\current 1
        \\e0 auto_toplevel {site}/links.html typed={site}/links.html title=links
        \\e1 link {site}/links.html#lfrag typed={site}/links.html title=links
        \\-- click a#doc (cross-document)
        \\current 2
        \\e0 auto_toplevel {site}/links.html typed={site}/links.html title=links
        \\e1 link {site}/links.html#lfrag typed={site}/links.html title=links
        \\e2 link {site}/two.html typed={site}/two.html title=two
        \\-- Page.navigate links
        \\current 3
        \\e0 auto_toplevel {site}/links.html typed={site}/links.html title=links
        \\e1 link {site}/links.html#lfrag typed={site}/links.html title=links
        \\e2 link {site}/two.html typed={site}/two.html title=two
        \\e3 typed {site}/links.html typed={site}/links.html title=links
        \\-- click a#doc with userGesture
        \\current 4
        \\e0 auto_toplevel {site}/links.html typed={site}/links.html title=links
        \\e1 link {site}/links.html#lfrag typed={site}/links.html title=links
        \\e2 link {site}/two.html typed={site}/two.html title=two
        \\e3 typed {site}/links.html typed={site}/links.html title=links
        \\e4 link {site}/two.html typed={site}/two.html title=two
    },
    .{
        "script",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- location.assign two
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\-- location.href = three
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\-- location.hash = y
        \\current 3
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\-- history.pushState
        \\current 4
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\e4 link {site}/pushed.html typed={site}/three.html title=three
        \\-- location.reload()
        \\current 4
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\e4 link {site}/pushed.html typed={site}/three.html title=pushed
        \\-- location.assign four
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\e4 link {site}/pushed.html typed={site}/three.html title=pushed
        \\e5 link {site}/four.html typed={site}/four.html title=four
        \\-- history.go(0)
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\e4 link {site}/pushed.html typed={site}/three.html title=pushed
        \\e5 link {site}/four.html typed={site}/four.html title=four
        \\-- location.replace one (cross-document replace)
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\e4 link {site}/pushed.html typed={site}/three.html title=pushed
        \\e6 link {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate same URL
        \\current 5
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three.html#y typed={site}/three.html title=three
        \\e4 link {site}/pushed.html typed={site}/three.html title=pushed
        \\e7 typed {site}/one.html typed={site}/one.html title=one
    },
    .{
        "reload",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- Page.reload (auto_toplevel entry)
        \\current 0
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate two
        \\current 1
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\-- Page.reload
        \\current 1
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html typed={site}/two.html title=two
        \\-- Page.reload ignoreCache
        \\current 1
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html typed={site}/two.html title=two
        \\-- click-free link: location.href three
        \\current 2
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\-- location.reload()
        \\current 2
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
        \\-- history.back
        \\current 1
        \\e0 reload {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html typed={site}/two.html title=two
        \\e2 link {site}/three.html typed={site}/three.html title=three
    },
    .{
        "back-forward",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate two
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\-- Page.navigate three
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- history.back
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- navigateToHistoryEntry e0
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- history.forward
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- history.go(1)
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- pushState then back (same-document)
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\e3 link {site}/three-p.html typed={site}/three.html title=three
    },
    .{
        "form",
        \\-- createTarget form
        \\current 0
        \\e0 auto_toplevel {site}/form.html typed={site}/form.html title=form
        \\-- submit GET form
        \\current 1
        \\e0 auto_toplevel {site}/form.html typed={site}/form.html title=form
        \\e1 form_submit {site}/two.html?q=1 typed={site}/two.html?q=1 title=two
        \\-- history.back
        \\current 0
        \\e0 auto_toplevel {site}/form.html typed={site}/form.html title=form
        \\e1 form_submit {site}/two.html?q=1 typed={site}/two.html?q=1 title=two
        \\-- submit POST form
        \\current 1
        \\e0 auto_toplevel {site}/form.html typed={site}/form.html title=form
        \\e2 form_submit {site}/three.html typed={site}/three.html title=three
        \\-- history.back
        \\current 0
        \\e0 auto_toplevel {site}/form.html typed={site}/form.html title=form
        \\e2 form_submit {site}/three.html typed={site}/three.html title=three
        \\-- requestSubmit GET form
        \\current 1
        \\e0 auto_toplevel {site}/form.html typed={site}/form.html title=form
        \\e3 form_submit {site}/two.html?q=1 typed={site}/two.html?q=1 title=two
    },
    .{
        "subframe",
        \\-- createTarget frame (iframe child.html)
        \\current 0
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\-- child navigates itself (location.href, child script)
        \\current 1
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\-- parent sets frames[0].location
        \\current 2
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\-- iframe.src = child4
        \\current 3
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\-- Page.navigate frame?b (fresh child)
        \\current 4
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child pushState
        \\current 5
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e5 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child replaceState
        \\current 5
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e5 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child clicks a link
        \\current 6
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e5 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e6 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- new iframe appended (initial load)
        \\current 6
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e5 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e6 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- history.back (top)
        \\current 5
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e5 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e6 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- history.back (top) again
        \\current 4
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e3 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e4 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e5 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e6 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
    },
    .{
        "subframe-replace",
        \\-- createTarget frame (iframe child.html)
        \\current 0
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\-- child navigates itself (push)
        \\current 1
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\-- Page.navigate frame?b (fresh child)
        \\current 2
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child location.replace (cross-document, child script)
        \\current 2
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- parent frames[0].location.replace (cross-document)
        \\current 2
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child navigates itself again (push)
        \\current 3
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e3 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child location.replace #x (same-document)
        \\current 3
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e3 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\-- child location.replace (cross-document) on its pushed entry
        \\current 3
        \\e0 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e1 auto_toplevel {site}/frame.html typed={site}/frame.html title=frame
        \\e2 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
        \\e3 typed {site}/frame.html?b typed={site}/frame.html?b title=frame
    },
    .{
        "popup",
        \\-- popup window.open(two)
        \\current 0
        \\e0 link {site}/two.html typed={site}/two.html title=two
        \\-- popup Page.navigate three
        \\current 1
        \\e0 link {site}/two.html typed={site}/two.html title=two
        \\e1 typed {site}/three.html typed={site}/three.html title=three
    },
    .{
        "meta-refresh",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate refresh (meta refresh 0 to two)
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 link {site}/two.html typed={site}/two.html title=two
    },
    .{
        "crash",
        \\-- createTarget one
        \\current 0
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\-- Page.navigate two
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html typed={site}/two.html title=two
        \\-- replaceState
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html?r=1 typed={site}/two.html title=two
        \\-- Page.navigate three
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html?r=1 typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- history.back
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html?r=1 typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- crashed
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 typed {site}/two.html?r=1 typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- Page.reload (revive)
        \\current 1
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html?r=1 typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
        \\-- history.forward
        \\current 2
        \\e0 auto_toplevel {site}/one.html typed={site}/one.html title=one
        \\e1 reload {site}/two.html?r=1 typed={site}/two.html title=two
        \\e2 typed {site}/three.html typed={site}/three.html title=three
    },
};
