//! The fixture lane cdpworker1's worker-target tests share (GH #87;
//! f3_worker_targets_test.zig, f3_worker_network_test.zig): a tab on
//! f3_worker_site.zig's page, a devtools server on its Browser (a context the
//! server does not own: the console's), and a client on the browser target
//! that discovers targets and has a flat session on the page.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const give_up = @import("give_up");
const cdp = @import("cdp_client.zig");
const site_mod = @import("f3_worker_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
pub const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

pub const Fixture = struct {
    allocator: std.mem.Allocator,
    site: *site_mod.Site,
    host: *BrowserHost,
    tab: Browser.TabId,
    server: ?*devtools.Server,
    client: ?*cdp.Client,
    /// The page target's session. OWNED.
    page_session: []u8,
    /// The page target's id (its main frame's): a dedicated worker's
    /// parentId and parentFrameId.
    page_id_buffer: [32]u8 = undefined,

    const Options = struct {
        /// The page session's Target.setAutoAttach: its
        /// waitForDebuggerOnStart, or null for no auto-attach.
        page_auto_attach: ?bool = null,
        /// The browser session's (shared and service workers), the same way.
        browser_auto_attach: ?bool = null,
        /// The Browser runs on the testing platform's virtual clock
        /// (PlatformBrowserOptions.virtual_clock): its time moves only when
        /// its loop is idle with a timer due, or when the test moves it.
        virtual_clock: bool = false,
        /// The host's calls give up on a Browser that stopped, not one a
        /// starved host makes slow (BrowserHost.test_give_up, GH #616): set
        /// on the host before anything is asked of it, so the fixture's own
        /// navigation waits that way too. Null: real-time limits.
        give_up: ?BrowserHost.TestGiveUp = null,
    };

    /// A tab on the site's page; a server on the host's Browser (a context
    /// the server does not own: the console's); a client on the browser
    /// target that discovers targets and has a flat session on the page.
    pub fn open(allocator: std.mem.Allocator, options: Options) !Fixture {
        const site = try site_mod.Site.start(allocator);
        errdefer site.stop();
        const host = try BrowserHost.start(allocator, .{ .platform = .{ .virtual_clock = options.virtual_clock } });
        errdefer host.stop();
        host.test_give_up = options.give_up;
        const tab = try host.createTab(.{});
        var url_buffer: [96]u8 = undefined;
        const loaded = try host.navigate(allocator, tab, try site.url(&url_buffer, "/page.html"), .{ .wait = .complete, .timeout_ms = give_up.hostCall(give_up.default_ms) });
        allocator.free(loaded);
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buffer: [96]u8 = undefined;
        const client = try cdp.Client.openWebSocket(allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
        errdefer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;

        const discover = try client.call("Target.setDiscoverTargets", "{\"discover\":true,\"filter\":[{}]}", "");
        discover.deinit();
        const page_url = try site.url(&url_buffer, "/page.html");
        var page_id_buffer: [32]u8 = undefined;
        const page_session = try attachPage(allocator, client, page_url, &page_id_buffer);
        errdefer allocator.free(page_session);
        var fx: Fixture = .{ .allocator = allocator, .site = site, .host = host, .tab = tab, .server = server, .client = client, .page_session = page_session, .page_id_buffer = page_id_buffer };
        if (options.page_auto_attach) |wait| try fx.autoAttach(page_session, wait, "[{}]");
        // Puppeteer's browser-session filter, the tabs left out too: only
        // the workers that are no page's child attach here.
        if (options.browser_auto_attach) |wait| try fx.autoAttach("", wait, "[{\"type\":\"page\",\"exclude\":true},{\"type\":\"tab\",\"exclude\":true},{}]");
        _ = client.dropQueued("Target.targetCreated");
        _ = client.dropQueued("Target.targetInfoChanged");
        return fx;
    }

    pub fn attachPage(allocator: std.mem.Allocator, client: *cdp.Client, page_url: []const u8, page_id: *[32]u8) ![]u8 {
        const listed = try client.call("Target.getTargets", "{}", "");
        defer listed.deinit();
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (!std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) continue;
            if (!std.mem.eql(u8, cdp.stringAt(info, "url").?, page_url)) continue;
            const id = cdp.stringAt(info, "targetId").?;
            if (id.len != page_id.len) return error.UnexpectedTargetId;
            @memcpy(page_id, id);
            var params_buffer: [128]u8 = undefined;
            const attached = try client.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(info, "targetId").?}), "");
            defer attached.deinit();
            return allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.AttachRefused);
        }
        return error.NoPageTarget;
    }

    pub fn autoAttach(self: *Fixture, session: []const u8, wait: bool, filter: []const u8) !void {
        var params_buffer: [256]u8 = undefined;
        const params = try std.fmt.bufPrint(&params_buffer, "{{\"autoAttach\":true,\"waitForDebuggerOnStart\":{},\"flatten\":true,\"filter\":{s}}}", .{ wait, filter });
        const reply = try self.client.?.call("Target.setAutoAttach", params, session);
        reply.deinit();
        // The targets that exist already (none of them a worker).
        _ = self.client.?.dropQueued("Target.attachedToTarget");
    }

    /// The client goes, then the server - the console's own Browser runs on.
    pub fn stopServer(self: *Fixture) void {
        if (self.client) |c| c.close();
        self.client = null;
        if (self.server) |s| s.stop();
        self.server = null;
    }

    pub fn close(self: *Fixture) void {
        self.allocator.free(self.page_session);
        self.stopServer();
        self.host.stop();
        self.site.stop();
    }

    pub fn url(self: *Fixture, buffer: []u8, path: []const u8) ![]const u8 {
        return self.site.url(buffer, path);
    }

    pub fn pageId(self: *const Fixture) []const u8 {
        return &self.page_id_buffer;
    }

    /// `source` evaluated in the tab, its promise awaited: the BiDi remote
    /// value's JSON. OWNED.
    pub fn evaluate(self: *Fixture, source: []const u8) ![]u8 {
        const result = try self.host.evaluate(self.allocator, self.tab, source, .{ .await_promise = true }, give_up.hostCall(give_up.default_ms));
        defer result.deinit(self.allocator);
        return self.allocator.dupe(u8, result.json);
    }

    pub fn expectEvaluate(self: *Fixture, source: []const u8, expected: []const u8) !void {
        const got = try self.evaluate(source);
        defer self.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    /// The page's log of its workers' messages, once it holds `count` of
    /// them, joined with ",": a promise the tab settles when they came.
    pub fn expectLog(self: *Fixture, count: usize, expected: []const u8) !void {
        var source_buffer: [256]u8 = undefined;
        const source = try std.fmt.bufPrint(&source_buffer, "new Promise((r) => {{ const t = setInterval(() => {{ if (log.length >= {d}) {{ clearInterval(t); r(log.join(',')); }} }}, 5); }})", .{count});
        var expected_buffer: [256]u8 = undefined;
        try self.expectEvaluate(source, try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"string\",\"value\":\"{s}\"}}", .{expected}));
    }

    pub fn call(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !std.json.Parsed(std.json.Value) {
        return self.client.?.call(method, params, session);
    }

    /// `method` on `session`, answered with a result (no error).
    pub fn ok(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !void {
        const r = try self.call(method, params, session);
        defer r.deinit();
        if (cdp.at(r.value, "result") == null) {
            std.debug.print("{s} failed: {s}\n", .{ method, cdp.stringAt(r.value, "error.message") orelse "?" });
            return error.CommandFailed;
        }
    }

    /// Send `method` on `session` without waiting for its answer: its id.
    pub fn sendOnly(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !i64 {
        const client = self.client.?;
        const id = client.next_id;
        client.next_id += 1;
        var buffer: [512]u8 = undefined;
        const text = try std.fmt.bufPrint(&buffer, "{{\"id\":{d},\"method\":\"{s}\",\"params\":{s},\"sessionId\":\"{s}\"}}", .{ id, method, params, session });
        try client.sendText(text);
        return id;
    }

    /// Whether an answer to command `id` has come (among the queued
    /// messages, after a devtools-thread round trip).
    pub fn answered(self: *Fixture, id: i64) !bool {
        const r = try self.call("Browser.getVersion", "{}", "");
        r.deinit();
        var prefix_buffer: [32]u8 = undefined;
        const prefix = try std.fmt.bufPrint(&prefix_buffer, "{{\"id\":{d},", .{id});
        for (self.client.?.queued.items) |text| {
            if (std.mem.startsWith(u8, text, prefix)) return true;
        }
        return false;
    }

    /// The next `method` event sent on `session` ("" for the browser
    /// session) - of a target of type `target_type` when given - among the
    /// queued messages, else after another devtools-thread round trip;
    /// error.EventNeverCame past the deadline. OWNED.
    pub fn awaitEvent(self: *Fixture, method: []const u8, session: ?[]const u8, target_type: ?[]const u8) !std.json.Parsed(std.json.Value) {
        const methods = [_][]const u8{method};
        return self.awaitFirstOf(&methods, session, target_type);
    }

    /// The first of `methods` that comes on `session` (null: on any), as
    /// `awaitEvent`: what an order test reads.
    pub fn awaitFirstOf(self: *Fixture, methods: []const []const u8, session: ?[]const u8, target_type: ?[]const u8) !std.json.Parsed(std.json.Value) {
        const client = self.client.?;
        const deadline = give_up.Deadline.default();
        while (true) {
            var i: usize = 0;
            while (i < client.queued.items.len) : (i += 1) {
                const parsed = try std.json.parseFromSlice(std.json.Value, self.allocator, client.queued.items[i], .{});
                if (matches(parsed.value, methods, session, target_type)) {
                    self.allocator.free(client.queued.orderedRemove(i));
                    return parsed;
                }
                parsed.deinit();
            }
            if (deadline.expired()) {
                std.debug.print("no {s} on session \"{s}\" in {d} ms\n", .{ methods[0], session orelse "(any)", give_up.default_ms });
                return error.EventNeverCame;
            }
            const r = try client.call("Browser.getVersion", "{}", "");
            r.deinit();
        }
    }

    fn matches(value: std.json.Value, methods: []const []const u8, session: ?[]const u8, target_type: ?[]const u8) bool {
        const method = cdp.stringAt(value, "method") orelse return false;
        for (methods) |m| {
            if (!std.mem.eql(u8, m, method)) continue;
            if (session) |wanted| if (!std.mem.eql(u8, cdp.stringAt(value, "sessionId") orelse "", wanted)) return false;
            const wanted = target_type orelse return true;
            const t = cdp.stringAt(value, "params.targetInfo.type") orelse return true;
            return std.mem.eql(u8, t, wanted);
        }
        return false;
    }
};

/// The worker session an attachedToTarget names, copied into `buffer`.
pub fn sessionOf(attached: std.json.Value, buffer: []u8) []const u8 {
    const id = cdp.stringAt(attached, "params.sessionId").?;
    @memcpy(buffer[0..id.len], id);
    return buffer[0..id.len];
}

/// The worker `w` busy in a task for `ms` (its `busy` op): it has said so,
/// so a command sent now waits behind the task. Its log then holds
/// "started,busy start".
pub fn startBusy(fx: *Fixture, ms: u32) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w.postMessage('busy|{d}'); 0", .{ms})));
    try fx.expectLog(2, "started,busy start");
}
