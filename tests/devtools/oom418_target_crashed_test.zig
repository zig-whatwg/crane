//! A tab whose page exhausts its JavaScript heap crashes its renderer, and
//! CDP clients hear it as Chrome tells them (GH #418, lane oom418).
//!
//! Chrome 157.0.8103.51 on macOS, a page running `function step(){ return
//! Promise.resolve().then(step) } step()` under --js-flags=--max-old-space-
//! size=64 (tmp/oom418-probe/result-chrome-promise.txt,
//! result-chrome-attach.txt):
//! - every session on the tab hears Inspector.targetCrashed {}, with or
//!   without Inspector.enable; then the discoverers hear Target.targetCrashed
//!   {targetId, status "crashed", errorCode 5};
//! - no detach and no targetDestroyed: the target stays listed, attached;
//! - a session attached after the crash gets its sessionId, and its
//!   Inspector.enable answers {} and tells Inspector.targetCrashed again;
//! - the tabs of other renderers answer on; Target.closeTarget removes the
//!   crashed one (success, then targetDestroyed).
//! Commands to the crashed tab wait for its reload and are answered -32000
//! "Target crashed" then, as Chrome 157 holds them (raw-CDP probe, wpt-
//! results/lanes/crash420/evidence/probe/result-chrome-flat-reload.txt):
//! this supersedes [ruling oom418-1] R3 - their answer "Target crashed" at
//! once, while Crane had no reload after a crash - by [ruling crash420-1]
//! (GH #420), and tests/devtools/crash420_reload_after_crash_test.zig pins
//! what is held and what is answered at once.
//!
//! A crashed tab's own page socket (/devtools/page/<id>), when
//! Target.closeTarget closes the tab or Target.disposeBrowserContext ends its
//! context, hears Inspector.detached {reason: "target_closed"} alone, then
//! the TCP end (tmp/oom418-probe/probe3.mjs -> result-chrome-closed.txt I,
//! J): no "Render process gone." - the renderer's end was told as the crash.
//!
//! The context's renderers have a small memory limit (BrowserConfig.
//! js_memory_limit), so the runaway reaches it in well under a second, and a
//! renderer pool of two keeps the second tab on a renderer of its own.

const std = @import("std");
const testing = std.testing;
const browser = @import("browser");
const devtools = @import("devtools");
const cdp = @import("cdp_client.zig");
const platform = @import("platform");

const Parsed = std.json.Parsed(std.json.Value);

const mb = 1024 * 1024;
const memory_limit = 48 * mb;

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

fn attach(client: *cdp.Client, allocator: std.mem.Allocator, target: []const u8) ![]u8 {
    var buffer: [160]u8 = undefined;
    const attached = try send(client, "Target.attachToTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{target}), "");
    defer attached.deinit();
    return allocator.dupe(u8, cdp.stringAt(attached.value, "result.sessionId") orelse return error.NotAttached);
}

/// A default Browser and a server whose context runs two renderers, every
/// renderer with the small memory limit, and one client.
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

    /// The default context's first page target, OWNED.
    fn firstTarget(self: *Fixture) ![]u8 {
        const listed = try send(self.client, "Target.getTargets", "{}", "");
        defer listed.deinit();
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (std.mem.eql(u8, cdp.stringAt(info, "type").?, "page")) return self.allocator.dupe(u8, cdp.stringAt(info, "targetId").?);
        }
        return error.NoTarget;
    }

    /// A new tab of the default context, OWNED.
    fn newTarget(self: *Fixture) ![]u8 {
        const made = try send(self.client, "Target.createTarget", "{\"url\":\"about:blank\"}", "");
        defer made.deinit();
        return self.allocator.dupe(u8, cdp.stringAt(made.value, "result.targetId").?);
    }

    /// `expression` evaluated in `session`'s tab must give `expected` (a
    /// string value).
    fn expectEvaluates(self: *Fixture, session: []const u8, expression: []const u8, expected: []const u8) !void {
        var buffer: [512]u8 = undefined;
        const answer = try send(self.client, "Runtime.evaluate", try std.fmt.bufPrint(&buffer, "{{\"expression\":\"{s}\",\"returnByValue\":true}}", .{expression}), session);
        defer answer.deinit();
        try testing.expectEqualStrings(expected, cdp.stringAt(answer.value, "result.result.value") orelse "");
    }

    /// Send `expression` to `session` and do not wait for its answer (the
    /// runaway never gives one).
    fn sendEvaluate(self: *Fixture, session: []const u8, expression: []const u8) !void {
        const id = self.client.next_id;
        self.client.next_id += 1;
        var buffer: [512]u8 = undefined;
        try self.client.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":{d},\"method\":\"Runtime.evaluate\",\"params\":{{\"expression\":\"{s}\"}},\"sessionId\":\"{s}\"}}", .{ id, expression, session }));
    }
};

const runaway_chain = "function step() { return Promise.resolve().then(step) } step(); 1";
const runaway_array = "const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });";

test "a tab whose page exhausts its heap: Inspector.targetCrashed on its sessions, then Target.targetCrashed, Chrome's way; its target stays; the other renderer's tab answers on" {
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const a = try f.firstTarget();
    defer testing.allocator.free(a);
    const b = try f.newTarget();
    defer testing.allocator.free(b);
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    _ = f.client.dropQueued("Target.targetCreated");
    const session_a = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(session_a);
    // A second session on the tab, with Inspector.enable.
    const session_a2 = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(session_a2);
    (try send(f.client, "Inspector.enable", "{}", session_a2)).deinit();
    const session_b = try attach(f.client, testing.allocator, b);
    defer testing.allocator.free(session_b);
    try f.expectEvaluates(session_b, "'b:' + (1 + 1)", "b:2");

    try f.sendEvaluate(session_a, runaway_chain);
    // Chrome's order: each session's Inspector.targetCrashed, then the
    // discoverers' Target.targetCrashed.
    var crashed_sessions: u32 = 0;
    while (true) {
        const event = try f.client.nextEventOf(&.{ "Inspector.targetCrashed", "Target.targetCrashed" });
        defer event.deinit();
        const method = cdp.stringAt(event.value, "method").?;
        if (std.mem.eql(u8, method, "Inspector.targetCrashed")) {
            const on = cdp.stringAt(event.value, "sessionId") orelse "";
            try testing.expect(std.mem.eql(u8, on, session_a) or std.mem.eql(u8, on, session_a2));
            crashed_sessions += 1;
            continue;
        }
        try testing.expectEqual(@as(u32, 2), crashed_sessions);
        try testing.expectEqualStrings(a, cdp.stringAt(event.value, "params.targetId").?);
        try testing.expectEqualStrings("crashed", cdp.stringAt(event.value, "params.status").?);
        const code = cdp.at(event.value, "params.errorCode").?;
        try testing.expectEqual(@as(i64, 5), code.integer);
        break;
    }
    // The other renderer's tab answers on.
    try f.expectEvaluates(session_b, "'b:' + (2 + 2)", "b:4");
    // Its target stays listed, attached.
    {
        const listed = try send(f.client, "Target.getTargets", "{}", "");
        defer listed.deinit();
        var found = false;
        for (cdp.at(listed.value, "result.targetInfos").?.array.items) |info| {
            if (!std.mem.eql(u8, cdp.stringAt(info, "targetId").?, a)) continue;
            found = true;
            try testing.expectEqualStrings("page", cdp.stringAt(info, "type").?);
            try testing.expect(cdp.at(info, "attached").?.bool);
        }
        try testing.expect(found);
    }
    // A session attached after the crash: its Inspector.enable answers {} and
    // tells the crash again.
    const late = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(late);
    (try send(f.client, "Inspector.enable", "{}", late)).deinit();
    const told = try f.client.waitEventOn("Inspector.targetCrashed", late);
    told.deinit();
    // A new tab goes to a live renderer, and answers.
    const c = try f.newTarget();
    defer testing.allocator.free(c);
    const session_c = try attach(f.client, testing.allocator, c);
    defer testing.allocator.free(session_c);
    try f.expectEvaluates(session_c, "'c:' + (3 + 3)", "c:6");
    // Closing the crashed tab: success, then its targetDestroyed.
    var buffer: [160]u8 = undefined;
    (try send(f.client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{a}), "")).deinit();
    while (true) {
        const destroyed = try f.client.waitEvent("Target.targetDestroyed");
        defer destroyed.deinit();
        if (std.mem.eql(u8, cdp.stringAt(destroyed.value, "params.targetId").?, a)) break;
    }
}

/// The Inspector.detached reasons `page` hears before its TCP end, joined by
/// "|" into `buffer`. error.CloseFrame on a WebSocket close frame (Chrome
/// sends none), error.NothingInTime when no end comes within 20 s.
fn detachedReasonsUntilEnd(page: *cdp.Client, buffer: []u8) ![]const u8 {
    var len: usize = 0;
    const deadline = platform.monotonicMillis() + 20_000;
    while (true) {
        // Something read already (a whole frame may wait in `pending`).
        if (page.queued.items.len == 0 and page.pending.items.len == 0) {
            const left = deadline - platform.monotonicMillis();
            if (left <= 0) return error.NothingInTime;
            var ready: [1]std.posix.pollfd = .{.{ .fd = page.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            if ((std.posix.poll(&ready, @intCast(@min(left, 200))) catch 0) == 0) continue;
        }
        const text = (page.receive() catch |err| switch (err) {
            error.Closed => return error.CloseFrame,
            else => return buffer[0..len],
        }) orelse return buffer[0..len];
        defer testing.allocator.free(text);
        const parsed = try std.json.parseFromSlice(std.json.Value, testing.allocator, text, .{});
        defer parsed.deinit();
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "method") orelse "", "Inspector.detached")) continue;
        const reason = cdp.stringAt(parsed.value, "params.reason") orelse "";
        const written = try std.fmt.bufPrint(buffer[len..], "{s}{s}", .{ if (len > 0) "|" else "", reason });
        len += written.len;
    }
}

const PageEnd = enum { close_target, dispose_context };

/// Open `target`'s own page socket, crash its tab, then end it by `how`:
/// the socket hears Inspector.targetCrashed, then Inspector.detached
/// (target_closed) alone, then its end.
fn expectCrashedPageSocketEnds(f: *Fixture, target: []const u8, context: []const u8, how: PageEnd) !void {
    var path_buffer: [96]u8 = undefined;
    const page = try cdp.Client.openWebSocket(testing.allocator, f.server.port, try std.fmt.bufPrint(&path_buffer, "/devtools/page/{s}", .{target}), null);
    defer page.close();
    try testing.expectEqual(@as(u16, 101), page.upgrade_status);
    (try send(page, "Inspector.enable", "{}", "")).deinit();
    var buffer: [256]u8 = undefined;
    try page.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":900,\"method\":\"Runtime.evaluate\",\"params\":{{\"expression\":\"{s}\"}}}}", .{runaway_chain}));
    (try page.waitEvent("Inspector.targetCrashed")).deinit();
    switch (how) {
        .close_target => (try send(f.client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{target}), "")).deinit(),
        .dispose_context => (try send(f.client, "Target.disposeBrowserContext", try std.fmt.bufPrint(&buffer, "{{\"browserContextId\":\"{s}\"}}", .{context}), "")).deinit(),
    }
    var reasons: [128]u8 = undefined;
    try testing.expectEqualStrings("target_closed", try detachedReasonsUntilEnd(page, &reasons));
}

test "a crashed tab's own page socket hears Inspector.detached (target_closed) alone, then its end, on Target.closeTarget and on Target.disposeBrowserContext: the renderer's end was told as the crash" {
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    // A tab of the default context, closed.
    const a = try f.newTarget();
    defer testing.allocator.free(a);
    try expectCrashedPageSocketEnds(f, a, "", .close_target);
    // A tab of a context the server made: its disposal stops the crashed
    // renderer's host.
    const made = try send(f.client, "Target.createBrowserContext", "{}", "");
    defer made.deinit();
    const context = cdp.stringAt(made.value, "result.browserContextId").?;
    var buffer: [160]u8 = undefined;
    const created = try send(f.client, "Target.createTarget", try std.fmt.bufPrint(&buffer, "{{\"url\":\"about:blank\",\"browserContextId\":\"{s}\"}}", .{context}), "");
    defer created.deinit();
    try expectCrashedPageSocketEnds(f, cdp.stringAt(created.value, "result.targetId").?, context, .dispose_context);
    // The server answers on, and a new tab goes to a live renderer.
    const c = try f.newTarget();
    defer testing.allocator.free(c);
    const session_c = try attach(f.client, testing.allocator, c);
    defer testing.allocator.free(session_c);
    try f.expectEvaluates(session_c, "'c:' + (3 + 3)", "c:6");
}

test "a debugged tab (Debugger.enable) that exhausts its heap is killed the same way: not paused at the limit, then aborted" {
    // V8's inspector adds a near-heap-limit callback of its own at
    // Debugger.enable (src/inspector/v8-debugger.cc V8Debugger::enable),
    // and V8 calls only the newest (src/heap/heap.cc
    // Heap::InvokeNearHeapLimitCallback): it would pause the tab
    // (Debugger.paused, reason "OOM"), raise the limit to four times the
    // initial one, and end the process at the next. The agent's own callback
    // is put back on top after the Debugger.enable dispatch.
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const a = try f.firstTarget();
    defer testing.allocator.free(a);
    const b = try f.newTarget();
    defer testing.allocator.free(b);
    const session_a = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(session_a);
    const session_b = try attach(f.client, testing.allocator, b);
    defer testing.allocator.free(session_b);
    (try send(f.client, "Debugger.enable", "{}", session_a)).deinit();
    (try send(f.client, "Runtime.enable", "{}", session_a)).deinit();
    try f.sendEvaluate(session_a, runaway_chain);
    // The crash, and no pause before it.
    const first = try f.client.nextEventOf(&.{ "Inspector.targetCrashed", "Debugger.paused" });
    defer first.deinit();
    try testing.expectEqualStrings("Inspector.targetCrashed", cdp.stringAt(first.value, "method").?);
    try f.expectEvaluates(session_b, "'b:' + (1 + 1)", "b:2");
}

/// The CPU throttle's pauses of `host`'s Browser report to `record` from now
/// on (BrowserPause.throttle_record, a test build's), set on the Browser's
/// thread. `record` must outlive the Browser.
fn recordThrottle(host: *browser.BrowserHost, record: *ThrottleRecord) !void {
    const Set = struct {
        host: *browser.BrowserHost,
        record: *ThrottleRecord,
        fn run(ctx: ?*anyopaque, b: *browser.Browser) void {
            _ = b;
            const self: *@This() = @ptrCast(@alignCast(ctx.?));
            self.host.pause.?.throttle_record = self.record;
        }
    };
    var set: Set = .{ .host = host, .record = record };
    try host.call(&set, Set.run);
}

/// runtime.BrowserPause's test-build record (this suite does not import
/// runtime; the host's field names the type).
const ThrottleRecord = std.meta.Child(std.meta.Child(@FieldType(browser.BrowserHost, "pause"))).ThrottleRecord;

test "a page that exhausts its heap in a session message the CPU throttle's pause runs: the pause ends at once, the tab crashes, nothing waits out the debt" {
    // [ruling oom418-3]: a loop reads the kill before every wait, nested
    // ones included. The throttle's pause (BrowserPause.pauseUntilDeadline)
    // runs session messages between tasks; a 30 ms task at rate 1000 owes
    // 30 s, capped at 10 s (EventLoop.max_throttle_debt_ns). The runaway
    // message runs inside that pause, and the pause must end at the kill,
    // not wait out the debt. (A debugger pause cannot be this nested loop:
    // V8 postpones every interrupt while paused - DebugScope's
    // PostponeInterruptsScope, src/debug/debug.h - so a script the
    // debugger's loop runs cannot be killed until the pause ends.)
    //
    // GH #454: the pause's own record says how it ended, by the event - the
    // kill, right after the message it ran - and never at its deadline; no
    // time is asserted. The test had bounded the crash at 5 s after the
    // runaway, and once, on a host at load 25 on 18 cores, it came at
    // 7,777 ms. A trace of the pause, the near-heap-limit callback and the
    // crash on that host (37 runs) put the time before the limit, and every
    // pause ended at the kill: quiet, the runaway filled the heap in 67 ms
    // on 58 ms of the Browser thread's CPU; starved (background QoS beside
    // 18 busy loops) the same fill took 3.66 s on 99 ms of CPU, and the crash
    // came at 5,219 ms. A time bound on that fill measures the host.
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const a = try f.firstTarget();
    defer testing.allocator.free(a);
    const b = try f.newTarget();
    defer testing.allocator.free(b);
    const session_a = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(session_a);
    const session_b = try attach(f.client, testing.allocator, b);
    defer testing.allocator.free(session_b);
    // The page's own chain of 30 ms tasks (loafcrash_throttle_pause_test's
    // shape), then the throttle: after the next of them the loop pays its
    // debt in the pause, where the runaway message runs.
    try f.expectEvaluates(session_a, "addEventListener('message', () => { const t = performance.now(); while (performance.now() - t < 30) {} postMessage('', '*'); }); postMessage('', '*'); 'chain'", "chain");
    // The tab is the default context's first, on the Fixture's own host.
    var record: ThrottleRecord = .{};
    try recordThrottle(f.host, &record);
    (try send(f.client, "Emulation.setCPUThrottlingRate", "{\"rate\":1000}", session_a)).deinit();
    // The runaway goes to a pause that waits, so its post must wake the
    // pause: the pause's first wait, then the message. A give-up limit, not
    // an assertion on time: a throttle that never pays its debt in a pause
    // fails here with its cause instead of hanging the batch.
    const give_up = platform.monotonicMillis() + 20_000;
    while (record.count(.wait) == 0) {
        if (platform.monotonicMillis() > give_up) return error.ThrottlePauseNeverWaited;
        platform.sleepThread(std.time.ns_per_ms);
    }
    try f.sendEvaluate(session_a, runaway_array);
    const crashed = try f.client.waitEventOn("Inspector.targetCrashed", session_a);
    crashed.deinit();
    // The one pause ended at the kill, after the runaway it ran - not at its
    // deadline, the debt waited out. (Only a runaway reaching the Browser
    // more than the debt's 10 s after the pause began to wait could end the
    // pause at its deadline first.)
    try testing.expectEqual(1, record.count(.killed_by_message));
    try testing.expectEqual(0, record.count(.deadline));
    try testing.expectEqual(0, record.count(.killed));
    try f.expectEvaluates(session_b, "'b:' + (1 + 1)", "b:2");
}

/// How many seeded rounds the race below runs.
const race_rounds = 8;

test "a crash racing a session's in-flight messages, both ways, and a client's detach of another session: every session freed once, nothing leaked (seeded rounds)" {
    // [ruling oom418-6]: the crash ends each session's Browser half on the
    // Browser's thread (PageSession.endWithBrowser) and the devtools thread
    // frees it later (DetachTask's drop); a detach the client asks for
    // meanwhile frees its session one way or the other, never both. The
    // testing allocator fails a leak and panics on a second free; the TSan
    // variant of this file (test-verify -Dsanitize-thread) sees the races.
    for (0..race_rounds) |round| {
        const seed: u64 = 0x0418_0000 + round;
        var prng: std.Random.DefaultPrng = .init(seed);
        const random = prng.random();
        roundOfRace(random) catch |err| {
            std.debug.print("round {d} (seed 0x{x}) failed: {t}\n", .{ round, seed, err });
            return err;
        };
    }
}

fn roundOfRace(random: std.Random) !void {
    const f = try Fixture.start(testing.allocator);
    defer f.stop();
    const a = try f.firstTarget();
    defer testing.allocator.free(a);
    (try send(f.client, "Target.setDiscoverTargets", "{\"discover\":true}", "")).deinit();
    const session_a = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(session_a);
    const session_a2 = try attach(f.client, testing.allocator, a);
    defer testing.allocator.free(session_a2);
    // Page-to-client traffic: every evaluation logs.
    (try send(f.client, "Runtime.enable", "{}", session_a)).deinit();
    (try send(f.client, "Runtime.enable", "{}", session_a2)).deinit();
    const before = random.intRangeAtMost(u32, 0, 12);
    const after = random.intRangeAtMost(u32, 0, 12);
    const detach_at = random.intRangeAtMost(u32, 0, before + after + 1);
    var sent: u32 = 0;
    var detached = false;
    for (0..before + after + 1) |i| {
        if (sent == detach_at and !detached) {
            var buffer: [160]u8 = undefined;
            const id = f.client.next_id;
            f.client.next_id += 1;
            try f.client.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":{d},\"method\":\"Target.detachFromTarget\",\"params\":{{\"sessionId\":\"{s}\"}}}}", .{ id, session_a2 }));
            detached = true;
        }
        const session = if (random.boolean() and !detached) session_a2 else session_a;
        if (i == before) try f.sendEvaluate(session_a, runaway_chain) else try f.sendEvaluate(session, "console.log('m'); 1");
        sent += 1;
    }
    if (!detached) {
        var buffer: [160]u8 = undefined;
        const id = f.client.next_id;
        f.client.next_id += 1;
        try f.client.sendText(try std.fmt.bufPrint(&buffer, "{{\"id\":{d},\"method\":\"Target.detachFromTarget\",\"params\":{{\"sessionId\":\"{s}\"}}}}", .{ id, session_a2 }));
    }
    const crashed = try f.client.waitEvent("Target.targetCrashed");
    crashed.deinit();
    // The crashed tab's last session goes with its target.
    var buffer: [160]u8 = undefined;
    (try send(f.client, "Target.closeTarget", try std.fmt.bufPrint(&buffer, "{{\"targetId\":\"{s}\"}}", .{a}), "")).deinit();
    while (true) {
        const destroyed = try f.client.waitEvent("Target.targetDestroyed");
        defer destroyed.deinit();
        if (std.mem.eql(u8, cdp.stringAt(destroyed.value, "params.targetId").?, a)) break;
    }
}
