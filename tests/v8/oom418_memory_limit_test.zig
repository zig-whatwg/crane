//! An agent whose script reaches its memory limit is killed, never the
//! process (GH #418, lane oom418).
//!
//! A page running `function step(){ return Promise.resolve().then(step) }
//! step()` grew its isolate to about 1.4 GB in 10 s and the whole process
//! aborted ("Fatal JavaScript out of memory: Ineffective mark-compacts near
//! heap limit", inside MicrotaskQueue::PerformCheckpoint). HTML 8.1.4.5
//! "Killing scripts" lets a user agent impose memory limits and abort a
//! script that exceeds one without an exception; V8 offers the moment
//! (Isolate::AddNearHeapLimitCallback) and Node ends a Worker whose isolate
//! reaches its resourceLimits there (v24.12.0 src/node_worker.cc
//! Worker::NearHeapLimit: TerminateExecution, and the limit raised so the
//! collection in progress can finish).
//!
//! Each test makes an agent with a small limit (engine.AgentOptions.
//! memory_limit) and a Window realm on std.testing.allocator, on a thread of
//! its own, and a bystander agent on another thread that keeps running
//! script the whole time. What a test checks:
//! - the process lives (at main it aborted: the red);
//! - the host hears it once (HostHooks.scriptExceededMemoryLimit);
//! - the agent runs no script again - not a classic script, not a callback;
//! - the bystander's every script ran, during and after;
//! - the agent's end frees everything (std.testing.allocator: a leak fails).

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");

const mb = 1024 * 1024;
/// The limit of the agent under test: a few times what a fresh Window realm
/// takes, so the runaway script reaches it in well under a second.
const memory_limit = 32 * mb;

fn createGlobal(realm: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
    return interfaces.Window.init(realm.allocator, realm) catch null;
}

fn report(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

fn evaluate(realm: runtime.Context, source: []const u8) engine.Error!engine.Owned {
    return engine.evaluateClassicScript(realm, .{ .utf8 = source }, "oom418.js", null, .{ .report = report });
}

/// What the agent's host heard.
const Heard = struct {
    limit_calls: std.atomic.Value(u32) = .init(0),

    fn exceeded(host: ?*anyopaque, _: *engine.Agent) void {
        const self: *Heard = @ptrCast(@alignCast(host.?));
        _ = self.limit_calls.fetchAdd(1, .monotonic);
    }
};

const limited_hooks: engine.HostHooks = .{ .scriptExceededMemoryLimit = Heard.exceeded };
const no_hooks: engine.HostHooks = .{};

/// An agent of another thread that runs a small script over and over while
/// the agent under test runs away, and after: every run must give its value.
const Bystander = struct {
    stop: std.atomic.Value(bool) = .init(false),
    started: std.atomic.Value(bool) = .init(false),
    /// Its thread has returned (`failure` is set by then).
    done: std.atomic.Value(bool) = .init(false),
    runs: std.atomic.Value(u32) = .init(0),
    /// Read only after the thread is joined.
    failure: ?anyerror = null,

    fn run(self: *Bystander) void {
        self.steps() catch |err| {
            self.failure = err;
        };
        self.started.store(true, .release);
        self.done.store(true, .release);
    }

    fn steps(self: *Bystander) !void {
        test_process.start();
        var scope = runtime.BrowserScope.init(std.heap.c_allocator);
        defer scope.deinit();
        const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .allocator = std.heap.c_allocator });
        defer engine.destroyAgent(agent);
        const realm = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = agent, .allocator = std.heap.c_allocator, .from_snapshot = false, .timer = null, .origin = "https://bystander.test", .browser_scope = &scope, .create_global_object = createGlobal });
        defer engine.destroyWindowRealm(realm, .global_detached);
        while (true) {
            const got = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = "Promise.resolve().then(() => 0); [1, 2, 3].map((x) => x * 2).join()" }, "bystander.js", null, std.testing.allocator, .{ .report = report });
            defer std.testing.allocator.free(got);
            if (!std.mem.eql(u8, got, "2,4,6")) return error.BystanderScriptGaveAnotherValue;
            _ = self.runs.fetchAdd(1, .acq_rel);
            self.started.store(true, .release);
            if (self.stop.load(.acquire)) break;
        }
    }
};

/// `body` in an agent with `memory_limit` and a Window realm on
/// std.testing.allocator, on a thread of its own, while a bystander agent
/// runs script on another; the bystander runs after `body` too, and stops
/// only once the agent under test has ended.
fn withRunaway(comptime body: fn (*engine.Agent, runtime.Context, *Heard) anyerror!void) !void {
    const Run = struct {
        fn thread(result: *anyerror!void) void {
            result.* = check();
        }

        fn check() !void {
            test_process.start();
            // A Browser scope of its own (not the process's standalone one,
            // which the bystander's thread may read meanwhile).
            var scope = runtime.BrowserScope.init(std.testing.allocator);
            defer scope.deinit();
            var heard: Heard = .{};
            const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &limited_hooks, .host = &heard, .allocator = std.testing.allocator, .memory_limit = memory_limit });
            defer engine.destroyAgent(agent);
            const realm = try engine.createWindowRealm(&.{ .agent_cluster_cross_origin_isolated = true, .agent = agent, .allocator = std.testing.allocator, .from_snapshot = false, .timer = null, .origin = "https://oom418.test", .browser_scope = &scope, .create_global_object = createGlobal });
            defer engine.destroyWindowRealm(realm, .global_detached);
            try body(agent, realm, &heard);
        }
    };
    if (engine.capabilities.memory_limit == .unsupported) return error.SkipZigTest;
    var bystander: Bystander = .{};
    const bystander_thread = try std.Thread.spawn(.{ .stack_size = 16 * mb }, Bystander.run, .{&bystander});
    var joined = false;
    defer if (!joined) {
        bystander.stop.store(true, .release);
        bystander_thread.join();
    };
    while (!bystander.started.load(.acquire)) std.Thread.yield() catch {};
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{ .stack_size = 16 * mb }, Run.thread, .{&result});
    thread.join();
    const runs_at_end = bystander.runs.load(.acquire);
    try result;
    // The bystander ran on after the agent under test had ended.
    while (bystander.runs.load(.acquire) < runs_at_end + 10 and !bystander.done.load(.acquire)) std.Thread.yield() catch {};
    bystander.stop.store(true, .release);
    bystander_thread.join();
    joined = true;
    if (bystander.failure) |err| return err;
}

/// `noteRun()`: counts in `Notes.runs`, the native side of every statement
/// a test asks the agent to run after its limit - so "it did not run" is a
/// count that did not move, not only an error.
const Notes = struct {
    runs: u32 = 0,

    fn steps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        const self: *Notes = @ptrCast(@alignCast(data.?));
        self.runs += 1;
        return .undefined;
    }

    fn define(self: *Notes, realm: runtime.Context, function: *runtime.BuiltinFunction) !void {
        function.* = .{ .steps = steps, .data = self };
        try engine.defineBuiltinFunction(realm, "noteRun", 0, function);
    }
};

/// The agent under test runs no script again: a classic script's first
/// statement never runs, and the script gives no value.
fn expectScriptRefused(realm: runtime.Context, notes: *const Notes) !void {
    const before = notes.runs;
    if (evaluate(realm, "noteRun(); 42")) |value| {
        value.release();
        return error.ScriptRanAfterTheLimit;
    } else |_| {}
    try std.testing.expectEqual(before, notes.runs);
}

test "a promise chain that reaches its agent's memory limit kills the agent, never the process, and another agent runs on" {
    try withRunaway(struct {
        fn body(_: *engine.Agent, realm: runtime.Context, heard: *Heard) !void {
            var notes: Notes = .{};
            var note_function: runtime.BuiltinFunction = undefined;
            try notes.define(realm, &note_function);
            // The issue's page: each microtask queues the next, and every
            // promise of the chain stays alive (each resolved with the next).
            // The script returns at once; its clean up's checkpoint runs away.
            if (evaluate(realm, "function step() { return Promise.resolve().then(step) } step(); 'started'")) |value| value.release() else |_| {}
            try std.testing.expectEqual(@as(u32, 1), heard.limit_calls.load(.monotonic));
            try expectScriptRefused(realm, &notes);
            try expectScriptRefused(realm, &notes);
            try std.testing.expectEqual(@as(u32, 1), heard.limit_calls.load(.monotonic));
        }
    }.body);
}

test "an array that grows without bound in one script kills the agent the same way" {
    try withRunaway(struct {
        fn body(_: *engine.Agent, realm: runtime.Context, heard: *Heard) !void {
            var notes: Notes = .{};
            var note_function: runtime.BuiltinFunction = undefined;
            try notes.define(realm, &note_function);
            // One script, no checkpoint: the loop's own allocations reach
            // the limit.
            if (evaluate(realm, "const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });")) |value| {
                value.release();
                return error.RunawayScriptReturnedAValue;
            } else |_| {}
            try std.testing.expectEqual(@as(u32, 1), heard.limit_calls.load(.monotonic));
            try expectScriptRefused(realm, &notes);
        }
    }.body);
}

test "a callback of an agent past its memory limit is not run" {
    try withRunaway(struct {
        fn body(_: *engine.Agent, realm: runtime.Context, heard: *Heard) !void {
            var notes: Notes = .{};
            var note_function: runtime.BuiltinFunction = undefined;
            try notes.define(realm, &note_function);
            // A function made before the limit, called by the host after it,
            // as a timer's or an event listener's callback would be.
            const function = try evaluate(realm, "(function () { noteRun(); return 7; })");
            const callback: engine.CallbackFunction = .{ .function = function, .context = realm };
            defer callback.release();
            if (evaluate(realm, "const keep = []; for (let i = 0; ; i++) keep.push({ i, s: 'x' + i });")) |value| value.release() else |_| {}
            try std.testing.expectEqual(@as(u32, 1), heard.limit_calls.load(.monotonic));
            if (engine.invokeCallbackFunction(realm, "", &callback, .undefined, &.{}, .rethrow)) |completion| switch (completion) {
                .normal => |value| {
                    value.release();
                    return error.CallbackRanAfterTheLimit;
                },
                .throw => |thrown| thrown.release(),
            } else |_| {}
            try std.testing.expectEqual(@as(u32, 0), notes.runs);
        }
    }.body);
}
