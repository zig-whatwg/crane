//! A browser context with no tab holds no renderer (GH #196, lane idle2,
//! [ruling idle2-3]).
//!
//! The report: each browser context an MCP or CDP client opens kept a
//! Browser - its thread, its JavaScript engine instance - until the context
//! was disposed, and chrome-devtools-mcp never disposes its isolated
//! contexts: threads 24, 34, 44 and footprint 40, 53, 66 MB after three
//! cycles of pages opened and closed in three fresh contexts. Chrome ends a
//! renderer process once no frame, keep-alive, worker or navigation refers to
//! it (content/browser/renderer_host/render_process_host_impl.cc,
//! RenderProcessHostImpl::Cleanup; chromium 354778f756b8); the browser
//! context - its cookies, its storage - stays in the browser process, and its
//! next tab gets a new renderer.
//!
//! What a test can count: the engine's live agents (every Browser holds one;
//! engine.diagnosticCounters `live_agents`, both OSes) and, on Linux, the
//! process's threads (/proc/self/task). Each wait is for the count to come
//! back, with a give-up limit, never a time.

const std = @import("std");
const testing = std.testing;
const browser = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const replay = @import("cdpr_replay.zig");
const engine = @import("engine");
const give_up = @import("give_up");

const Parsed = std.json.Parsed(std.json.Value);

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

/// The engine's live agents: one per Browser, one per running worker.
fn liveAgents() !i64 {
    if (engine.capabilities.diagnostic_counters == .unsupported) return error.SkipZigTest;
    const counters = try engine.diagnosticCounters(testing.allocator);
    defer testing.allocator.free(counters);
    for (counters) |c| if (std.mem.eql(u8, c.name, "live_agents")) return c.value;
    return error.CounterMissing;
}

/// The process's threads, from /proc/self/task; null where the system has
/// no such listing (macOS).
fn threadCount() ?usize {
    var tasks = std.Io.Dir.cwd().openDir(testing.io, "/proc/self/task", .{ .iterate = true }) catch return null;
    defer tasks.close(testing.io);
    var count: usize = 0;
    var entries = tasks.iterate();
    while (entries.next(testing.io) catch return null) |_| count += 1;
    return count;
}

/// What the process holds when no context but the default one has a tab.
const Baseline = struct {
    agents: i64,
    threads: ?usize,

    fn take() !Baseline {
        return .{ .agents = try liveAgents(), .threads = threadCount() };
    }

    /// What `expectBack` counts besides the live agents.
    const Also = union(enum) {
        /// The process's threads too (Linux): none of the renderers', and at
        /// most `profiles` more - the threads of the contexts' Profiles,
        /// which outlive their renderers (each Profile's own thread, and the
        /// network thread of one whose pages fetched; their idle exit is a
        /// follow-up of GH #196).
        threads: struct { profiles: usize },
        /// The agents alone.
        agents_only,
    };

    /// Until the live agents - and, `also`, on Linux the threads - are back
    /// at the baseline: every renderer a tabless context ran has ended.
    fn expectBack(self: Baseline, what: []const u8, also: Also) !void {
        const deadline: give_up.Deadline = .default();
        while (true) {
            const agents = try liveAgents();
            const threads = threadCount();
            const threads_back = switch (also) {
                .agents_only => true,
                .threads => |t| if (self.threads) |base| threads.? <= base + t.profiles else true,
            };
            if (agents <= self.agents and threads_back) return;
            if (deadline.expired()) {
                std.debug.print("{s}: {d} live agents (baseline {d}), {?d} threads (baseline {?d})\n", .{ what, agents, self.agents, threads, self.threads });
                return error.RendererStillRunning;
            }
            try testing.io.sleep(.fromMilliseconds(10), .awake);
        }
    }
};

/// A default Browser, a DevTools server over it and one CDP connection.
const Fixture = struct {
    allocator: std.mem.Allocator,
    host: *browser.BrowserHost,
    server: *devtools.Server,
    client: *cdp.Client,
    site: *replay.Site,

    fn start(allocator: std.mem.Allocator) !*Fixture {
        const self = try allocator.create(Fixture);
        errdefer allocator.destroy(self);
        const host = try browser.BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
        errdefer server.stop();
        var path_buffer: [96]u8 = undefined;
        const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
        const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
        errdefer client.close();
        if (client.upgrade_status != 101) return error.UpgradeRefused;
        const site = try replay.Site.start(allocator);
        self.* = .{ .allocator = allocator, .host = host, .server = server, .client = client, .site = site };
        return self;
    }

    fn stop(self: *Fixture) void {
        self.client.close();
        self.server.stop();
        self.host.stop();
        self.site.stop();
        self.allocator.destroy(self);
    }

    /// Target.createBrowserContext: its id, OWNED.
    fn newContext(self: *Fixture) ![]u8 {
        const made = try send(self.client, "Target.createBrowserContext", "{}", "");
        defer made.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(made.value, "result.browserContextId") orelse return error.NoContext);
    }

    /// Target.createTarget in `context`: its target id, OWNED.
    fn newTab(self: *Fixture, context: []const u8, url: []const u8) ![]u8 {
        var buffer: [512]u8 = undefined;
        const made = try send(self.client, "Target.createTarget", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ url, context }), "");
        defer made.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(made.value, "result.targetId") orelse return error.NoTarget);
    }

    fn closeTab(self: *Fixture, target: []const u8) !void {
        var buffer: [256]u8 = undefined;
        (try send(self.client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{target}), "")).deinit();
    }

    /// A flat session on `target`, its Page domain on: its id, OWNED.
    fn attach(self: *Fixture, target: []const u8) ![]u8 {
        var buffer: [256]u8 = undefined;
        const attached = try send(self.client, "Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
        defer attached.deinit();
        const session = try self.allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached);
        errdefer self.allocator.free(session);
        (try send(self.client, "Page.enable", "{}", session)).deinit();
        return session;
    }

    /// Page.navigate the session's tab to the site's `page`, then its load.
    fn load(self: *Fixture, session: []const u8, page: []const u8) !void {
        var url_buffer: [256]u8 = undefined;
        const url = try self.site.url(&url_buffer, page);
        var buffer: [512]u8 = undefined;
        _ = self.client.dropQueued("Page.loadEventFired");
        const navigated = try send(self.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{url}), session);
        defer navigated.deinit();
        if (cdp.stringAt(navigated.value, "result.errorText")) |text| {
            std.debug.print("Page.navigate {s}: {s}\n", .{ url, text });
            return error.NavigationFailed;
        }
        (try self.client.waitEventOn("Page.loadEventFired", session)).deinit();
    }

    /// `expression`'s string value in the session's page, OWNED.
    fn evaluate(self: *Fixture, session: []const u8, expression: []const u8) ![]u8 {
        var buffer: [1024]u8 = undefined;
        const answer = try send(self.client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{expression}), session);
        defer answer.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(answer.value, "result.result.value") orelse "");
    }
};

test "a context's renderer ends with its last tab, in every fresh context, cycle after cycle: live agents back at the baseline, and no thread of any renderer left" {
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const baseline = try Baseline.take();
    // chrome-devtools-mcp's pattern: fresh isolated contexts per cycle, a
    // page opened and closed in each, the contexts never disposed.
    for (0..3) |cycle| {
        var contexts: [3][]u8 = undefined;
        var made: usize = 0;
        defer for (contexts[0..made]) |c| testing.allocator.free(c);
        for (&contexts) |*c| {
            c.* = try f.newContext();
            made += 1;
            const tab = try f.newTab(c.*, "about:blank");
            defer testing.allocator.free(tab);
            try f.closeTab(tab);
        }
        try baseline.expectBack("three fresh contexts, each with its tab closed", .{ .threads = .{ .profiles = 3 * (cycle + 1) } });
    }
}

test "a context's next tab after its renderer ended starts one again, and the context's web state outlived it: its cookie and its localStorage item are read there" {
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const baseline = try Baseline.take();
    const context = try f.newContext();
    defer testing.allocator.free(context);

    const first = try f.newTab(context, "about:blank");
    defer testing.allocator.free(first);
    const first_session = try f.attach(first);
    defer testing.allocator.free(first_session);
    try f.load(first_session, "/index.html");
    const set = try f.evaluate(first_session, "document.cookie = 'kept=1; path=/'; localStorage.setItem('kept', 'yes'); 'set'");
    defer testing.allocator.free(set);
    try testing.expectEqualStrings("set", set);
    try f.closeTab(first);
    try baseline.expectBack("the context's only tab closed", .agents_only);

    const next = try f.newTab(context, "about:blank");
    defer testing.allocator.free(next);
    const next_session = try f.attach(next);
    defer testing.allocator.free(next_session);
    try f.load(next_session, "/index.html");
    const read = try f.evaluate(next_session, "document.cookie + '|' + localStorage.getItem('kept')");
    defer testing.allocator.free(read);
    try testing.expectEqualStrings("kept=1|yes", read);
    try f.closeTab(next);
    try baseline.expectBack("the context's next tab closed", .agents_only);
}

test "a context keeps its renderer while a tab not made yet waits for it: the last made tab's close does not end it" {
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const context = try f.newContext();
    defer testing.allocator.free(context);
    const busy = try f.newTab(context, "about:blank");
    defer testing.allocator.free(busy);
    const busy_session = try f.attach(busy);
    defer testing.allocator.free(busy_session);

    // The tab's script holds its Browser's thread, so the next tab of the
    // context is made later (a PendingTab, GH #130).
    const spin_id = f.client.next_id;
    f.client.next_id += 1;
    var spin_buffer: [256]u8 = undefined;
    try f.client.sendText(try std.fmt.bufPrint(&spin_buffer, "{{\"id\":{d},\"method\":\"Runtime.evaluate\",\"params\":{{\"expression\":\"for (;;) {{}}\"}},\"sessionId\":\"{s}\"}}", .{ spin_id, busy_session }));
    const pending = try f.newTab(context, "about:blank");
    defer testing.allocator.free(pending);
    // Closing the busy tab stops its script (GH #130) and removes its
    // target; the pending one still needs the renderer.
    try f.closeTab(busy);
    const session = try f.attach(pending);
    defer testing.allocator.free(session);
    const answer = try f.evaluate(session, "'made ' + (1 + 1)");
    defer testing.allocator.free(answer);
    try testing.expectEqualStrings("made 2", answer);
    try f.closeTab(pending);
}
