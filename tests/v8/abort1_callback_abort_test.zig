//! A call the host's abort ended answers `error.ScriptAborted`, never as a
//! failure and never as a throw (GitHub #612, lane abort1, [ruling abort1-1]).
//!
//! HTML 8.1.4.5 "abort a running script" ends a script without an
//! exception. The host asks it through engine.abortRunningScript (a
//! navigation away, a script deadline, a worker's end),
//! engine.abortInterruptedScript (DevTools Runtime.terminateExecution) or
//! engine.killAgent (the Browser's own stop). Each callback operation used to
//! answer such a call with `error.OperationFailed` - "the engine failed" -
//! and its callers logged it as one: IntersectionObserver and
//! MutationObserver warned "invoking ... callback failed: OperationFailed"
//! (seen in lane flk605's traces). The caller cannot tell afterwards, as
//! the engine withdraws the abort as the call ends (V8: a TryCatch at call
//! depth zero clears the termination), so the operation says so itself, as
//! Gecko's CallSetup marks such a call NS_ERROR_UNCATCHABLE_EXCEPTION.
//!
//! Pinned here, with the abort asked from inside the script it ends (a
//! builtin, `abortAgent()`, then a loop the termination ends at its next
//! interrupt check):
//! - every callback operation ends ScriptAborted, reporting nothing, and the
//!   agent runs script after;
//! - a callback that throws completes as before: a throw completion, or one
//!   report;
//! - a killed agent's callback is not run: ScriptAborted;
//! - a callback aborted inside a binding's call takes the abort with it: the
//!   binding throws nothing over the termination in flight (V8's
//!   Isolate::ThrowException replaces it), so the calling script's `catch`
//!   never runs - as Blink's V8ThrowException::ThrowException and WebKit's
//!   VM::throwException never throw over a termination;
//! - an aborted classic script is not reported as if it threw, nor is an
//!   aborted module script's evaluation a rejection for the host to report
//!   ([ruling abort1-3]).

const std = @import("std");
const test_process = @import("test_process.zig");
const testing = std.testing;
const runtime = @import("runtime");
const protocol = @import("engine");
const interfaces = @import("interfaces");

const page_url = "https://example.test/abort1.html";

/// The script that aborts the agent's running script - itself - and then
/// spins until the termination reaches it.
const abort_then_spin = "abortAgent(); for (;;) {}";

const Reports = struct {
    count: usize = 0,

    fn report(host: ?*anyopaque, info: *const protocol.ErrorInfo) void {
        _ = info;
        const self: *Reports = @ptrCast(@alignCast(host.?));
        self.count += 1;
    }

    fn reporter(self: *Reports) protocol.Reporter {
        return .{ .report = report, .host = self };
    }
};

const WindowHost = struct {
    fn createGlobalObject(r: runtime.Context, global_this: runtime.JSValue, host: ?*anyopaque) ?*runtime.Instance {
        _ = global_this;
        _ = host;
        return interfaces.Window.init(std.heap.c_allocator, r) catch null;
    }
};

const no_hooks: protocol.HostHooks = .{};

/// `abortAgent()`: engine.abortRunningScript on the agent - the abort a
/// script deadline and a worker's end ask.
fn abortSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    protocol.abortRunningScript(@ptrCast(@alignCast(data.?)));
    return .undefined;
}

/// `interruptAgent()`: the abort DevTools' Runtime.terminateExecution and a
/// navigation away from a hung page ask (BrowserHost) - an interrupt
/// (engine.requestInterrupt) whose callback aborts the script it
/// interrupted (engine.abortInterruptedScript), at the script's next
/// interrupt check: the loop after the call.
fn interruptSteps(data: ?*anyopaque, _: []const runtime.JSValue) runtime.EngineError!runtime.JSValue {
    protocol.requestInterrupt(@ptrCast(@alignCast(data.?)), abortInterrupted, null);
    return .undefined;
}

fn abortInterrupted(agent: *protocol.Agent, _: ?*anyopaque) callconv(.c) void {
    protocol.abortInterruptedScript(agent);
}

/// The builtins' records, BORROWED by the realm until `Page.close`.
const Aborts = struct {
    abort: runtime.BuiltinFunction = undefined,
    interrupt: runtime.BuiltinFunction = undefined,
};

/// An agent of its own and a Window realm with `abortAgent()` and
/// `interruptAgent()` on its global.
const Page = struct {
    agent: *protocol.Agent,
    realm: runtime.Context,

    fn open(aborts: *Aborts) !Page {
        test_process.start();
        const agent = try protocol.createAgent(.{ .can_block = false, .from_snapshot = false, .hooks = &no_hooks, .host = null, .allocator = std.heap.c_allocator });
        errdefer protocol.destroyAgent(agent);
        const realm = try protocol.createWindowRealm(&.{
            .agent_cluster_cross_origin_isolated = true,
            .agent = agent,
            .allocator = std.heap.c_allocator,
            .from_snapshot = false,
            .timer = null,
            .origin = "https://example.test",
            .create_global_object = WindowHost.createGlobalObject,
        });
        errdefer protocol.destroyWindowRealm(realm, .global_detached);
        aborts.* = .{
            .abort = .{ .steps = abortSteps, .data = agent },
            .interrupt = .{ .steps = interruptSteps, .data = agent },
        };
        try protocol.defineBuiltinFunction(realm, "abortAgent", 0, &aborts.abort);
        try protocol.defineBuiltinFunction(realm, "interruptAgent", 0, &aborts.interrupt);
        return .{ .agent = agent, .realm = realm };
    }

    fn close(self: Page) void {
        protocol.destroyWindowRealm(self.realm, .global_detached);
        protocol.destroyAgent(self.agent);
    }

    /// `source`'s completion value; what it throws fails the test.
    fn eval(self: Page, source: []const u8) !protocol.Owned {
        var reports: Reports = .{};
        const owned = try protocol.evaluateClassicScript(self.realm, .{ .utf8 = source }, page_url, null, reports.reporter());
        try testing.expectEqual(@as(usize, 0), reports.count);
        return owned;
    }

    fn function(self: Page, source: []const u8) !protocol.CallbackFunction {
        return .{ .function = try self.eval(source), .context = self.realm };
    }

    fn object(self: Page, source: []const u8) !protocol.CallbackInterface {
        return .{ .object = try self.eval(source), .context = self.realm };
    }

    /// `source` ToString'd: `expected`.
    fn expectRuns(self: Page, source: []const u8, expected: []const u8) !void {
        var reports: Reports = .{};
        const text = try protocol.evaluateClassicScriptToString(self.realm, .{ .utf8 = source }, page_url, null, testing.allocator, reports.reporter());
        defer testing.allocator.free(text);
        try testing.expectEqualStrings(expected, text);
        try testing.expectEqual(@as(usize, 0), reports.count);
    }

    /// The abort ended the call it was asked in; whatever of it is still in
    /// force goes, and the agent runs script.
    fn afterAbort(self: Page, comptime tag: []const u8) !void {
        protocol.resumeScripts(self.agent);
        try self.expectRuns("'" ++ tag ++ " ' + (6 * 7)", tag ++ " 42");
    }
};

/// A dictionary a callback returns (WebIDL invoke step 13): its member is
/// read by the conversion, a getter included.
const Returned = struct {
    pub const webidl_dictionary = true;
    offset: ?f64 = null,
    pub const nullable_members = .{"offset"};
};

test "abort1: a callback the host's abort ends answers ScriptAborted from every callback operation, reports nothing, and the agent runs script after" {
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();
    const a = testing.allocator;
    var reports: Reports = .{};

    // invokeCallbackFunction, under "rethrow" and "report".
    const spins = try page.function("(() => { " ++ abort_then_spin ++ " })");
    defer spins.release();
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunction(page.realm, "", &spins, .undefined, &.{}, .rethrow));
    try page.afterAbort("invoke rethrow");
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunction(page.realm, "", &spins, .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("invoke report");

    // callUserObjectOperation: the operation's call, and its Get (step 10.1).
    const listener = try page.object("({ handleEvent() { " ++ abort_then_spin ++ " } })");
    defer listener.release();
    try testing.expectError(error.ScriptAborted, protocol.callUserObjectOperation(page.realm, "", &listener, "handleEvent", .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("operation");
    const getter = try page.object("({ get handleEvent() { " ++ abort_then_spin ++ " } })");
    defer getter.release();
    try testing.expectError(error.ScriptAborted, protocol.callUserObjectOperation(page.realm, "", &getter, "handleEvent", .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("operation get");

    // constructCallbackFunction.
    const constructor = try page.function("(class { constructor() { " ++ abort_then_spin ++ " } })");
    defer constructor.release();
    try testing.expectError(error.ScriptAborted, protocol.constructCallbackFunction(page.realm, "", &constructor, &.{}));
    try page.afterAbort("construct");

    // The typed operations: the call, and the return value's conversion
    // (invoke step 13 reads the dictionary's member through its getter).
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunctionAs(void, .{}, page.realm, &spins, .undefined, .{}, .{ .report = reports.reporter() }, a));
    try page.afterAbort("invoke typed");
    const converted = try page.function("(() => ({ get offset() { " ++ abort_then_spin ++ " } }))");
    defer converted.release();
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunctionAs(Returned, .{}, page.realm, &converted, .undefined, .{}, .{ .report = reports.reporter() }, a));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("invoke conversion");
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunctionToPromise(.webidl, "", page.realm, &spins, .undefined, .{}));
    try page.afterAbort("invoke promise");
    try testing.expectError(error.ScriptAborted, protocol.constructCallbackFunctionAs(runtime.JSValue, .{}, page.realm, &constructor, .{}, a));
    try page.afterAbort("construct typed");
    try testing.expectError(error.ScriptAborted, protocol.callUserObjectOperationAs(void, .{}, page.realm, &listener, "handleEvent", .undefined, .{}, .{ .report = reports.reporter() }, a));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("operation typed");
}

test "abort1: an interrupt's abort - Runtime.terminateExecution's, a navigation's - ends a callback ScriptAborted too, and the agent runs script after with no resumeScripts" {
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();
    var reports: Reports = .{};
    const spins = try page.function("(() => { interruptAgent(); for (;;) {} })");
    defer spins.release();
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunction(page.realm, "", &spins, .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectEqual(@as(usize, 0), reports.count);
    // No resumeScripts: the interrupt's abort ends with the call it ended.
    try page.expectRuns("'after the call ' + (6 * 7)", "after the call 42");
    const listener = try page.object("({ handleEvent() { interruptAgent(); for (;;) {} } })");
    defer listener.release();
    try testing.expectError(error.ScriptAborted, protocol.callUserObjectOperation(page.realm, "", &listener, "handleEvent", .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.expectRuns("'after the operation ' + (6 * 7)", "after the operation 42");
}

test "abort1: a callback that throws still completes as a throw, or is reported once - never ScriptAborted" {
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();
    const throws = try page.function("(() => { throw new Error('thrown'); })");
    defer throws.release();

    const rethrown = try protocol.invokeCallbackFunction(page.realm, "", &throws, .undefined, &.{}, .rethrow);
    switch (rethrown) {
        .normal => |value| {
            value.release();
            return error.ThrowCompletedNormally;
        },
        .throw => |thrown| thrown.release(),
    }
    var reports: Reports = .{};
    const reported = try protocol.invokeCallbackFunction(page.realm, "", &throws, .undefined, &.{}, .{ .report = reports.reporter() });
    switch (reported) {
        .normal => |value| value.release(),
        .throw => |thrown| {
            thrown.release();
            return error.ReportedThrowCameBack;
        },
    }
    try testing.expectEqual(@as(usize, 1), reports.count);
    try page.expectRuns("'after ' + (6 * 7)", "after 42");
}

test "abort1: a killed agent's callback is not run - ScriptAborted, as an aborted call" {
    if (comptime protocol.capabilities.agent_kill == .unsupported) return error.SkipZigTest;
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();
    try page.expectRuns("globalThis.ran = 0; 'ready'", "ready");
    const counts = try page.function("(() => { ran++; })");
    defer counts.release();
    const counted = try page.object("({ handleEvent() { ran++; } })");
    defer counted.release();
    const constructor = try page.function("(class { constructor() { ran++; } })");
    defer constructor.release();

    // The Browser's own stop: the agent ends for good (engine.killAgent).
    protocol.killAgent(page.agent);
    var reports: Reports = .{};
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunction(page.realm, "", &counts, .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectError(error.ScriptAborted, protocol.callUserObjectOperation(page.realm, "", &counted, "handleEvent", .undefined, &.{}, .{ .report = reports.reporter() }));
    try testing.expectError(error.ScriptAborted, protocol.constructCallbackFunction(page.realm, "", &constructor, &.{}));
    try testing.expectError(error.ScriptAborted, protocol.invokeCallbackFunctionAs(void, .{}, page.realm, &counts, .undefined, .{}, .{ .report = reports.reporter() }, testing.allocator));
    try testing.expectEqual(@as(usize, 0), reports.count);
}

/// Runs `source`, which the abort ends; then the abort goes.
fn runAborted(page: Page, source: []const u8) !void {
    var reports: Reports = .{};
    if (protocol.evaluateClassicScript(page.realm, .{ .utf8 = source }, page_url, null, reports.reporter())) |value| {
        value.release();
        return error.AbortedScriptCompleted;
    } else |_| {}
    protocol.resumeScripts(page.agent);
}

test "abort1: a callback aborted inside a binding's call takes the abort with it - the binding throws nothing over it, and the calling script's catch never runs" {
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();
    try page.expectRuns(
        \\globalThis.caught = 'nothing'; globalThis.after = false;
        \\globalThis.d = new Document();
        \\globalThis.root = d.createElement('r');
        \\root.appendChild(d.createElement('c'));
        \\'ready'
    , "ready");

    // A NodeFilter: TreeWalker.firstChild calls its acceptNode (DOM "filter"
    // step 5, "call a user object's operation"), which the abort ends.
    try runAborted(page,
        \\const walker = d.createTreeWalker(root, NodeFilter.SHOW_ALL, { acceptNode() { abortAgent(); for (;;) {} } });
        \\try { walker.firstChild(); } catch (e) { caught = String(e); }
        \\after = true;
    );
    try page.expectRuns("caught + ' ' + after", "nothing false");

    // An underlying source's start: ReadableStream's constructor calls it
    // ("set up a readable stream default controller" step 10), and the
    // streams error it fails with is not ScriptAborted - the binding still
    // throws nothing while the termination is in flight.
    try runAborted(page,
        \\try { new ReadableStream({ start() { abortAgent(); for (;;) {} } }); } catch (e) { caught = String(e); }
        \\after = true;
    );
    try page.expectRuns("caught + ' ' + after", "nothing false");
}

test "abort1: an aborted classic script is not reported as if it threw - it ends ScriptAborted; a script that throws is still reported" {
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();

    var reports: Reports = .{};
    try testing.expectError(error.ScriptAborted, protocol.runClassicScript(page.realm, .{ .utf8 = abort_then_spin }, page_url, null, reports.reporter()));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("run");
    try testing.expectError(error.ScriptAborted, protocol.evaluateClassicScript(page.realm, .{ .utf8 = abort_then_spin }, page_url, null, reports.reporter()));
    try testing.expectEqual(@as(usize, 0), reports.count);
    try page.afterAbort("evaluate");

    // A throw is reported, once, as before.
    try testing.expectError(error.ExceptionReported, protocol.runClassicScript(page.realm, .{ .utf8 = "throw new Error('thrown')" }, page_url, null, reports.reporter()));
    try testing.expectEqual(@as(usize, 1), reports.count);
    try page.expectRuns("'after ' + (6 * 7)", "after 42");
}

const NoImports = struct {
    fn resolve(_: ?*anyopaque, _: *protocol.ModuleRecord, _: protocol.ModuleRequest) ?*protocol.ModuleRecord {
        return null;
    }
};

/// `source` parsed and linked as a module script of the page. OWNED
/// (releaseModuleRecord).
fn linkedModule(page: Page, source: []const u8) !*protocol.ModuleRecord {
    const record = switch (try protocol.parseModule(page.realm, source, .{}, "https://example.test/abort1.mjs", null)) {
        .record => |r| r,
        .parse_error => |e| {
            e.release();
            return error.DidNotParse;
        },
    };
    errdefer protocol.releaseModuleRecord(record);
    try testing.expect(try protocol.linkModule(page.realm, record, NoImports.resolve, null) == null);
    return record;
}

test "abort1: an aborted module script is not reported - its evaluation ends ScriptAborted, never rejected; a module that throws is still rejected for the host to report" {
    var aborts: Aborts = .{};
    const page = try Page.open(&aborts);
    defer page.close();

    // HTML "run a module script" step 8 reports a rejected evaluation: an
    // aborted one must not be one.
    const aborted = try linkedModule(page, abort_then_spin);
    defer protocol.releaseModuleRecord(aborted);
    var scope = try protocol.prepareToRunScript(page.realm);
    const evaluation = protocol.evaluateModule(page.realm, aborted);
    protocol.cleanUpAfterRunningScript(scope);
    if (evaluation) |result| switch (result) {
        .completed => return error.AbortedModuleCompleted,
        .rejected => |reason| {
            reason.release();
            return error.AbortedModuleRejected;
        },
        .pending => |promise| {
            promise.release();
            return error.AbortedModulePending;
        },
    } else |err| try testing.expectEqual(error.ScriptAborted, err);
    try page.afterAbort("module");

    const throws = try linkedModule(page, "throw new Error('thrown');");
    defer protocol.releaseModuleRecord(throws);
    scope = try protocol.prepareToRunScript(page.realm);
    const thrown = try protocol.evaluateModule(page.realm, throws);
    protocol.cleanUpAfterRunningScript(scope);
    switch (thrown) {
        .rejected => |reason| reason.release(),
        .completed => return error.ThrowingModuleCompleted,
        .pending => |promise| {
            promise.release();
            return error.ThrowingModulePending;
        },
    }
}
