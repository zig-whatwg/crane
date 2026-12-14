//! How soon Target.closeTarget's abort (GH #130) stops a timer callback's
//! busy loop: at V8's second interrupt check after the request, as Chrome's
//! Runtime.terminateExecution (GH #429, lane cdp417 batch 3,
//! [ruling cdp417-8]).
//!
//! The abort is two steps, each taken at an interrupt check of the running
//! script. The request interrupts it (engine.requestInterrupt); inside that
//! interrupt the host decides whose script it is and calls V8's
//! TerminateExecution (BrowserHost.ScriptAbort.interrupted). V8 delivers that
//! termination only at the NEXT check: StackGuard::HandleInterrupts takes the
//! pending flags once, tests TERMINATE_EXECUTION first and API_INTERRUPT last,
//! so a termination asked for while the API interrupt callbacks run waits for
//! the following round (v8/src/execution/stack-guard.cc). Where the next check
//! is depends on the code:
//!
//!   - A loop in unoptimized code checks only when its interrupt budget runs
//!     out (v8/src/interpreter/interpreter-generator.cc, JumpLoop: "The
//!     backward jump can trigger a budget interrupt, which can handle stack
//!     interrupts"). A loop whose body is only a native call -
//!     `while (performance.now() - t < 150) {}` - spends little bytecode per
//!     turn, so in this Debug build its next check is about 100 ms away
//!     (Linux; longer on macOS, where the 150-ms callback ends first and the
//!     host withdraws the termination as the script is over, by design).
//!   - Every call of a bytecode function checks on entry (the interpreter
//!     entry trampoline compares the stack pointer with the interrupt limit),
//!     so a loop that calls one stops at once.
//!
//! Chrome's Runtime.terminateExecution is the same two steps: the DevTools
//! session sends it through the inspector task runner's interrupt
//! (third_party/blink/renderer/core/inspector/devtools_session.cc,
//! ShouldInterruptForMethod; inspector_task_runner.cc AppendTask:
//! isolate_->RequestInterrupt), and inside it V8Debugger::terminateExecution
//! calls Isolate::TerminateExecution (v8/src/inspector/v8-debugger.cc).
//! Chromium and V8 are BSD-3; the design is cited, nothing is copied. Crane
//! cannot end the tab's process as Chrome's closeTarget does: every tab of a
//! Browser shares its isolate and thread. So GH #429 is scoped to this: the
//! running script is stopped within two V8 interrupt checks, and the close
//! itself still lands at the Browser loop's next task boundary (GH #417 batch
//! 2), whichever comes first. A V8 change that delivered a termination asked
//! for inside an interrupt at the same check would make the first test fail:
//! then the abort is immediate here too, and this test and #429 are updated.
//!
//! The page logs "s N" as callback N starts; the close is sent on the fifth,
//! with 150 ms of it to run. The time measured is from the closeTarget answer
//! to the closed session's Target.detachedFromTarget, which the close sends
//! once it has run.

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

/// 20 intervals, each callback busy for 150 ms in a loop whose body is only a
/// native call: the thread is always in one of them.
const native_call_loop_url = "data:text/html,<script>let n = 0; for (let k = 0; k < 20; k++) setInterval(() => { const id = ++n; console.log('s', id); const t = performance.now(); while (performance.now() - t < 150) {} console.log('e', id); }, 50);</script>";

/// The same, with the loop calling a bytecode function each turn.
const js_call_loop_url = "data:text/html,<script>function now() { return performance.now(); } let n = 0; for (let k = 0; k < 20; k++) setInterval(() => { const id = ++n; console.log('s', id); const t = now(); while (now() - t < 150) {} console.log('e', id); }, 50);</script>";

fn receiveWithin(client: *cdp.Client, ms: i64) !?[]u8 {
    const deadline = platform.monotonicMillis() + ms;
    while (true) {
        if (client.queued.items.len == 0 and client.pending.items.len == 0) {
            const left = deadline - platform.monotonicMillis();
            if (left <= 0) return null;
            var ready: [1]std.posix.pollfd = .{.{ .fd = client.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
            const n = std.posix.poll(&ready, @intCast(@min(left, 50))) catch 0;
            if (n == 0) continue;
        }
        return (try client.receive()) orelse error.ConnectionClosed;
    }
}

const Seen = enum { start, detached, other };

fn classify(allocator: std.mem.Allocator, text: []const u8, session: []const u8) Seen {
    const parsed = std.json.parseFromSlice(std.json.Value, allocator, text, .{}) catch return .other;
    defer parsed.deinit();
    const method = cdp.stringAt(parsed.value, "method") orelse return .other;
    if (std.mem.eql(u8, method, "Target.detachedFromTarget")) {
        return if (std.mem.eql(u8, cdp.stringAt(parsed.value, "params.sessionId") orelse "", session)) .detached else .other;
    }
    if (!std.mem.eql(u8, method, "Runtime.consoleAPICalled")) return .other;
    if (!std.mem.eql(u8, cdp.stringAt(parsed.value, "sessionId") orelse "", session)) return .other;
    const args = (cdp.at(parsed.value, "params.args") orelse return .other).array.items;
    if (args.len < 1) return .other;
    return if (std.mem.eql(u8, cdp.stringAt(args[0], "value") orelse "", "s")) .start else .other;
}

/// Open `url` in a new tab, close it as its fifth callback starts, and return
/// the milliseconds from the closeTarget answer to its session's detach.
fn closeDuringCallback(url: []const u8) !i64 {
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

    var params_buffer: [1024]u8 = undefined;
    const create = try std.fmt.bufPrint(&params_buffer, "{{\"url\":\"{s}\"}}", .{url});
    const created = try client.call("Target.createTarget", create, "");
    defer created.deinit();
    var id_buffer: [32]u8 = undefined;
    @memcpy(&id_buffer, cdp.stringAt(created.value, "result.targetId").?);
    const id: []const u8 = &id_buffer;
    var attach_buffer: [128]u8 = undefined;
    const attach = try std.fmt.bufPrint(&attach_buffer, "{{\"targetId\":\"{s}\",\"flatten\":true}}", .{id});
    const attached = try client.call("Target.attachToTarget", attach, "");
    defer attached.deinit();
    var session_buffer: [32]u8 = undefined;
    @memcpy(&session_buffer, cdp.stringAt(attached.value, "result.sessionId").?);
    const session: []const u8 = &session_buffer;
    const enabled = try client.call("Runtime.enable", "{}", session);
    enabled.deinit();

    var starts: u32 = 0;
    // When the closeTarget answer came (null: not sent yet).
    var answered_at: ?i64 = null;
    const deadline = platform.monotonicMillis() + wait_ms;
    while (platform.monotonicMillis() < deadline) {
        if (answered_at == null and starts >= 5) {
            var close_buffer: [96]u8 = undefined;
            const close = try std.fmt.bufPrint(&close_buffer, "{{\"targetId\":\"{s}\"}}", .{id});
            const answer = try client.call("Target.closeTarget", close, "");
            answer.deinit();
            answered_at = platform.monotonicMillis();
        }
        const text = (try receiveWithin(client, 1000)) orelse continue;
        defer allocator.free(text);
        switch (classify(allocator, text, session)) {
            .start => starts += 1,
            .detached => {
                const at = answered_at orelse return error.DetachedBeforeTheClose;
                return platform.monotonicMillis() - at;
            },
            .other => {},
        }
    }
    return error.NoDetachInTime;
}

test "closeTarget of a tab whose timer callback loops on a native call: its script stops at V8's second interrupt check, and the close lands by the next task boundary" {
    const ms = try closeDuringCallback(native_call_loop_url);
    if (ms < 20) std.debug.print("the close came {d} ms after its answer: the abort reached the native-call loop at once (has V8 started delivering a termination asked for inside an interrupt at the same check? then update this test and GH #429)\n", .{ms});
    try testing.expect(ms >= 20);
    // The callback has 150 ms to run: whether or not the termination came
    // first, the close runs at the boundary after it.
    try testing.expect(ms <= 1000);
}

test "closeTarget of a tab whose timer callback loops through a JS function: its script stops at once" {
    const ms = try closeDuringCallback(js_call_loop_url);
    if (ms > 50) std.debug.print("the close came {d} ms after its answer: the abort did not stop the callback at a function entry\n", .{ms});
    try testing.expect(ms <= 50);
}
