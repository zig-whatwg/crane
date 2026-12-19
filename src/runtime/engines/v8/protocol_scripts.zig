//! The engine protocol's running of script on V8 (design 4.3, classic
//! scripts): HTML 8.1.4 "calling scripts" - prepare to run script, run a
//! classic script, clean up after running script - and what the host needs
//! around it: a host script's completion value, an event handler content
//! attribute's function, and "extract error information".
//!
//! protocol.zig forwards these operations here. "Check if we can run script"
//! (a Window whose Document is not fully active; scripting disabled) is the
//! host's, before it calls: the engine knows neither.

const std = @import("std");
const runtime = @import("runtime");
const engine = @import("engine");

const ffi = @import("ffi.zig");
const realm_entry = @import("realm_entry.zig");
const js_scope = @import("js_scope.zig");
const protocol_agents = @import("protocol_agents.zig");
const context_manager = @import("context_manager.zig");
const conversions = @import("conversions.zig");
const support = @import("protocol_support.zig");

const Context = engine.Context;
const JSValue = engine.JSValue;
const Owned = engine.Owned;
const Error = engine.Error;
const Allocator = std.mem.Allocator;

/// The protocol's "prepare to run script" state: the realm entered, and the
/// count of its agent's open prepares it added to.
pub const ScriptScope = struct {
    isolate: *ffi.Isolate,
    entered_isolate: bool,
    scope: js_scope.JsScope,
    /// The agent's count of open "prepare to run script"s
    /// (protocol_agents `AgentRecord.prepared_scripts`), found once, when
    /// the scope is prepared; null for an isolate createAgent did not make,
    /// whose prepares are not counted.
    prepared: ?*u32,

    pub fn context(self: ScriptScope) *ffi.Context {
        return self.scope.context;
    }
};

/// Whether a "prepare to run script" is open on `isolate`'s agent without its
/// "clean up": a realm execution context on the agent's JavaScript execution
/// context stack (engine.hasRunningScript). Each agent has its own stack
/// (ECMAScript 9.4), so the count is the agent's
/// (`protocol_agents.preparedScriptsOf`); it was one per thread, and one
/// agent's open prepare made another agent's clean up skip its checkpoint.
pub fn hasPreparedScript(isolate: *ffi.Isolate) bool {
    const prepared = protocol_agents.preparedScriptsOf(isolate) orelse return false;
    return prepared.* > 0;
}

// ============================================================================
// Prepare to run script / clean up after running script (HTML 8.1.4.3)
// ============================================================================

/// HTML "prepare to run script" with `realm`'s settings object.
pub fn prepareToRunScript(realm: Context) Error!ScriptScope {
    // 1. Push the realm execution context onto the JavaScript execution
    // context stack: the realm entered - V8's entered context, which is what
    // entryRealm() reads - on its agent's stack.
    const entered = try support.enter(realm);
    const prepared = protocol_agents.preparedScriptsOf(entered.isolate);
    if (prepared) |count| {
        // [memory_limit] A killed agent runs no script - its script reached
        // its memory limit (memory_limit.zig; GH #418): "do not run", as HTML
        // "check if we can run script" answers for scripting disabled. One
        // load of the record the count is on.
        // The refusal is an abort's (engine.killAgent: "every later entry
        // into the agent's script fails as an aborted one does";
        // engine.Error.ScriptAborted, GitHub #612), never the engine failing.
        const record: *protocol_agents.AgentRecord = @alignCast(@fieldParentPtr("prepared_scripts", count));
        if (record.memory_limit.isExceeded()) {
            entered.leave();
            return error.ScriptAborted;
        }
        count.* += 1;
    }
    // 2. (The currently running task's script evaluation environment settings
    // object set is the host event loop's; Crane's records none.)
    return .{ .isolate = entered.isolate, .entered_isolate = entered.entered_isolate, .scope = entered.scope, .prepared = prepared };
}

/// HTML "clean up after running script" with the settings object `scope`
/// prepared.
pub fn cleanUpAfterRunningScript(scope: ScriptScope) void {
    // 1-2. Remove the realm execution context from its agent's stack.
    const open: u32 = if (scope.prepared) |count| blk: {
        count.* -|= 1;
        break :blk count.*;
    } else 0;
    const isolate = scope.isolate;
    ffi.v8_Context_Exit(scope.scope.context);
    // 3. If the agent's JavaScript execution context stack is now empty - no
    // realm execution context the host pushed, no JavaScript frame - perform
    // a microtask checkpoint. The agent stays entered for it, and the scope's
    // handle scope stays open: an agent the host entered only for this has
    // no other, and the checkpoint's callbacks make handles.
    if (open == 0 and !ffi.v8_Isolate_HasJavaScriptOnStack(isolate)) {
        // The script an interrupt's abort was made in is over: the abort is
        // withdrawn before the checkpoint (engine.abortInterruptedScript).
        if (scope.prepared) |count| protocol_agents.endInterruptedAbortAtCleanUp(@alignCast(@fieldParentPtr("prepared_scripts", count)), isolate);
        // [window_agent_microtask_queues] The realm's event loop's: its
        // window agent's queue alone (protocol_agents.cleanUpCheckpoint).
        protocol_agents.cleanUpCheckpoint(isolate, scope.scope.context);
    }
    ffi.v8_HandleScope_Dispose(scope.scope.handle_scope);
    if (scope.entered_isolate) ffi.v8_Isolate_Exit(isolate);
}

/// "Prepare to run script" for a promise job (HTML HostEnqueuePromiseJob),
/// from inside the job: the reaction function V8 is calling, whose own
/// context - the job's realm's - is the current one.
///
/// Unlike prepareToRunScript, it holds a handle of its OWN to the context:
/// the job's steps may end the realm they run in (a media element's stable
/// state callback retiring its realm, parser_stable_activity_test's
/// self-retirement case), and the realm's end disposes the realm's own
/// handle (context_manager.retireEntry) - which the clean up after would
/// otherwise exit through. The clean up reads nothing of the realm.
pub const JobScope = struct {
    isolate: *ffi.Isolate,
    /// OWNED: disposed by cleanUpAfterRunningJob.
    context: *ffi.Context,
    handle_scope: *ffi.HandleScope,
    /// The agent's count of open prepares (ScriptScope.prepared).
    prepared: ?*u32,
};

/// `prepareToRunScript` for the promise job running now, in its realm
/// (see JobScope). Null when no context is current (no job runs).
pub fn prepareToRunJob(isolate: *ffi.Isolate) ?JobScope {
    // 1. The job's realm execution context: the current context, held by a
    // handle of this scope's own.
    const context = ffi.v8_Isolate_GetCurrentContext(isolate) orelse return null;
    const handle_scope = ffi.v8_HandleScope_New(isolate) orelse {
        ffi.v8_Context_Dispose(context);
        return null;
    };
    ffi.v8_Context_Enter(context);
    const prepared = protocol_agents.preparedScriptsOf(isolate);
    if (prepared) |count| count.* += 1;
    return .{ .isolate = isolate, .context = context, .handle_scope = handle_scope, .prepared = prepared };
}

/// "Clean up after running script" for a promise job: steps 1-2 only. The
/// job runs inside a microtask checkpoint, so step 3's checkpoint would
/// return at once ("if the event loop's performing a microtask checkpoint
/// is true, return") - and asking whether the stack is empty costs a stack
/// walk per job. Reads nothing of the job's realm, which may have ended.
pub fn cleanUpAfterRunningJob(scope: JobScope) void {
    if (scope.prepared) |count| count.* -|= 1;
    ffi.v8_Context_Exit(scope.context);
    ffi.v8_HandleScope_Dispose(scope.handle_scope);
    ffi.v8_Context_Dispose(scope.context);
}

// ============================================================================
// Reporting
// ============================================================================

/// `info` - what V8 caught - as HTML "extract error information" gives it.
/// Every field is BORROWED from `info`.
fn protocolErrorInfo(info: *const ffi.V8ErrorInfo, realm: ?Context) engine.ErrorInfo {
    return .{
        .message = info.getMessage() orelse "Uncaught exception",
        .filename = info.getResourceName() orelse "",
        .lineno = if (info.line_number > 0) @intCast(info.line_number) else 0,
        // V8 counts columns from 0; ErrorEvent.colno counts from 1.
        .colno = if (info.column_number >= 0) @intCast(info.column_number + 1) else 0,
        .error_value = if (info.exception) |exception| .{ .handle = .{ .ptr = exception } } else JSValue.jsUndefined,
        .realm = realm,
    };
}

const PendingReport = struct {
    info: engine.ErrorInfo,
    reporter: engine.Reporter,

    fn run(data: ?*anyopaque) callconv(.c) void {
        const self: *PendingReport = @ptrCast(@alignCast(data orelse return));
        self.reporter.report(self.reporter.host, &self.info);
    }
};

/// HTML "report an exception" through the host's reporter, with V8's
/// automatic microtask checkpoints held off until it returns: the algorithms
/// here report before "clean up after running script" performs the
/// checkpoint, so an error handler's promise reactions wait for that one.
fn report(isolate: *ffi.Isolate, info: engine.ErrorInfo, reporter: engine.Reporter) void {
    var pending = PendingReport{ .info = info, .reporter = reporter };
    ffi.v8_RunWithMicrotasksSuppressed(isolate, PendingReport.run, &pending);
}

// ============================================================================
// Classic scripts (HTML 8.1.4.4)
// ============================================================================

/// "Create a classic script" (its parse) and ScriptEvaluation, in an entered
/// realm: the V8 results, freed together once the caller has read them.
const Evaluation = struct {
    compiled: *ffi.V8ScriptCompileResult,
    run: ?*ffi.V8ScriptRunResult = null,

    /// Whether the script failed to compile: its parse error is what it
    /// "threw" (HTML "create a classic script": parse error and error to
    /// rethrow).
    fn parseFailed(self: Evaluation) bool {
        return self.compiled.script == null;
    }

    /// What the evaluation threw - a parse error, or an exception - as V8
    /// caught it; null for a normal completion.
    fn thrown(self: Evaluation) ?*const ffi.V8ErrorInfo {
        if (self.compiled.script == null) return self.compiled.error_info;
        const run = self.run orelse return null;
        return run.error_info;
    }

    /// The normal completion's value, OWNED by the caller from here.
    fn takeValue(self: *Evaluation) ?*ffi.Value {
        const run = self.run orelse return null;
        const value = run.value;
        run.value = null;
        return value;
    }

    fn free(self: Evaluation) void {
        if (self.run) |run| {
            if (run.value) |value| ffi.v8_Global_Dispose(value);
            ffi.v8_FreeScriptRunResult(run);
        }
        if (self.compiled.script) |script| ffi.v8_Script_Dispose(script);
        ffi.v8_FreeScriptCompileResult(self.compiled);
    }
};

/// A classic script's source text as a V8 string, and where it starts in its
/// resource. `made` is the string this made, OWNED (`free`); a string value
/// source is borrowed.
const SourceText = struct {
    text: *ffi.String,
    made: ?*ffi.String = null,
    /// ScriptOrigin's resource_line_offset and resource_column_offset: the
    /// protocol's 1-based SourcePosition less one.
    line_offset: c_int = 0,
    column_offset: c_int = 0,

    fn of(isolate: *ffi.Isolate, source: engine.ScriptSource) Error!SourceText {
        return switch (source) {
            // UTF-8, a resource of its own.
            .utf8 => |bytes| blk: {
                const made = try support.newString(isolate, bytes);
                break :blk .{ .text = made, .made = made };
            },
            // UTF-8 inside its document: offset to where it starts there.
            // The offsets are part of V8's script compilation cache key
            // (V8 13.1 src/objects/compilation-cache-table.cc: ScriptHash
            // :243 combines line_offset and column_offset into the hash of a
            // named script, and ScriptCacheKey::MatchesScript :265-266
            // rejects a cached script at another offset), so identical
            // inline scripts at different positions no longer share one
            // compile - as in Chrome, which passes the same offsets. Measured
            // (lane engine1, 7 pairs): 1,000 identical inline scripts +9.3%
            // (crane/e1-inline-script-cost.html, integrator's bounded
            // exception), 1,000 distinct ones +1.4%
            // (crane/e1-inline-script-distinct-cost.html).
            .embedded => |embedded| blk: {
                const made = try support.newString(isolate, embedded.utf8);
                const offsets = originOffsets(embedded.start);
                break :blk .{ .text = made, .made = made, .line_offset = offsets.line, .column_offset = offsets.column };
            },
            // A string value, kept with every code unit.
            .string => |value| blk: {
                const handle = support.handleOf(value) orelse return error.TypeError;
                if (!ffi.v8_Value_IsString(handle)) return error.TypeError;
                break :blk .{ .text = @ptrCast(handle) };
            },
        };
    }

    fn free(self: SourceText) void {
        if (self.made) |t| ffi.v8_String_Dispose(t);
    }
};

/// The protocol's SourcePosition (1-based) as ScriptOrigin's offsets
/// (0-based). A position of 0 - unknown - is no offset.
pub fn originOffsets(start: engine.SourcePosition) struct { line: c_int, column: c_int } {
    const max: u32 = std.math.maxInt(c_int);
    return .{
        .line = @intCast(@min(start.line -| 1, max)),
        .column = @intCast(@min(start.column -| 1, max)),
    };
}

fn evaluate(scope: ScriptScope, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, muted_errors: bool, evaluation_starting: ?engine.EvaluationStarting) Error!Evaluation {
    const isolate = scope.isolate;
    const context = scope.context();

    // The source text: UTF-8, or a string value kept with every code unit.
    const text = try SourceText.of(isolate, source);
    defer text.free();

    // The script's URL is its ScriptOrigin's resource name - the filename of
    // what it throws, and the referrer of its import() calls, with the host's
    // script as the host-defined options.
    var name: ?*ffi.String = null;
    defer if (name) |n| ffi.v8_String_Dispose(n);
    if (url.len > 0) name = try support.newString(isolate, url);

    var evaluation = Evaluation{ .compiled = ffi.v8_Script_CompileWithHostDefined_Safe(context, text.text, name, text.line_offset, text.column_offset, host_defined, muted_errors) };
    // Step 3, the host's (ClassicScriptOptions.evaluation_starting): Long
    // Animation Frames "record classic script execution start time", once
    // the script is created and before it is evaluated - parsed or not,
    // as step 3 precedes step 6. (Step 4's "prepare to run script" is done
    // already: unobservable, the steps run no script.)
    if (evaluation_starting) |starting| starting.steps(starting.data);
    // "Create a classic script": a script that does not parse has a parse
    // error, which run a classic script step 6 turns into the evaluation
    // status - thrown, like anything evaluation throws.
    if (evaluation.compiled.script) |script| {
        // Step 7: ScriptEvaluation.
        evaluation.run = ffi.v8_Script_Run_Safe(context, script);
    }
    return evaluation;
}

/// Whether the host's abort ended `evaluation` (HTML 8.1.4.5 "abort a
/// running script": abortRunningScript, abortInterruptedScript, killAgent,
/// the memory limit; engine.Error.ScriptAborted, GitHub #612). V8's TryCatch
/// catches the termination as it catches a throw (HasCaught), and the
/// evaluation hands it on as what the script threw; the isolate is still
/// terminating here, inside the evaluation's microtask-suppressed body,
/// whose raised call depth made that TryCatch rethrow it (V8 api.cc
/// TryCatch::~TryCatch). The question is asked here, as Blink asks
/// isolate->IsExecutionTerminating() before it reports
/// (bindings/core/v8/v8_initializer.cc MessageHandlerInMainThread; V8's own
/// Isolate::ReportPendingMessages skips an exception script cannot catch;
/// chromium 28518395e752, v8 a4ced0e705cf; BSD - the design, not the code).
/// Reported, the termination reached the host's reporter as an uncaught
/// exception. A parse error is never an abort: the script did not start.
fn abortedEvaluation(isolate: *ffi.Isolate, evaluation: *const Evaluation) bool {
    if (evaluation.parseFailed()) return false;
    if (evaluation.thrown() == null) return false;
    return ffi.v8_Isolate_IsExecutionTerminating(isolate);
}

/// Steps 5-8.3.1 of "run a classic script" - the evaluation, and the report
/// of what it threw - as a body v8_RunWithMicrotasksSuppressed runs. V8's
/// kAuto policy performs a microtask checkpoint whenever its call depth
/// returns to zero, which is at the end of Script::Run; the suppression scope
/// holds the depth above zero, so the checkpoint is the one "clean up after
/// running script" performs, after the report (8.3.1 before 8.3.2) - the
/// order Blink gets from the MicrotasksScope around its script run.
const EvaluateAndReport = struct {
    scope: ScriptScope,
    realm: Context,
    source: engine.ScriptSource,
    url: []const u8,
    host_defined: ?*anyopaque,
    muted_errors: bool = false,
    /// HTML "run a classic script" step 3's host steps (ClassicScriptOptions).
    evaluation_starting: ?engine.EvaluationStarting = null,
    reporter: engine.Reporter,
    /// Keep the normal completion's value.
    keep_value: bool,
    /// Out: an error before evaluation (the source was no string).
    failure: ?Error = null,
    /// Out: the evaluation threw, and it was reported.
    threw: bool = false,
    /// Out: the host's abort ended the evaluation (`abortedEvaluation`):
    /// nothing was reported.
    aborted: bool = false,
    /// Out: the normal completion's value, OWNED, when kept.
    value: ?*ffi.Value = null,

    fn run(data: ?*anyopaque) callconv(.c) void {
        const self: *EvaluateAndReport = @ptrCast(@alignCast(data orelse return));
        // 5-7. The evaluation status: the parse error, or ScriptEvaluation.
        var evaluation = evaluate(self.scope, self.source, self.url, self.host_defined, self.muted_errors, self.evaluation_starting) catch |err| {
            self.failure = err;
            return;
        };
        defer evaluation.free();
        // 8. An abrupt completion, rethrow errors false (8.3): 1. report an
        // exception for the global - unless the host's abort ended the
        // script, which HTML 8.1.4.5 ends "without an exception": there is
        // nothing to report (`abortedEvaluation`).
        if (abortedEvaluation(self.scope.isolate, &evaluation)) {
            self.aborted = true;
            return;
        }
        if (evaluation.thrown()) |info| {
            var error_info = protocolErrorInfo(info, self.realm);
            // The parse error, as opposed to what evaluation threw.
            error_info.parse_error = evaluation.parseFailed();
            self.reporter.report(self.reporter.host, &error_info);
            self.threw = true;
            return;
        }
        if (self.keep_value) self.value = evaluation.takeValue();
    }

    /// Run the evaluation in the prepared realm, then "clean up after running
    /// script" - 8.3.2 for an abrupt completion, 9 for a normal one.
    fn runThenCleanUp(self: *EvaluateAndReport) Error!void {
        ffi.v8_RunWithMicrotasksSuppressed(self.scope.isolate, run, self);
        cleanUpAfterRunningScript(self.scope);
        if (self.failure) |err| return err;
        // The host's abort ended it: nothing reported, nothing pending.
        if (self.aborted) return error.ScriptAborted;
        // 8.3.3: return the evaluation status - reported, nothing pending.
        if (self.threw) return error.ExceptionReported;
    }
};

/// HTML "run a classic script" with rethrow errors false.
pub fn runClassicScript(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, reporter: engine.Reporter) Error!void {
    return runClassicScriptWithOptions(realm, source, url, .{ .host_defined = host_defined }, reporter);
}

pub fn runClassicScriptWithOptions(realm: Context, source: engine.ScriptSource, url: []const u8, options: engine.ClassicScriptOptions, reporter: engine.Reporter) Error!void {
    // 1-2. The settings object is the realm's; "check if we can run script"
    // is the host's. 3. The long-animation-frame timing is the host's too,
    // called between creating and evaluating (options.evaluation_starting).
    // 4. Prepare to run script.
    var call = EvaluateAndReport{
        .scope = try prepareToRunScript(realm),
        .realm = realm,
        .source = source,
        .url = url,
        .host_defined = options.host_defined,
        .muted_errors = options.muted_errors,
        .evaluation_starting = options.evaluation_starting,
        .reporter = reporter,
        .keep_value = false,
    };
    // 5-9, and 10: a normal completion.
    try call.runThenCleanUp();
}

/// Steps 5-8 of "run a classic script" with rethrow errors true, as a body
/// v8_RunWithMicrotasksSuppressed runs: the wrapper compiles and runs the
/// script, and ReThrow()s what it threw (8.1) - or, muted, clears it (8.2).
const EvaluateRethrowing = struct {
    scope: ScriptScope,
    source: engine.ScriptSource,
    url: []const u8,
    host_defined: ?*anyopaque,
    muted_errors: bool,
    /// Out: an error before evaluation (the source was no string).
    failure: ?Error = null,
    /// Out: v8_Script_RunRethrowingErrors' answer.
    outcome: c_int = 0,
    /// Out: the host's abort ended the script - not a throw: what is in
    /// flight is the termination (`abortedEvaluation`).
    aborted: bool = false,

    fn run(data: ?*anyopaque) callconv(.c) void {
        const self: *EvaluateRethrowing = @ptrCast(@alignCast(data orelse return));
        const isolate = self.scope.isolate;
        const text = SourceText.of(isolate, self.source) catch |err| {
            self.failure = err;
            return;
        };
        defer text.free();
        var name: ?*ffi.String = null;
        defer if (name) |n| ffi.v8_String_Dispose(n);
        if (self.url.len > 0) name = support.newString(isolate, self.url) catch |err| {
            self.failure = err;
            return;
        };
        self.outcome = ffi.v8_Script_RunRethrowingErrors(self.scope.context(), text.text, name, text.line_offset, text.column_offset, self.host_defined, self.muted_errors);
        // Asked inside the body, where the termination is still in force
        // (`abortedEvaluation`).
        if (self.outcome != 0 and self.outcome != 2) self.aborted = ffi.v8_Isolate_IsExecutionTerminating(isolate);
    }
};

/// HTML "run a classic script" with rethrow errors true (see the
/// declaration): what the script throws stays pending as it was thrown, or
/// - muted - is cleared for the host's NetworkError. "Clean up after running
/// script" runs first either way: the exception stays pending through it,
/// and, called from script (importScripts()), the stack is not empty, so it
/// performs no checkpoint.
pub fn runClassicScriptRethrowingErrors(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, muted_errors: bool) Error!void {
    // 4. Prepare to run script.
    var call = EvaluateRethrowing{
        .scope = try prepareToRunScript(realm),
        .source = source,
        .url = url,
        .host_defined = host_defined,
        .muted_errors = muted_errors,
    };
    // 5-7, and the wrapper's ReThrow or clear of 8.1-8.2.
    ffi.v8_RunWithMicrotasksSuppressed(call.scope.isolate, EvaluateRethrowing.run, &call);
    // 8.1.1, 8.2.1, 9: clean up after running script.
    cleanUpAfterRunningScript(call.scope);
    if (call.failure) |err| return err;
    // The host's abort ended it: the termination is in flight - nothing to
    // throw over it (engine.Error.ScriptAborted).
    if (call.aborted) return error.ScriptAborted;
    return switch (call.outcome) {
        // 10: a normal completion.
        0 => {},
        // 8.2.2: muted - nothing pending; the host throws the NetworkError.
        2 => error.MutedScriptError,
        // 8.1.2: the original exception, pending.
        else => error.ExceptionPending,
    };
}

/// A classic script's completion value (see the declaration): run a classic
/// script, with what it throws reported as step 8.3 does, and the normal
/// completion's value kept.
pub fn evaluateClassicScript(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, reporter: engine.Reporter) Error!Owned {
    var call = EvaluateAndReport{
        .scope = try prepareToRunScript(realm),
        .realm = realm,
        .source = source,
        .url = url,
        .host_defined = host_defined,
        .reporter = reporter,
        .keep_value = true,
    };
    call.runThenCleanUp() catch |err| {
        if (call.value) |value| ffi.v8_Global_Dispose(value);
        return err;
    };
    const value = call.value orelse return .{ .value = JSValue.jsUndefined };
    return .{ .value = realm_entry.owned(value) };
}

/// ToString(value) as a body v8_RunCatching runs under its TryCatch.
const ToStringCall = struct {
    value: *ffi.Value,
    context: *ffi.Context,
    /// OWNED when set.
    result: ?*ffi.String = null,

    fn run(data: ?*anyopaque) callconv(.c) void {
        const call: *ToStringCall = @ptrCast(@alignCast(data orelse return));
        call.result = ffi.v8_Value_ToString(call.value, call.context);
    }
};

/// evaluateClassicScript, then ECMAScript ToString of the completion value.
pub fn evaluateClassicScriptToString(realm: Context, source: engine.ScriptSource, url: []const u8, host_defined: ?*anyopaque, allocator: Allocator, reporter: engine.Reporter) Error![]u8 {
    const completion = try evaluateClassicScript(realm, source, url, host_defined, reporter);
    defer completion.release();

    const entered = try support.enter(realm);
    defer entered.leave();
    const value = realm_entry.EngineValue.of(entered.isolate, entered.context(), completion.value) catch |err| return support.protocolError(err);
    defer value.release();

    // ToString runs script - a toString method - which can throw: that is
    // reported like anything the script threw.
    var call = ToStringCall{ .value = value.ptr, .context = entered.context() };
    var thrown: ?*ffi.Value = null;
    if (ffi.v8_RunCatching(entered.isolate, ToStringCall.run, &call, &thrown)) {
        const exception = thrown orelse return error.ExceptionReported;
        defer ffi.v8_Global_Dispose(exception);
        const info = ffi.v8_Exception_GetErrorInfo(entered.context(), exception);
        defer ffi.v8_FreeErrorInfo(info);
        var error_info: engine.ErrorInfo = if (info) |i| protocolErrorInfo(i, realm) else .{
            .message = "Uncaught exception",
            .filename = "",
            .lineno = 0,
            .colno = 0,
            .error_value = JSValue.jsUndefined,
            .realm = realm,
        };
        error_info.error_value = .{ .handle = .{ .ptr = exception } };
        report(entered.isolate, error_info, reporter);
        return error.ExceptionReported;
    }
    // Null without a throw only for a terminating isolate: the host's abort.
    const string = call.result orelse return error.ScriptAborted;
    defer ffi.v8_String_Dispose(string);
    const length = ffi.v8_String_Utf8Length(string);
    if (length <= 0) return allocator.alloc(u8, 0);
    const buffer = try allocator.alloc(u8, @intCast(length));
    const written = ffi.v8_String_WriteUtf8(string, buffer.ptr, length);
    if (written < length) return allocator.realloc(buffer, @intCast(@max(written, 0)));
    return buffer;
}

// ============================================================================
// Event handler content attributes (HTML 8.1.8.1)
// ============================================================================

/// HTML "get the current value of the event handler", step 3 from 3.7 on -
/// steps 3.1-3.6 (the element, its document, the sandboxing check, the body,
/// its location, the form owner, the settings object) are the host's, which
/// hands them over in `source` and `realm`.
pub fn compileEventHandler(realm: Context, source: *const engine.EventHandlerSource, reporter: engine.Reporter) Error!?Owned {
    // 8. Push the settings object's realm execution context, so that
    // OrdinaryFunctionCreate takes place in the right realm. (10: removed
    // when this returns.) No script runs, so there is no clean up to do.
    const entered = try support.enter(realm);
    defer entered.leave();
    const isolate = entered.isolate;
    const context = entered.context();

    // 9. The function's ParameterList: `event` - `evt` for an SVG element's
    // handler - or, for a Window's onerror, the five of the error handler.
    const event_parameters = [_][*:0]const u8{"event"};
    const svg_parameters = [_][*:0]const u8{"evt"};
    const onerror_parameters = [_][*:0]const u8{ "event", "source", "lineno", "colno", "error" };
    const parameters: []const [*:0]const u8 = switch (source.parameters) {
        .event => &event_parameters,
        .evt => &svg_parameters,
        .onerror => &onerror_parameters,
    };

    // 9, scope: the global environment, wrapped by object environments of
    // the document (for an element's handler), the form owner, and the
    // element - outermost first. Each is the platform object's wrapper; the
    // wrapper cache holds it WEAKLY, and the next one made can allocate and
    // collect it, so each is cloned as it is made (docs/lessons/
    // architecture-a-weakly-held-wrapper-dies-at-the-next-allocation.md).
    var scopes: [3]?*ffi.Object = .{ null, null, null };
    var scope_count: usize = 0;
    defer for (scopes[0..scope_count]) |scope| ffi.v8_Global_Dispose(@ptrCast(scope));
    for ([_]?*engine.Instance{ source.document, source.form_owner, source.element }) |maybe| {
        const instance = maybe orelse continue;
        // A scope whose wrapper could not be recorded fails the compile
        // (lane traceerr1, ruling traceerr1-4). No test makes it fail: the
        // scopes are nodes, whose wrap uses no wrapper cache and fails only
        // after engine.releaseNodeWrappers, when no script runs.
        const wrapper = try conversions.instanceToV8Checked(isolate, instance);
        scopes[scope_count] = @ptrCast(ffi.v8_Global_Clone(@ptrCast(wrapper)) orelse continue);
        scope_count += 1;
    }

    var parse_error: ?*ffi.V8ErrorInfo = null;
    defer ffi.v8_FreeErrorInfo(parse_error);
    // 4. `location`, where the body originated: the document's URL and the
    // body's position in it - the ScriptOrigin the body is compiled with, so
    // that what it throws, and a violation inside it, report them (Blink's
    // JSEventHandlerForContentAttribute compiles with its TextPosition).
    // 11. [[ScriptOrModule]] is null: no host-defined options, so an import()
    // in it names no referrer.
    const offsets = originOffsets(.{ .line = source.lineno, .column = source.colno });
    const function = ffi.v8_CompileEventHandlerWithParameters(
        context,
        source.name.ptr,
        @intCast(source.name.len),
        source.body.ptr,
        @intCast(source.body.len),
        parameters.ptr,
        @intCast(parameters.len),
        &scopes,
        @intCast(scope_count),
        source.url.ptr,
        @intCast(source.url.len),
        offsets.line,
        offsets.column,
        &parse_error,
    );
    if (function) |f| {
        // The raw-handler path transfers this same Global directly, without
        // keepCallbackFunction. Detaching the document must weaken its root
        // just as it weakens an IDL-assigned callback's (HTML steps 3.12-13).
        if (context_manager.keyOf(context)) |key| ffi.v8_Global_TagRealm(f, key);
        return .{ .value = realm_entry.owned(f) };
    }

    // 7. The body does not parse: 2. a SyntaxError of the settings object's
    // realm, based on `location` - V8 counts its line from the body's
    // position - 3. reported for the global, 4. return null. (7.1, setting
    // the handler's value to null, is the host's.)
    const info = parse_error orelse return error.OperationFailed;
    var error_info = protocolErrorInfo(info, realm);
    error_info.filename = source.url;
    report(isolate, error_info, reporter);
    return null;
}

// ============================================================================
// Extract error information (HTML 8.1.4.6)
// ============================================================================

/// CSP 2.4.1 step 2's running script position, for `agent` (its isolate):
/// StackTrace::CurrentStackTrace's top frame - the topmost JavaScript frame,
/// a script's - read for its script name or sourceURL
/// (GetScriptNameOrSourceURL: a `//# sourceURL=` when the script has one -
/// V8's Script::GetNameOrSourceURL, whatever v8-debug.h's comment says -
/// else the name it was compiled with) and its 1-based line and column. Blink's
/// SourceLocation::Capture reads the same frame. Null when the isolate is not
/// this thread's current one (no script of it can be running here) or the
/// stack has no frame.
pub fn runningScriptLocation(agent: *engine.Agent, allocator: Allocator) Error!?engine.ScriptLocation {
    const isolate: *ffi.Isolate = @ptrCast(@alignCast(agent));
    if (ffi.v8_Isolate_GetCurrent() != isolate) return null;
    var url: ?[*]u8 = null;
    var url_len: usize = 0;
    var line: c_int = 0;
    var column: c_int = 0;
    if (!ffi.v8_Isolate_RunningScriptLocation(isolate, &url, &url_len, &line, &column)) return null;
    defer if (url) |p| std.c.free(p);
    return .{
        .url = try allocator.dupe(u8, if (url) |p| p[0..url_len] else ""),
        // Message::kNoLineNumberInfo and kNoColumnInfo are 0: unknown.
        .line = if (line > 0) @intCast(line) else 0,
        .column = if (column > 0) @intCast(column) else 0,
    };
}

/// Long Animation Frames "apply source location": where `function`
/// (BORROWED) was defined, through bound functions
/// (ffi.v8_Function_DefinitionLocation). Null when it is not a function -
/// an inline value included - or was defined in no script.
pub fn functionDefinitionLocation(realm: Context, function: JSValue, allocator: Allocator) Error!?engine.FunctionDefinitionLocation {
    const value = support.handleOf(function) orelse return null;
    if (ffi.v8_Global_IsEmpty(value)) return null;
    const entered = try support.enter(realm);
    defer entered.leave();
    var url: ?[*]u8 = null;
    var url_len: usize = 0;
    var name: ?[*]u8 = null;
    var name_len: usize = 0;
    var muted = false;
    var char_position: c_int = -1;
    var line: c_int = -1;
    var column: c_int = -1;
    const found = ffi.v8_Function_DefinitionLocation(entered.context(), value, &url, &url_len, &name, &name_len, &muted, &char_position, &line, &column);
    defer if (url) |p| std.c.free(p);
    defer if (name) |p| std.c.free(p);
    if (!found) return null;
    const url_copy = try allocator.dupe(u8, if (url) |p| p[0..url_len] else "");
    errdefer allocator.free(url_copy);
    const name_copy = try allocator.dupe(u8, if (name) |p| p[0..name_len] else "");
    return .{
        .url = url_copy,
        .muted_errors = muted,
        .name = name_copy,
        .char_position = char_position,
        .line = line,
        .column = column,
    };
}

/// HTML "extract error information" from `value`. `message` and `filename`
/// are allocated with `allocator` (the caller frees both); `error_value` is
/// `value`, BORROWED.
pub fn extractErrorInformation(realm: Context, value: JSValue, allocator: Allocator) Error!engine.ErrorInfo {
    const entered = try support.enter(realm);
    defer entered.leave();
    const exception = realm_entry.EngineValue.of(entered.isolate, entered.context(), value) catch |err| return support.protocolError(err);
    defer exception.release();

    // 1-2. The attributes' `error` is the value itself.
    // 3. `message`, `filename`, `lineno` and `colno` are implementation-
    // defined, derived from the value: V8's message for it - the location it
    // was thrown at, for an Error it made.
    const info = ffi.v8_Exception_GetErrorInfo(entered.context(), exception.ptr);
    defer ffi.v8_FreeErrorInfo(info);
    const found: engine.ErrorInfo = if (info) |i| protocolErrorInfo(i, realm) else .{
        .message = "Uncaught exception",
        .filename = "",
        .lineno = 0,
        .colno = 0,
        .error_value = value,
        .realm = realm,
    };
    const message = try allocator.dupe(u8, found.message);
    errdefer allocator.free(message);
    const filename = try allocator.dupe(u8, found.filename);
    // 4. Return the attributes.
    return .{
        .message = message,
        .filename = filename,
        .lineno = found.lineno,
        .colno = found.colno,
        .error_value = value,
        .realm = realm,
    };
}
