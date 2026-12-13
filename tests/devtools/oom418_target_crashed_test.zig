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
//! Commands to the crashed tab are answered -32000 "Target crashed" at once
//! ([ruling oom418-1] R3; Chrome holds them until a reload).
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

/// Whether `answer` is the error -32000 "Target crashed".
fn isTargetCrashed(answer: std.json.Value) bool {
    const message = cdp.stringAt(answer, "error.message") orelse return false;
    const code = cdp.at(answer, "error.code") orelse return false;
    return code == .integer and code.integer == -32000 and std.mem.eql(u8, message, "Target crashed");
}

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
    // A command to the crashed tab: "Target crashed", at once.
    const refused = try f.client.call("Runtime.evaluate", "{\"expression\":\"1\"}", session_a);
    defer refused.deinit();
    try testing.expect(isTargetCrashed(refused.value));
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

test "a page that exhausts its heap in a session message the CPU throttle's pause runs: the pause ends at once, the tab crashes, nothing waits out the debt" {
    // [ruling oom418-3]: a loop reads the kill before every wait, nested
    // ones included. The throttle's pause (BrowserPause.pauseUntilDeadline)
    // runs session messages between tasks; a 30 ms task at rate 1000 owes
    // 30 s, capped at 10 s (EventLoop.max_throttle_debt_ns). The runaway
    // message runs inside that pause, and the tab must crash long before
    // the debt is paid: with the pause's check taken out it came at 10.03 s. (A debugger pause cannot be
    // this nested loop: V8 postpones every interrupt while paused -
    // DebugScope's PostponeInterruptsScope, src/debug/debug.h - so a script
    // the debugger's loop runs cannot be killed until the pause ends.)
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
    (try send(f.client, "Emulation.setCPUThrottlingRate", "{\"rate\":1000}", session_a)).deinit();
    const start = platform.monotonicNow().ns;
    try f.sendEvaluate(session_a, runaway_array);
    const crashed = try f.client.waitEventOn("Inspector.targetCrashed", session_a);
    crashed.deinit();
    const elapsed_ms = (platform.monotonicNow().ns - start) / std.time.ns_per_ms;
    if (elapsed_ms > 5_000) {
        std.debug.print("the crash came {d} ms after the runaway: the throttle's pause waited out its debt\n", .{elapsed_ms});
        return error.PauseWaitedOutTheDebt;
    }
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
