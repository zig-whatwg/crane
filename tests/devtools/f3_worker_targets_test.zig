//! CDP worker targets (lane cdpworker1 batch F3a, GH #87;
//! tmp/plans/cdp-workers-design.md as ruled, rulings cdpworker1-1..8):
//! dedicated, nested, shared and service workers are targets as Chrome 157
//! reports them - their targetCreated, their auto-attach on the page session
//! (a dedicated worker) or the browser session (shared and service workers),
//! waitingForDebugger under waitForDebuggerOnStart - and a held worker runs
//! nothing until every waiting session sent Runtime.runIfWaitingForDebugger:
//! Blink's WorkerInspectorController::WaitForDebuggerIfNeeded ->
//! WorkerThreadDebugger::PauseWorkerOnStart -> WorkerThread::Pause, a pause
//! that runs inspector tasks only, so the worker's other tasks - its owner's
//! messages, a shared worker's first connect - wait for the script.
//!
//! The lifetimes: a worker that ends with a session attached, a session that
//! detaches while a command waits, a context disposed and a server stopped
//! while a worker is held - each on a leak-checking, poisoning allocator.
//! Chrome's answers come from the raw-CDP probe
//! tmp/probes/mcp4-workers/result-3.txt (lane mcp4, Chrome for Testing
//! 157.0.8103.78) and lane cdpworker1's step-0 probe.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");
const cdp = @import("cdp_client.zig");
const site_mod = @import("f3_worker_site.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// How long an event may take before the test fails: only a failure's bound
/// (an event that never comes), never a wait for work to happen - each
/// round of the wait is a devtools-thread round trip, and the event is
/// taken the round it is there.
const event_deadline_ms = 60_000;

const Fixture = struct {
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
    };

    /// A tab on the site's page; a server on the host's Browser (a context
    /// the server does not own: the console's); a client on the browser
    /// target that discovers targets and has a flat session on the page.
    fn open(allocator: std.mem.Allocator, options: Options) !Fixture {
        const site = try site_mod.Site.start(allocator);
        errdefer site.stop();
        const host = try BrowserHost.start(allocator, .{});
        errdefer host.stop();
        const tab = try host.createTab(.{});
        var url_buffer: [96]u8 = undefined;
        const loaded = try host.navigate(allocator, tab, try site.url(&url_buffer, "/page.html"), .{ .wait = .complete, .timeout_ms = 10_000 });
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

    fn attachPage(allocator: std.mem.Allocator, client: *cdp.Client, page_url: []const u8, page_id: *[32]u8) ![]u8 {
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

    fn autoAttach(self: *Fixture, session: []const u8, wait: bool, filter: []const u8) !void {
        var params_buffer: [256]u8 = undefined;
        const params = try std.fmt.bufPrint(&params_buffer, "{{\"autoAttach\":true,\"waitForDebuggerOnStart\":{},\"flatten\":true,\"filter\":{s}}}", .{ wait, filter });
        const reply = try self.client.?.call("Target.setAutoAttach", params, session);
        reply.deinit();
        // The targets that exist already (none of them a worker).
        _ = self.client.?.dropQueued("Target.attachedToTarget");
    }

    /// The client goes, then the server - the console's own Browser runs on.
    fn stopServer(self: *Fixture) void {
        if (self.client) |c| c.close();
        self.client = null;
        if (self.server) |s| s.stop();
        self.server = null;
    }

    fn close(self: *Fixture) void {
        self.allocator.free(self.page_session);
        self.stopServer();
        self.host.stop();
        self.site.stop();
    }

    fn url(self: *Fixture, buffer: []u8, path: []const u8) ![]const u8 {
        return self.site.url(buffer, path);
    }

    fn pageId(self: *const Fixture) []const u8 {
        return &self.page_id_buffer;
    }

    /// `source` evaluated in the tab, its promise awaited: the BiDi remote
    /// value's JSON. OWNED.
    fn evaluate(self: *Fixture, source: []const u8) ![]u8 {
        const result = try self.host.evaluate(self.allocator, self.tab, source, .{ .await_promise = true }, 20_000);
        defer result.deinit(self.allocator);
        return self.allocator.dupe(u8, result.json);
    }

    fn expectEvaluate(self: *Fixture, source: []const u8, expected: []const u8) !void {
        const got = try self.evaluate(source);
        defer self.allocator.free(got);
        try testing.expectEqualStrings(expected, got);
    }

    /// The page's log of its workers' messages, once it holds `count` of
    /// them, joined with ",": a promise the tab settles when they came.
    fn expectLog(self: *Fixture, count: usize, expected: []const u8) !void {
        var source_buffer: [256]u8 = undefined;
        const source = try std.fmt.bufPrint(&source_buffer, "new Promise((r) => {{ const t = setInterval(() => {{ if (log.length >= {d}) {{ clearInterval(t); r(log.join(',')); }} }}, 5); }})", .{count});
        var expected_buffer: [256]u8 = undefined;
        try self.expectEvaluate(source, try std.fmt.bufPrint(&expected_buffer, "{{\"type\":\"string\",\"value\":\"{s}\"}}", .{expected}));
    }

    fn call(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !std.json.Parsed(std.json.Value) {
        return self.client.?.call(method, params, session);
    }

    /// `method` on `session`, answered with a result (no error).
    fn ok(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !void {
        const r = try self.call(method, params, session);
        defer r.deinit();
        if (cdp.at(r.value, "result") == null) {
            std.debug.print("{s} failed: {s}\n", .{ method, cdp.stringAt(r.value, "error.message") orelse "?" });
            return error.CommandFailed;
        }
    }

    /// Send `method` on `session` without waiting for its answer: its id.
    fn sendOnly(self: *Fixture, method: []const u8, params: []const u8, session: []const u8) !i64 {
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
    fn answered(self: *Fixture, id: i64) !bool {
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
    fn awaitEvent(self: *Fixture, method: []const u8, session: ?[]const u8, target_type: ?[]const u8) !std.json.Parsed(std.json.Value) {
        const methods = [_][]const u8{method};
        return self.awaitFirstOf(&methods, session, target_type);
    }

    /// The first of `methods` that comes on `session` (null: on any), as
    /// `awaitEvent`: what an order test reads.
    fn awaitFirstOf(self: *Fixture, methods: []const []const u8, session: ?[]const u8, target_type: ?[]const u8) !std.json.Parsed(std.json.Value) {
        const client = self.client.?;
        const deadline = platform.monotonicMillis() + event_deadline_ms;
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
            if (platform.monotonicMillis() >= deadline) {
                std.debug.print("no {s} on session \"{s}\" in {d} ms\n", .{ methods[0], session orelse "(any)", event_deadline_ms });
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
fn sessionOf(attached: std.json.Value, buffer: []u8) []const u8 {
    const id = cdp.stringAt(attached, "params.sessionId").?;
    @memcpy(buffer[0..id.len], id);
    return buffer[0..id.len];
}

test "F3a 1: a dedicated worker is created to the discoverers with Chrome's empty url and title, then attached on its page's session waiting, typed worker with its script URL as url and title" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = true });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    var url_buffer: [96]u8 = undefined;
    const script_url = try fx.url(&url_buffer, "/dw.js");

    // Chrome (result-3): targetCreated {type worker, url "", title ""} to
    // the discoverers first, then attachedToTarget on the page session.
    const order = [_][]const u8{ "Target.targetCreated", "Target.attachedToTarget" };
    const created = try fx.awaitFirstOf(&order, null, "worker");
    defer created.deinit();
    try testing.expectEqualStrings("Target.targetCreated", cdp.stringAt(created.value, "method").?);
    try testing.expect(cdp.at(created.value, "sessionId") == null);
    try testing.expectEqualStrings("", cdp.stringAt(created.value, "params.targetInfo.url").?);
    try testing.expectEqualStrings("", cdp.stringAt(created.value, "params.targetInfo.title").?);
    try testing.expect(!cdp.at(created.value, "params.targetInfo.attached").?.bool);
    // Its parent is the page (ruling cdpworker1-10: result-chrome-1.txt,
    // parentId and parentFrameId the page's target and main frame).
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(created.value, "params.targetInfo.parentId").?);
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(created.value, "params.targetInfo.parentFrameId").?);

    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    try testing.expect(cdp.at(attached.value, "params.waitingForDebugger").?.bool);
    try testing.expectEqualStrings(script_url, cdp.stringAt(attached.value, "params.targetInfo.url").?);
    try testing.expectEqualStrings(script_url, cdp.stringAt(attached.value, "params.targetInfo.title").?);
    try testing.expect(cdp.at(attached.value, "params.targetInfo.attached").?.bool);
    try testing.expectEqualStrings(cdp.stringAt(created.value, "params.targetInfo.targetId").?, cdp.stringAt(attached.value, "params.targetInfo.targetId").?);

    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);
    try fx.ok("Runtime.runIfWaitingForDebugger", "{}", worker_session);
    try fx.expectLog(1, "started");
}

test "F3a 2: a held dedicated worker runs no script until runIfWaitingForDebugger, answers its session meanwhile, and its owner's message sent during the hold arrives after its script ran" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = true });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); w.postMessage('during hold'); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    try testing.expect(cdp.at(attached.value, "params.waitingForDebugger").?.bool);
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);

    // Answered from inside the pause (Blink runs inspector tasks there).
    try fx.ok("Runtime.enable", "{}", worker_session);
    // The worker decided to hold before it was announced: no script ran.
    try fx.expectEvaluate("log.length", "{\"type\":\"number\",\"value\":0}");
    try fx.ok("Runtime.runIfWaitingForDebugger", "{}", worker_session);
    // The script first, then the message its owner posted during the hold.
    try fx.expectLog(2, "started,got during hold");
}

test "F3a 3: a held shared worker attaches on the browser session typed shared_worker with an empty title, and its first connect reaches onconnect once released" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = true });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.s = new SharedWorker('/shared.js'); s.port.onmessage = (e) => log.push(e.data); s.port.start(); 0"));
    var url_buffer: [96]u8 = undefined;
    const script_url = try fx.url(&url_buffer, "/shared.js");
    const attached = try fx.awaitEvent("Target.attachedToTarget", "", "shared_worker");
    defer attached.deinit();
    try testing.expect(cdp.at(attached.value, "params.waitingForDebugger").?.bool);
    try testing.expectEqualStrings(script_url, cdp.stringAt(attached.value, "params.targetInfo.url").?);
    try testing.expectEqualStrings("", cdp.stringAt(attached.value, "params.targetInfo.title").?);
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);

    try fx.ok("Runtime.enable", "{}", worker_session);
    try fx.expectEvaluate("log.length", "{\"type\":\"number\",\"value\":0}");
    try fx.ok("Runtime.runIfWaitingForDebugger", "{}", worker_session);
    // The connect posted as the worker started waited for its script.
    try fx.expectLog(1, "connected");
}

test "F3a 4: terminate() with a session attached sends detachedFromTarget on the page session, then targetDestroyed" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);
    const target_id = cdp.stringAt(attached.value, "params.targetInfo.targetId").?;
    try fx.expectLog(1, "started");

    gpa.allocator().free(try fx.evaluate("w.terminate(); 0"));
    // Chrome's order: the session's detach, then the target's end.
    const order = [_][]const u8{ "Target.detachedFromTarget", "Target.targetDestroyed" };
    const detached = try fx.awaitFirstOf(&order, null, null);
    defer detached.deinit();
    try testing.expectEqualStrings("Target.detachedFromTarget", cdp.stringAt(detached.value, "method").?);
    try testing.expectEqualStrings(fx.page_session, cdp.stringAt(detached.value, "sessionId").?);
    try testing.expectEqualStrings(worker_session, cdp.stringAt(detached.value, "params.sessionId").?);
    try testing.expectEqualStrings(target_id, cdp.stringAt(detached.value, "params.targetId").?);
    const destroyed = try fx.awaitEvent("Target.targetDestroyed", "", null);
    defer destroyed.deinit();
    try testing.expectEqualStrings(target_id, cdp.stringAt(destroyed.value, "params.targetId").?);
}

test "F3a 5: a held service worker attaches on the browser session typed service_worker titled 'Service Worker <url>', and its registration settles only after release" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .browser_auto_attach = true });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.state = 'pending'; navigator.serviceWorker.register('/sw.js').then(() => { state = 'resolved'; }, (e) => { state = 'rejected ' + e; }); 0"));
    var url_buffer: [96]u8 = undefined;
    const script_url = try fx.url(&url_buffer, "/sw.js");
    const attached = try fx.awaitEvent("Target.attachedToTarget", "", "service_worker");
    defer attached.deinit();
    try testing.expect(cdp.at(attached.value, "params.waitingForDebugger").?.bool);
    try testing.expectEqualStrings(script_url, cdp.stringAt(attached.value, "params.targetInfo.url").?);
    var title_buffer: [128]u8 = undefined;
    try testing.expectEqualStrings(try std.fmt.bufPrint(&title_buffer, "Service Worker {s}", .{script_url}), cdp.stringAt(attached.value, "params.targetInfo.title").?);
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);

    try fx.ok("Runtime.enable", "{}", worker_session);
    // Its script has not been evaluated: the Update job waits for it.
    try fx.expectEvaluate("state", "{\"type\":\"string\",\"value\":\"pending\"}");
    try fx.ok("Runtime.runIfWaitingForDebugger", "{}", worker_session);
    try fx.expectEvaluate("new Promise((r) => { const t = setInterval(() => { if (state !== 'pending') { clearInterval(t); r(state); } }, 5); })", "{\"type\":\"string\",\"value\":\"resolved\"}");
}

test "F3a 6: with no session waiting for the debugger a worker attaches not waiting and its script runs with no runIfWaitingForDebugger" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    try fx.expectEvaluate("new Promise((r) => { window.w = new Worker('/dw.js'); w.onmessage = (e) => r(e.data); })", "{\"type\":\"string\",\"value\":\"started\"}");
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    try testing.expect(!cdp.at(attached.value, "params.waitingForDebugger").?.bool);
}

/// The worker `w` busy in a task for `ms` (its `busy` op): it has said so,
/// so a command sent now waits behind the task. Its log then holds
/// "started,busy start".
fn startBusy(fx: *Fixture, ms: u32) !void {
    var source_buffer: [192]u8 = undefined;
    fx.allocator.free(try fx.evaluate(try std.fmt.bufPrint(&source_buffer, "w.postMessage('busy|{d}'); 0", .{ms})));
    try fx.expectLog(2, "started,busy start");
}

test "F3a 7: a worker that ends with a command waiting for it answers it before its session detaches, and leaks nothing" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);
    try fx.expectLog(1, "started");

    try startBusy(&fx, 3_000);
    const waiting = try fx.sendOnly("Runtime.enable", "{}", worker_session);
    // The devtools thread took the command to the worker's channel before
    // this round trip's answer (one connection, in order): it waits there,
    // behind the busy task, when the worker is terminated.
    const round = try fx.call("Browser.getVersion", "{}", "");
    round.deinit();
    gpa.allocator().free(try fx.evaluate("w.terminate(); 0"));
    const detached = try fx.awaitEvent("Target.detachedFromTarget", fx.page_session, null);
    defer detached.deinit();
    try testing.expectEqualStrings(worker_session, cdp.stringAt(detached.value, "params.sessionId").?);
    const destroyed = try fx.awaitEvent("Target.targetDestroyed", "", null);
    destroyed.deinit();
    // Answered before the detach, as Chrome 157 answers what a worker was
    // sent before its end (ruling cdpworker1-15; result-chrome-1.txt: the
    // queued Network.enable answered {} before detachedFromTarget).
    try testing.expect(try fx.answered(waiting));
}

test "F3a 8: a session that detaches while its command waits gets no answer on its ended link, and the worker runs on" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);
    try fx.expectLog(1, "started");

    try startBusy(&fx, 1_500);
    const waiting = try fx.sendOnly("Runtime.enable", "{}", worker_session);
    var params_buffer: [96]u8 = undefined;
    try fx.ok("Target.detachFromTarget", try std.fmt.bufPrint(&params_buffer, "{{\"sessionId\":\"{s}\"}}", .{worker_session}), fx.page_session);
    const detached = try fx.awaitEvent("Target.detachedFromTarget", fx.page_session, null);
    detached.deinit();
    // The worker finishes its task and runs on; the command it then took
    // answers nobody.
    try fx.expectLog(3, "started,busy start,busy done");
    gpa.allocator().free(try fx.evaluate("w.postMessage('after'); 0"));
    try fx.expectLog(4, "started,busy start,busy done,got after");
    try testing.expect(!try fx.answered(waiting));
}

/// A worker held for the debugger in a tab of a new browser context
/// (Target.createBrowserContext: a Browser the server owns): its context, the
/// flat session on the tab's page (which auto-attaches waiting) and the
/// worker's session, copied into the struct.
const HeldInNewContext = struct {
    context_buffer: [64]u8 = undefined,
    context_len: usize = 0,
    page_buffer: [64]u8 = undefined,
    page_len: usize = 0,
    worker_buffer: [64]u8 = undefined,
    worker_len: usize = 0,

    fn context(self: *const HeldInNewContext) []const u8 {
        return self.context_buffer[0..self.context_len];
    }
    fn pageSession(self: *const HeldInNewContext) []const u8 {
        return self.page_buffer[0..self.page_len];
    }
    fn workerSession(self: *const HeldInNewContext) []const u8 {
        return self.worker_buffer[0..self.worker_len];
    }

    fn copy(buffer: []u8, len: *usize, text: []const u8) void {
        @memcpy(buffer[0..text.len], text);
        len.* = text.len;
    }

    fn open(fx: *Fixture) !HeldInNewContext {
        var self: HeldInNewContext = .{};
        const made = try fx.call("Target.createBrowserContext", "{}", "");
        defer made.deinit();
        copy(&self.context_buffer, &self.context_len, cdp.stringAt(made.value, "result.browserContextId").?);
        var url_buffer: [96]u8 = undefined;
        var params_buffer: [256]u8 = undefined;
        const created = try fx.call("Target.createTarget", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\",\"browserContextId\":\"{s}\"}}", .{ try fx.url(&url_buffer, "/page.html"), self.context() }), "");
        defer created.deinit();
        const attached_page = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(created.value, "result.targetId").?}), "");
        defer attached_page.deinit();
        copy(&self.page_buffer, &self.page_len, cdp.stringAt(attached_page.value, "result.sessionId").?);
        // Its page loaded (the evaluation waits for it).
        try fx.ok("Runtime.evaluate", "{\"expression\":\"new Promise((r) => document.readyState === 'complete' ? r(1) : addEventListener('load', () => r(1)))\",\"awaitPromise\":true}", self.pageSession());
        try fx.autoAttach(self.pageSession(), true, "[{}]");
        try fx.ok("Runtime.evaluate", "{\"expression\":\"window.w = new Worker('/dw.js'); 0\"}", self.pageSession());
        const attached = try fx.awaitEvent("Target.attachedToTarget", self.pageSession(), "worker");
        defer attached.deinit();
        try testing.expect(cdp.at(attached.value, "params.waitingForDebugger").?.bool);
        copy(&self.worker_buffer, &self.worker_len, cdp.stringAt(attached.value, "params.sessionId").?);
        return self;
    }
};

test "F3a 9: Target.disposeBrowserContext with a worker held for the debugger detaches the worker's session on its page's session and ends it with nothing leaked" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    const held = try HeldInNewContext.open(&fx);
    var params_buffer: [128]u8 = undefined;
    try fx.ok("Target.disposeBrowserContext", try std.fmt.bufPrint(&params_buffer, "{{\"browserContextId\":\"{s}\"}}", .{held.context()}), "");
    // The context's newest target first: the worker's session detaches,
    // announced on its parent, before the page's.
    const detached = try fx.awaitEvent("Target.detachedFromTarget", held.pageSession(), null);
    defer detached.deinit();
    try testing.expectEqualStrings(held.workerSession(), cdp.stringAt(detached.value, "params.sessionId").?);
}

test "F3a 10a: Server.stop on the console's own Browser with a worker running: the worker runs on, ends later, and posts nothing to the stopped server" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    attached.deinit();
    try fx.expectLog(1, "started");

    fx.stopServer();
    // The worker runs on without the server, and its end - after the
    // server's - reaches nothing the server freed.
    gpa.allocator().free(try fx.evaluate("w.postMessage('fetch|/data.json'); 0"));
    try fx.expectLog(2, "started,status 200");
    gpa.allocator().free(try fx.evaluate("w.terminate(); 0"));
    try fx.expectEvaluate("new Promise((r) => setTimeout(() => r(log.length), 0))", "{\"type\":\"number\",\"value\":2}");
}

test "F3a 10b: Server.stop on the console's own Browser with a worker held for the debugger releases it, and its script runs" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = true });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    try testing.expect(cdp.at(attached.value, "params.waitingForDebugger").?.bool);
    try fx.expectEvaluate("log.length", "{\"type\":\"number\",\"value\":0}");

    // The waiting session goes with the server: no one waits any more.
    fx.stopServer();
    try fx.expectLog(1, "started");
}

test "F3a 11: the server's stop ends a Browser it owns while that Browser's worker is held for the debugger, with nothing leaked" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    _ = try HeldInNewContext.open(&fx);
    // StopTask stops the owned Browser; its end terminates the paused worker.
    fx.stopServer();
}

test "F3a 13: a nested dedicated worker attaches on its owner worker's session" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);
    try fx.expectLog(1, "started");
    try fx.autoAttach(worker_session, false, "[{}]");

    gpa.allocator().free(try fx.evaluate("w.postMessage('nest'); 0"));
    var url_buffer: [96]u8 = undefined;
    const nested_url = try fx.url(&url_buffer, "/nested.js");
    const nested = try fx.awaitEvent("Target.attachedToTarget", worker_session, "worker");
    defer nested.deinit();
    try testing.expectEqualStrings(nested_url, cdp.stringAt(nested.value, "params.targetInfo.url").?);
    try testing.expect(!cdp.at(nested.value, "params.waitingForDebugger").?.bool);
    // Its parent is its owner worker; its parent frame the page's, which made
    // the first worker of the chain (result-chrome-1.txt).
    try testing.expectEqualStrings(cdp.stringAt(attached.value, "params.targetInfo.targetId").?, cdp.stringAt(nested.value, "params.targetInfo.parentId").?);
    try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(nested.value, "params.targetInfo.parentFrameId").?);
    try fx.expectLog(2, "started,nested started");
}

/// The target of type `target_type` whose URL is `url` in Target.getTargets,
/// once it is listed (a round trip a try): its JSON. OWNED (`parsed`).
fn awaitListed(fx: *Fixture, target_type: []const u8, url: []const u8) !struct { parsed: std.json.Parsed(std.json.Value), index: usize } {
    const deadline = platform.monotonicMillis() + event_deadline_ms;
    while (true) {
        const listed = try fx.call("Target.getTargets", "{}", "");
        for (cdp.at(listed.value, "result.targetInfos").?.array.items, 0..) |info, i| {
            if (!std.mem.eql(u8, cdp.stringAt(info, "type").?, target_type)) continue;
            if (!std.mem.eql(u8, cdp.stringAt(info, "url").?, url)) continue;
            return .{ .parsed = listed, .index = i };
        }
        listed.deinit();
        if (platform.monotonicMillis() >= deadline) {
            std.debug.print("no {s} at {s} in Target.getTargets in {d} ms\n", .{ target_type, url, event_deadline_ms });
            return error.TargetNeverListed;
        }
    }
}

test "F3a 14: Target.getTargets and /json/list list every worker kind, a dedicated worker with its parentId, as Chrome 157" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{});
    defer fx.close();

    try fx.expectEvaluate(
        \\Promise.all([
        \\  new Promise((r) => { window.w = new Worker('/dw.js'); w.onmessage = (e) => r(e.data); }),
        \\  new Promise((r) => { window.s = new SharedWorker('/shared.js'); s.port.onmessage = (e) => r(e.data); s.port.start(); }),
        \\  navigator.serviceWorker.register('/sw.js').then(() => navigator.serviceWorker.ready).then(() => 'ready'),
        \\]).then((a) => a.join(','))
    , "{\"type\":\"string\",\"value\":\"started,connected,ready\"}");

    var url_buffer: [96]u8 = undefined;
    var title_buffer: [128]u8 = undefined;
    // Ruling cdpworker1-11 (result-chrome-1.txt): every kind listed, the
    // dedicated worker with its page as parentId.
    {
        const listed = try awaitListed(&fx, "worker", try fx.url(&url_buffer, "/dw.js"));
        defer listed.parsed.deinit();
        const info = cdp.at(listed.parsed.value, "result.targetInfos").?.array.items[listed.index];
        try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(info, "parentId").?);
    }
    {
        const listed = try awaitListed(&fx, "shared_worker", try fx.url(&url_buffer, "/shared.js"));
        defer listed.parsed.deinit();
        const info = cdp.at(listed.parsed.value, "result.targetInfos").?.array.items[listed.index];
        try testing.expect(cdp.at(info, "parentId") == null);
        try testing.expectEqualStrings("", cdp.stringAt(info, "title").?);
    }
    const sw_url = try fx.url(&url_buffer, "/sw.js");
    {
        const listed = try awaitListed(&fx, "service_worker", sw_url);
        defer listed.parsed.deinit();
        const info = cdp.at(listed.parsed.value, "result.targetInfos").?.array.items[listed.index];
        try testing.expectEqualStrings(try std.fmt.bufPrint(&title_buffer, "Service Worker {s}", .{sw_url}), cdp.stringAt(info, "title").?);
    }

    // /json/list: the same targets, a dedicated worker's front end the
    // inspector's, a shared or service worker's worker_app's
    // (result-chrome-3.txt).
    var response = try cdp.httpGet(gpa.allocator(), fx.server.?.port, "/json/list", &.{});
    defer response.deinit();
    const list = try std.json.parseFromSlice(std.json.Value, gpa.allocator(), response.body, .{});
    defer list.deinit();
    var seen: [3]bool = .{ false, false, false };
    for (list.value.array.items) |entry| {
        const kind = cdp.stringAt(entry, "type").?;
        const front_end = cdp.stringAt(entry, "devtoolsFrontendUrl").?;
        if (std.mem.eql(u8, kind, "worker")) {
            seen[0] = true;
            try testing.expectEqualStrings(fx.pageId(), cdp.stringAt(entry, "parentId").?);
            try testing.expect(std.mem.indexOf(u8, front_end, "/inspector.html?ws=") != null);
        } else if (std.mem.eql(u8, kind, "shared_worker")) {
            seen[1] = true;
            try testing.expect(std.mem.indexOf(u8, front_end, "/worker_app.html?ws=") != null);
        } else if (std.mem.eql(u8, kind, "service_worker")) {
            seen[2] = true;
            try testing.expect(std.mem.indexOf(u8, front_end, "/worker_app.html?ws=") != null);
            try testing.expect(std.mem.startsWith(u8, cdp.stringAt(entry, "webSocketDebuggerUrl").?, "ws://"));
        }
    }
    try testing.expect(seen[0] and seen[1] and seen[2]);
}

test "F3a 15: every worker session hears Inspector.workerScriptLoaded once the worker's script has loaded, and a session attached later right after its attach" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = true });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); 0"));
    const attached = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer attached.deinit();
    var session_buffer: [64]u8 = undefined;
    const worker_session = sessionOf(attached.value, &session_buffer);
    try fx.ok("Runtime.runIfWaitingForDebugger", "{}", worker_session);
    // Ruling cdpworker1-12 (result-chrome-1.txt, -3.txt).
    const loaded = try fx.awaitEvent("Inspector.workerScriptLoaded", worker_session, null);
    loaded.deinit();
    try fx.expectLog(1, "started");

    // A second session, attached to the running worker: told at once.
    var params_buffer: [128]u8 = undefined;
    const second = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(attached.value, "params.targetInfo.targetId").?}), "");
    defer second.deinit();
    const again = try fx.awaitEvent("Inspector.workerScriptLoaded", cdp.stringAt(second.value, "result.sessionId").?, null);
    again.deinit();
}

test "F3a 16: Target.closeTarget refuses a dedicated worker with Chrome's error, and ends a shared worker - targetCrashed on its session, then its detach and its targetDestroyed" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false, .browser_auto_attach = false });
    defer fx.close();

    gpa.allocator().free(try fx.evaluate("window.log = []; window.w = new Worker('/dw.js'); w.onmessage = (e) => log.push(e.data); window.s = new SharedWorker('/shared.js'); s.port.onmessage = (e) => log.push(e.data); s.port.start(); 0"));
    const dedicated = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "worker");
    defer dedicated.deinit();
    const shared = try fx.awaitEvent("Target.attachedToTarget", "", "shared_worker");
    defer shared.deinit();
    var session_buffer: [64]u8 = undefined;
    const shared_session = sessionOf(shared.value, &session_buffer);

    // Ruling cdpworker1-13 (result-chrome-1.txt).
    var params_buffer: [128]u8 = undefined;
    const refused = try fx.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{cdp.stringAt(dedicated.value, "params.targetInfo.targetId").?}), "");
    defer refused.deinit();
    try testing.expectEqual(@as(i64, -32602), cdp.at(refused.value, "error.code").?.integer);
    try testing.expectEqualStrings("Specified target doesn't support closing", cdp.stringAt(refused.value, "error.message").?);
    try fx.ok("Target.activateTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{cdp.stringAt(dedicated.value, "params.targetInfo.targetId").?}), "");

    const shared_id = cdp.stringAt(shared.value, "params.targetInfo.targetId").?;
    const closed = try fx.call("Target.closeTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\"}}", .{shared_id}), "");
    defer closed.deinit();
    try testing.expect(cdp.at(closed.value, "result.success").?.bool);
    const crashed = try fx.awaitEvent("Inspector.targetCrashed", shared_session, null);
    crashed.deinit();
    const detached = try fx.awaitEvent("Target.detachedFromTarget", "", null);
    defer detached.deinit();
    try testing.expectEqualStrings(shared_session, cdp.stringAt(detached.value, "params.sessionId").?);
    const destroyed = try fx.awaitEvent("Target.targetDestroyed", "", null);
    defer destroyed.deinit();
    try testing.expectEqualStrings(shared_id, cdp.stringAt(destroyed.value, "params.targetId").?);
}

test "F3a 17: a service worker auto-attaches on the page sessions whose page has its scope's origin - when it starts, and after a page commits a document of that origin; a page that leaves the origin detaches it" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var fx = try Fixture.open(gpa.allocator(), .{ .page_auto_attach = false });
    defer fx.close();

    // A second tab on about:blank whose session auto-attaches.
    const created = try fx.call("Target.createTarget", "{\"url\":\"about:blank\"}", "");
    defer created.deinit();
    var params_buffer: [256]u8 = undefined;
    const other = try fx.call("Target.attachToTarget", try std.fmt.bufPrint(&params_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{cdp.stringAt(created.value, "result.targetId").?}), "");
    defer other.deinit();
    const other_session = cdp.stringAt(other.value, "result.sessionId").?;
    try fx.autoAttach(other_session, false, "[{}]");

    // Ruling cdpworker1-14 (result-chrome-3.txt; Chromium frame_auto_attacher.cc
    // GetMatchingServiceWorkers): the page of the worker's origin gets it,
    // the about:blank tab does not.
    try fx.expectEvaluate("navigator.serviceWorker.register('/sw.js', { scope: '/sub/' }).then((r) => new Promise((res) => { const w = r.installing || r.waiting || r.active; if (w.state === 'activated') return res('activated'); w.onstatechange = () => { if (w.state === 'activated') res('activated'); }; }))", "{\"type\":\"string\",\"value\":\"activated\"}");
    const on_page = try fx.awaitEvent("Target.attachedToTarget", fx.page_session, "service_worker");
    defer on_page.deinit();

    // The about:blank tab commits a page of the worker's origin: attached
    // (ruling cdpworker1-16's re-match, Chromium ReattachServiceWorkers).
    var url_buffer: [96]u8 = undefined;
    try fx.ok("Page.navigate", try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{try fx.url(&url_buffer, "/other/page.html")}), other_session);
    const on_other = try fx.awaitEvent("Target.attachedToTarget", other_session, "service_worker");
    defer on_other.deinit();
    var session_buffer: [64]u8 = undefined;
    const sw_session = sessionOf(on_other.value, &session_buffer);
    // It leaves the origin: its service worker session detaches.
    try fx.ok("Page.navigate", "{\"url\":\"about:blank\"}", other_session);
    while (true) {
        const detached = try fx.awaitEvent("Target.detachedFromTarget", other_session, null);
        defer detached.deinit();
        if (std.mem.eql(u8, cdp.stringAt(detached.value, "params.sessionId").?, sw_session)) break;
    }
}
