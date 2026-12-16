//! The renderer pool of a DevTools browser context (GH #208, lane conc1 B2,
//! tmp/plans/conc1-design.md 4.1 and section 9; ruling conc1-11).
//!
//! A context's tabs run on up to `renderer_limit` renderers - Browsers on
//! threads of their own that share the context's Profile - as Chrome's run in
//! up to --renderer-process-limit renderer processes of one BrowserContext
//! (content/browser/renderer_host/render_process_host_impl.cc
//! GetMaxRendererProcessCount, content_switches.cc kRendererProcessLimit). A
//! host-made tab goes to an idle renderer of its context first, else to a new
//! one while the context has fewer than the limit, else to the renderer with
//! the fewest tabs (Firefox's MinTabSelect, dom/ipc/ContentParent.cpp); a
//! popup with an opener stays in its opener's renderer (same browsing context
//! group, HTML 7.3.1). The limit is 1 by default until every state a
//! context's tabs share has moved to the Profile (design section 9).
//!
//! What a test can see without a clock: two tabs run at once exactly when a
//! script that spins in one sees a cookie the other sets while it spins (the
//! cookie jar is the Profile's, lane conc1 B1b). The spin first sets a
//! cookie of its own, and the other tab sets its cookie only once it has seen
//! that one, so the order the two commands arrive in decides nothing (they
//! come on two connections): on one renderer whichever runs second waits
//! behind the first, which ends after a count of looks (`apart_looks`). Two
//! tabs that must run at once spin with no cap, and a give-up limit ends the
//! test if they never do (lane count1: no clock in the page or the test).
//! And how many renderers hold the default context's Profile: its reference
//! count, less the test's own reference.

const std = @import("std");
const testing = std.testing;
const browser = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const replay = @import("cdpr_replay.zig");
const platform = @import("platform");
const engine = @import("engine");
const give_up = @import("give_up");

const Parsed = std.json.Parsed(std.json.Value);

/// How many times a spin looks for the other tab's cookie when the two tabs
/// share a renderer: the other tab's command cannot run before the spin
/// ends, however many - a count, so the spin ends on a host of any speed.
const apart_looks = 1_000;

/// `method`'s answer, OWNED; a CDP error fails the test, printed.
fn send(client: *cdp.Client, method: []const u8, params: []const u8, session: []const u8) !Parsed {
    const answer = try client.call(method, params, session);
    errdefer answer.deinit();
    if (cdp.at(answer.value, "error")) |err| {
        std.debug.print("{s} failed: {f}\n", .{ method, std.json.fmt(err, .{}) });
        return error.CommandFailed;
    }
    return answer;
}

/// A page target and a flat session on it of each of the test's two
/// connections: `session` for commands, `spin_session` for the spinning
/// script, whose answer comes on its own connection (all OWNED).
const Tab = struct {
    target: []u8,
    session: []u8,
    spin_session: []u8,

    fn deinit(self: *Tab, allocator: std.mem.Allocator) void {
        allocator.free(self.target);
        allocator.free(self.session);
        allocator.free(self.spin_session);
    }
};

fn sessionOn(client: *cdp.Client, allocator: std.mem.Allocator, target: []const u8) ![]u8 {
    var buffer: [160]u8 = undefined;
    const attached = try send(client, "Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
    defer attached.deinit();
    return allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached);
}

/// The default context's first tab and the pool's two connections.
const Pool = struct {
    allocator: std.mem.Allocator,
    /// The default context's Profile, null for a default Browser with none.
    profile: ?*browser.Profile,
    host: *browser.BrowserHost,
    server: *devtools.Server,
    client: *cdp.Client,
    spinner: *cdp.Client,
    site: *replay.Site,

    /// A default Browser (with a Profile of its own when `shared`) and a
    /// server whose contexts may use `limit` renderers (null: none given,
    /// the default).
    fn start(allocator: std.mem.Allocator, limit: ?u32, shared: bool) !*Pool {
        const self = try allocator.create(Pool);
        errdefer allocator.destroy(self);
        const profile: ?*browser.Profile = if (shared) try browser.Profile.create(allocator, .{}) else null;
        errdefer if (profile) |p| p.release();
        // Its own first page is the context's first tab.
        const host = try browser.BrowserHost.start(allocator, .{ .profile = profile });
        errdefer host.stop();
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host, .default_profile = profile, .renderer_limit = limit });
        errdefer server.stop();
        var path_buffer: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
        const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
        errdefer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;
        const spinner = try cdp.Client.openWebSocket(allocator, server.port, path, null);
        errdefer spinner.close();
        if (spinner.upgrade_status != 101) return error.UpgradeRefused;
        const site = try replay.Site.start(allocator);
        self.* = .{ .allocator = allocator, .profile = profile, .host = host, .server = server, .client = client, .spinner = spinner, .site = site };
        return self;
    }

    fn stop(self: *Pool) void {
        self.spinner.close();
        self.client.close();
        self.server.stop();
        self.host.stop();
        if (self.profile) |p| p.release();
        self.site.stop();
        self.allocator.destroy(self);
    }

    /// How many renderers hold the default context's Profile.
    fn renderers(self: *const Pool) u32 {
        return self.profile.?.refs.load(.acquire) - 1;
    }

    /// Until `n` renderers hold the default context's Profile: a renderer
    /// with no tab left ends on its own thread after its last tab's target
    /// went (GH #196). The give-up turns one that never ends into a failure.
    fn waitRenderers(self: *const Pool, n: u32) !void {
        const deadline: give_up.Deadline = .default();
        while (self.renderers() != n) {
            if (deadline.expired()) {
                std.debug.print("{d} renderers, want {d}\n", .{ self.renderers(), n });
                return error.RendererCount;
            }
            try testing.io.sleep(.fromMilliseconds(10), .awake);
        }
    }

    fn tabOf(self: *Pool, target: []const u8) !Tab {
        const owned_target = try self.allocator.dupe(u8, target);
        errdefer self.allocator.free(owned_target);
        const session = try sessionOn(self.client, self.allocator, target);
        errdefer self.allocator.free(session);
        const spin_session = try sessionOn(self.spinner, self.allocator, target);
        errdefer self.allocator.free(spin_session);
        (try send(self.client, "Page.enable", "{}", session)).deinit();
        return .{ .target = owned_target, .session = session, .spin_session = spin_session };
    }

    /// The default context's first tab (the embedder's), on the site's page.
    fn firstTab(self: *Pool, page: []const u8) !Tab {
        const listed = try send(self.client, "Target.getTargets", "{}", "");
        defer listed.deinit();
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (!std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) continue;
            var tab = try self.tabOf(cdp.stringAt(info, "targetId").?);
            errdefer tab.deinit(self.allocator);
            try self.load(&tab, page);
            return tab;
        }
        return error.NoTarget;
    }

    /// A new tab of `context` (null: the default one), on the site's page.
    fn newTab(self: *Pool, context: ?[]const u8, page: []const u8) !Tab {
        var buffer: [160]u8 = undefined;
        const params = if (context) |id| try std.fmt.bufPrint(&buffer, "{{\"url\":\"about:blank\",\"browserContextId\":\"{s}\"}}", .{id}) else "{\"url\":\"about:blank\"}";
        const made = try send(self.client, "Target.createTarget", params, "");
        defer made.deinit();
        var tab = try self.tabOf(cdp.stringAt(made.value, "result.targetId").?);
        errdefer tab.deinit(self.allocator);
        try self.load(&tab, page);
        return tab;
    }

    /// Page.navigate `tab` to the site's `page`, then its load event.
    fn load(self: *Pool, tab: *const Tab, page: []const u8) !void {
        var url_buffer: [256]u8 = undefined;
        const url = try self.site.url(&url_buffer, page);
        var buffer: [512]u8 = undefined;
        _ = self.client.dropQueued("Page.loadEventFired");
        const navigated = try send(self.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{url}), tab.session);
        defer navigated.deinit();
        if (cdp.stringAt(navigated.value, "result.errorText")) |text| {
            std.debug.print("Page.navigate {s}: {s}\n", .{ url, text });
            return error.NavigationFailed;
        }
        const loaded = try self.client.waitEventOn("Page.loadEventFired", tab.session);
        loaded.deinit();
    }

    /// `expression`'s value in `tab` (a string), OWNED.
    fn evaluate(self: *Pool, tab: *const Tab, expression: []const u8) ![]u8 {
        var buffer: [1024]u8 = undefined;
        const answer = try send(self.client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true,\"userGesture\":true}}", .{expression}), tab.session);
        defer answer.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(answer.value, "result.result.value") orelse "");
    }

    /// `x` and `y` run at once: `x` sets the cookie `s_<key>`, then spins
    /// until its document sees the cookie `k_<key>`, with no cap; `y` spins
    /// until it sees `s_<key>`, then sets `k_<key>`. Both answer only if `y`
    /// ran while `x` spun. Neither answering by the give-up limit fails the
    /// test, once both spins are ended (Runtime.terminateExecution).
    fn expectTogether(self: *Pool, x: *const Tab, y: *const Tab, key: []const u8) !void {
        try testing.expectEqualStrings("go", try self.spinPair(x, y, key, null));
    }

    /// `x` and `y` share a renderer: each spin looks `apart_looks` times and
    /// ends by itself, and whichever runs first, `x` never sees `k_<key>` -
    /// `y` runs before `x` set `s_<key>` (and gives up) or after `x` was
    /// done. ORDER, whatever the host's speed.
    fn expectApart(self: *Pool, x: *const Tab, y: *const Tab, key: []const u8) !void {
        try testing.expectEqualStrings("alone", try self.spinPair(x, y, key, apart_looks));
    }

    /// `x`'s spin's answer ("go", or "alone" when `looks` ran out), once
    /// `y`'s answered too.
    fn spinPair(self: *Pool, x: *const Tab, y: *const Tab, key: []const u8, looks: ?u32) ![]const u8 {
        var cap_buffer: [32]u8 = undefined;
        const cap = if (looks) |n| try std.fmt.bufPrint(&cap_buffer, "n < {d}", .{n}) else "true";
        const x_id = self.spinner.next_id;
        self.spinner.next_id += 1;
        var spin_buffer: [1024]u8 = undefined;
        try self.spinner.sendText(try std.fmt.bufPrint(&spin_buffer, "{{\"id\":{d},\"method\":\"Runtime.evaluate\",\"params\":{{\"expression\":\"(() => {{ document.cookie = 's_{s}=1; path=/'; for (let n = 0; {s}; n++) if (document.cookie.indexOf('k_{s}=1') >= 0) return 'go'; return 'alone'; }})()\",\"returnByValue\":true}},\"sessionId\":\"{s}\"}}", .{ x_id, key, cap, key, x.spin_session }));
        const y_id = self.client.next_id;
        self.client.next_id += 1;
        var set_buffer: [1024]u8 = undefined;
        // `y` looks as many times as `x`: on one renderer whichever command
        // runs first must end by itself for the other to run at all.
        try self.client.sendText(try std.fmt.bufPrint(&set_buffer, "{{\"id\":{d},\"method\":\"Runtime.evaluate\",\"params\":{{\"expression\":\"(() => {{ for (let n = 0; {s}; n++) if (document.cookie.indexOf('s_{s}=1') >= 0) {{ document.cookie = 'k_{s}=1; path=/'; return 'set'; }} return 'unset'; }})()\",\"returnByValue\":true}},\"sessionId\":\"{s}\"}}", .{ y_id, cap, key, key, y.session }));
        const deadline: give_up.Deadline = .default();
        const x_answer = (try answerBy(self.spinner, x_id, &deadline)) orelse return self.endSpins(x, y);
        defer x_answer.deinit();
        const y_answer = (try answerBy(self.client, y_id, &deadline)) orelse return self.endSpins(x, y);
        defer y_answer.deinit();
        // Apart, `y` ran before `x` set its cookie or after `x` was done:
        // either answer. Together, it saw `x`'s cookie and set its own.
        if (looks == null) try testing.expectEqualStrings("set", cdp.stringAt(y_answer.value, "result.result.value") orelse "");
        const value = cdp.stringAt(x_answer.value, "result.result.value") orelse return error.NoAnswer;
        if (std.mem.eql(u8, value, "go")) return "go";
        if (std.mem.eql(u8, value, "alone")) return "alone";
        return error.NoAnswer;
    }

    /// The give-up: end both spins, so the renderers can stop, and fail.
    fn endSpins(self: *Pool, x: *const Tab, y: *const Tab) error{GaveUp} {
        std.debug.print("gave up after {d} ms (the give-up limit) waiting for two tabs' spins: they never ran at once\n", .{give_up.default_ms});
        if (self.spinner.call("Runtime.terminateExecution", "{}", x.spin_session)) |r| r.deinit() else |_| {}
        if (self.client.call("Runtime.terminateExecution", "{}", y.session)) |r| r.deinit() else |_| {}
        return error.GaveUp;
    }

    /// Until `tab`'s document is the site's `path` and loaded (a popup's
    /// load may come before its session enabled Page).
    fn waitLoaded(self: *Pool, tab: *const Tab, path: []const u8) !void {
        const deadline: give_up.Deadline = .default();
        while (!deadline.expired()) {
            const state = try self.evaluate(tab, "document.readyState + ' ' + location.pathname");
            defer self.allocator.free(state);
            if (std.mem.startsWith(u8, state, "complete ") and std.mem.eql(u8, state["complete ".len..], path)) return;
            platform.sleepThread(20 * std.time.ns_per_ms);
        }
        return error.NotLoaded;
    }

    fn closeTab(self: *Pool, tab: *const Tab) !void {
        var buffer: [160]u8 = undefined;
        _ = self.client.dropQueued("Target.targetDestroyed");
        (try send(self.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
        (try send(self.client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{tab.target}), "")).deinit();
        while (true) {
            const destroyed = try self.client.waitEvent("Target.targetDestroyed");
            defer destroyed.deinit();
            if (std.mem.eql(u8, cdp.stringAt(destroyed.value, "params.targetId") orelse "", tab.target)) return;
        }
    }
};

test "two tabs of the default context run at once: a script spinning in one sees a cookie the other sets" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);

    try pool.expectTogether(&a, &b, "ab");
    try pool.expectTogether(&b, &a, "ba");
}

test "placement with a limit of 1: every tab of the context shares the first renderer" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 1, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);

    try testing.expectEqual(@as(u32, 1), pool.renderers());
    try pool.expectApart(&a, &b, "one");
}

test "placement with a limit of 2: a new renderer under the cap, then the one with the fewest tabs" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    // At the cap, each renderer one tab: the first of them.
    var c = try pool.newTab(null, "/frame.html");
    defer c.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());
    try pool.expectApart(&a, &c, "ac");
    try pool.expectTogether(&b, &c, "bc");

    // Now the second has fewer.
    var d = try pool.newTab(null, "/frame.html");
    defer d.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());
    try pool.expectApart(&b, &d, "bd");
    try pool.expectTogether(&a, &d, "ad");
}

test "placement: a renderer of the context that ended with its last tab starts again for its next tab, before any new one" {
    // GH #196: a renderer with no tab ends (Chrome's RenderProcessHostImpl::
    // Cleanup), its record kept; the context's next tab starts it again
    // rather than a third renderer.
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 3, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    try pool.closeTab(&b);
    b.deinit(allocator);
    try pool.waitRenderers(1);

    var c = try pool.newTab(null, "/frame.html");
    defer c.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());
    try pool.expectTogether(&a, &c, "ac");
}

test "placement: a popup with an opener stays in its opener's renderer" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);

    (try send(pool.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    _ = pool.client.dropQueued("Target.targetCreated");
    var open_buffer: [256]u8 = undefined;
    var url_buffer: [256]u8 = undefined;
    const opened = try pool.evaluate(&b, try std.fmt.bufPrint(&open_buffer, "window.open('{s}', 'popup') ? 'opened' : 'blocked'", .{try pool.site.url(&url_buffer, "/frame.html")}));
    defer allocator.free(opened);
    try testing.expectEqualStrings("opened", opened);
    const popup_target = while (true) {
        const created = try pool.client.waitEvent("Target.targetCreated");
        defer created.deinit();
        if (!std.mem.eql(u8, cdp.stringAt(created.value, "params.targetInfo.type") orelse "", "page")) continue;
        if (!std.mem.eql(u8, cdp.stringAt(created.value, "params.targetInfo.openerId") orelse "", b.target)) continue;
        break try allocator.dupe(u8, cdp.stringAt(created.value, "params.targetInfo.targetId").?);
    };
    defer allocator.free(popup_target);
    var popup = try pool.tabOf(popup_target);
    defer popup.deinit(allocator);
    try pool.waitLoaded(&popup, "/frame.html");

    try testing.expectEqual(@as(u32, 2), pool.renderers());
    try pool.expectApart(&b, &popup, "bp");
    try pool.expectTogether(&a, &popup, "ap");
}

test "routing over two renderers: each tab answers for itself, the targets list holds both, and a closed tab goes alone, leaving the cookie it set in the shared jar" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html?a");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html?b");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());
    try testing.expect(!std.mem.eql(u8, a.target, b.target));

    const href_a = try pool.evaluate(&a, "location.search");
    defer allocator.free(href_a);
    try testing.expectEqualStrings("?a", href_a);
    const href_b = try pool.evaluate(&b, "location.search");
    defer allocator.free(href_b);
    try testing.expectEqualStrings("?b", href_b);

    const listed = try send(pool.client, "Target.getTargets", "{}", "");
    defer listed.deinit();
    var seen: u32 = 0;
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        const id = cdp.stringAt(info, "targetId").?;
        if (std.mem.eql(u8, id, a.target) or std.mem.eql(u8, id, b.target)) seen += 1;
    }
    try testing.expectEqual(@as(u32, 2), seen);

    const set = try pool.evaluate(&b, "document.cookie = 'routed=yes; path=/'");
    allocator.free(set);

    try pool.closeTab(&b);
    const after = try pool.evaluate(&a, "document.cookie");
    defer allocator.free(after);
    try testing.expect(std.mem.indexOf(u8, after, "routed=yes") != null);
}

test "a context Target.createBrowserContext made uses up to the limit too, its tabs sharing its own cookie jar, and its dispose ends every renderer" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    const made = try send(pool.client, "Target.createBrowserContext", "{}", "");
    defer made.deinit();
    const context = cdp.stringAt(made.value, "result.browserContextId").?;
    var x = try pool.newTab(context, "/frame.html");
    defer x.deinit(allocator);
    var y = try pool.newTab(context, "/frame.html");
    defer y.deinit(allocator);

    try pool.expectTogether(&x, &y, "xy");
    // The context's jar is its own: the default context's tabs see nothing.
    const seen = try pool.evaluate(&a, "document.cookie");
    defer allocator.free(seen);
    try testing.expect(std.mem.indexOf(u8, seen, "k_xy=1") == null);

    var buffer: [160]u8 = undefined;
    (try send(pool.client, "Target.disposeBrowserContext", try std.fmt.bufPrint(&buffer, "{{\"browserContextId\":\"{s}\"}}", .{context}), "")).deinit();
    const contexts = try send(pool.client, "Target.getBrowserContexts", "{}", "");
    defer contexts.deinit();
    try testing.expectEqual(@as(usize, 0), cdp.at(contexts.value, "result.browserContextIds").?.array.items.len);
}

test "with no limit given, a context Target.createBrowserContext made runs its tabs at once: the default is defaultCap renderers (lane conc1 B6b)" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, null, false);
    defer pool.stop();
    const made = try send(pool.client, "Target.createBrowserContext", "{}", "");
    defer made.deinit();
    const context = cdp.stringAt(made.value, "result.browserContextId").?;
    var x = try pool.newTab(context, "/frame.html");
    defer x.deinit(allocator);
    var y = try pool.newTab(context, "/frame.html");
    defer y.deinit(allocator);

    try pool.expectTogether(&x, &y, "dflt");
}

test "a default Browser with no Profile of its own keeps the context on one renderer, whatever the limit" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, false);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);

    try pool.expectApart(&a, &b, "solo");
}

/// The answer to command `id` on `client`, or null once `deadline` (a
/// give-up limit) passed: each look at the socket is a 50 ms poll, a pace.
/// Every other message stays queued, in order. OWNED.
fn answerBy(client: *cdp.Client, id: i64, deadline: *const give_up.Deadline) !?Parsed {
    for (client.queued.items, 0..) |text, i| {
        const parsed = try std.json.parseFromSlice(std.json.Value, client.allocator, text, .{});
        if (isAnswer(parsed.value, id)) {
            client.allocator.free(client.queued.orderedRemove(i));
            return parsed;
        }
        parsed.deinit();
    }
    // From the wire: `receive` takes the queue first, so it is set aside
    // meanwhile and what is not the answer joins it.
    var kept = client.queued;
    client.queued = .empty;
    defer client.queued = kept;
    while (true) {
        if (client.pending.items.len == 0) {
            if (deadline.expired()) return null;
            var ready: [1]std.posix.pollfd = .{.{ .fd = client.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            if ((std.posix.poll(&ready, 50) catch 0) == 0) continue;
        }
        const text = (try client.receive()) orelse return error.ConnectionClosed;
        const parsed = std.json.parseFromSlice(std.json.Value, client.allocator, text, .{}) catch |err| {
            client.allocator.free(text);
            return err;
        };
        if (isAnswer(parsed.value, id)) {
            client.allocator.free(text);
            return parsed;
        }
        parsed.deinit();
        kept.append(client.allocator, text) catch |err| {
            client.allocator.free(text);
            return err;
        };
    }
}

fn isAnswer(value: std.json.Value, id: i64) bool {
    if (value != .object) return false;
    const answer_id = value.object.get("id") orelse return false;
    return answer_id == .integer and answer_id.integer == id;
}

/// Until `expression` answers `want` in `tab` (its renderer's loop runs on
/// its own thread meanwhile).
fn waitFor(pool: *Pool, tab: *const Tab, expression: []const u8, want: []const u8) !void {
    const deadline: give_up.Deadline = .default();
    while (!deadline.expired()) {
        const got = try pool.evaluate(tab, expression);
        defer pool.allocator.free(got);
        if (std.mem.eql(u8, got, want)) return;
        platform.sleepThread(20 * std.time.ns_per_ms);
    }
    return error.TimedOut;
}

test "two tabs on two renderers share the context's localStorage, and each hears the other's storage events (lane conc1 B3)" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    const listen = "globalThis.heard = []; addEventListener('storage', e => heard.push(e.key + '=' + e.newValue)); 'ok'";
    const ok_a = try pool.evaluate(&a, listen);
    allocator.free(ok_a);
    const ok_b = try pool.evaluate(&b, listen);
    allocator.free(ok_b);
    const set = try pool.evaluate(&a, "localStorage.setItem('pool', 'from a'); 'set'");
    allocator.free(set);
    try waitFor(pool, &b, "heard.join()", "pool=from a");
    try waitFor(pool, &b, "localStorage.getItem('pool')", "from a");
    const back = try pool.evaluate(&b, "localStorage.setItem('pool', 'from b'); 'set'");
    allocator.free(back);
    try waitFor(pool, &a, "heard.join()", "pool=from b");
    try waitFor(pool, &a, "localStorage.getItem('pool')", "from b");
}

test "two tabs on two renderers: a BroadcastChannel message one posts arrives in the other (lane conc1 B4)" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    const listen = "globalThis.heard = []; globalThis.channel = new BroadcastChannel('pool'); channel.onmessage = e => heard.push(e.data); 'ok'";
    const ok_a = try pool.evaluate(&a, listen);
    allocator.free(ok_a);
    const ok_b = try pool.evaluate(&b, listen);
    allocator.free(ok_b);
    const sent = try pool.evaluate(&a, "channel.postMessage('across renderers'); 'sent'");
    allocator.free(sent);
    try waitFor(pool, &b, "heard.join()", "across renderers");
    try waitFor(pool, &a, "String(heard.length)", "0");
}

test "two tabs on two renderers: a blob URL one makes is fetched by the other (lane conc1 B5a)" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    // The context's blob URL store is its Profile's: a URL one renderer's
    // page makes resolves in the other's, of the same storage key.
    const url = try pool.evaluate(&a, "URL.createObjectURL(new Blob(['across renderers']))");
    defer allocator.free(url);
    var buffer: [512]u8 = undefined;
    const started = try pool.evaluate(&b, try std.fmt.bufPrint(&buffer, "globalThis.t = 'pending'; fetch('{s}').then(r => r.text()).then(t => {{ globalThis.t = t; }}, e => {{ globalThis.t = 'failed: ' + e.name; }}); 'started'", .{url}));
    allocator.free(started);
    try waitFor(pool, &b, "globalThis.t", "across renderers");
}

test "two tabs on two renderers: a file DOM.setFileInputFiles chose in one, sent over BroadcastChannel, reads in the other (lane conc1 B5a)" {
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "pool.txt", .data = "chosen in a" });
    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = path_buffer[0..try tmp.dir.realPathFile(testing.io, "pool.txt", &path_buffer)];
    const path_json = try std.json.Stringify.valueAlloc(allocator, path, .{});
    defer allocator.free(path_json);

    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    const listen = try pool.evaluate(&b, "globalThis.t = 'pending'; globalThis.channel = new BroadcastChannel('pool-file'); channel.onmessage = e => e.data.text().then(t => { globalThis.t = t; }, err => { globalThis.t = 'failed: ' + err.name; }); 'ok'");
    allocator.free(listen);
    const made = try pool.evaluate(&a, "document.body.innerHTML = '<input type=file>'; 'ok'");
    allocator.free(made);
    // The file is chosen as a remote end chooses it: the context's Profile
    // keeps its token (html.file_selection), so the other renderer reads it.
    const document = try send(pool.client, "DOM.getDocument", "{}", a.session);
    defer document.deinit();
    const root = (cdp.at(document.value, "result.root.nodeId") orelse return error.NoDocument).integer;
    var buffer: [512]u8 = undefined;
    const found = try send(pool.client, "DOM.querySelector", try std.fmt.bufPrint(&buffer, "{{\"nodeId\":{d},\"selector\":\"input\"}}", .{root}), a.session);
    defer found.deinit();
    const input = (cdp.at(found.value, "result.nodeId") orelse return error.NoInput).integer;
    (try send(pool.client, "DOM.setFileInputFiles", try std.fmt.bufPrint(&buffer, "{{\"nodeId\":{d},\"files\":[{s}]}}", .{ input, path_json }), a.session)).deinit();
    const sent = try pool.evaluate(&a, "new BroadcastChannel('pool-file').postMessage(document.querySelector('input').files[0]); 'sent'");
    allocator.free(sent);
    try waitFor(pool, &b, "globalThis.t", "chosen in a");
}

/// The URL of the next Network.requestWillBeSent on `tab`'s session for one
/// of the test's own fetches (a URL with "?from="), OWNED; the page's other
/// requests (its icon) are passed over.
fn nextTestRequestOn(pool: *Pool, tab: *const Tab) ![]u8 {
    for (0..20) |_| {
        const event = try pool.client.waitEventOn("Network.requestWillBeSent", tab.session);
        defer event.deinit();
        const url = cdp.stringAt(event.value, "params.request.url") orelse continue;
        if (std.mem.indexOf(u8, url, "?from=") == null) continue;
        return pool.allocator.dupe(u8, url);
    }
    return error.NoTestRequest;
}

test "two tabs on two renderers: each renderer's DevTools hears its own tab's fetches only, on the context's one network (lane conc1 B5b)" {
    // The renderers share their Profile's network context; its fetch
    // observers are one per renderer thread ([ruling conc1-33] (b)), so a's
    // Network domain is told of a's fetch and b's of b's - never of each
    // other's (one observer slot would be the last renderer's alone).
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    (try send(pool.client, "Network.enable", "{}", a.session)).deinit();
    (try send(pool.client, "Network.enable", "{}", b.session)).deinit();
    _ = pool.client.dropQueued("Network.requestWillBeSent");
    const from_a = try pool.evaluate(&a, "fetch('/frame.html?from=a'); 'sent'");
    allocator.free(from_a);
    const heard_a = try nextTestRequestOn(pool, &a);
    defer allocator.free(heard_a);
    try testing.expect(std.mem.endsWith(u8, heard_a, "/frame.html?from=a"));
    const from_b = try pool.evaluate(&b, "fetch('/frame.html?from=b'); 'sent'");
    allocator.free(from_b);
    // b's session's next request is b's own: a's never reached it.
    const heard_b = try nextTestRequestOn(pool, &b);
    defer allocator.free(heard_b);
    try testing.expect(std.mem.endsWith(u8, heard_b, "/frame.html?from=b"));
}

/// The shared workers Target.getTargets lists, of `type` shared_worker.
fn sharedWorkerTargets(pool: *Pool) !usize {
    const listed = try send(pool.client, "Target.getTargets", "{}", "");
    defer listed.deinit();
    var found: usize = 0;
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, cdp.stringAt(info, "type") orelse "", "shared_worker")) found += 1;
    }
    return found;
}

test "two tabs on two renderers: one shared worker both connect to is ONE target of the context, listed by Target.getTargets (lane conc1 B6a-1)" {
    // The context's shared workers are its Profile's (html
    // SharedWorkerManager.Home): the context's worker door is installed on
    // the Profile's scope too, as Chrome's DevTools lists a shared worker
    // its StoragePartition's SharedWorkerServiceImpl runs once, whichever
    // renderers connect to it.
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    // A's page makes the worker's script a blob URL - the Profile's, which
    // b's page of the same storage key resolves too (lane conc1 B5a).
    const url = try pool.evaluate(&a, "globalThis.url = URL.createObjectURL(new Blob(['let n = 0; onconnect = e => { n += 1; e.ports[0].postMessage(n); };'], { type: 'text/javascript' })); url");
    defer allocator.free(url);
    const connect_a = "globalThis.heard = []; globalThis.worker = new SharedWorker(url, 'conc1-pool'); worker.port.onmessage = e => heard.push(e.data); worker.port.start(); 'ok'";
    allocator.free(try pool.evaluate(&a, connect_a));
    try waitFor(pool, &a, "heard.join()", "1");
    var connect_b_buffer: [512]u8 = undefined;
    const connect_b = try std.fmt.bufPrint(&connect_b_buffer, "globalThis.heard = []; globalThis.worker = new SharedWorker('{s}', 'conc1-pool'); worker.port.onmessage = e => heard.push(e.data); worker.port.start(); 'ok'", .{url});
    allocator.free(try pool.evaluate(&b, connect_b));
    // B joined A's worker: its second connection.
    try waitFor(pool, &b, "heard.join()", "2");
    const deadline: give_up.Deadline = .default();
    while (try sharedWorkerTargets(pool) == 0 and !deadline.expired()) platform.sleepThread(20 * std.time.ns_per_ms);
    try testing.expectEqual(@as(usize, 1), try sharedWorkerTargets(pool));
}

/// A Browser of the pool's Profile that no DevTools serves: its page, on
/// the site's `path`, runs `source` (a string's value), on its own thread.
const Unserved = struct {
    url: []const u8,
    source: []const u8 = "''",
    load: bool = false,
    text: ?[]u8 = null,
    failure: ?anyerror = null,
    allocator: std.mem.Allocator,

    fn run(ctx: ?*anyopaque, b: *browser.Browser) void {
        const self: *Unserved = @ptrCast(@alignCast(ctx.?));
        self.steps(b) catch |err| {
            self.failure = err;
        };
    }

    fn steps(self: *Unserved, b: *browser.Browser) !void {
        if (self.load) {
            try b.navigateWithOptions(self.url, .window, .{ .skip_load = true });
            const page = b.current_context orelse return error.NoPage;
            try page.loadHTML("<!doctype html><body></body>", .{ .base_url = self.url });
            return;
        }
        const held = try b.evaluateScript(self.source);
        defer held.release();
        const realm = b.getRealm() orelse return error.NoRealm;
        self.text = try engine.convertToDOMString(realm, held.borrow(), self.allocator);
    }
};

fn unservedEval(host: *browser.BrowserHost, allocator: std.mem.Allocator, url: []const u8, source: []const u8) ![]u8 {
    var job: Unserved = .{ .url = url, .source = source, .allocator = allocator };
    try host.call(&job, Unserved.run);
    if (job.failure) |err| return err;
    return job.text.?;
}

test "a Profile's shared worker outlives the Browser whose page made it: its later fetches report on its own target's session (lane conc1 B6a-1)" {
    // [ruling conc1-47]. Chrome's model: a shared worker is a target of its
    // own, and its requests report on its own sessions (worker_fetch_observer
    // .zig, result-chrome-4.txt) - no page's - so they reach DevTools
    // whichever Browser's page made it, after that Browser ended too. Only
    // its main script's events are its creator frame's, posted to the
    // creator's loop, and dropped once that loop is gone (WorkerRelay
    // .report_sink: a counted sink, never a freed one).
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);

    // The creator: a Browser of the Profile on the site's origin.
    var url_buffer: [256]u8 = undefined;
    const page_url = try pool.site.url(&url_buffer, "/frame.html");
    const creator = try browser.BrowserHost.start(allocator, .{ .profile = pool.profile });
    var creator_running = true;
    defer if (creator_running) creator.stop();
    {
        var job: Unserved = .{ .url = page_url, .load = true, .allocator = allocator };
        try creator.call(&job, Unserved.run);
        if (job.failure) |err| return err;
        // The Browser's current realm is the new page's only from its
        // loop's next turn: until then a script runs in the page it left.
        var loaded: u32 = 0;
        while (loaded < 250) : (loaded += 1) {
            const href = try unservedEval(creator, allocator, page_url, "location.href");
            defer allocator.free(href);
            if (std.mem.eql(u8, href, page_url)) break;
            platform.sleepThread(20 * std.time.ns_per_ms);
        } else return error.PageNotShown;
    }

    // A's page makes the worker's script a blob URL - the Profile's, which
    // the creator's page of the same storage key resolves.
    const script_url = try pool.evaluate(&a, "globalThis.url = URL.createObjectURL(new Blob(['onconnect = e => { const p = e.ports[0]; p.onmessage = m => { fetch(m.data); }; p.postMessage(1); };'], { type: 'text/javascript' })); url");
    defer allocator.free(script_url);
    var make_buffer: [512]u8 = undefined;
    const make = try std.fmt.bufPrint(&make_buffer, "globalThis.heard = []; globalThis.worker = new SharedWorker('{s}', 'conc1-net'); worker.port.onmessage = e => heard.push(e.data); worker.port.start(); 'made'", .{script_url});
    allocator.free(try unservedEval(creator, allocator, page_url, make));
    const heard_deadline: give_up.Deadline = .default();
    while (!heard_deadline.expired()) {
        const heard = try unservedEval(creator, allocator, page_url, "heard.join()");
        defer allocator.free(heard);
        if (std.mem.eql(u8, heard, "1")) break;
        platform.sleepThread(20 * std.time.ns_per_ms);
    }
    // A joins the creator's worker.
    allocator.free(try pool.evaluate(&a, "globalThis.heard = []; globalThis.worker = new SharedWorker(url, 'conc1-net'); worker.port.onmessage = e => heard.push(e.data); worker.port.start(); 'ok'"));
    try waitFor(pool, &a, "heard.join()", "1");

    // The worker's own target and a session on it, Network enabled.
    var worker_target: ?[]u8 = null;
    defer if (worker_target) |t| allocator.free(t);
    const target_deadline: give_up.Deadline = .default();
    while (worker_target == null and !target_deadline.expired()) {
        const listed = try send(pool.client, "Target.getTargets", "{}", "");
        defer listed.deinit();
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (!std.mem.eql(u8, cdp.stringAt(info, "type") orelse "", "shared_worker")) continue;
            worker_target = try allocator.dupe(u8, cdp.stringAt(info, "targetId").?);
            break;
        }
        if (worker_target == null) platform.sleepThread(20 * std.time.ns_per_ms);
    }
    const target = worker_target orelse return error.NoWorkerTarget;
    const session = try sessionOn(pool.client, allocator, target);
    defer allocator.free(session);
    (try send(pool.client, "Network.enable", "{}", session)).deinit();

    // The creator's Browser ends; A still owns the worker.
    creator_running = false;
    creator.stop();

    var fetch_url_buffer: [256]u8 = undefined;
    const fetch_url = try pool.site.url(&fetch_url_buffer, "/frame.html?after-creator");
    var ask_buffer: [512]u8 = undefined;
    allocator.free(try pool.evaluate(&a, try std.fmt.bufPrint(&ask_buffer, "worker.port.postMessage('{s}'); 'asked'", .{fetch_url})));
    const sent = try pool.client.waitNetworkEventFor("Network.requestWillBeSent", .{ .url_suffix = "/frame.html?after-creator" });
    defer sent.deinit();
    try testing.expectEqualStrings(session, cdp.stringAt(sent.value, "sessionId") orelse "");
}

/// The service workers Target.getTargets lists.
fn serviceWorkerTargets(pool: *Pool) !usize {
    const listed = try send(pool.client, "Target.getTargets", "{}", "");
    defer listed.deinit();
    var found: usize = 0;
    for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
        if (std.mem.eql(u8, cdp.stringAt(info, "type") orelse "", "service_worker")) found += 1;
    }
    return found;
}

test "two tabs on two renderers register one service worker: ONE registration of the context's Profile, ONE target (lane conc1 B6a-2)" {
    // The context's service workers are its Profile's (service_worker
    // .Manager, [ruling conc1-51]): two tabs of the origin on two renderers
    // registering one script and scope reach one registration and one
    // worker, as Chrome's ServiceWorkerContextCore is its StoragePartition's
    // - and its target is listed once, through the door on the Profile's
    // scope (lane conc1 B6a-1).
    var gpa: replay.LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const pool = try Pool.start(allocator, 2, true);
    defer pool.stop();
    var a = try pool.firstTab("/frame.html");
    defer a.deinit(allocator);
    var b = try pool.newTab(null, "/frame.html");
    defer b.deinit(allocator);
    try testing.expectEqual(@as(u32, 2), pool.renderers());

    const register = "globalThis.ready = 'no'; navigator.serviceWorker.register('/sw.js').then(() => navigator.serviceWorker.ready).then(r => { ready = r.active ? 'yes' : 'none'; }, e => { ready = 'failed: ' + e; }); 'ok'";
    allocator.free(try pool.evaluate(&a, register));
    try waitFor(pool, &a, "ready", "yes");
    allocator.free(try pool.evaluate(&b, register));
    try waitFor(pool, &b, "ready", "yes");
    const deadline: give_up.Deadline = .default();
    while (try serviceWorkerTargets(pool) == 0 and !deadline.expired()) platform.sleepThread(20 * std.time.ns_per_ms);
    try testing.expectEqual(@as(usize, 1), try serviceWorkerTargets(pool));
}
