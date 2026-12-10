//! One microtask queue per similar-origin window agent (GH #162, lane mtq1).
//!
//! HTML gives each similar-origin window agent an event loop of its own, and
//! each event loop has one microtask queue. Crane runs every Window realm of
//! a Browser in one engine agent (one V8 isolate), and every realm used the
//! isolate's one queue: a checkpoint that a termination ended deleted it
//! whole (V8 15.7 MicrotaskQueue::RunMicrotasks: the ring goes when
//! execution is terminating), with every other tab's jobs in it. Blink keeps
//! one v8::MicrotaskQueue per WindowAgent and makes each window's contexts
//! with it (window_agent.cc, LocalWindowProxy::CreateContext); its task end
//! drains every agent's queue (MainThreadSchedulerImpl::
//! PerformMicrotaskCheckpoint) and a script's clean up only its context's
//! (V8ScriptRunner's MicrotasksScope). Chromium 157.0.8103.51, read.
//!
//! The realms here are made with WindowRealmOptions.agent_cluster keys the
//! way the host makes them (html.agent_clusters.windowAgentKey): A and C in
//! window agent 1, B in window agent 2, D a frame of A made with 0 - its
//! parent's queue - and E a top-level realm of an opaque origin made with 0
//! and no parent: the engine agent's own queue, the isolate's default.
//!
//! Every test aborts or interrupts from inside the checkpoint itself (a
//! builtin the microtask calls), so nothing here depends on timing. Each
//! runs on a thread of its own, with an agent and realms on
//! std.testing.allocator.

const std = @import("std");
const testing = std.testing;
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const engine = @import("engine");
const interfaces = @import("interfaces");

fn createGlobal(realm: runtime.Context, _: runtime.JSValue, _: ?*anyopaque) ?*runtime.Instance {
    return interfaces.Window.init(realm.allocator, realm) catch null;
}

fn report(_: ?*anyopaque, _: *const engine.ErrorInfo) void {}

/// Run `source` in `realm`; what it throws (a termination included) is
/// ignored.
fn run(realm: runtime.Context, source: []const u8) void {
    if (engine.evaluateClassicScript(realm, .{ .utf8 = source }, "mtq1.js", null, .{ .report = report })) |value| value.release() else |_| {}
}

/// `source` in `realm`, ToString'd, is `expected`.
fn expectAnswer(realm: runtime.Context, source: []const u8, expected: []const u8) !void {
    const got = try engine.evaluateClassicScriptToString(realm, .{ .utf8 = source }, "mtq1.js", null, testing.allocator, .{ .report = report });
    defer testing.allocator.free(got);
    if (!std.mem.eql(u8, got, expected)) std.debug.print("{s}\n  expected {s}, got {s}\n", .{ source, expected, got });
    try testing.expectEqualStrings(expected, got);
}

/// An agent with Window realms A and C in window agent 1, B in window agent
/// 2, D, a frame of A made with key 0, and E, a top-level realm of an opaque
/// origin made with key 0 (the agent's own queue).
const Realms = struct {
    agent: *engine.Agent,
    a: runtime.Context,
    b: runtime.Context,
    c: runtime.Context,
    d: runtime.Context,
    e: runtime.Context,
};

fn windowRealm(agent: *engine.Agent, key: u64, parent: ?runtime.Context, origin: ?[]const u8, entered_for_life: bool) !runtime.Context {
    return engine.createWindowRealm(&.{
        .agent_cluster_cross_origin_isolated = true,
        .agent = agent,
        .allocator = testing.allocator,
        .from_snapshot = false,
        .timer = null,
        .origin = origin,
        .parent = parent,
        .create_global_object = createGlobal,
        .entered_for_life = entered_for_life,
        .agent_cluster = key,
    });
}

/// `body` with the agent and its four realms, on a thread of its own (tests/v8
/// is one process: the testing allocator's lock and traces must not be
/// shared with another file's agent). The realms end after `body`, frames
/// and later tabs first.
fn withRealms(comptime body: fn (*const Realms) anyerror!void) !void {
    const Run = struct {
        fn thread(result: *anyerror!void) void {
            result.* = check();
        }

        fn check() !void {
            test_process.start();
            const own_runtime = test_process.OwnRuntime.begin(testing.allocator);
            defer own_runtime.end();
            interfaces.process_hooks.startHooksForTest();
            const hooks: engine.HostHooks = .{};
            const agent = try engine.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &hooks, .allocator = testing.allocator });
            defer engine.destroyAgent(agent);
            const a = try windowRealm(agent, 1, null, "https://a.mtq1.test", true);
            defer engine.destroyWindowRealm(a, .global_detached);
            const b = try windowRealm(agent, 2, null, "https://b.mtq1.test", false);
            defer engine.destroyWindowRealm(b, .global_detached);
            const c = try windowRealm(agent, 1, null, "https://a.mtq1.test", false);
            defer engine.destroyWindowRealm(c, .global_detached);
            const d = try windowRealm(agent, 0, a, "https://a.mtq1.test", false);
            defer engine.destroyWindowRealm(d, .navigable_destroyed);
            const e = try windowRealm(agent, 0, null, null, false);
            defer engine.destroyWindowRealm(e, .global_detached);
            try body(&.{ .agent = agent, .a = a, .b = b, .c = c, .d = d, .e = e });
        }
    };
    var result: anyerror!void = {};
    const thread = try std.Thread.spawn(.{}, Run.thread, .{&result});
    thread.join();
    try result;
}

/// `abortAgent()`: engine.abortRunningScript on the agent, as a worker's
/// termination and a script deadline do.
fn abortSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    engine.abortRunningScript(@ptrCast(@alignCast(data.?)));
    return .undefined;
}

/// The interrupt `interruptAgent()` asks for: inside a checkpoint, abort the
/// interrupted microtask, as the hung-tab abort does (BrowserHost.ScriptAbort
/// once its bound has passed).
fn onInterrupt(agent: *engine.Agent, _: ?*anyopaque) callconv(.c) void {
    if (!engine.interruptedInMicrotask(agent)) return;
    engine.abortInterruptedScript(agent);
}

/// `interruptAgent()`: engine.requestInterrupt on the agent, from its own
/// thread - delivered at the running script's next interrupt check.
fn interruptSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    engine.requestInterrupt(@ptrCast(@alignCast(data.?)), onInterrupt, null);
    return .undefined;
}

/// Each realm's jobs as they ran: `note<Label>()` appends its label.
const Log = struct {
    labels: [16]u8 = undefined,
    len: usize = 0,

    fn seen(self: *const Log) []const u8 {
        return self.labels[0..self.len];
    }
};

const Note = struct {
    log: *Log,
    label: u8,
    function: runtime.BuiltinFunction = undefined,

    fn steps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
        const self: *Note = @ptrCast(@alignCast(data.?));
        if (self.log.len < self.log.labels.len) {
            self.log.labels[self.log.len] = self.label;
            self.log.len += 1;
        }
        return .undefined;
    }

    fn define(self: *Note, realm: runtime.Context, name: []const u8) !void {
        self.function = .{ .steps = steps, .data = self };
        try engine.defineBuiltinFunction(realm, name, 0, &self.function);
    }
};

test "a checkpoint a termination ends discards only its own window agent's jobs: another window agent's run after" {
    try withRealms(struct {
        fn body(r: *const Realms) !void {
            var abort_function: runtime.BuiltinFunction = .{ .steps = abortSteps, .data = r.agent };
            try engine.defineBuiltinFunction(r.a, "abortAgent", 0, &abort_function);
            // A script of A stays open, so nothing below checkpoints until
            // its clean up: A's job that aborts is queued first, then a job
            // of each other realm.
            const scope = try engine.prepareToRunScript(r.a);
            run(r.a, "queueMicrotask(() => { abortAgent(); for (;;) {} });");
            run(r.b, "queueMicrotask(() => { globalThis.ran = 'b'; });");
            run(r.c, "queueMicrotask(() => { globalThis.ran = 'c'; });");
            run(r.d, "queueMicrotask(() => { globalThis.ran = 'd'; });");
            // A's clean up runs A's window agent's checkpoint, which the
            // abort ends.
            engine.cleanUpAfterRunningScript(scope);
            engine.resumeScripts(r.agent);
            // The event loop's checkpoint: every window agent's queue.
            try engine.performMicrotaskCheckpoint(r.agent);
            // B's window agent kept its job.
            try expectAnswer(r.b, "String(globalThis.ran)", "b");
            // A's window agent's jobs - C's, and D's (a frame made with 0,
            // its parent's queue) - went with the abort, as in Chrome.
            try expectAnswer(r.c, "String(globalThis.ran)", "undefined");
            try expectAnswer(r.d, "String(globalThis.ran)", "undefined");
            // And every realm runs script and jobs again.
            run(r.a, "queueMicrotask(() => { globalThis.ran = 'a'; });");
            try expectAnswer(r.a, "String(globalThis.ran)", "a");
        }
    }.body);
}

test "an interrupt's abort inside a window agent's checkpoint leaves another window agent's jobs, and ends with that checkpoint" {
    try withRealms(struct {
        fn body(r: *const Realms) !void {
            var interrupt_function: runtime.BuiltinFunction = .{ .steps = interruptSteps, .data = r.agent };
            try engine.defineBuiltinFunction(r.a, "interruptAgent", 0, &interrupt_function);
            const scope = try engine.prepareToRunScript(r.a);
            run(r.a, "queueMicrotask(() => { interruptAgent(); for (;;) {} });");
            run(r.b, "queueMicrotask(() => { globalThis.ran = 'b'; });");
            run(r.c, "queueMicrotask(() => { globalThis.ran = 'c'; });");
            engine.cleanUpAfterRunningScript(scope);
            // No resumeScripts: the interrupt's abort ended with the
            // checkpoint it was made in (engine.abortInterruptedScript).
            try engine.performMicrotaskCheckpoint(r.agent);
            try expectAnswer(r.b, "String(globalThis.ran)", "b");
            try expectAnswer(r.c, "String(globalThis.ran)", "undefined");
        }
    }.body);
}

test "a realm's clean up runs its own window agent's jobs, in order across its realms, and another window agent's wait for the event loop's checkpoint" {
    try withRealms(struct {
        fn body(r: *const Realms) !void {
            var log: Log = .{};
            var notes = [_]Note{
                .{ .log = &log, .label = '1' },
                .{ .log = &log, .label = 'b' },
                .{ .log = &log, .label = 'c' },
                .{ .log = &log, .label = 'd' },
                .{ .log = &log, .label = '2' },
            };
            try notes[0].define(r.a, "note1");
            try notes[1].define(r.b, "noteB");
            try notes[2].define(r.c, "noteC");
            try notes[3].define(r.d, "noteD");
            try notes[4].define(r.a, "note2");
            const scope = try engine.prepareToRunScript(r.a);
            run(r.a, "Promise.resolve().then(() => note1());");
            run(r.b, "Promise.resolve().then(() => noteB());");
            run(r.c, "Promise.resolve().then(() => noteC());");
            run(r.d, "Promise.resolve().then(() => noteD());");
            run(r.a, "Promise.resolve().then(() => note2());");
            // HTML "clean up after running script" step 3: A's event loop's
            // checkpoint - A's window agent's queue, FIFO across its realms.
            engine.cleanUpAfterRunningScript(scope);
            try testing.expectEqualStrings("1cd2", log.seen());
            // B's is its own event loop's, run at that loop's checkpoint.
            try engine.performMicrotaskCheckpoint(r.agent);
            try testing.expectEqualStrings("1cd2b", log.seen());
        }
    }.body);
}

/// Host steps queued for a realm (engine.queueAgentMicrotask): appends 'h'.
fn noteHost(data: ?*anyopaque) void {
    const log: *Log = @ptrCast(@alignCast(data.?));
    if (log.len < log.labels.len) {
        log.labels[log.len] = 'h';
        log.len += 1;
    }
}

test "the agent's own queue - a realm with no window agent's, the host's steps for it - waits through two window agents' checkpoints and runs at the event loop's" {
    try withRealms(struct {
        fn body(r: *const Realms) !void {
            var log: Log = .{};
            var notes = [_]Note{
                .{ .log = &log, .label = 'a' },
                .{ .log = &log, .label = 'b' },
                .{ .log = &log, .label = 'e' },
            };
            try notes[0].define(r.a, "noteA");
            try notes[1].define(r.b, "noteB");
            try notes[2].define(r.e, "noteE");
            // A's script, inside which E's (no clean up of its own) queues
            // a job on the agent's own queue: A's clean up runs A's window
            // agent's queue alone.
            const first = try engine.prepareToRunScript(r.a);
            run(r.a, "Promise.resolve().then(() => noteA());");
            run(r.e, "Promise.resolve().then(() => noteE());");
            engine.cleanUpAfterRunningScript(first);
            try testing.expectEqualStrings("a", log.seen());
            // Between two window agents' checkpoints the host queues steps
            // for E: the agent's own queue too.
            try engine.queueAgentMicrotask(r.e, noteHost, &log);
            // B's clean up runs B's window agent's queue alone.
            const second = try engine.prepareToRunScript(r.b);
            run(r.b, "Promise.resolve().then(() => noteB());");
            engine.cleanUpAfterRunningScript(second);
            try testing.expectEqualStrings("ab", log.seen());
            // The event loop's checkpoint: the agent's own queue first, in
            // the order queued (Blink's MainThreadSchedulerImpl::
            // PerformMicrotaskCheckpoint drains the isolate's default queue,
            // then each agent's).
            try engine.performMicrotaskCheckpoint(r.agent);
            try testing.expectEqualStrings("abeh", log.seen());
        }
    }.body);
}
