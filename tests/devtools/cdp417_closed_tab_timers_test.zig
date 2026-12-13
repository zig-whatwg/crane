//! Target.closeTarget ends the closed tab's work at the next task boundary:
//! none of its timers' callbacks starts after the one the close stopped
//! (GH #417, lane cdp417 batch 2).
//!
//! Every tab of a Browser shares its thread. Before this, closeTarget stopped
//! the script running at that instant (GH #130's abort) and posted the close
//! as an ordinary command, which ran in step 2 of the NEXT turn; the turn's
//! timer step meanwhile fired every due timer of the closing tab, back to
//! back. A page with 20 busy intervals ran about 750 ms more after its close
//! (each next tab's Page.enable waited as long); on live sites (apnews.com,
//! reddit.com) 6 to 13 s, which is how GH #417's report saw letterboxd.com's
//! Page.enable fail. Chrome ends a closed tab's frame work at once - its
//! renderer process ends when the tab was alone in it (RenderFrameDevTools
//! AgentHost::RenderProcessExited), and a frame that shares one is detached.
//!
//! The page logs "s N" when callback N starts. The closeTarget answer and the
//! console events share the connection's FIFO (outbound.zig: per-session
//! production order, the devtools thread and the Browser's pushing into one
//! queue), so an "s" that comes after the answer is a callback that started
//! after the close was posted. With the close at the next task boundary, at
//! most one can: the one a boundary that looked just before the post let
//! start (the callback running when the close comes ends there, or is
//! stopped by #130's abort). Before this, the rest of the turn's due timers
//! started after it.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const platform = @import("platform");
const cdp = @import("cdp_client.zig");

const BrowserHost = browser_mod.BrowserHost;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// How long any one wait lasts at most.
const wait_ms: i64 = 30_000;

/// 20 intervals, each callback busy for 150 ms: the thread is always in one
/// of them, and each poll of the timers finds several due.
const storm_url = "data:text/html,<title>storm</title><script>let n = 0; for (let k = 0; k < 20; k++) setInterval(() => { console.log('s', ++n); const t = performance.now(); while (performance.now() - t < 150) {} }, 50);</script>";

fn receiveWithin(client: *cdp.Client, ms: i64) !?[]u8 {
    const deadline = platform.monotonicMillis() + ms;
    while (true) {
        if (client.queued.items.len == 0 and client.pending.items.len == 0) {
            const left = deadline - platform.monotonicMillis();
            if (left <= 0) return null;
            var ready: [1]std.posix.pollfd = .{.{ .fd = client.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            const n = std.posix.poll(&ready, @intCast(@min(left, 200))) catch 0;
            if (n == 0) continue;
        }
        return (try client.receive()) orelse error.ConnectionClosed;
    }
}

/// What one close showed, from the closing tab's console messages.
const Outcome = struct {
    /// Callbacks that started before the closeTarget answer came.
    started_before: u32 = 0,
    /// Callbacks that started after it.
    started_after: u32 = 0,
};

fn closeOnce(allocator: std.mem.Allocator, client: *cdp.Client) !Outcome {
    var params_buffer: [1024]u8 = undefined;
    const create = try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{storm_url});
    const created = try client.call("Target.createTarget", create, "");
    defer created.deinit();
    var id_buffer: [32]u8 = undefined;
    const id_text = cdp.stringAt(created.value, "result.targetId").?;
    @memcpy(&id_buffer, id_text);
    const id: []const u8 = &id_buffer;
    var attach_buffer: [128]u8 = undefined;
    const attach = try std.fmt.bufPrint(&attach_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{id});
    const attached = try client.call("Target.attachToTarget", attach, "");
    defer attached.deinit();
    var session_buffer: [32]u8 = undefined;
    const session_text = cdp.stringAt(attached.value, "result.sessionId").?;
    @memcpy(&session_buffer, session_text);
    const session: []const u8 = &session_buffer;
    const enabled = try client.call("Runtime.enable", "{}", session);
    enabled.deinit();

    var outcome: Outcome = .{};
    var seen_starts: u32 = 0;
    var closed = false;
    // Messages that came before the closeTarget answer and are still queued
    // when it returns (cdp.Client.call keeps them, in order).
    var before_answer: usize = 0;
    const deadline = platform.monotonicMillis() + wait_ms;
    while (platform.monotonicMillis() < deadline) {
        // A few callbacks first: the storm runs.
        if (!closed and seen_starts >= 4) {
            var close_buffer: [96]u8 = undefined;
            const close = try std.fmt.bufPrint(&close_buffer, "{{\"targetId\":\"{s}\"}}", .{id});
            const answer = try client.call("Target.closeTarget", close, "");
            answer.deinit();
            closed = true;
            before_answer = client.queued.items.len;
        }
        const text = (try receiveWithin(client, 1000)) orelse continue;
        defer allocator.free(text);
        const after_answer = closed and before_answer == 0;
        if (before_answer > 0) before_answer -= 1;
        const parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch continue;
        defer parsed.deinit();
        const method = cdp.stringAt(parsed.value, "method") orelse continue;
        if (std.mem.eql(u8, method, "Target.detachedFromTarget")) {
            if (std.mem.eql(u8, cdp.stringAt(parsed.value, "params.sessionId") orelse "", session)) break;
            continue;
        }
        if (!std.mem.eql(u8, method, "Runtime.consoleAPICalled")) continue;
        if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", session)) continue;
        const args = (cdp.at(parsed.value, "params.args") orelse continue).array.items;
        if (args.len < 1 or !std.mem.eql(u8, cdp.stringAt(args[0], "value") orelse "", "s")) continue;
        seen_starts += 1;
        if (after_answer) outcome.started_after += 1 else outcome.started_before += 1;
    } else return error.NoDetachInTime;
    return outcome;
}

test "Target.closeTarget of a tab whose timers keep the thread busy: at most one callback of it starts after the close is answered" {
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    _ = try host.createTab(.{});
    const server = try devtools.Server.start(allocator, .{ .port = 0, .default_host = host });
    defer server.stop();
    var path_buffer: [96]u8 = undefined;
    const path = try std.fmt.bufPrint(&path_buffer, "/devtools/browser/{s}", .{server.browser_id.slice()});
    const client = try cdp.Client.openWebSocket(allocator, server.port, path, null);
    defer client.close();
    try testing.expectEqual(@as(u16, 101), client.upgrade_status);

    const outcome = try closeOnce(allocator, client);
    if (outcome.started_after > 1) {
        std.debug.print("{d} of the closed tab's callbacks started after the closeTarget answer ({d} before it)\n", .{ outcome.started_after, outcome.started_before });
    }
    try testing.expect(outcome.started_after <= 1);
}
