//! Agent operations as V8 implements them (worker_realm.zig): a realm is
//! entered with ITS agent, whichever agent is current; and createAgent,
//! destroyAgent, hasRunningScript, hasPendingEngineWork, runEngineTasks.
//!
//! A worker's realm lives in the worker's own agent (a V8 isolate), and its
//! tasks are fired from the page's event loop - with the page's isolate
//! current. runTaskInRealm used to enter the CURRENT isolate unless the realm
//! had a Realm recording one, and a worker realm has none: a HandleScope of
//! the page's isolate over the worker's context. The context manager now
//! records every realm's agent (ContextData.agent), and entering a realm
//! enters it.

const std = @import("std");
const test_process = @import("test_process.zig");
const runtime = @import("runtime");
const v8 = @import("v8");
const ffi = v8.ffi;
const protocol = @import("engine");

/// Two agents, each with a context and a realm over it, for the test. The
/// first is "the page's" - the test's own (test_agent), entered while the
/// test runs; the second is "the worker's", made with the page's entered as
/// a worker's owner makes it, and entered only by the operations under test.
/// Both end with the test, the worker's first.
var page: ?*ffi.Isolate = null;
var page_context: ?*ffi.Context = null;
var worker: ?*ffi.Isolate = null;
var worker_context: ?*ffi.Context = null;
var worker_realm: ?*runtime.ContextData = null;

/// The test's own agent, ended with the test (test_process.TestAgent);
/// `reset` clears what the file caches of it.
var test_agent: test_process.TestAgent = .{ .reset = reset };

fn reset() void {
    page = null;
    page_context = null;
    worker = null;
    worker_context = null;
    worker_realm = null;
}

fn setup() !void {
    const p = try test_agent.open(.{});
    if (page == null) try makeAgents(p);
}

fn makeAgents(p: *ffi.Isolate) !void {
    page = p;
    page_context = test_agent.context.?;

    // The worker's agent, entered only to make its context.
    const worker_agent = try protocol.createAgent(.{ .can_block = true, .from_snapshot = false, .hooks = &test_process.no_hooks, .host = null, .allocator = std.heap.c_allocator });
    test_agent.endWith(.{ .agent = worker_agent });
    const w: *ffi.Isolate = @ptrCast(@alignCast(worker_agent));
    ffi.v8_Isolate_Enter(w);
    const scope = ffi.v8_HandleScope_New(w);
    const context = ffi.v8_Context_New(w) orelse return error.ContextCreationFailed;
    if (scope) |s| ffi.v8_HandleScope_Dispose(s);
    ffi.v8_Isolate_Exit(w);
    test_agent.endWith(.{ .context = context });

    const data = try test_agent.contextData(std.heap.page_allocator, .{ .engine_ctx = context });
    // What the context manager records for every realm it registers.
    data.agent = @ptrCast(w);

    worker = w;
    worker_context = context;
    worker_realm = data;
}

const Seen = struct {
    current: ?*ffi.Isolate = null,
    running: bool = false,
};

fn observe(data: ?*anyopaque) void {
    const seen: *Seen = @ptrCast(@alignCast(data.?));
    seen.current = ffi.v8_Isolate_GetCurrent();
    seen.running = v8.worker_realm.hasRunningScript(@ptrCast(worker.?));
}

test "a task fired into a realm from another agent runs with the realm's agent entered" {
    defer test_agent.close();
    try setup();
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());

    var seen: Seen = .{};
    try v8.engine.v8RunTaskInRealm(worker_realm.?, observe, &seen);
    try std.testing.expectEqual(worker, seen.current);
    try std.testing.expect(seen.running);
    // And the page's is current again after.
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());

    var sync: Seen = .{};
    try v8.engine.v8RunInRealm(worker_realm.?, observe, &sync);
    try std.testing.expectEqual(worker, sync.current);
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
}

test "script runs in the realm's agent, not the current one" {
    defer test_agent.close();
    try setup();
    const Reports = struct {
        count: usize = 0,
        fn report(host: ?*anyopaque, _: *const protocol.ErrorInfo) void {
            const self: *@This() = @ptrCast(@alignCast(host.?));
            self.count += 1;
        }
    };
    var reports: Reports = .{};
    const reporter: protocol.Reporter = .{ .report = Reports.report, .host = &reports };
    try protocol.runClassicScript(worker_realm.?, .{ .utf8 = "globalThis.inWorker = 41 + 1;" }, "", null, reporter);
    try std.testing.expectEqual(@as(usize, 0), reports.count);
    // The value is in the worker's context: read it there.
    try protocol.runClassicScript(worker_realm.?, .{ .utf8 = "if (globalThis.inWorker !== 42) throw new Error('not here');" }, "", null, reporter);
    try std.testing.expectEqual(@as(usize, 0), reports.count);
    // Not in the page's.
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
}

// engine.hasRunningScript answers the protocol's contract: whether the
// agent's JavaScript execution context stack is non-empty - a realm execution
// context the host pushed ("prepare to run script") or a JavaScript frame.
// An agent that is merely entered, as the page's is for its whole life, runs
// none: the HTML parser's "if the JavaScript execution context stack is
// empty, perform a microtask checkpoint" steps read this, and the old answer
// ("the current agent is running") skipped every one of them in a page.

test "an agent with no script on the stack is not running any, entered or not" {
    defer test_agent.close();
    try setup();
    try std.testing.expect(!protocol.hasRunningScript(@ptrCast(worker.?)));
    // The page's agent is entered, and its context too, but no realm
    // execution context was prepared and no JavaScript frame runs.
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
    try std.testing.expect(!protocol.hasRunningScript(@ptrCast(page.?)));
}

test "a prepared realm is on the stack until its clean-up" {
    defer test_agent.close();
    try setup();
    const scope = try protocol.prepareToRunScript(worker_realm.?);
    try std.testing.expect(protocol.hasRunningScript(@ptrCast(worker.?)));
    protocol.cleanUpAfterRunningScript(scope);
    try std.testing.expect(!protocol.hasRunningScript(@ptrCast(worker.?)));
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
}

var seen_from_script: ?bool = null;

fn recordRunning(_: *const ffi.FunctionCallbackInfo) callconv(.c) void {
    seen_from_script = protocol.hasRunningScript(@ptrCast(page.?));
}

test "a JavaScript frame on the stack is running script, with no realm prepared" {
    defer test_agent.close();
    try setup();
    const isolate = page.?;
    const context = page_context.?;
    const template = ffi.v8_FunctionTemplate_New(isolate, recordRunning, null) orelse return error.TemplateFailed;
    defer ffi.v8_FunctionTemplate_Dispose(template);
    const function = ffi.v8_FunctionTemplate_GetFunction(template, context) orelse return error.FunctionFailed;
    defer ffi.v8_Function_Dispose(function);
    const global = ffi.v8_Context_Global(context) orelse return error.NoGlobal;
    defer ffi.v8_Object_Dispose(global);
    const name = "recordRunning";
    const key = ffi.v8_String_NewFromUtf8(isolate, name.ptr, name.len) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(key);
    _ = ffi.v8_Object_Set(global, context, @ptrCast(key), @ptrCast(function));
    // Run straight through V8, not through prepareToRunScript: only the
    // JavaScript frame is on the stack.
    const code = "recordRunning();";
    const text = ffi.v8_String_NewFromUtf8(isolate, code.ptr, code.len) orelse return error.StringFailed;
    defer ffi.v8_String_Dispose(text);
    const script = ffi.v8_Script_Compile(context, text) orelse return error.CompileFailed;
    defer ffi.v8_Script_Dispose(script);
    const result = ffi.v8_Script_Run(context, script) orelse return error.RunFailed;
    ffi.v8_Value_Dispose(result);
    try std.testing.expectEqual(@as(?bool, true), seen_from_script);
    try std.testing.expect(!protocol.hasRunningScript(@ptrCast(page.?)));
}

fn observeProtocol(data: ?*anyopaque) void {
    const seen: *Seen = @ptrCast(@alignCast(data.?));
    seen.current = ffi.v8_Isolate_GetCurrent();
    seen.running = protocol.hasRunningScript(@ptrCast(worker.?));
}

test "a task's own steps run with the stack empty, in the realm's entered agent" {
    defer test_agent.close();
    try setup();
    var seen: Seen = .{ .running = true };
    try v8.engine.v8RunTaskInRealm(worker_realm.?, observeProtocol, &seen);
    try std.testing.expectEqual(worker, seen.current);
    try std.testing.expect(!seen.running);
}

test "a new agent is made and disposed, and an idle one has no engine work" {
    defer test_agent.close();
    try setup();
    // Made as every agent is, with the allocator its owner gives (lane
    // alloc2: the bare isolate worker_realm made had none).
    const agent = try protocol.createAgent(.{ .can_block = true, .from_snapshot = false, .hooks = &test_process.no_hooks, .allocator = std.testing.allocator });
    try std.testing.expect(!v8.worker_realm.hasRunningScript(agent));
    try std.testing.expect(!v8.worker_realm.hasPendingEngineWork(agent));
    try std.testing.expect(!v8.worker_realm.runEngineTasks(agent));
    // Neither left the new agent entered.
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
    protocol.destroyAgent(agent);
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
}

// ---- lane: speed ----
// HTML 8.1.4.5 "abort a running script": engine.abortRunningScript from
// another thread, engine.resumeScripts on the agent's own.

const clock = @import("clock");

/// Calls abortRunningScript on `agent` from its own thread after `after_ms`.
const Aborter = struct {
    agent: *protocol.Agent,
    after_ms: u64,

    fn run(self: *const Aborter) void {
        clock.sleep(self.after_ms * std.time.ns_per_ms);
        protocol.abortRunningScript(self.agent);
    }
};

const AbortReports = struct {
    count: usize = 0,
    fn report(host: ?*anyopaque, _: *const protocol.ErrorInfo) void {
        const self: *@This() = @ptrCast(@alignCast(host.?));
        self.count += 1;
    }
};

/// A realm of the worker's agent whose allocator is std.testing.allocator, so
/// that whatever an aborted script's host steps allocate and do not free fails
/// the test. Destroyed by the caller.
fn testingRealm() !*runtime.ContextData {
    const w = worker.?;
    ffi.v8_Isolate_Enter(w);
    const scope = ffi.v8_HandleScope_New(w);
    const context = ffi.v8_Context_New(w) orelse return error.ContextCreationFailed;
    if (scope) |s| ffi.v8_HandleScope_Dispose(s);
    ffi.v8_Isolate_Exit(w);
    const data = try std.testing.allocator.create(runtime.ContextData);
    data.* = try runtime.ContextData.init(std.testing.allocator, .{ .engine_ctx = context });
    data.agent = @ptrCast(w);
    return data;
}

fn destroyTestingRealm(data: *runtime.ContextData) void {
    const context: *ffi.Context = @ptrCast(@alignCast(data.engine_ctx.?));
    data.deinit();
    std.testing.allocator.destroy(data);
    ffi.v8_Context_Dispose(context);
}

test "abortRunningScript from another thread ends an infinite loop, and the agent runs script after resumeScripts" {
    defer test_agent.close();
    try setup();
    const agent: *protocol.Agent = @ptrCast(worker.?);
    const realm = try testingRealm();
    defer destroyTestingRealm(realm);
    var reports: AbortReports = .{};
    const reporter: protocol.Reporter = .{ .report = AbortReports.report, .host = &reports };

    const handle_bytes_before = ffi.v8_Isolate_GetGlobalHandleBytes(worker.?);
    for (0..4) |_| {
        const aborter: Aborter = .{ .agent = agent, .after_ms = 50 };
        const thread = try std.Thread.spawn(.{}, Aborter.run, .{&aborter});
        const started = clock.monotonicMillis();
        // A loop that never ends by itself, and a finally that must not run.
        const outcome = protocol.runClassicScript(realm, .{ .utf8 = "globalThis.spins = 0; globalThis.finallyRan = false; try { for (;;) { spins++; } } finally { finallyRan = true; }" }, "", null, reporter);
        thread.join();
        // Ended, abruptly, and promptly.
        if (outcome) |_| return error.NotAborted else |_| {}
        try std.testing.expect(clock.monotonicMillis() - started < 10_000);

        protocol.resumeScripts(agent);
        // The agent runs script again: the loop ran, and no finally did.
        try protocol.runClassicScript(realm, .{ .utf8 = "if (!(globalThis.spins > 0)) throw new Error('the loop never ran'); if (globalThis.finallyRan) throw new Error('a finally ran');" }, "", null, reporter);
    }
    // Nothing kept per abort. (V8 may keep a node or two of its own as the
    // script tiers up, as engine_webidl_conversions_test allows.)
    try std.testing.expect(ffi.v8_Isolate_GetGlobalHandleBytes(worker.?) <= handle_bytes_before + 64);
    // The page's agent is current again, untouched.
    try std.testing.expectEqual(page, ffi.v8_Isolate_GetCurrent());
}

test "an abort requested while no script runs ends the next script; resumeScripts first lets it run" {
    defer test_agent.close();
    try setup();
    const agent: *protocol.Agent = @ptrCast(worker.?);
    const realm = try testingRealm();
    defer destroyTestingRealm(realm);
    var reports: AbortReports = .{};
    const reporter: protocol.Reporter = .{ .report = AbortReports.report, .host = &reports };

    // Requested with nothing running: the next script to start is aborted.
    protocol.abortRunningScript(agent);
    const aborted = protocol.runClassicScript(realm, .{ .utf8 = "for (let i = 0; i < 1e9; i++) {} globalThis.ranToEnd = true;" }, "", null, reporter);
    if (aborted) |_| return error.NotAborted else |_| {}
    protocol.resumeScripts(agent);
    try protocol.runClassicScript(realm, .{ .utf8 = "if (globalThis.ranToEnd) throw new Error('the aborted script ran to its end');" }, "", null, reporter);

    // Requested, then resumed before any script: nothing is aborted.
    protocol.abortRunningScript(agent);
    protocol.resumeScripts(agent);
    try protocol.runClassicScript(realm, .{ .utf8 = "globalThis.resumed = 1;" }, "", null, reporter);
    try protocol.runClassicScript(realm, .{ .utf8 = "if (globalThis.resumed !== 1) throw new Error('not run');" }, "", null, reporter);
}
// ---- end lane: speed ----

/// What a classic-script operation reported: how often, and whether it was
/// the script's parse error.
const ParseReport = struct {
    count: usize = 0,
    parse_error: bool = false,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        const self: *ParseReport = @ptrCast(@alignCast(host.?));
        self.count += 1;
        self.parse_error = info.parse_error;
    }

    fn reporter(self: *ParseReport) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

test "a classic script that fails to parse is reported as its parse error; one that throws, even a SyntaxError, is not" {
    defer test_agent.close();
    try setup();
    // HTML "create a classic script": unparsable source text - the script's
    // parse error and error to rethrow ("run a worker" onComplete step 1).
    var seen: ParseReport = .{};
    try std.testing.expectError(error.ExceptionReported, protocol.runClassicScript(worker_realm.?, .{ .utf8 = "this is not javascript" }, "bad.js", null, seen.reporter()));
    try std.testing.expectEqual(@as(usize, 1), seen.count);
    try std.testing.expect(seen.parse_error);

    // Evaluation threw: an exception, whatever its type.
    seen = .{};
    try std.testing.expectError(error.ExceptionReported, protocol.runClassicScript(worker_realm.?, .{ .utf8 = "throw new SyntaxError('at run time');" }, "throws.js", null, seen.reporter()));
    try std.testing.expectEqual(@as(usize, 1), seen.count);
    try std.testing.expect(!seen.parse_error);

    // evaluateClassicScript shares the path.
    seen = .{};
    try std.testing.expectError(error.ExceptionReported, protocol.evaluateClassicScript(worker_realm.?, .{ .utf8 = "1 +" }, "bad2.js", null, seen.reporter()));
    try std.testing.expectEqual(@as(usize, 1), seen.count);
    try std.testing.expect(seen.parse_error);
}
