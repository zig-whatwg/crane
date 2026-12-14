//! A crashed tab is brought back by Page.reload or Page.navigate, as Chrome
//! brings it back (GH #420, lane crash420; [ruling crash420-1]).
//!
//! Chrome 157.0.8103.51, headless, macOS, a tab whose page exhausts its heap
//! (a runaway promise chain under --max-old-space-size=64), driven over raw
//! CDP in both attach modes - flat sessions and the tab's own page socket
//! behave the same (wpt-results/lanes/crash420/evidence/probe/probe.mjs ->
//! result-chrome-{flat,page}-{reload,navigate,close}.txt,
//! result-chrome-flat-detach.txt, result-chrome-flat-reload-browser.txt):
//! - while the tab is crashed, what the browser process answers itself is
//!   answered at once - Target.getTargetInfo, Page.bringToFront {},
//!   Page.captureScreenshot -32603 "Internal error", Page.crash -32000 "The
//!   target has already crashed", Input.dispatchKeyEvent {},
//!   Input.dispatchMouseEvent -32603 "Internal error", and Inspector.enable,
//!   which tells Inspector.targetCrashed again BEFORE its answer {}
//!   (InspectorHandler::Enable);
//! - every other command waits - an unknown method, the commands sent on the
//!   IO thread (Runtime.terminateExecution) and the command in flight at the
//!   crash included - in its session's pending messages;
//! - Input.insertText is never answered, not even after the reload;
//! - Page.reload (or Page.navigate) starts a new renderer. Every waiting
//!   command is answered -32000 "Target crashed" - per session in the order
//!   it came, the sessions in the order they attached - then
//!   Inspector.targetReloadedAfterCrash goes to each session that was told
//!   Inspector.targetCrashed (not to one attached after the crash that never
//!   sent Inspector.enable), then the reload is answered
//!   (render_frame_devtools_agent_host.cc UpdateFrameAlive ->
//!   devtools_session.cc ClearPendingMessages(did_crash) ->
//!   inspector_handler.cc TargetReloadedAfterCrash; Chromium 461c62b66d);
//! - the target id, the main frame id and every session id stay;
//! - a session that detaches, or whose target closes, while its commands
//!   wait: they are never answered.
//!
//! The context's renderers have a small memory limit (BrowserConfig.
//! js_memory_limit), so the runaway reaches it in well under a second.

const std = @import("std");
const testing = std.testing;
const browser = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const platform = @import("platform");

const Parsed = std.json.Parsed(std.json.Value);

const mb = 1024 * 1024;
const memory_limit = 48 * mb;

const page_url = "data:text/html,<title>page</title><p>page";
const other_url = "data:text/html,<title>other</title><p>other";
const runaway_chain = "function step() { return Promise.resolve().then(step) } step(); 1";
/// The runaway as a command in flight at the crash: its evaluation awaits a
/// promise that never settles, so its answer is still owed when the heap
/// runs out - in Chrome and here alike. (A plain evaluation of the runaway
/// is answered before its microtasks run here, and never in Chrome, whose
/// inspector runs them inside the evaluation: V8InspectorSession's
/// MicrotasksScope under Blink's scoped microtask policy.)
const runaway_params = "{\"expression\":\"" ++ runaway_chain ++ "; new Promise(() => {})\",\"awaitPromise\":true}";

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

/// Send a command and return its id at once, without waiting for an answer.
fn sendOnly(client: *cdp.Client, method: []const u8, params: []const u8, session: []const u8) !i64 {
    const id = client.next_id;
    client.next_id += 1;
    var message: std.ArrayList(u8) = .empty;
    defer message.deinit(testing.allocator);
    try message.print(testing.allocator, "{{\"id\":{d},\"method\":\"{s}\",\"params\":{s}", .{ id, method, params });
    if (session.len > 0) try message.print(testing.allocator, ",\"sessionId\":\"{s}\"", .{session});
    try message.appendSlice(testing.allocator, "}");
    try client.sendText(message.items);
    return id;
}

fn attach(client: *cdp.Client, target: []const u8) ![]u8 {
    var buffer: [160]u8 = undefined;
    const attached = try send(client, "Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
    defer attached.deinit();
    return testing.allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached);
}

/// Every message a client receives, in arrival order, from one point on.
const Log = struct {
    items: std.ArrayList(Parsed) = .empty,

    fn deinit(self: *Log) void {
        for (self.items.items) |p| p.deinit();
        self.items.deinit(testing.allocator);
    }

    /// Read until the answer to `id` - kept as the last item - within a
    /// minute: a wait past it prints what came and fails, naming the id.
    fn until(self: *Log, client: *cdp.Client, id: i64) !void {
        const deadline = platform.monotonicMillis() + 60_000;
        while (true) {
            if (client.queued.items.len == 0 and client.pending.items.len == 0) {
                const left = deadline - platform.monotonicMillis();
                if (left <= 0) {
                    std.debug.print("no answer to #{d} in 60 s; the last messages:\n", .{id});
                    const from = self.items.items.len -| 12;
                    for (self.items.items[from..]) |p| std.debug.print("  {f}\n", .{std.json.fmt(p.value, .{})});
                    return error.NoAnswerInTime;
                }
                var ready: [1]std.posix.pollfd = .{.{ .fd = client.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
                if ((std.posix.poll(&ready, @intCast(@min(left, 200))) catch 0) == 0) continue;
            }
            const text = (try client.receive()) orelse return error.ConnectionClosed;
            defer testing.allocator.free(text);
            const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, text, .{ .allocate = .alloc_always });
            self.items.append(testing.allocator, parsed) catch |err| {
                parsed.deinit();
                return err;
            };
            if (answerId(parsed.value)) |got| if (got == id) return;
        }
    }

    fn indexOfAnswer(self: *const Log, id: i64) ?usize {
        for (self.items.items, 0..) |p, i| if (answerId(p.value)) |got| if (got == id) return i;
        return null;
    }

    fn answer(self: *const Log, id: i64) ?std.json.Value {
        const i = self.indexOfAnswer(id) orelse return null;
        return self.items.items[i].value;
    }

    /// The first `method` event on `session` ("" for none) at or after `from`.
    fn indexOfEvent(self: *const Log, method: []const u8, session: []const u8, from: usize) ?usize {
        for (self.items.items[from..], from..) |p, i| {
            if (!std.mem.eql(u8, cdp.stringAt(p.value, "method") orelse continue, method)) continue;
            if (!std.mem.eql(u8, cdp.stringAt(p.value, "sessionId") orelse "", session)) continue;
            return i;
        }
        return null;
    }
};

fn answerId(value: std.json.Value) ?i64 {
    if (value != .object) return null;
    if (value.object.get("method") != null) return null;
    const id = value.object.get("id") orelse return null;
    return if (id == .integer) id.integer else null;
}

/// Whether `answer` is the error `code` `message`.
fn isError(answer: std.json.Value, code: i64, message: []const u8) bool {
    const got_message = cdp.stringAt(answer, "error.message") orelse return false;
    const got_code = cdp.at(answer, "error.code") orelse return false;
    return got_code == .integer and got_code.integer == code and std.mem.eql(u8, got_message, message);
}

fn isTargetCrashed(answer: std.json.Value) bool {
    return isError(answer, -32000, "Target crashed");
}

/// Whether `answer` is a success whose result is the empty object.
fn isEmptyResult(answer: std.json.Value) bool {
    const result = cdp.at(answer, "result") orelse return false;
    return result == .object and result.object.count() == 0;
}

fn expectAnsweredWith(log: *const Log, id: i64, what: []const u8, ok: bool) !void {
    if (ok) return;
    if (log.answer(id)) |a| {
        std.debug.print("{s} (#{d}) answered {f}\n", .{ what, id, std.json.fmt(a, .{}) });
    } else std.debug.print("{s} (#{d}) not answered\n", .{ what, id });
    return error.WrongAnswer;
}

/// `expression` evaluated on `session` until it gives the string
/// `expected`: a loading page's commands wait for its navigation.
fn evaluateOn(client: *cdp.Client, session: []const u8, expression: []const u8, expected: []const u8) !void {
    var buffer: [512]u8 = undefined;
    const params = try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{expression});
    const deadline = platform.monotonicMillis() + 30_000;
    var last_buffer: [512]u8 = undefined;
    var last: []const u8 = "no answer";
    while (true) {
        const answer = try client.call("Runtime.evaluate", params, session);
        defer answer.deinit();
        if (std.mem.eql(u8, cdp.stringAt(answer.value, "result.result.value") orelse "", expected)) return;
        last = std.fmt.bufPrint(&last_buffer, "{f}", .{std.json.fmt(answer.value, .{})}) catch "an answer too long to show";
        if (platform.monotonicMillis() >= deadline) {
            std.debug.print("{s} never evaluated to {s}; the last answer: {s}\n", .{ expression, expected, last });
            return error.NeverEvaluated;
        }
        std.Io.sleep(std.testing.io, .fromMilliseconds(20), .awake) catch {};
    }
}

/// A default Browser and a server whose contexts run `renderer_limit`
/// renderers, every renderer with the small memory limit, and one client on
/// the browser target.
const Fixture = struct {
    allocator: std.mem.Allocator,
    profile: *browser.Profile,
    host: *browser.BrowserHost,
    server: *devtools.Server,
    client: *cdp.Client,

    fn start(allocator: std.mem.Allocator, renderer_limit: u32) !*Fixture {
        const self = try allocator.create(Fixture);
        errdefer allocator.destroy(self);
        const profile = try browser.Profile.create(allocator, .{});
        errdefer profile.release();
        const config: browser.BrowserConfig = .{ .profile = profile, .js_memory_limit = memory_limit };
        const host = try browser.BrowserHost.start(allocator, config);
        errdefer host.stop();
        var context_config = config;
        context_config.profile = null;
        const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host, .default_profile = profile, .renderer_limit = renderer_limit, .context_config = context_config });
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

    /// The default context's first page target, OWNED.
    fn firstTarget(self: *Fixture) ![]u8 {
        const listed = try send(self.client, "Target.getTargets", "{}", "");
        defer listed.deinit();
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) return self.allocator.dupe(u8, cdp.stringAt(info, "targetId").?);
        }
        return error.NoTarget;
    }

    /// A new tab at `url` (of `context`, or the default one), OWNED.
    fn newTarget(self: *Fixture, url: []const u8, context: ?[]const u8) ![]u8 {
        var buffer: [256]u8 = undefined;
        const params = if (context) |c|
            try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ url, c })
        else
            try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{url});
        const made = try send(self.client, "Target.createTarget", params, "");
        defer made.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(made.value, "result.targetId").?);
    }

    fn evaluateUntil(self: *Fixture, client: *cdp.Client, session: []const u8, expression: []const u8, expected: []const u8) !void {
        _ = self;
        return evaluateOn(client, session, expression, expected);
    }

    /// Crash `target`'s tab with the runaway sent on `session` (its id
    /// returned: it is never answered before the reload), and read Chrome's
    /// order: Inspector.targetCrashed on each of `told`, then the
    /// discoverers' Target.targetCrashed.
    fn crash(self: *Fixture, client: *cdp.Client, session: []const u8, target: []const u8, told: usize) !i64 {
        const id = try sendOnly(client, "Runtime.evaluate", runaway_params, session);
        var heard: usize = 0;
        while (heard < told) : (heard += 1) (try client.waitEvent("Inspector.targetCrashed")).deinit();
        while (true) {
            const event = try self.client.waitEvent("Target.targetCrashed");
            defer event.deinit();
            if (std.mem.eql(u8, cdp.stringAt(event.value, "params.targetId").?, target)) break;
        }
        return id;
    }
};

test "Page.reload brings back a crashed tab on flat sessions: what the browser answers is answered at once, the rest waits - the command in flight at the crash too - and is answered \"Target crashed\" at the reload, then Inspector.targetReloadedAfterCrash to the sessions told of the crash; the tab answers again under the same ids" {
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const t = try f.newTarget(page_url, null);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    const b = try attach(f.client, t);
    defer testing.allocator.free(b);
    try f.evaluateUntil(f.client, a, "document.title", "page");

    const runaway = try f.crash(f.client, a, t, 2);
    // A session attached after the crash, that sends no Inspector.enable.
    const c = try attach(f.client, t);
    defer testing.allocator.free(c);

    // While crashed.
    const evaluate_a = try sendOnly(f.client, "Runtime.evaluate", "{\"expression\":\"1 + 1\"}", a);
    const unknown_a = try sendOnly(f.client, "Foo.bar", "{}", a);
    const inspector_enable = try sendOnly(f.client, "Inspector.enable", "{}", a);
    const bring_to_front = try sendOnly(f.client, "Page.bringToFront", "{}", a);
    const screenshot = try sendOnly(f.client, "Page.captureScreenshot", "{}", a);
    const crash_again = try sendOnly(f.client, "Page.crash", "{}", a);
    const key = try sendOnly(f.client, "Input.dispatchKeyEvent", "{\"type\":\"keyDown\",\"key\":\"a\"}", a);
    const mouse = try sendOnly(f.client, "Input.dispatchMouseEvent", "{\"type\":\"mouseMoved\",\"x\":1,\"y\":1}", a);
    const insert_text = try sendOnly(f.client, "Input.insertText", "{\"text\":\"x\"}", a);
    const terminate = try sendOnly(f.client, "Runtime.terminateExecution", "{}", a);
    const enable_b = try sendOnly(f.client, "Runtime.enable", "{}", b);
    const evaluate_c = try sendOnly(f.client, "Runtime.evaluate", "{\"expression\":\"2 + 2\"}", c);
    // Answered by the browser too, and last: every answer the commands above
    // get at once comes before it.
    const info = try sendOnly(f.client, "Target.getTargetInfo", "{}", a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, info);
        const enabled_at = log.indexOfAnswer(inspector_enable) orelse return error.InspectorEnableUnanswered;
        try expectAnsweredWith(&log, inspector_enable, "Inspector.enable", isEmptyResult(log.answer(inspector_enable).?));
        // Inspector.targetCrashed again, before Inspector.enable's answer.
        const told_at = log.indexOfEvent("Inspector.targetCrashed", a, 0) orelse return error.EnableToldNoCrash;
        try testing.expect(told_at < enabled_at);
        try expectAnsweredWith(&log, bring_to_front, "Page.bringToFront", if (log.answer(bring_to_front)) |x| isEmptyResult(x) else false);
        try expectAnsweredWith(&log, screenshot, "Page.captureScreenshot", if (log.answer(screenshot)) |x| isError(x, -32603, "Internal error") else false);
        try expectAnsweredWith(&log, crash_again, "Page.crash", if (log.answer(crash_again)) |x| isError(x, -32000, "The target has already crashed") else false);
        try expectAnsweredWith(&log, key, "Input.dispatchKeyEvent", if (log.answer(key)) |x| isEmptyResult(x) else false);
        try expectAnsweredWith(&log, mouse, "Input.dispatchMouseEvent", if (log.answer(mouse)) |x| isError(x, -32603, "Internal error") else false);
        try testing.expectEqualStrings(t, cdp.stringAt(log.answer(info).?, "result.targetInfo.targetId") orelse "");
        // The rest waits.
        for ([_]i64{ runaway, evaluate_a, unknown_a, insert_text, terminate, enable_b, evaluate_c }) |id| {
            try expectAnsweredWith(&log, id, "a waiting command", log.answer(id) == null);
        }
    }

    // The reload.
    const reload = try sendOnly(f.client, "Page.reload", "{}", a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, reload);
        // Every waiting command, "Target crashed": A's in the order they
        // came, then B's, then C's (the order the sessions attached).
        var last: usize = 0;
        for ([_]i64{ runaway, evaluate_a, unknown_a, terminate, enable_b, evaluate_c }) |id| {
            const at = log.indexOfAnswer(id) orelse {
                std.debug.print("#{d} not answered at the reload\n", .{id});
                return error.HeldUnanswered;
            };
            try expectAnsweredWith(&log, id, "a waiting command", isTargetCrashed(log.items.items[at].value));
            try testing.expect(at >= last);
            last = at;
        }
        // Then Inspector.targetReloadedAfterCrash, to A and B, not C.
        const reloaded_a = log.indexOfEvent("Inspector.targetReloadedAfterCrash", a, 0) orelse return error.NoReloadedOnA;
        const reloaded_b = log.indexOfEvent("Inspector.targetReloadedAfterCrash", b, 0) orelse return error.NoReloadedOnB;
        try testing.expect(reloaded_a > last and reloaded_b > reloaded_a);
        try testing.expect(log.indexOfEvent("Inspector.targetReloadedAfterCrash", c, 0) == null);
        // Then the reload's answer.
        try expectAnsweredWith(&log, reload, "Page.reload", isEmptyResult(log.answer(reload).?));
        try testing.expect(log.indexOfAnswer(insert_text) == null);
    }

    // The tab answers again, on every session, under the same ids.
    try f.evaluateUntil(f.client, a, "document.title", "page");
    try f.evaluateUntil(f.client, b, "String(3 + 3)", "6");
    try f.evaluateUntil(f.client, c, "String(4 + 4)", "8");
    {
        var buffer: [160]u8 = undefined;
        const got = try send(f.client, "Target.getTargetInfo", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{t}), "");
        defer got.deinit();
        try testing.expectEqualStrings(t, cdp.stringAt(got.value, "result.targetInfo.targetId").?);
        try testing.expectEqualStrings("page", cdp.stringAt(got.value, "result.targetInfo.type").?);
        try testing.expect(cdp.at(got.value, "result.targetInfo.attached").?.bool);
    }
    {
        const tree = try send(f.client, "Page.getFrameTree", "{}", a);
        defer tree.deinit();
        try testing.expectEqualStrings(t, cdp.stringAt(tree.value, "result.frameTree.frame.id").?);
    }
    // Input.insertText is never answered, and C was never told.
    const sentinel = try sendOnly(f.client, "Target.getTargetInfo", "{}", c);
    var rest: Log = .{};
    defer rest.deinit();
    try rest.until(f.client, sentinel);
    try testing.expect(rest.indexOfAnswer(insert_text) == null);
    try testing.expect(rest.indexOfEvent("Inspector.targetReloadedAfterCrash", c, 0) == null);
}

test "Page.reload brings back a crashed tab on its own page socket the same way" {
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const t = try f.newTarget(page_url, null);
    defer testing.allocator.free(t);
    var path_buffer: [96]u8 = undefined;
    const page = try cdp.Client.openWebSocket(testing.allocator, f.server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/page/{s}", .{t}), null);
    defer page.close();
    try testing.expectEqual(@as(u16, 101), page.upgrade_status);
    try f.evaluateUntil(page, "", "document.title", "page");

    const runaway = try f.crash(page, "", t, 1);
    const evaluate = try sendOnly(page, "Runtime.evaluate", "{\"expression\":\"1 + 1\"}", "");
    const inspector_enable = try sendOnly(page, "Inspector.enable", "{}", "");
    const unknown = try sendOnly(page, "Foo.bar", "{}", "");
    const info = try sendOnly(page, "Target.getTargetInfo", "{}", "");
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(page, info);
        const enabled_at = log.indexOfAnswer(inspector_enable) orelse return error.InspectorEnableUnanswered;
        const told_at = log.indexOfEvent("Inspector.targetCrashed", "", 0) orelse return error.EnableToldNoCrash;
        try testing.expect(told_at < enabled_at);
        for ([_]i64{ runaway, evaluate, unknown }) |id| try expectAnsweredWith(&log, id, "a waiting command", log.answer(id) == null);
    }
    const reload = try sendOnly(page, "Page.reload", "{}", "");
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(page, reload);
        var last: usize = 0;
        for ([_]i64{ runaway, evaluate, unknown }) |id| {
            const at = log.indexOfAnswer(id) orelse return error.HeldUnanswered;
            try expectAnsweredWith(&log, id, "a waiting command", isTargetCrashed(log.items.items[at].value));
            try testing.expect(at >= last);
            last = at;
        }
        const reloaded = log.indexOfEvent("Inspector.targetReloadedAfterCrash", "", 0) orelse return error.NoReloaded;
        try testing.expect(reloaded > last);
        try expectAnsweredWith(&log, reload, "Page.reload", isEmptyResult(log.answer(reload).?));
    }
    try f.evaluateUntil(page, "", "document.title", "page");
}

test "Page.navigate brings back a crashed tab too: the waiting commands \"Target crashed\", Inspector.targetReloadedAfterCrash, then the navigation's answer naming the same frame" {
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const t = try f.newTarget(page_url, null);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    try f.evaluateUntil(f.client, a, "document.title", "page");
    const runaway = try f.crash(f.client, a, t, 1);
    const evaluate = try sendOnly(f.client, "Runtime.evaluate", "{\"expression\":\"1 + 1\"}", a);
    var buffer: [160]u8 = undefined;
    const navigate = try sendOnly(f.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{other_url}), a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, navigate);
        const first = log.indexOfAnswer(runaway) orelse return error.HeldUnanswered;
        const second = log.indexOfAnswer(evaluate) orelse return error.HeldUnanswered;
        try testing.expect(isTargetCrashed(log.items.items[first].value) and isTargetCrashed(log.items.items[second].value));
        try testing.expect(first < second);
        const reloaded = log.indexOfEvent("Inspector.targetReloadedAfterCrash", a, 0) orelse return error.NoReloaded;
        try testing.expect(reloaded > second);
        const answer = log.answer(navigate).?;
        try testing.expectEqualStrings(t, cdp.stringAt(answer, "result.frameId") orelse "");
        try testing.expect(cdp.stringAt(answer, "result.loaderId") != null);
    }
    try f.evaluateUntil(f.client, a, "document.title", "other");
}

test "the commands a crashed tab's session waits on are never answered once it detaches or its target closes" {
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const t = try f.newTarget(page_url, null);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    const b = try attach(f.client, t);
    defer testing.allocator.free(b);
    try f.evaluateUntil(f.client, a, "document.title", "page");
    const runaway = try f.crash(f.client, a, t, 2);
    const held_a = try sendOnly(f.client, "Runtime.evaluate", "{\"expression\":\"1 + 1\"}", a);
    const held_b = try sendOnly(f.client, "Runtime.evaluate", "{\"expression\":\"2 + 2\"}", b);
    var buffer: [160]u8 = undefined;
    // A detaches: Target.detachedFromTarget, and nothing it waited on is
    // answered.
    const detach = try sendOnly(f.client, "Target.detachFromTarget", try std.fmt.bufPrint(&buffer, "{{\"sessionId\":\"{s}\"}}", .{a}), "");
    // The target closes: B detaches with it.
    const close = try sendOnly(f.client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{t}), "");
    const sentinel = try sendOnly(f.client, "Target.getTargets", "{}", "");
    var log: Log = .{};
    defer log.deinit();
    try log.until(f.client, sentinel);
    try testing.expect(isEmptyResult(log.answer(detach).?));
    try testing.expect(cdp.at(log.answer(close).?, "result.success").?.bool);
    for ([_]i64{ runaway, held_a, held_b }) |id| try expectAnsweredWith(&log, id, "a dropped command", log.answer(id) == null);
    // The page is gone from the list, and the server answers on.
    const c = try f.newTarget(page_url, null);
    defer testing.allocator.free(c);
    const session_c = try attach(f.client, c);
    defer testing.allocator.free(session_c);
    try f.evaluateUntil(f.client, session_c, "document.title", "page");
    const end = try sendOnly(f.client, "Target.getTargets", "{}", "");
    var rest: Log = .{};
    defer rest.deinit();
    try rest.until(f.client, end);
    for ([_]i64{ runaway, held_a, held_b }) |id| try expectAnsweredWith(&rest, id, "a dropped command", rest.answer(id) == null);
}

test "a context limited to one renderer whose renderer crashed gets a new one: Target.createTarget makes its tab there, and the crashed tab's reload runs there too" {
    const f = try Fixture.start(testing.allocator, 1);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const made = try send(f.client, "Target.createBrowserContext", "{}", "");
    defer made.deinit();
    const context = cdp.stringAt(made.value, "result.browserContextId").?;
    const t = try f.newTarget(page_url, context);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    try f.evaluateUntil(f.client, a, "document.title", "page");
    _ = try f.crash(f.client, a, t, 1);
    // A new tab of the context: a renderer replaces the crashed one.
    const n = try f.newTarget(other_url, context);
    defer testing.allocator.free(n);
    const session_n = try attach(f.client, n);
    defer testing.allocator.free(session_n);
    try f.evaluateUntil(f.client, session_n, "document.title", "other");
    // The crashed tab stays crashed until it is reloaded.
    {
        var buffer: [160]u8 = undefined;
        const listed = try send(f.client, "Target.getTargetInfo", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{t}), "");
        listed.deinit();
    }
    const reload = try sendOnly(f.client, "Page.reload", "{}", a);
    var log: Log = .{};
    defer log.deinit();
    try log.until(f.client, reload);
    try testing.expect(log.indexOfEvent("Inspector.targetReloadedAfterCrash", a, 0) != null);
    try testing.expect(isEmptyResult(log.answer(reload).?));
    try f.evaluateUntil(f.client, a, "document.title", "page");
    // Both tabs answer, on the one renderer the context may run.
    try f.evaluateUntil(f.client, session_n, "document.title", "other");
}

test "the default context's own renderer - the embedder's Browser - crashes and its tab is reloaded: a new renderer takes the tab, the embedder's crashed host stays its own to stop" {
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    const t = try f.firstTarget();
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    var buffer: [160]u8 = undefined;
    (try send(f.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{page_url}), a)).deinit();
    try f.evaluateUntil(f.client, a, "document.title", "page");
    _ = try f.crash(f.client, a, t, 1);
    try testing.expect(f.host.crashReason() != null);
    const reload = try sendOnly(f.client, "Page.reload", "{}", a);
    var log: Log = .{};
    defer log.deinit();
    try log.until(f.client, reload);
    try testing.expect(log.indexOfEvent("Inspector.targetReloadedAfterCrash", a, 0) != null);
    try f.evaluateUntil(f.client, a, "document.title", "page");
    // The embedder's host is still the crashed one (Fixture.stop stops it).
    try testing.expect(f.host.crashReason() != null);
}

test "the default context's one renderer on a profile directory (the console's --user-data-dir, one renderer) crashes: its reload waits for the crashed Browser's whole end, then the new one opens the directory" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const base = try tmp.dir.realPathFileAlloc(testing.io, ".", testing.allocator);
    defer testing.allocator.free(base);
    const profile = try std.fs.path.join(testing.allocator, &.{ base, "profile" });
    defer testing.allocator.free(profile);
    const config: browser.BrowserConfig = .{ .profile_dir = profile, .js_memory_limit = memory_limit };
    const host = try browser.BrowserHost.start(testing.allocator, config);
    defer host.stop();
    const server = try devtools.Server.start(testing.allocator, .{ .port = 0, .default_host = host, .renderer_limit = 1, .context_config = config, .user_data_dir = profile });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const client = try cdp.Client.openWebSocket(testing.allocator, server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()}), null);
    defer client.close();
    try testing.expectEqual(@as(u16, 101), client.upgrade_status);
    (try send(client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const t = blk: {
        const listed = try send(client, "Target.getTargets", "{}", "");
        defer listed.deinit();
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) break :blk try testing.allocator.dupe(u8, cdp.stringAt(info, "targetId").?);
        }
        return error.NoTarget;
    };
    defer testing.allocator.free(t);
    const a = try attach(client, t);
    defer testing.allocator.free(a);
    var buffer: [160]u8 = undefined;
    (try send(client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{page_url}), a)).deinit();
    try evaluateOn(client, a, "document.title", "page");
    const runaway = try sendOnly(client, "Runtime.evaluate", runaway_params, a);
    (try client.waitEvent("Inspector.targetCrashed")).deinit();
    const reload = try sendOnly(client, "Page.reload", "{}", a);
    var log: Log = .{};
    defer log.deinit();
    try log.until(client, reload);
    try testing.expect(isTargetCrashed(log.answer(runaway).?));
    try expectAnsweredWith(&log, reload, "Page.reload", isEmptyResult(log.answer(reload).?));
    try evaluateOn(client, a, "document.title", "page");
    try testing.expect(host.crashReason() != null);
}

const site_mod = @import("crash420_site.zig");

/// The first index at or after `from` of an event `method` on `session`
/// whose text holds `needle`.
fn indexOfEventWith(log: *const Log, method: []const u8, session: []const u8, needle: []const u8) ?usize {
    for (log.items.items, 0..) |p, i| {
        if (!std.mem.eql(u8, cdp.stringAt(p.value, "method") orelse continue, method)) continue;
        if (!std.mem.eql(u8, cdp.stringAt(p.value, "sessionId") orelse "", session)) continue;
        var buffer: [4096]u8 = undefined;
        const text = std.fmt.bufPrint(&buffer, "{f}", .{std.json.fmt(p.value, .{})}) catch continue;
        if (std.mem.indexOf(u8, text, needle) != null) return i;
    }
    return null;
}

test "B2: each session keeps its state across the crash, as Chrome's session state cookie keeps it: Page, Runtime, Network and lifecycle events go on after the reload with no enable sent, overrides and scripts and bindings stay, what the browser answers while crashed takes effect, and a Runtime.enable that waited does not" {
    // Chrome 157 (result2-chrome-state.txt, result-chrome-flat-reload.txt):
    // the user agent, media, a new-document script and a binding set before
    // the crash, and the device metrics and a cookie set while crashed, are
    // all in force after the reload; session B's Runtime.enable, sent while
    // crashed, was answered "Target crashed" and B heard no context.
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    // The crash is read as the discoverers hear it (Fixture.crash).
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    var url_buffer: [96]u8 = undefined;
    const one = try site.url(&url_buffer, "one");
    const t = try f.newTarget(one, null);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    const b = try attach(f.client, t);
    defer testing.allocator.free(b);
    try evaluateOn(f.client, a, "document.title", "one");
    for ([_][2][]const u8{
        .{ "Page.enable", "{}" },
        .{ "Runtime.enable", "{}" },
        .{ "Network.enable", "{}" },
        .{ "Page.setLifecycleEventsEnabled", "{\"enabled\":true}" },
        .{ "Emulation.setUserAgentOverride", "{\"userAgent\":\"before-ua\"}" },
        .{ "Emulation.setEmulatedMedia", "{\"media\":\"print\"}" },
        .{ "Page.addScriptToEvaluateOnNewDocument", "{\"source\":\"window.__before = 1\"}" },
        .{ "Runtime.addBinding", "{\"name\":\"probeBinding\"}" },
        .{ "Network.setExtraHTTPHeaders", "{\"headers\":{\"x-probe\":\"before\"}}" },
    }) |c| (try send(f.client, c[0], c[1], a)).deinit();

    std.debug.print("B2: enabled; crashing\n", .{});
    _ = try f.crash(f.client, a, t, 2);
    var buffer: [256]u8 = undefined;
    const metrics = try sendOnly(f.client, "Emulation.setDeviceMetricsOverride", "{\"width\":777,\"height\":555,\"deviceScaleFactor\":1,\"mobile\":false}", a);
    const cookie_url = one[0 .. std.mem.lastIndexOfScalar(u8, one, '/').? + 1];
    const cookie = try sendOnly(f.client, "Network.setCookie", try std.fmt.bufPrint(&buffer, "{{\"name\":\"during\",\"value\":\"crash\",\"url\":\"{s}\"}}", .{cookie_url}), a);
    const all = try sendOnly(f.client, "Network.getAllCookies", "{}", a);
    const history = try sendOnly(f.client, "Page.getNavigationHistory", "{}", a);
    const enable_b = try sendOnly(f.client, "Runtime.enable", "{}", b);
    const info = try sendOnly(f.client, "Target.getTargetInfo", "{}", a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, info);
        try expectAnsweredWith(&log, metrics, "Emulation.setDeviceMetricsOverride", if (log.answer(metrics)) |x| isEmptyResult(x) else false);
        try expectAnsweredWith(&log, cookie, "Network.setCookie", if (log.answer(cookie)) |x| cdp.at(x, "result.success") != null and cdp.at(x, "result.success").?.bool else false);
        const listed = log.answer(all) orelse return error.GetAllCookiesUnanswered;
        try testing.expectEqualStrings("during", cdp.stringAt(cdp.at(listed, "result.cookies").?.array.items[0], "name").?);
        const entries = log.answer(history) orelse return error.HistoryUnanswered;
        try testing.expectEqual(@as(i64, 0), cdp.at(entries, "result.currentIndex").?.integer);
        try testing.expectEqualStrings(one, cdp.stringAt(cdp.at(entries, "result.entries").?.array.items[0], "url").?);
        try testing.expectEqualStrings("one", cdp.stringAt(cdp.at(entries, "result.entries").?.array.items[0], "title").?);
        try testing.expect(log.answer(enable_b) == null);
    }

    std.debug.print("B2: crashed answers read; reloading\n", .{});
    const reload = try sendOnly(f.client, "Page.reload", "{}", a);
    var log: Log = .{};
    defer log.deinit();
    try log.until(f.client, reload);
    std.debug.print("B2: reload answered; evaluating\n", .{});
    try testing.expect(isTargetCrashed(log.answer(enable_b).?));
    try evaluateOn(f.client, a, "[navigator.userAgent, matchMedia('print').matches, innerWidth, typeof probeBinding, window.__before, document.cookie].join('|')", "before-ua|true|777|function|1|during=crash");
    const end = try sendOnly(f.client, "Target.getTargetInfo", "{}", b);
    try log.until(f.client, end);
    // A's domains went on: its new document's context, frame and load.
    try testing.expect(log.indexOfEvent("Runtime.executionContextsCleared", a, 0) != null);
    try testing.expect(indexOfEventWith(&log, "Runtime.executionContextCreated", a, "127.0.0.1") != null);
    try testing.expect(log.indexOfEvent("Page.frameNavigated", a, 0) != null);
    try testing.expect(indexOfEventWith(&log, "Page.lifecycleEvent", a, "\"load\"") != null);
    try testing.expect(indexOfEventWith(&log, "Network.requestWillBeSent", a, "one.html") != null);
    // B's Runtime.enable never took effect.
    try testing.expect(log.indexOfEvent("Runtime.executionContextCreated", b, 0) == null);
    // The request carried the overrides.
    const seen = site.last();
    try testing.expectEqualStrings("before-ua", seen.userAgent());
    try testing.expectEqualStrings("before", seen.probeHeader());
    try testing.expectEqualStrings("during=crash", seen.cookieHeader());
}

test "B2: while crashed, the browser answers from what it keeps - the window's bounds, a WebAuthn authenticator still there after the reload, Fetch's patterns still in force, and Page.close closes the crashed tab" {
    // Chrome 157 (result2-chrome-window.txt, result-chrome-flat-reload-
    // browser.txt): Browser.getWindowForTarget answers the window, the
    // virtual authenticators stay in the browser, and Page.close on a
    // crashed tab closes it: {}, then its detach and targetDestroyed.
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const t = try f.newTarget(page_url, null);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    try evaluateOn(f.client, a, "document.title", "page");
    (try send(f.client, "WebAuthn.enable", "{}", a)).deinit();
    const added = try send(f.client, "WebAuthn.addVirtualAuthenticator", "{\"options\":{\"protocol\":\"ctap2\",\"transport\":\"usb\"}}", a);
    defer added.deinit();
    const authenticator = cdp.stringAt(added.value, "result.authenticatorId").?;
    _ = try f.crash(f.client, a, t, 1);
    var buffer: [256]u8 = undefined;
    const window = try sendOnly(f.client, "Browser.getWindowForTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{t}), "");
    const fetch = try sendOnly(f.client, "Fetch.enable", "{\"patterns\":[{\"urlPattern\":\"*nomatch*\"}]}", a);
    const info = try sendOnly(f.client, "Target.getTargetInfo", "{}", a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, info);
        const got = log.answer(window) orelse return error.WindowUnanswered;
        try testing.expect(cdp.at(got, "result.bounds.width") != null);
        try testing.expect(isEmptyResult(log.answer(fetch) orelse return error.FetchUnanswered));
    }
    const reload = try sendOnly(f.client, "Page.reload", "{}", a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, reload);
    }
    try evaluateOn(f.client, a, "document.title", "page");
    // The authenticator is still there, by its id.
    const listed = try send(f.client, "WebAuthn.getCredentials", try std.fmt.bufPrint(&buffer, "{{\"authenticatorId\":\"{s}\"}}", .{authenticator}), a);
    listed.deinit();
    // Page.close on a crashed tab closes it.
    _ = try f.crash(f.client, a, t, 1);
    const close = try sendOnly(f.client, "Page.close", "{}", a);
    var log: Log = .{};
    defer log.deinit();
    try log.until(f.client, close);
    try testing.expect(isEmptyResult(log.answer(close).?));
    while (true) {
        const destroyed = try f.client.waitEvent("Target.targetDestroyed");
        defer destroyed.deinit();
        if (std.mem.eql(u8, cdp.stringAt(destroyed.value, "params.targetId").?, t)) break;
    }
}

/// `expression`'s string value on `session`, OWNED.
fn evaluateString(client: *cdp.Client, session: []const u8, expression: []const u8) ![]u8 {
    var buffer: [512]u8 = undefined;
    const params = try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{expression});
    const answer = try send(client, "Runtime.evaluate", params, session);
    defer answer.deinit();
    return testing.allocator.dupe(u8, cdp.stringAt(answer.value, "result.result.value") orelse return error.NotAString);
}

/// The navigation API keys of the tab's entries, "/"-joined.
const keys_expression = "navigation.entries().map((e) => e.key).join('/')";

/// One "/"-separated part of `keys`.
fn keyAt(keys: []const u8, index: usize) []const u8 {
    var it = std.mem.splitScalar(u8, keys, '/');
    var i: usize = 0;
    while (it.next()) |key| : (i += 1) if (i == index) return key;
    return "";
}

/// Page.getNavigationHistory on `session`: the current index and each
/// entry's id, url and transition type, as one line
/// ("1|8 one.html typed|...").
fn historyLine(client: *cdp.Client, session: []const u8, out: []u8) ![]const u8 {
    const listed = try send(client, "Page.getNavigationHistory", "{}", session);
    defer listed.deinit();
    var w: std.Io.Writer = .fixed(out);
    try w.print("{d}", .{cdp.at(listed.value, "result.currentIndex").?.integer});
    for (cdp.at(listed.value, "result.entries").?.array.items) |e| {
        const url = cdp.stringAt(e, "url").?;
        try w.print("|{d} {s} {s}", .{ cdp.at(e, "id").?.integer, url[std.mem.lastIndexOfScalar(u8, url, '/').? + 1 ..], cdp.stringAt(e, "transitionType").? });
    }
    return w.buffered();
}

/// A tab of `site` with three entries - one, two, three - gone back to
/// two, whose classic history state is {kept: 'two-state'}: Chrome's probe
/// sequence (probe2.mjs "keys"/"navnav"). Its target and session, OWNED.
fn threeEntries(f: *Fixture, site: *site_mod.Site) !struct { target: []u8, session: []u8 } {
    var url_buffer: [96]u8 = undefined;
    const target = try f.newTarget(try site.url(&url_buffer, "one"), null);
    errdefer testing.allocator.free(target);
    const session = try attach(f.client, target);
    errdefer testing.allocator.free(session);
    try evaluateOn(f.client, session, "document.title", "one");
    for ([_][]const u8{ "two", "three" }) |name| {
        var buffer: [160]u8 = undefined;
        (try send(f.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, name)}), session)).deinit();
        try evaluateOn(f.client, session, "document.title", name);
    }
    (try send(f.client, "Runtime.evaluate", "{\"expression\":\"history.back()\"}", session)).deinit();
    try evaluateOn(f.client, session, "document.title", "two");
    (try send(f.client, "Runtime.evaluate", "{\"expression\":\"history.replaceState({ kept: 'two-state' }, '')\"}", session)).deinit();
    try evaluateOn(f.client, session, "[location.pathname, history.length, JSON.stringify(history.state), navigation.entries().length, navigation.currentEntry.index].join('|')", "/two.html|3|{\"kept\":\"two-state\"}|3|1");
    return .{ .target = target, .session = session };
}

test "B3: Page.reload brings back the crashed tab's session history - its entries and their ids kept, the reloaded entry's document state started afresh (no classic state, a new navigation API key) and the rest kept, the navigation a reload - and back and forward go on through it" {
    // Chrome 157 (wpt-results/lanes/crash420/evidence/probe/
    // result2-chrome-keys.txt, result2-chrome-history.txt): after the reload
    // two is /two.html of 3 at index 1 with history.state null, a new key in
    // place of two's, one's and three's keys kept, navigation.activation
    // "reload", the navigation timing type "reload" (performance.navigation
    // .type 1); getNavigationHistory keeps every id and records two's
    // transition as "reload"; back goes to one, then forward twice to three.
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const tab = try threeEntries(f, site);
    defer testing.allocator.free(tab.target);
    defer testing.allocator.free(tab.session);
    const a = tab.session;
    const before = try evaluateString(f.client, a, keys_expression);
    defer testing.allocator.free(before);
    var before_buffer: [512]u8 = undefined;
    const history_before = try historyLine(f.client, a, &before_buffer);

    _ = try f.crash(f.client, a, tab.target, 1);
    const reload = try sendOnly(f.client, "Page.reload", "{}", a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, reload);
    }
    try evaluateOn(f.client, a, "[location.pathname, history.length, JSON.stringify(history.state), navigation.entries().length, navigation.currentEntry.index, navigation.activation.navigationType, performance.getEntriesByType('navigation')[0].type, performance.navigation.type].join('|')", "/two.html|3|null|3|1|reload|reload|1");
    const after = try evaluateString(f.client, a, keys_expression);
    defer testing.allocator.free(after);
    try testing.expectEqualStrings(keyAt(before, 0), keyAt(after, 0));
    try testing.expect(!std.mem.eql(u8, keyAt(before, 1), keyAt(after, 1)));
    try testing.expectEqual(@as(usize, 36), keyAt(after, 1).len);
    try testing.expectEqualStrings(keyAt(before, 2), keyAt(after, 2));
    // The same ids, titles and transitions, but two's is now "reload".
    var expected: std.ArrayList(u8) = .empty;
    defer expected.deinit(testing.allocator);
    var parts = std.mem.splitScalar(u8, history_before, '|');
    var part_index: usize = 0;
    while (parts.next()) |part| : (part_index += 1) {
        if (part_index > 0) try expected.append(testing.allocator, '|');
        if (part_index != 2) {
            try expected.appendSlice(testing.allocator, part);
            continue;
        }
        try testing.expect(std.mem.indexOf(u8, part, "two.html") != null);
        try expected.appendSlice(testing.allocator, part[0 .. std.mem.lastIndexOfScalar(u8, part, ' ').? + 1]);
        try expected.appendSlice(testing.allocator, "reload");
    }
    var after_buffer: [512]u8 = undefined;
    try testing.expectEqualStrings(expected.items, try historyLine(f.client, a, &after_buffer));

    (try send(f.client, "Runtime.evaluate", "{\"expression\":\"history.back()\"}", a)).deinit();
    try evaluateOn(f.client, a, "[location.pathname, history.length, navigation.currentEntry.index, navigation.currentEntry.key === navigation.entries()[0].key, performance.getEntriesByType('navigation')[0].type].join('|')", "/one.html|3|0|true|back_forward");
    const back = try evaluateString(f.client, a, "navigation.currentEntry.key");
    defer testing.allocator.free(back);
    try testing.expectEqualStrings(keyAt(before, 0), back);
    (try send(f.client, "Runtime.evaluate", "{\"expression\":\"history.forward()\"}", a)).deinit();
    try evaluateOn(f.client, a, "location.pathname", "/two.html");
    (try send(f.client, "Runtime.evaluate", "{\"expression\":\"history.forward()\"}", a)).deinit();
    try evaluateOn(f.client, a, "[location.pathname, history.length, navigation.currentEntry.index].join('|')", "/three.html|3|2");
}

test "B3: Page.navigate on a crashed tab pushes onto its kept session history after the current entry - the forward entry goes, the entries before it keep their ids, keys and classic state - as Chrome does (a crashed tab is not on its initial empty document)" {
    // Chrome 157 (result2-chrome-navnav.txt): one, two, three, back to two
    // with history.state {kept}, crash, Page.navigate four: /four.html of 3
    // at index 2, history.state null, navigation.activation "push", one's
    // and two's keys kept and a new one for four; getNavigationHistory
    // lists one and two under their ids and four under a new one; back is
    // two again, its state and key kept, activation "traverse".
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const tab = try threeEntries(f, site);
    defer testing.allocator.free(tab.target);
    defer testing.allocator.free(tab.session);
    const a = tab.session;
    const before = try evaluateString(f.client, a, keys_expression);
    defer testing.allocator.free(before);
    var before_buffer: [512]u8 = undefined;
    const history_before = try historyLine(f.client, a, &before_buffer);

    _ = try f.crash(f.client, a, tab.target, 1);
    var url_buffer: [96]u8 = undefined;
    var buffer: [160]u8 = undefined;
    const navigate = try sendOnly(f.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, "four")}), a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, navigate);
    }
    try evaluateOn(f.client, a, "[location.pathname, history.length, JSON.stringify(history.state), navigation.entries().length, navigation.currentEntry.index, navigation.activation.navigationType].join('|')", "/four.html|3|null|3|2|push");
    const after = try evaluateString(f.client, a, keys_expression);
    defer testing.allocator.free(after);
    try testing.expectEqualStrings(keyAt(before, 0), keyAt(after, 0));
    try testing.expectEqualStrings(keyAt(before, 1), keyAt(after, 1));
    try testing.expect(!std.mem.eql(u8, keyAt(before, 2), keyAt(after, 2)));
    // one and two under their ids, four under a new one at index 2.
    var after_buffer: [512]u8 = undefined;
    const history_after = try historyLine(f.client, a, &after_buffer);
    try testing.expectEqualStrings("2", history_after[0..1]);
    const kept_end = std.mem.indexOf(u8, history_before, "three.html").?;
    const kept = history_before[1..std.mem.lastIndexOfScalar(u8, history_before[0..kept_end], '|').?];
    try testing.expect(std.mem.indexOf(u8, history_after, kept) == 1);
    try testing.expect(std.mem.endsWith(u8, history_after, "four.html typed"));
    try testing.expect(std.mem.indexOf(u8, history_after, "three.html") == null);

    (try send(f.client, "Runtime.evaluate", "{\"expression\":\"history.back()\"}", a)).deinit();
    try evaluateOn(f.client, a, "[location.pathname, history.length, JSON.stringify(history.state), navigation.entries().length, navigation.currentEntry.index, navigation.activation.navigationType].join('|')", "/two.html|3|{\"kept\":\"two-state\"}|3|1|traverse");
    const back = try evaluateString(f.client, a, "navigation.currentEntry.key");
    defer testing.allocator.free(back);
    try testing.expectEqualStrings(keyAt(before, 1), back);
}

test "B3: Page.navigateToHistoryEntry on a crashed tab brings it back at that entry - a traversal (back_forward) through its kept session history, its ids kept" {
    // Chrome 157 (result2-chrome-navhistory.txt): one, two, three, crash,
    // Page.navigateToHistoryEntry one's id: "Target crashed" for the waiting
    // command, Inspector.targetReloadedAfterCrash, then /one.html of 3 with
    // the navigation timing type back_forward; getNavigationHistory has the
    // same ids at index 0.
    const site = try site_mod.Site.start(testing.allocator);
    defer site.stop();
    const f = try Fixture.start(testing.allocator, 2);
    defer f.stop();
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    var url_buffer: [96]u8 = undefined;
    const t = try f.newTarget(try site.url(&url_buffer, "one"), null);
    defer testing.allocator.free(t);
    const a = try attach(f.client, t);
    defer testing.allocator.free(a);
    try evaluateOn(f.client, a, "document.title", "one");
    for ([_][]const u8{ "two", "three" }) |name| {
        var buffer: [160]u8 = undefined;
        (try send(f.client, "Page.navigate", try std.fmt.bufPrint(&buffer, "{{\"url\":\"{s}\"}}", .{try site.url(&url_buffer, name)}), a)).deinit();
        try evaluateOn(f.client, a, "document.title", name);
    }
    var before_buffer: [512]u8 = undefined;
    const history_before = try historyLine(f.client, a, &before_buffer);
    const first_id = history_before[2..std.mem.indexOfScalarPos(u8, history_before, 2, ' ').?];

    const runaway = try f.crash(f.client, a, t, 1);
    var buffer: [96]u8 = undefined;
    const go = try sendOnly(f.client, "Page.navigateToHistoryEntry", try std.fmt.bufPrint(&buffer, "{{\"entryId\":{s}}}", .{first_id}), a);
    {
        var log: Log = .{};
        defer log.deinit();
        try log.until(f.client, go);
        try testing.expect(isTargetCrashed(log.answer(runaway) orelse return error.HeldUnanswered));
        const reloaded = log.indexOfEvent("Inspector.targetReloadedAfterCrash", a, 0) orelse return error.NoReloaded;
        try testing.expect(reloaded > log.indexOfAnswer(runaway).?);
        try testing.expect(isEmptyResult(log.answer(go).?));
    }
    try evaluateOn(f.client, a, "[location.pathname, history.length, performance.getEntriesByType('navigation')[0].type].join()", "/one.html,3,back_forward");
    var after_buffer: [512]u8 = undefined;
    const expected = try std.fmt.allocPrint(testing.allocator, "0{s}", .{history_before[1..]});
    defer testing.allocator.free(expected);
    try testing.expectEqualStrings(expected, try historyLine(f.client, a, &after_buffer));
}
