//! engine.killAgent [agent_kill] (lane idle2, GH #161): a host ends an agent
//! for good from another thread, as a browser terminates a renderer process
//! at shutdown (Chrome's ChildProcessLauncher at its client's end:
//! ForceNormalProcessTerminationSync, process.Terminate - never waiting for
//! the page's script). The op's contract, pinned from another thread:
//! - a script that never returns ends;
//! - a microtask checkpoint whose microtasks queue themselves for ever ends;
//! - no script of the agent runs after it, and resumeScripts does not undo it;
//! - the agent is then destroyed as any other.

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

/// `source`'s completion value as a string, or an error: the script was
/// aborted, or refused.
fn run(realm: runtime.Context, source: []const u8) ![]u8 {
    return protocol.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "", null, testing.allocator, .{ .report = ignoreReport });
}

/// Kills the agent from a thread of its own once `after_ms` has passed - a
/// lower bound only: the script it ends runs until it is killed, however
/// long that takes.
const Killer = struct {
    fn run(agent: *protocol.Agent, after_ms: u64) void {
        std.Io.sleep(std.testing.io, .fromMilliseconds(@intCast(after_ms)), .awake) catch {};
        protocol.killAgent(agent);
    }
};

test "killAgent from another thread ends a script that never returns, and no script of the agent runs again - resumeScripts included" {
    if (comptime protocol.capabilities.agent_kill == .unsupported) return error.SkipZigTest;
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);
    try expectRuns(tab, "String(1 + 1)", "2");

    const killer = try std.Thread.spawn(.{}, Killer.run, .{ agent, 50 });
    const ended = run(tab, "for (;;) {}");
    killer.join();
    if (ended) |text| {
        testing.allocator.free(text);
        return error.NotKilled;
    } else |_| {}

    // Killed for good: a fresh script is refused, and asking the agent to
    // resume - which ends an abort - does not end a kill.
    try expectRefused(tab, "String(2 + 2)");
    if (comptime protocol.capabilities.script_abort != .unsupported) protocol.resumeScripts(agent);
    try expectRefused(tab, "String(3 + 3)");
}

test "killAgent ends a microtask checkpoint whose microtasks queue themselves for ever" {
    if (comptime protocol.capabilities.agent_kill == .unsupported) return error.SkipZigTest;
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);

    // The chain runs in a checkpoint that never ends by itself: every
    // microtask queues the next. The script's own clean up performs it (HTML
    // "clean up after running script": the stack is empty), so the kill must
    // come while the evaluation runs.
    try expectRuns(tab, "globalThis.turns = 0; 'ready'", "ready");
    const killer = try std.Thread.spawn(.{}, Killer.run, .{ agent, 50 });
    if (run(tab, "(async () => { for (;;) { turns++; await null; } })(); 'queued'")) |text| {
        testing.allocator.free(text);
    } else |_| {}
    killer.join();
    // It ended, and nothing of the agent runs after it: not the chain's next
    // microtask at the next checkpoint, nor a script.
    protocol.performMicrotaskCheckpoint(agent) catch {};
    try expectRefused(tab, "String(turns)");
}

test "killAgent on an agent that runs nothing: its next script is refused, and the agent is destroyed as any other" {
    if (comptime protocol.capabilities.agent_kill == .unsupported) return error.SkipZigTest;
    test_process.start();
    const agent = try newAgent();
    defer protocol.destroyAgent(agent);
    const tab = try tabRealm(agent);
    defer protocol.destroyWindowRealm(tab, .global_detached);
    try expectRuns(tab, "'ok'", "ok");
    // From this thread, between scripts; twice is the same as once.
    protocol.killAgent(agent);
    protocol.killAgent(agent);
    try expectRefused(tab, "'again'");
}

fn expectRuns(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const text = try run(realm, source);
    defer testing.allocator.free(text);
    try testing.expectEqualStrings(expected, text);
}

fn expectRefused(realm: runtime.Context, source: []const u8) !void {
    if (run(realm, source)) |text| {
        defer testing.allocator.free(text);
        std.debug.print("a killed agent ran `{s}`: {s}\n", .{ source, text });
        return error.KilledAgentRanScript;
    } else |_| {}
}
