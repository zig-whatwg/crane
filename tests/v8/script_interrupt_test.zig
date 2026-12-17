//! engine.requestInterrupt [script_interrupt] (lane cdpworker1, GH #130): a
//! host on another thread reaches an agent's running script between two of
//! its steps, as Blink's InspectorTaskRunner reaches a busy main thread with
//! v8::Isolate::RequestInterrupt. The contract the op's doc comment states,
//! pinned here from another thread:
//! - the callback runs on the agent's thread, inside the running script, at
//!   its next interrupt check;
//! - there it may read the entry realm and abort the script, and V8 ends the
//!   abort by itself once the script has unwound - the agent's next script
//!   runs with no resumeScripts;
//! - a request made while no script runs is run as script next runs, in
//!   whichever realm that script is;
//! - a request pending when its agent is destroyed is never run.

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const no_hooks: protocol.HostHooks = .{};

fn newAgent() !*protocol.Agent {
    return protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
}

/// A host tab's realm: entered only for the calls that run in it, as every
/// Window realm is (engine.createWindowRealm).
fn tabRealm(agent: *protocol.Agent) !runtime.Context {
    return protocol.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = false,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
    });
}

fn ignoreReport(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
    _ = host;
    _ = info;
}

fn evaluates(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const result = try protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreReport });
    defer testing.allocator.free(result);
    try testing.expectEqualStrings(expected, result);
}

/// What the callback saw, written on the agent's thread.
const Interrupted = struct {
    abort: bool,
    thread: std.Thread.Id = 0,
    entry: ?runtime.Context = null,
    calls: std.atomic.Value(u32) = .init(0),

    fn callback(agent: *protocol.Agent, data: ?*anyopaque) callconv(.c) void {
        const self: *Interrupted = @ptrCast(@alignCast(data.?));
        self.thread = std.Thread.getCurrentId();
        self.entry = protocol.entryRealm();
        if (self.abort) protocol.abortRunningScript(agent);
        _ = self.calls.fetchAdd(1, .release);
    }
};

/// Asks for the interrupt from a thread of its own, after `after_ms`.
const Requester = struct {
    fn run(agent: *protocol.Agent, state: *Interrupted, after_ms: u64) void {
        std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(after_ms)), .awake) catch {};
        protocol.requestInterrupt(agent, Interrupted.callback, state);
    }
};

test "requestInterrupt from another thread reaches a script that never returns: the callback runs on the agent's thread inside it, reads its entry realm and aborts it; the agent's next script runs with no resumeScripts" {
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);
    const other = try tabRealm(agent);
    defer protocol.destroyWindowRealm(other, .global_detached);

    for (0..3) |_| {
        var state: Interrupted = .{ .abort = true };
        const requester = try std.Thread.spawn(.{}, Requester.run, .{ agent, &state, 50 });
        const ended = protocol.evaluateClassicScriptToString(tab, .{ .utf8 = "for (;;) {}" }, "", null, testing.allocator, .{ .report = ignoreReport });
        requester.join();
        if (ended) |text| {
            testing.allocator.free(text);
            return error.NotAborted;
        } else |_| {}
        try testing.expectEqual(@as(u32, 1), state.calls.load(.acquire));
        // On this, the agent's thread, inside the script: its realm entered.
        try testing.expectEqual(std.Thread.getCurrentId(), state.thread);
        try testing.expect(state.entry != null and state.entry.? == tab);
        // V8 ended the abort as the script unwound past its outermost frame.
        try evaluates(tab, "String(1 + 1)", "2");
        try evaluates(other, "String(2 + 2)", "4");
    }
}

test "a request made while no script runs is run as script next runs, in that script's realm; one that aborts nothing lets the script finish" {
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);

    var state: Interrupted = .{ .abort = false };
    protocol.requestInterrupt(agent, Interrupted.callback, &state);
    try testing.expectEqual(@as(u32, 0), state.calls.load(.acquire));
    try evaluates(tab, "let s = 0; for (let i = 0; i < 1e6; i++) s += i; String(s > 0)", "true");
    try testing.expectEqual(@as(u32, 1), state.calls.load(.acquire));
    try testing.expect(state.entry != null and state.entry.? == tab);
    // Once: the next script runs no callback.
    try evaluates(tab, "String(3)", "3");
    try testing.expectEqual(@as(u32, 1), state.calls.load(.acquire));
}

test "a request still pending when its agent is destroyed is never run" {
    test_process.start();
    var state: Interrupted = .{ .abort = true };
    const agent = try newAgent();
    protocol.requestInterrupt(agent, Interrupted.callback, &state);
    protocol.destroyAgent(agent);
    try testing.expectEqual(@as(u32, 0), state.calls.load(.acquire));
}

/// What a host's interrupt does (BrowserHost.interrupted): asks whether the
/// script is a microtask, then aborts it with `abortInterruptedScript`.
const AimedAbort = struct {
    abort: bool = true,
    calls: std.atomic.Value(u32) = .init(0),
    in_microtask: std.atomic.Value(bool) = .init(false),

    fn callback(agent: *protocol.Agent, data: ?*anyopaque) callconv(.c) void {
        const self: *AimedAbort = @ptrCast(@alignCast(data.?));
        self.in_microtask.store(protocol.interruptedInMicrotask(agent), .release);
        if (self.abort) protocol.abortInterruptedScript(agent);
        _ = self.calls.fetchAdd(1, .release);
    }

    /// From a thread of its own, after `after_ms`.
    fn requestAfter(agent: *protocol.Agent, state: *AimedAbort, after_ms: u64) void {
        std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(after_ms)), .awake) catch {};
        protocol.requestInterrupt(agent, AimedAbort.callback, state);
    }
};

test "an abort made in an interrupt ends with the call it interrupted: a script that returns before the abort reaches it ends normally, and the agent's next script - another realm's - runs to completion" {
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);
    const other = try tabRealm(agent);
    defer protocol.destroyWindowRealm(other, .global_detached);

    // Compiled once: each run below starts at the script's entry check.
    try evaluates(tab, "'a'", "a");
    for (0..3) |_| {
        var state: AimedAbort = .{};
        protocol.requestInterrupt(agent, AimedAbort.callback, &state);
        // The interrupt runs at the script's entry check and aborts; the
        // abort is due at V8's next check, and the script has none left.
        try evaluates(tab, "'a'", "a");
        try testing.expectEqual(@as(u32, 1), state.calls.load(.acquire));
        try testing.expect(!state.in_microtask.load(.acquire));
        // It ended with the call it interrupted: the next scripts run.
        try evaluates(other, "(function () { return 'b'; })()", "b");
        try evaluates(tab, "(function () { return 'c'; })()", "c");
    }
}

test "interruptedInMicrotask tells an interrupt inside a microtask checkpoint from one inside a script; asking aborts nothing, and every job of the checkpoint runs" {
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);

    // Two jobs for the script's clean up to run: the first takes 300 ms.
    var in_job: AimedAbort = .{ .abort = false };
    const requester = try std.Thread.spawn(.{}, AimedAbort.requestAfter, .{ agent, &in_job, 60 });
    try evaluates(tab, "Promise.resolve().then(() => { const e = Date.now() + 300; while (Date.now() < e); }); Promise.resolve().then(() => { globalThis.second = 1; }); 'queued'", "queued");
    requester.join();
    try testing.expectEqual(@as(u32, 1), in_job.calls.load(.acquire));
    try testing.expect(in_job.in_microtask.load(.acquire));
    try evaluates(tab, "String(globalThis.second)", "1");

    // Inside a script: not a microtask.
    var in_script: AimedAbort = .{ .abort = false };
    const second = try std.Thread.spawn(.{}, AimedAbort.requestAfter, .{ agent, &in_script, 60 });
    try evaluates(tab, "(() => { const e = Date.now() + 300; while (Date.now() < e); return 'ran'; })()", "ran");
    second.join();
    try testing.expectEqual(@as(u32, 1), in_script.calls.load(.acquire));
    try testing.expect(!in_script.in_microtask.load(.acquire));
}

/// The host microtasks that ran, in the order they ran.
const RunLog = struct {
    ids: [4]u8 = undefined,
    len: usize = 0,

    const Entry = struct { log: *RunLog, id: u8 };

    fn run(data: ?*anyopaque) void {
        const entry: *Entry = @ptrCast(@alignCast(data.?));
        entry.log.ids[entry.log.len] = entry.id;
        entry.log.len += 1;
    }
};

test "an abort made in an interrupt inside a microtask checkpoint stops a job that never ends; the host's own microtasks the checkpoint discarded run at the next one, in order, and none leaks" {
    test_process.start();
    var debug_allocator: @import("root").poisoning.DebugAllocator(.{}) = .init;
    defer testing.expect(debug_allocator.deinit() == .ok) catch @panic("leak");
    const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = debug_allocator.allocator() });
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);

    var log: RunLog = .{};
    var first: RunLog.Entry = .{ .log = &log, .id = 1 };
    var second: RunLog.Entry = .{ .log = &log, .id = 2 };
    var state: AimedAbort = .{};
    {
        // Inside a prepared script, the evaluate's clean up runs no
        // checkpoint: the job and the host's microtasks wait in the queue,
        // the job first, for the outer clean up's.
        const scope = try protocol.prepareToRunScript(tab);
        try evaluates(tab, "Promise.resolve().then(() => { for (;;) {} }); 'queued'", "queued");
        try protocol.queueMicrotask(agent, RunLog.run, &first);
        try protocol.queueMicrotask(agent, RunLog.run, &second);
        const requester = try std.Thread.spawn(.{}, AimedAbort.requestAfter, .{ agent, &state, 60 });
        protocol.cleanUpAfterRunningScript(scope);
        requester.join();
    }
    try testing.expectEqual(@as(u32, 1), state.calls.load(.acquire));
    try testing.expect(state.in_microtask.load(.acquire));
    // Discarded with the rest of the queue, queued again: not run yet.
    try testing.expectEqual(@as(usize, 0), log.len);
    try protocol.performMicrotaskCheckpoint(agent);
    try testing.expectEqualSlices(u8, &.{ 1, 2 }, log.ids[0..log.len]);
    // The abort ended with the checkpoint: the agent runs script.
    try evaluates(tab, "String(1 + 1)", "2");
}
