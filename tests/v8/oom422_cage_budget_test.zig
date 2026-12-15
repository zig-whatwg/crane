//! The cage budget (GH #422, lane oom422): every agent's V8 heap ceiling is
//! a grant from one budget for the process's one pointer-compression cage,
//! so agents together can never exhaust it - the 4 GiB every isolate of the
//! process shares, which four Browsers each under its own ceiling exhausted,
//! ending the process ("Fatal JavaScript out of memory: CALL_AND_RETRY_LAST";
//! the lane's evidence, both OSes). An agent the budget cannot start is
//! refused; one that cannot grow is the asker, killed as at its own limit
//! (GH #418), and every other agent runs on.
//!
//! The tests run the budget at a small capacity through the test build's
//! hook ([ruling oom422-2]) and restore it: the production budget is 3,824
//! MiB, and filling it would commit 4 GiB.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");
const v8 = @import("v8");

/// The test build's hook (cage_budget.zig): the budget's capacity (0: the
/// production one), what is granted, how many idle agents the production
/// budget holds, the asks and nudges so far, and the agents checked in the
/// middle of their end (memory_limit.uninstall) with how many of them a
/// nudge would have reached.
extern fn crane_test_set_cage_budget_capacity(bytes: usize) usize;
extern fn crane_test_cage_budget_granted() usize;
extern fn crane_test_cage_budget_idle_admission() usize;
extern fn crane_test_cage_budget_asks() usize;
extern fn crane_test_cage_budget_nudges() usize;
extern fn crane_test_cage_budget_ending_checks() usize;
extern fn crane_test_cage_budget_ending_nudgeable() usize;

const mb = 1024 * 1024;
/// An agent's young generation at one growth step past V8's 1 MiB first
/// semispace: two semispaces and a new large-object space of 2 MiB.
const young_grant = 6 * mb;

/// The rule's start, restated (cage_budget.zig shareOfFree): half of what
/// is free while less than an eighth of the budget is granted, an eighth
/// after; the floor is applied by the caller.
fn expectedStart(granted: usize, capacity: usize) usize {
    const divisor: usize = if (granted < capacity / 8) 2 else 8;
    return @min(1400 * mb, (capacity - granted) / divisor);
}

fn createGlobal(realm: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
    return interfaces.Window.init(realm.allocator, realm) catch null;
}

fn report(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// What an agent's host heard.
const Heard = struct {
    limit_calls: std.atomic.Value(u32) = .init(0),

    fn exceeded(host: ?*anyopaque, _: *engine.Agent) void {
        const self: *Heard = @ptrCast(@alignCast(host.?));
        _ = self.limit_calls.fetchAdd(1, .monotonic);
    }
};

const hooks: engine.HostHooks = .{ .scriptExceededMemoryLimit = Heard.exceeded };

/// A script that keeps `megabytes` of flat one-byte strings, 1 MiB each
/// (repeat makes a rope; charCodeAt flattens it), and gives "filled".
fn fillScript(buffer: []u8, megabytes: usize) ![]const u8 {
    return std.fmt.bufPrint(buffer, "globalThis.keep = []; for (let i = 0; i < {d}; i++) {{ const s = String(10000000 + i).repeat(1 << 17); s.charCodeAt(3); keep.push(s); }} 'filled'", .{megabytes});
}

/// An agent with a Window realm on a thread of its own.
const Agent = struct {
    heard: Heard = .{},
    scope: runtime.BrowserScope,
    agent: *engine.Agent,
    realm: runtime.Context,

    fn init(self: *Agent) !void {
        self.* = .{ .scope = runtime.BrowserScope.init(std.testing.allocator), .agent = undefined, .realm = undefined };
        errdefer self.scope.deinit();
        self.agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .host = &self.heard, .allocator = std.testing.allocator });
        errdefer engine.destroyAgent(self.agent);
        self.realm = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = self.agent, .allocator = std.testing.allocator, .from_snapshot = false, .timer = null, .origin = "https://oom422.test", .browser_scope = &self.scope, .create_global_object = createGlobal });
    }

    fn deinit(self: *Agent) void {
        engine.destroyWindowRealm(self.realm, .global_detached);
        engine.destroyAgent(self.agent);
        self.scope.deinit();
    }

    /// `source`'s value as a string, or the error that ended it.
    fn run(self: *Agent, source: []const u8) ![]u8 {
        return engine.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, "oom422.js", null, std.testing.allocator, .{ .report = report });
    }
};

test "the production budget holds 202 idle agents, past the 200 the ruling asks for" {
    // The first at V8's own ceiling (1400 MiB old, 6 MiB young), half of
    // 3,824 MiB being more; every other idle agent at the floor its nudged
    // collection lowers it to (6 MiB old, 6 MiB young).
    try std.testing.expectEqual(@as(usize, 202), crane_test_cage_budget_idle_admission());
}

test "an agent the budget cannot start is refused with OutOfMemory after the admission's wait, and every grant comes back at its agent's end" {
    const Run = struct {
        fn thread(result: *anyerror!void) void {
            result.* = check();
        }

        fn check() !void {
            test_process.start();
            const before = crane_test_cage_budget_granted();
            // 40 MiB past what is granted. Each agent starts at its share of
            // what is free (`expectedStart`), with its 6 MiB of young
            // generation, until one finds less than the 6 MiB floor and its
            // young generation. These agents run no event loop, so the
            // nudge's collections never come: the admission waits its 2 s
            // and refuses.
            const capacity = before + 40 * mb;
            const previous = crane_test_set_cage_budget_capacity(capacity);
            defer _ = crane_test_set_cage_budget_capacity(previous);
            var agents: [8]*engine.Agent = undefined;
            var made: usize = 0;
            {
                defer while (made > 0) {
                    made -= 1;
                    engine.destroyAgent(agents[made]);
                };
                const refused = while (made < agents.len) : (made += 1) {
                    agents[made] = engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .allocator = std.testing.allocator }) catch |err| break err;
                } else return error.NoAgentWasRefused;
                try std.testing.expect(refused == error.OutOfMemory);
                // The starts the rule gives; the refused one took nothing.
                var granted = before;
                var expected_made: usize = 0;
                while (granted + @max(6 * mb, expectedStart(granted, capacity)) + young_grant <= capacity) : (expected_made += 1) {
                    granted += @max(6 * mb, expectedStart(granted, capacity)) + young_grant;
                }
                try std.testing.expect(expected_made >= 1);
                try std.testing.expectEqual(expected_made, made);
                try std.testing.expectEqual(granted, crane_test_cage_budget_granted());
            }
            try std.testing.expectEqual(before, crane_test_cage_budget_granted());
        }
    };
    if (engine.capabilities.memory_limit == .unsupported) return error.SkipZigTest;
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * mb }, Run.thread, .{&result});
    thread.join();
    try result;
}

test "an agent past its start is granted what the budget holds; one the budget cannot hold is killed - never the process - and the other runs on" {
    const Shared = struct {
        before: usize = 0,
        a_made: std.atomic.Value(bool) = .init(false),
        b_made: std.atomic.Value(bool) = .init(false),
        a_filled: std.atomic.Value(bool) = .init(false),
        b_done: std.atomic.Value(bool) = .init(false),
        a_result: anyerror!void = {},
        b_result: anyerror!void = {},
        b_heard: u32 = 0,

        fn waitFor(flag: *const std.atomic.Value(bool)) void {
            while (!flag.load(.acquire)) std.Thread.yield() catch {};
        }
    };
    const Run = struct {
        /// A starts at an eighth of the 200 MiB (25 MiB), keeps 60 MiB -
        /// granted on the way - and runs script again after B has been
        /// killed.
        fn a(shared: *Shared) void {
            shared.a_result = aSteps(shared);
            shared.a_made.store(true, .release);
            shared.a_filled.store(true, .release);
        }

        fn aSteps(shared: *Shared) !void {
            test_process.start();
            var agent: Agent = undefined;
            try agent.init();
            defer agent.deinit();
            shared.a_made.store(true, .release);
            Shared.waitFor(&shared.b_made);
            var buffer: [256]u8 = undefined;
            const filled = try agent.run(try fillScript(&buffer, 60));
            defer std.testing.allocator.free(filled);
            try std.testing.expectEqualStrings("filled", filled);
            shared.a_filled.store(true, .release);
            Shared.waitFor(&shared.b_done);
            const kept = try agent.run("keep.length + ':' + keep[59].length");
            defer std.testing.allocator.free(kept);
            try std.testing.expectEqualStrings("60:1048576", kept);
            try std.testing.expectEqual(@as(u32, 0), agent.heard.limit_calls.load(.monotonic));
        }

        /// B starts at an eighth of what A left and would keep 200 MiB: its
        /// asks take the rest of the budget and the overdraft, and the next
        /// gets nothing, so B is the asker the budget cannot hold.
        fn b(shared: *Shared) void {
            shared.b_result = bSteps(shared);
            shared.b_made.store(true, .release);
        }

        fn bSteps(shared: *Shared) !void {
            test_process.start();
            Shared.waitFor(&shared.a_made);
            var agent: Agent = undefined;
            try agent.init();
            defer agent.deinit();
            shared.b_made.store(true, .release);
            Shared.waitFor(&shared.a_filled);
            var buffer: [256]u8 = undefined;
            if (agent.run(try fillScript(&buffer, 200))) |value| {
                std.testing.allocator.free(value);
                return error.TheBudgetHeldMoreThanItHas;
            } else |_| {}
            shared.b_heard = agent.heard.limit_calls.load(.monotonic);
            // Killed for good: its next script is refused too.
            if (agent.run("1 + 1")) |value| {
                std.testing.allocator.free(value);
                return error.ScriptRanAfterTheKill;
            } else |_| {}
        }
    };
    if (engine.capabilities.memory_limit == .unsupported) return error.SkipZigTest;
    test_process.start();
    var shared: Shared = .{ .before = crane_test_cage_budget_granted() };
    const asks_before = crane_test_cage_budget_asks();
    const previous = crane_test_set_cage_budget_capacity(shared.before + 200 * mb);
    defer _ = crane_test_set_cage_budget_capacity(previous);
    const a_thread = try std.Thread.spawn(.{ .stack_size = 16 * mb }, Run.a, .{&shared});
    const b_thread = try std.Thread.spawn(.{ .stack_size = 16 * mb }, Run.b, .{&shared});
    b_thread.join();
    shared.b_done.store(true, .release);
    a_thread.join();
    try shared.a_result;
    try shared.b_result;
    // B's host heard it once; A's never. B asked at least twice: granted
    // the rest, then refused.
    try std.testing.expectEqual(@as(u32, 1), shared.b_heard);
    try std.testing.expect(crane_test_cage_budget_asks() >= asks_before + 2);
    // Both ended: every grant came back.
    try std.testing.expectEqual(shared.before, crane_test_cage_budget_granted());
}

test "a nudge skips an agent whose end has begun" {
    const Run = struct {
        fn thread(result: *anyerror!void) void {
            result.* = check();
        }

        fn check() !void {
            test_process.start();
            const checks = crane_test_cage_budget_ending_checks();
            const nudgeable = crane_test_cage_budget_ending_nudgeable();
            const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .allocator = std.testing.allocator });
            const isolate: *v8.ffi.Isolate = @ptrCast(@alignCast(agent));
            // Live: a nudge reaches it.
            try std.testing.expect(v8.protocol_agents.nudgeable(isolate));
            // Its end checks, in the middle (its end begun, its isolate not
            // yet disposed - memory_limit.uninstall), whether a nudge would
            // still reach it: it would not.
            engine.destroyAgent(agent);
            try std.testing.expectEqual(checks + 1, crane_test_cage_budget_ending_checks());
            try std.testing.expectEqual(nudgeable, crane_test_cage_budget_ending_nudgeable());
        }
    };
    if (engine.capabilities.memory_limit == .unsupported) return error.SkipZigTest;
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * mb }, Run.thread, .{&result});
    thread.join();
    try result;
}
