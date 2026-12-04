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

/// A host tab's realm: entered only for the calls that run in it.
fn tabRealm(agent: *protocol.Agent) !runtime.Context {
    return protocol.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = false,
        .agent = agent,
        .allocator = std.heap.c_allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = "https://example.test",
        .create_global_object = WindowHost.createGlobalObject,
        .entered_for_life = false,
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
