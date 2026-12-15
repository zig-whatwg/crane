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
//!     turn, so its next check is often about 100 ms away in this Debug build
//!     (Linux; longer on macOS, where the 150-ms callback ends first and the
//!     host withdraws the termination as the script is over, by design). But
//!     not always: the periods between checks differ. Traced on Linux (GH
//!     #441), the fifth callback's checks fell after 2 calls, after 1,118,
//!     then every 44,609; on a loaded machine, whose callbacks run fewer
//!     calls each, after 2 and 3,069. A request that lands just before the
//!     check at 2 is stopped 1,116 or 3,067 calls later - 0 to 31 ms, not
//!     100. (Why the periods differ is read, not traced: V8 sizes each
//!     budget by the function's tiering state, tiering-manager.cc
//!     InterruptBudgetFor.)
//!   - Every call of a bytecode function checks on entry (the interpreter
//!     entry trampoline compares the stack pointer with the interrupt limit;
//!     optimized code has its own entry check), so a loop that calls one
//!     stops at once - while the call stays a call. Inlined, it checks only
//!     on the loop's budget, as above. Traced (GH #441; 2 of about 210 runs
//!     under load failed): the fifth callback ran in Maglev OSR code with `now()`
//!     inlined (its code-source-info lists now's function at both call
//!     sites) and no Turbofan OSR code replaced it, as one had within 4-11
//!     ms in the four callbacks before; the loop made 38,105 calls after the
//!     request and none ran the interrupt, so the callback ran to its end.
//!     So the loop calls `now` through a Proxy, a call neither optimizing
//!     tier inlines: Maglev inlines only a constant JSFunction or a closure
//!     it made (v8/src/maglev/maglev-graph-builder.cc ReduceCall), Turbofan
//!     only JSFunctions (v8/src/compiler/js-inlining-heuristic.cc
//!     CollectFunctions); a Proxy's [[Call]] goes through the CallProxy
//!     builtin into `now`, whose entry checks.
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
//! 2), whichever comes first.
//!
//! So the native-call tests pin the PROPERTY, never a time (GH #441: a lower
//! bound of 20 ms failed once, at 11 ms, when the next check was near): the
//! script the abort was asked in made at least one binding entry after the
//! ask - it ran on past the check that asked it. The agent's deferred
//! teardown queue counts them in test builds (runtime.gc.TeardownProbe:
//! every call from script into a platform object, the loop's
//! performance.now() among them, between engine.abortInterruptedScript and
//! the end of that script). A V8 change that delivered a termination asked
//! for inside an interrupt at the same check would leave none, and fail both
//! (the held test in every run; the fifth-start test in every run whose
//! request comes before the callback's last check, which is nearly all):
//! then the abort is immediate here too, and these tests and #429 are
//! updated. The JavaScript-call test pins the other side by the same count:
//! a check comes at every call of `now`, so the termination lands within a
//! turn or two of the ask - 0 or 2 binding entries in 150 traced runs under
//! load - never a budget period's (1,116 calls at the shortest traced).
//!
//! The page logs "s N" as callback N starts; the close is sent on the fifth,
//! with 150 ms of it to run - or while a callback is held before it runs, so
//! the abort is pending at its entry (the early case, made certain). That
//! the close lands by the next task boundary is ORDER, counted on the
//! Browser's thread, never timed (tests/AGENTS.md, "Tests come first"): the
//! callbacks that BEGIN after the closeTarget answer - the close was posted
//! before it answered - until the closed session's Target.detachedFromTarget.
//! At most one: the callback whose task the close was posted in, between
//! that task's boundary check and its callback's start. A close that waited
//! behind the page's queued intervals (GH #417: 0.75 s of 150-ms callbacks)
//! begins several. The page's performance.now() is the loop's native call,
//! the subject of these tests, not a measurement.

const std = @import("std");
const testing = std.testing;
const browser_mod = @import("browser");
const devtools = @import("devtools");
const engine = @import("engine");
const give_up = @import("give_up");
const cdp = @import("cdp_client.zig");

const BrowserHost = browser_mod.BrowserHost;
const Browser = browser_mod.Browser;
const LeakChecked = @import("root").poisoning.DebugAllocator(.{ .thread_safe = true });

/// How long any one wait lasts at most: a give-up (module give_up).
const wait_ms: u64 = 30_000;

/// 20 intervals, each callback busy for 150 ms in a loop whose body is only a
/// native call: the thread is always in one of them.
const native_call_loop_url = "data:text/html,<script>let n = 0; for (let k = 0; k < 20; k++) setInterval(() => { const id = ++n; console.log('s', id); const t = performance.now(); while (performance.now() - t < 150) {} console.log('e', id); }, 50);</script>";

/// The same, with the loop calling a bytecode function each turn - through
/// a Proxy, so no tier inlines the call away (above).
const js_call_loop_url = "data:text/html,<script>const now = new Proxy(function () { return performance.now(); }, {}); let n = 0; for (let k = 0; k < 20; k++) setInterval(() => { const id = ++n; console.log('s', id); const t = now(); while (now() - t < 150) {} console.log('e', id); }, 50);</script>";

/// The next message, or null when none is ready after one poll of the
/// socket of `poll_ms` - the caller's pace, never a bound.
fn receivePoll(client: *cdp.Client, poll_ms: i32) !?[]u8 {
    if (client.queued.items.len == 0 and client.pending.items.len == 0) {
        var ready: [1]std.posix.pollfd = .{.{ .fd = client.transport.socket.socket.handle, .events = std.posix.POLL.IN, .revents = 0 }};
        const n = std.posix.poll(&ready, poll_ms) catch 0;
        if (n == 0) return null;
    }
    return (try client.receive()) orelse error.ConnectionClosed;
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

/// When the close is asked for.
const When = enum {
    /// As the fifth callback starts: wherever the loop's interrupt checks
    /// happen to fall then.
    on_fifth_start,
    /// While a callback is held before it runs (`Hold`), so the abort is
    /// pending when its script begins: the interrupt runs at the callback's
    /// entry and the termination at the loop's first check after it - the
    /// early case of GH #441, made certain.
    held_before_a_callback,
};

/// Holds the Browser's thread where a callback invocation begins, once
/// armed: the agent's deferred teardown queue calls `at` as each one begins
/// (runtime.gc.TeardownProbe.on_callback, test builds only).
///
/// It also counts the callbacks that begin once the closeTarget answer came
/// (`answered`, set by the test thread): each began after the close was
/// posted.
const Hold = struct {
    armed: std.atomic.Value(bool) = .init(false),
    holding: std.atomic.Value(bool) = .init(false),
    released: std.atomic.Value(bool) = .init(false),
    answered: std.atomic.Value(bool) = .init(false),
    begun_after_answer: std.atomic.Value(u32) = .init(0),

    fn at(context: ?*anyopaque) void {
        const self: *Hold = @ptrCast(@alignCast(context.?));
        if (self.answered.load(.acquire)) _ = self.begun_after_answer.fetchAdd(1, .acq_rel);
        if (!self.armed.swap(false, .acq_rel)) return;
        self.holding.store(true, .release);
        const deadline: give_up.Deadline = .start(wait_ms);
        while (!self.released.load(.acquire) and !deadline.expired()) std.atomic.spinLoopHint();
    }

    /// On the Browser's thread (BrowserHost.call): `at` is the agent's hook.
    fn install(context: ?*anyopaque, b: *Browser) void {
        const agent = b.agent orelse return;
        const queue = engine.deferredTeardownOf(agent) orelse return;
        queue.probe.on_callback = .{ .context = context, .call = at };
    }
};

/// What a close during a callback showed.
const Closed = struct {
    /// The callbacks that began between the closeTarget answer and the
    /// closed session's detach (`Hold.begun_after_answer`).
    begun_after_answer: u32,
    /// The binding entries the agent made between the abort being asked
    /// inside the interrupt and the end of the script it was asked in
    /// (runtime.gc.TeardownProbe.entries_after_abort): null when none ended.
    entries_after_abort: ?u64,
};

/// On the Browser's thread (BrowserHost.call): the last interrupt's abort's
/// count into `context`, a ?u64.
fn readEntriesAfterAbort(context: ?*anyopaque, b: *Browser) void {
    const out: *?u64 = @ptrCast(@alignCast(context.?));
    const agent = b.agent orelse return;
    const queue = engine.deferredTeardownOf(agent) orelse return;
    out.* = queue.probe.entries_after_abort;
}

/// Open `url` in a new tab and close it during one of its callbacks, `when`.
fn closeDuringCallback(url: []const u8, when: When) !Closed {
    var hold: Hold = .{};
    var gpa: LeakChecked = .init;
    defer testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    const allocator = gpa.allocator();
    const host = try BrowserHost.start(allocator, .{});
    defer host.stop();
    _ = try host.createTab(.{});
    // Released however the test ends, so the Browser's thread never waits on
    // it past here.
    defer hold.released.store(true, .release);
    try host.call(&hold, Hold.install);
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
    // Whether the closeTarget answer came.
    var answered = false;
    const begun_after_answer: u32 = wait: {
        const deadline: give_up.Deadline = .start(wait_ms);
        while (!deadline.expired()) {
            if (!answered) {
                const close_now = switch (when) {
                    .on_fifth_start => starts >= 5,
                    .held_before_a_callback => hold.holding.load(.acquire),
                };
                if (close_now) {
                    var close_buffer: [96]u8 = undefined;
                    const close = try std.fmt.bufPrint(&close_buffer, "{{\"targetId\":\"{s}\"}}", .{id});
                    const answer = try client.call("Target.closeTarget", close, "");
                    answer.deinit();
                    answered = true;
                    hold.answered.store(true, .release);
                    // The abort is asked (closeTarget answers after asking
                    // it): the held callback may run.
                    hold.released.store(true, .release);
                }
            }
            const text = (try receivePoll(client, 10)) orelse continue;
            defer allocator.free(text);
            switch (classify(allocator, text, session)) {
                .start => {
                    starts += 1;
                    // The fourth callback runs: hold the next one before it
                    // starts.
                    if (when == .held_before_a_callback and starts == 4) hold.armed.store(true, .release);
                },
                .detached => {
                    if (!answered) return error.DetachedBeforeTheClose;
                    // The close ran: no callback of the tab begins after it.
                    break :wait hold.begun_after_answer.load(.acquire);
                },
                .other => {},
            }
        }
        std.debug.print("gave up after {d} ms (the give-up limit) waiting for the closed session's detach\n", .{wait_ms});
        return error.GaveUp;
    };
    var entries: ?u64 = null;
    try host.call(&entries, readEntriesAfterAbort);
    return .{ .begun_after_answer = begun_after_answer, .entries_after_abort = entries };
}

/// The native-call tests' checks: the script ran on past the check that
/// asked its abort, and the close came by the task boundary after it. On
/// the fifth start the request may also land after the callback's last
/// check - the next is a budget period away, past its end - so no abort is
/// asked in it and the close comes at the task boundary, #429's other
/// outcome: that run shows nothing of the asking check. The held callback's
/// abort is pending at its entry, so it is always asked there.
fn expectStoppedAtALaterCheck(closed: Closed, when: When) !void {
    if (closed.entries_after_abort) |entries| {
        if (entries == 0) std.debug.print("the script made no binding entry after its abort was asked ({d} callbacks began after the close's answer): has V8 started delivering a termination asked for inside an interrupt at the same check? then update this test and GH #429\n", .{closed.begun_after_answer});
        try testing.expect(entries >= 1);
    } else if (when == .held_before_a_callback) {
        std.debug.print("no interrupt's abort ended: {d} callbacks began after the close's answer, and none was stopped\n", .{closed.begun_after_answer});
        return error.NoAbortEnded;
    }
    // The callback has 150 ms to run: whether or not the termination came
    // first, the close runs at the boundary after it.
    try expectClosedAtTheBoundary(closed);
}

/// The close ran at the task boundary after the one it was posted in: at
/// most that task's callback began after its answer.
fn expectClosedAtTheBoundary(closed: Closed) !void {
    if (closed.begun_after_answer <= 1) return;
    if (closed.entries_after_abort) |entries|
        std.debug.print("{d} callbacks began after the close's answer (outcome: an abort was asked in the script, {d} binding entries after the ask)\n", .{ closed.begun_after_answer, entries })
    else
        std.debug.print("{d} callbacks began after the close's answer (outcome: no abort was asked in the script - the task boundary)\n", .{closed.begun_after_answer});
    return error.CloseWaitedBehindTasks;
}

test "closeTarget of a tab whose timer callback loops on a native call: its script stops at V8's second interrupt check, and the close lands by the next task boundary" {
    try expectStoppedAtALaterCheck(try closeDuringCallback(native_call_loop_url, .on_fifth_start), .on_fifth_start);
}

test "closeTarget asked while a native-call loop's callback is held before it runs: its script stops at the check after the one that asked it" {
    try expectStoppedAtALaterCheck(try closeDuringCallback(native_call_loop_url, .held_before_a_callback), .held_before_a_callback);
}

/// The most binding entries the JavaScript-call loop may make between its
/// abort's ask and its stop: a few turns (one performance.now() each; 0 or 2
/// were traced), far below the shortest budget period traced, 1,116 calls -
/// what a loop whose call was inlined away runs before its next check.
const js_call_entries_max: u64 = 16;

test "closeTarget of a tab whose timer callback loops through a JS function: its script stops at once" {
    const closed = try closeDuringCallback(js_call_loop_url, .on_fifth_start);
    const entries = closed.entries_after_abort orelse {
        std.debug.print("no interrupt's abort ended: {d} callbacks began after the close's answer, and none was stopped\n", .{closed.begun_after_answer});
        return error.NoAbortEnded;
    };
    if (entries > js_call_entries_max) std.debug.print("the script made {d} binding entries after its abort was asked ({d} callbacks began after the close's answer): it did not stop at the next call's entry check\n", .{ entries, closed.begun_after_answer });
    try testing.expect(entries <= js_call_entries_max);
    try expectClosedAtTheBoundary(closed);
}
