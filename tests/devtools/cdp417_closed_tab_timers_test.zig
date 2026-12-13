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
//! The page logs "s N" when callback N starts and "e N" when it ends. The
//! close stops the callback running when it comes (#130), so that one has an
//! "s" and no "e". Nothing of the tab may start after it.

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
const storm_url = "data:text/html,<title>storm</title><script>let n = 0; for (let k = 0; k < 20; k++) setInterval(() => { const id = ++n; console.log('s', id); const t = performance.now(); while (performance.now() - t < 150) {} console.log('e', id); }, 50);</script>";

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
    /// The callback the close stopped (an "s" with no "e"), if one was running.
    stopped: ?i64 = null,
    /// Callbacks that started after the stopped one.
    started_after: u32 = 0,
    /// Callbacks seen in all.
    started: u32 = 0,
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

    // Starts and ends, by callback number, in arrival order.
    var starts: std.ArrayList(i64) = .empty;
    defer starts.deinit(allocator);
    var ended: std.AutoHashMapUnmanaged(i64, void) = .empty;
    defer ended.deinit(allocator);
    var closed = false;
    const deadline = platform.monotonicMillis() + wait_ms;
    while (platform.monotonicMillis() < deadline) {
        // A few callbacks first: the storm runs.
        if (!closed and ended.count() >= 4) {
            var close_buffer: [96]u8 = undefined;
            const close = try std.fmt.bufPrint(&close_buffer, "{{\"targetId\":\"{s}\"}}", .{id});
            const answer = try client.call("Target.closeTarget", close, "");
            answer.deinit();
            closed = true;
        }
        const text = (try receiveWithin(client, 1000)) orelse continue;
        defer allocator.free(text);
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
        if (args.len < 2) continue;
        const kind = cdp.stringAt(args[0], "value") orelse continue;
        const number: i64 = switch (cdp.at(args[1], "value") orelse continue) {
            .integer => |v| v,
            .float => |v| @intFromFloat(v),
            else => continue,
        };
        if (std.mem.eql(u8, kind, "s")) try starts.append(allocator, number) else try ended.put(allocator, number, {});
    } else return error.NoDetachInTime;

    var outcome: Outcome = .{ .started = @intCast(starts.items.len) };
    for (starts.items) |number| {
        if (outcome.stopped != null) {
            outcome.started_after += 1;
        } else if (!ended.contains(number)) outcome.stopped = number;
    }
    return outcome;
}

test "Target.closeTarget of a tab whose timers keep the thread busy: no callback of it starts after the one the close stopped" {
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

    // The close lands inside a callback nearly always (the thread is always
    // in one); a close that lands between two is tried again.
    var tries: usize = 0;
    while (tries < 4) : (tries += 1) {
        const outcome = try closeOnce(allocator, client);
        if (outcome.stopped == null) continue;
        if (outcome.started_after != 0) {
            std.debug.print("callback {d} was stopped by the close; {d} more of the closed tab's callbacks started after it ({d} in all)\n", .{ outcome.stopped.?, outcome.started_after, outcome.started });
        }
        try testing.expectEqual(@as(u32, 0), outcome.started_after);
        return;
    }
    return error.NoCloseInsideACallback;
}
