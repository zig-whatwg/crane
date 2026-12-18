//! The engine protocol's test adapter: module `engine_impl` for the runtime
//! tier's tests (build.zig, "Runtime tests"), which bind the protocol here
//! and link no JavaScript engine.
//!
//! Every operation is explicit (AGENTS.md, "The engine boundary"):
//! NotSupported where it can fail, and the answer "nothing" where it cannot -
//! no realm, nothing callable, nothing to release, destroy or collect; a
//! value's type and identity read from its IDL arm. It declares none of the
//! engine capabilities; the operations gated on one are declared anyway (the
//! protocol checks every signature) and never reachable.
//!
//! Teardown and the collector (engine_protocol.zig 4.12): there is no
//! collector, so no teardown can run inside one - the contract holds as
//! stated.

const std = @import("std");
const engine = @import("engine");

pub const protocol = @This();

pub const name = "test";

/// engine.log_scope.
pub const log_scope = .protocol_test;

pub const capabilities: engine.Capabilities = .{
    .module_scripts = .unsupported,
    .promise_rejection_tracking = .unsupported,
    .reuse_window_proxy = .unsupported,
    .microtask_checkpoint_control = .unsupported,
    .exact_function_realm = .unsupported,
    .restores_snapshots = .unsupported,
    .can_block_control = .unsupported,
    .heap_statistics = .unsupported,
    .heap_snapshots = .unsupported,
    .diagnostic_counters = .unsupported,
    .script_abort = .unsupported,
    .script_interrupt = .unsupported,
    .agent_kill = .unsupported,
    .window_agent_microtask_queues = .unsupported,
    .code_generation_checks = .unsupported,
    .html_constructor = .unsupported,
    .cross_origin_objects = .unsupported,
    .window_access_reporting = .unsupported,
    .webassembly_streaming = .unsupported,
    .wrap_tracking = .unsupported,
    .host_clock = .unsupported,
    .seeded_random = .unsupported,
    .repl_mode = .unsupported,
    .external_memory = .unsupported,
    .external_memory_at_collection = .unsupported,
    // Node wrapper reachability (the wrapper redesign's P5): the engine-less test adapter has no collector.
    .wrapper_tracing = .unsupported,
    .inspector_protocol = .unsupported,
    // No engine, no heap.
    .memory_limit = .unsupported,
};

/// No engine behind it.
pub const links_engine = false;

/// Nothing runs script, so nothing is ever prepared to.
pub const ScriptScope = struct {};

/// engine.NodeWrapperSlot: 8 opaque bytes, never written - this adapter wraps
/// no platform object yet (the wrapper redesign's P1,
/// tmp/redesign/wrapper-redesign-design.md section 3.3), so every node's
/// slot stays `.empty`.
pub const NodeWrapperSlot = extern struct {
    bytes: u64 = 0,

    pub const empty: NodeWrapperSlot = .{};

    pub fn isEmpty(self: *const NodeWrapperSlot) bool {
        return self.bytes == 0;
    }
};

/// engine.Tracer: never made - nothing here calls runtime.lifetime's
/// traceTree hook (`capabilities.wrapper_tracing` is unsupported).
pub const Tracer = opaque {};

const Context = engine.Context;
const JSValue = engine.JSValue;
const Owned = engine.Owned;
const Error = engine.Error;
const Agent = engine.Agent;
const Instance = engine.Instance;
const Allocator = std.mem.Allocator;

// 4.1 Engine and agents
/// No engine: nothing threads inherit.
pub fn initializeBeforeThreadCreation() void {}
pub fn initializeEngine(_: engine.EngineOptions) Error!void {
    return error.NotSupported;
}
pub fn deinitializeEngine() void {}

/// No engine, no version.
pub fn engineVersion() error{NotSupported}![]const u8 {
    return error.NotSupported;
}
pub fn createAgent(_: engine.AgentOptions) Error!*Agent {
    return error.NotSupported;
}
pub fn destroyAgent(_: *Agent) void {}
/// engine.releaseNodeWrappers: this adapter keeps no node wrapper in an agent.
pub fn releaseNodeWrappers(_: *Agent) void {}
/// No agent is made here (createAgent is NotSupported), and nothing is
/// restored from a snapshot.
pub fn agentRestoredFromSnapshot(_: *Agent) bool {
    return false;
}
/// No agent is made here (createAgent is NotSupported): none has a host.
pub fn agentHost(_: *Agent) ?*anyopaque {
    return null;
}
/// No agent is made here: none has host state.
pub fn hostStateOf(_: *Agent) ?*engine.HostState {
    return null;
}
/// No agent is made here: none has a queue.
pub fn deferredTeardownOf(_: *Agent) ?*engine.DeferredTeardown {
    return null;
}
pub fn hasRunningScript(_: *Agent) bool {
    return false;
}
pub fn hasPendingEngineWork(_: *Agent) bool {
    return false;
}
pub fn runEngineTasks(_: *Agent) bool {
    return false;
}
pub fn nextEngineTaskDelay(_: *Agent) ?u64 {
    return null;
}

pub fn requestGarbageCollection(_: *Agent) void {}
pub fn notifyMemoryPressure(_: *Agent, _: engine.MemoryPressure) void {}

// 4.2 Realms
/// No engine: no realm, so none that exposes a [SecureContext] construct
/// it was asked to hide (WindowRealmOptions.secure_context), nor a
/// SharedArrayBuffer it was asked to delete
/// (WindowRealmOptions.agent_cluster_cross_origin_isolated).
/// Nor one to adopt (WindowRealmOptions.auxiliary: [reuse_window_proxy] is
/// unsupported here, so the host keeps one Window per navigable).
pub fn createWindowRealm(_: *const engine.WindowRealmOptions) Error!Context {
    return error.NotSupported;
}
pub fn destroyWindowRealm(_: Context, _: engine.WindowRealmEnd) void {}
pub fn detachWindowRealm(_: Context) void {}
pub fn windowDocumentChanged(_: *engine.Instance) Error!void {}
pub fn documentNamedPropertyChanged(_: *engine.Instance, _: []const u8) Error!void {}
pub fn createWorkerRealm(_: *Agent, _: *const engine.WorkerRealmOptions) Error!engine.WorkerRealm {
    return error.NotSupported;
}
pub fn destroyWorkerRealm(_: Context, _: ?engine.RealmSteps, _: ?*anyopaque) void {}
pub fn createWorkletRealm(_: *Agent, _: *const engine.WorkletRealmOptions) Error!engine.WorkletRealm {
    return error.NotSupported;
}
pub fn destroyWorkletRealm(_: Context) void {}
pub fn currentRealm() ?Context {
    return null;
}
pub fn entryRealm() ?Context {
    return null;
}
pub fn incumbentRealm() ?Context {
    return null;
}
pub fn functionRealm(_: JSValue) ?Context {
    return null;
}
pub fn installWindowOperations(_: Context, _: *const engine.WindowOperations) Error!void {
    return error.NotSupported;
}
pub fn defineBuiltinFunction(_: Context, _: []const u8, _: u32, _: *const engine.BuiltinFunction) Error!void {
    return error.NotSupported;
}

pub fn globalBuiltinFunction(_: Context, _: []const u8, _: []const u8, _: u32, _: *const engine.BuiltinFunction) Error!engine.Owned {
    return error.NotSupported;
}
// Isolated worlds (engine.createWorldRealm and the rest): no engine linked,
// no world realm - the host has no worlds (engine-protocol.md, "Isolated
// worlds").
pub fn createWorldRealm(_: Context, _: *const engine.WorldRealmOptions) Error!Context {
    return error.NotSupported;
}
pub fn worldRealmFor(main: Context, world: engine.WorldId) ?Context {
    return if (world == engine.main_world) main else null;
}
pub fn worldOf(_: Context) engine.WorldId {
    return engine.main_world;
}
pub fn mainRealmOf(realm: Context) Context {
    return realm;
}
pub fn worldInfoOf(_: Context) ?engine.WorldInfo {
    return null;
}
pub fn worldRealmsOf(_: Context, _: []Context) usize {
    return 0;
}
pub fn installWorldObserver(_: *Agent, _: ?*const engine.WorldObserver, _: ?*anyopaque) void {}
// [inspector_protocol] (engine section 4.2b): unsupported - no inspector, no
// JavaScript domains of CDP.
pub fn installInspectorClient(_: *Agent, _: ?*const engine.InspectorClient) void {}
pub fn inspectorConnect(_: *Agent, _: engine.InspectorGroup, _: engine.InspectorChannel) Error!*engine.InspectorSession {
    return error.NotSupported;
}
pub fn inspectorConnectWithState(_: *Agent, _: engine.InspectorGroup, _: engine.InspectorChannel, _: []const u8) Error!*engine.InspectorSession {
    return error.NotSupported;
}
pub fn inspectorSessionState(_: *engine.InspectorSession, _: std.mem.Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn inspectorDisconnect(_: *engine.InspectorSession) void {}
pub fn inspectorDispatch(_: *engine.InspectorSession, _: []const u8) void {}
pub fn inspectorCanDispatch(_: []const u8) bool {
    return false;
}
pub fn inspectorContextCreated(_: *const engine.InspectorContext) Error!i64 {
    return error.NotSupported;
}
pub fn inspectorContextDestroyed(_: Context) void {}
pub fn inspectorResetGroup(_: *Agent, _: engine.InspectorGroup) void {}
pub fn inspectorContextId(_: Context) ?i64 {
    return null;
}
pub fn inspectorRealmOfContextId(_: *Agent, _: i64) ?Context {
    return null;
}
pub fn inspectorWrap(_: *engine.InspectorSession, _: Context, _: JSValue, _: []const u8, _: std.mem.Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn inspectorUnwrap(_: *engine.InspectorSession, _: []const u8) Error!?engine.InspectorUnwrapped {
    return error.NotSupported;
}
pub fn inspectorUnwrapWithGroup(_: *engine.InspectorSession, _: []const u8, _: std.mem.Allocator) Error!?engine.InspectorUnwrappedWithGroup {
    return error.NotSupported;
}
pub fn inspectorFunctionLocation(_: Context, _: JSValue) Error!?engine.InspectorFunctionLocation {
    return error.NotSupported;
}
pub fn inspectorConsoleMessage(_: Context, _: []const u8, _: []const JSValue) void {}
pub fn inspectorExceptionThrown(_: Context, _: JSValue, _: *const engine.InspectorExceptionDetails) u32 {
    return 0;
}
pub fn inspectorExceptionRevoked(_: Context, _: u32, _: []const u8) void {}
pub fn inspectorCaptureStack(_: Context) ?*engine.InspectorStack {
    return null;
}
pub fn inspectorReleaseStack(_: *engine.InspectorStack) void {}
pub fn inspectorStackTrace(_: *Agent, _: u32, _: std.mem.Allocator) Error!?[]u8 {
    return null;
}

// 4.3 Running script

/// No engine parses here, so every non-empty script fails to parse: it is
/// reported as its parse error (ErrorInfo.parse_error), as an engine reports a
/// script it cannot compile - what a host's "run a worker" onComplete step 1
/// is driven by. An empty script completes normally. A string value source
/// has no text to look at: NotSupported. The parse error is at the script's
/// first character: line 1, column 1 of a script of its own, an embedded
/// one's start in its document.
pub fn runClassicScript(realm: Context, source: engine.ScriptSource, url: []const u8, _: ?*anyopaque, reporter: engine.Reporter) Error!void {
    const text, const start: engine.SourcePosition = switch (source) {
        .utf8 => |bytes| .{ bytes, .{} },
        .embedded => |embedded| .{ embedded.utf8, embedded.start },
        .string => return error.NotSupported,
    };
    if (text.len == 0) return;
    const info: engine.ErrorInfo = .{
        .message = "SyntaxError: the test adapter parses no script",
        .filename = url,
        .lineno = start.line,
        .colno = start.column,
        .error_value = JSValue.jsUndefined,
        .realm = realm,
        .parse_error = true,
    };
    reporter.report(reporter.host, &info);
    return error.ExceptionReported;
}
/// The test adapter parses no script, and has no engine to leave an
/// exception pending in: an empty script completes; a muted one "throws"
/// (the host's NetworkError path); any other cannot be run.
pub fn runClassicScriptWithOptions(realm: Context, source: engine.ScriptSource, url: []const u8, options: engine.ClassicScriptOptions, reporter: engine.Reporter) Error!void {
    // "Run a classic script" step 3, between creating and evaluating.
    if (options.evaluation_starting) |starting| starting.steps(starting.data);
    return runClassicScript(realm, source, url, options.host_defined, reporter);
}

pub fn runClassicScriptRethrowingErrors(_: Context, source: engine.ScriptSource, _: []const u8, _: ?*anyopaque, muted_errors: bool) Error!void {
    const text = switch (source) {
        .utf8 => |bytes| bytes,
        .embedded => |embedded| embedded.utf8,
        .string => return error.NotSupported,
    };
    if (text.len == 0) return;
    if (muted_errors) return error.MutedScriptError;
    return error.NotSupported;
}
pub fn evaluateClassicScript(_: Context, _: engine.ScriptSource, _: []const u8, _: ?*anyopaque, _: engine.Reporter) Error!Owned {
    return error.NotSupported;
}
pub fn evaluateClassicScriptToString(_: Context, _: engine.ScriptSource, _: []const u8, _: ?*anyopaque, _: Allocator, _: engine.Reporter) Error![]u8 {
    return error.NotSupported;
}
pub fn evaluateReplScript(_: Context, _: []const u8, _: *const engine.PromiseReactionSteps, _: ?*anyopaque) Error!engine.ReplInput {
    return error.NotSupported;
}
pub fn compileEventHandler(_: Context, _: *const engine.EventHandlerSource, _: engine.Reporter) Error!?Owned {
    return error.NotSupported;
}
pub fn prepareToRunScript(_: Context) Error!ScriptScope {
    return error.NotSupported;
}
pub fn cleanUpAfterRunningScript(_: ScriptScope) void {}
pub fn runInRealm(_: Context, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn runTaskInRealm(_: Context, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn performMicrotaskCheckpoint(_: *Agent) Error!void {}
pub fn queueMicrotask(_: *Agent, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn queueAgentMicrotask(_: Context, _: engine.RealmSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn extractErrorInformation(_: Context, _: JSValue, _: Allocator) Error!engine.ErrorInfo {
    return error.NotSupported;
}
pub fn runningScriptLocation(_: *Agent, _: Allocator) Error!?engine.ScriptLocation {
    return null;
}
/// Long Animation Frames "apply source location" needs where a function was
/// defined; this adapter cannot say.
pub fn functionDefinitionLocation(_: Context, _: JSValue, _: Allocator) Error!?engine.FunctionDefinitionLocation {
    return null;
}
pub fn parseModule(_: Context, _: []const u8, _: engine.SourcePosition, _: []const u8, _: ?*anyopaque) Error!engine.ParseResult {
    return error.NotSupported;
}
pub fn parseJSONModule(_: Context, _: []const u8, _: []const u8, _: ?*anyopaque) Error!engine.ParseResult {
    return error.NotSupported;
}
pub fn createDefaultExportSyntheticModule(_: Context, _: JSValue, _: []const u8, _: ?*anyopaque) Error!*engine.ModuleRecord {
    return error.NotSupported;
}
pub fn moduleRequests(_: *engine.ModuleRecord, _: Allocator) Error![]engine.ModuleRequest {
    return error.NotSupported;
}
pub fn linkModule(_: Context, _: *engine.ModuleRecord, _: engine.ResolveModule, _: ?*anyopaque) Error!?Owned {
    return error.NotSupported;
}
pub fn evaluateModule(_: Context, _: *engine.ModuleRecord) Error!engine.ModuleEvaluation {
    return error.NotSupported;
}
pub fn finishDynamicImport(_: *engine.ImportRequest, _: engine.DynamicImportOutcome) void {}
pub fn discardDynamicImport(_: *engine.ImportRequest) void {}
pub fn releaseModuleRecord(_: *engine.ModuleRecord) void {}

// 4.4 Invoking callbacks
/// No engine: no callback runs, so none of a Window whose Document is not
/// fully active either (engine_protocol.zig invokeCallbackFunction).
pub fn invokeCallbackFunction(_: Context, _: []const u8, _: *const engine.CallbackFunction, _: engine.CallbackThis, _: []const JSValue, _: engine.ExceptionBehavior) Error!engine.Completion {
    return error.NotSupported;
}

/// No engine: nothing to construct.
pub fn constructCallbackFunction(_: Context, _: []const u8, _: *const engine.CallbackFunction, _: []const JSValue) Error!engine.Completion {
    return error.NotSupported;
}
pub fn callUserObjectOperation(_: Context, _: []const u8, _: *const engine.CallbackInterface, _: []const u8, _: engine.CallbackThis, _: []const JSValue, _: engine.ExceptionBehavior) Error!engine.Completion {
    return error.NotSupported;
}
pub fn invokeCallbackFunctionAs(comptime R: type, comptime _: engine.ReturnOptions, _: Context, _: *const engine.CallbackFunction, _: engine.CallbackThis, _: anytype, _: engine.ExceptionBehavior, _: std.mem.Allocator) Error!engine.Returned(R) {
    return error.NotSupported;
}
pub fn invokeCallbackFunctionToPromise(comptime _: engine.PromiseResolution, comptime _: []const u8, _: Context, _: *const engine.CallbackFunction, _: engine.CallbackThis, _: anytype) Error!Owned {
    return error.NotSupported;
}
pub fn constructCallbackFunctionAs(comptime R: type, comptime _: engine.ReturnOptions, _: Context, _: *const engine.CallbackFunction, _: anytype, _: std.mem.Allocator) Error!engine.Returned(R) {
    return error.NotSupported;
}
pub fn callUserObjectOperationAs(comptime R: type, comptime _: engine.ReturnOptions, _: Context, _: *const engine.CallbackInterface, _: []const u8, _: engine.CallbackThis, _: anytype, _: engine.ExceptionBehavior, _: std.mem.Allocator) Error!engine.Returned(R) {
    return error.NotSupported;
}
pub fn convertFromJS(comptime T: type, comptime _: engine.ReturnOptions, _: Context, _: JSValue, _: std.mem.Allocator) Error!engine.Returned(T) {
    return error.NotSupported;
}
pub fn releaseReturned(comptime R: type, _: std.mem.Allocator, held: engine.Held(R)) void {
    held.js.release();
}
pub fn isCallable(_: Context, _: JSValue) bool {
    return false;
}
pub fn isConstructor(_: Context, _: JSValue) bool {
    return false;
}
/// The binding's callback-function value is BORROWED for the call; the take
/// is a hold of the caller's own, released once. This adapter has no
/// binding and holds nothing: undefined, whose release is a no-op.
// No engine to hold a function in: the kept value is undefined, with no
// callback context.
pub fn keepCallbackFunction(_: engine.BorrowedCallbackFunction) engine.CallbackFunction {
    return .{ .function = .{ .value = JSValue.jsUndefined }, .context = null };
}
pub fn keepCallbackInterface(_: engine.BorrowedCallbackInterface) engine.CallbackInterface {
    return .{ .object = .{ .value = JSValue.jsUndefined }, .context = null };
}

// 4.5 ECMAScript values
pub fn getProperty(_: Context, _: JSValue, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn setProperty(_: Context, _: JSValue, _: []const u8, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn defineOwnProperty(_: Context, _: JSValue, _: []const u8, _: JSValue, _: engine.PropertyAttributes) Error!void {
    return error.NotSupported;
}
pub fn hasProperty(_: Context, _: JSValue, _: []const u8) Error!bool {
    return error.NotSupported;
}
/// Read from the value's IDL arm; with no engine, a handle or a platform
/// object is an object.
pub fn typeOf(_: Context, value: JSValue) engine.ValueType {
    return switch (value) {
        .undefined => .undefined,
        .null => .null,
        .boolean => .boolean,
        .number => .number,
        .string => .string,
        .handle, .instance => .object,
    };
}
/// SameValue over the IDL arms: numbers by SameValue (NaN is NaN, +0 is not
/// -0), strings by their code units, objects by identity.
pub fn sameValue(_: Context, a: JSValue, b: JSValue) bool {
    return switch (a) {
        .undefined => b == .undefined,
        .null => b == .null,
        .boolean => |x| b == .boolean and b.boolean == x,
        .number => |x| b == .number and (if (std.math.isNan(x)) std.math.isNan(b.number) else x == b.number and std.math.signbit(x) == std.math.signbit(b.number)),
        .string => |x| b == .string and std.mem.eql(u8, x.data, b.string.data),
        .handle => |x| b == .handle and x.ptr == b.handle.ptr,
        .instance => |x| b == .instance and x == b.instance,
    };
}
/// engine.identityHash (lane rejprom1): NotSupported, as engine.WeakHold.
pub fn identityHash(_: Context, _: JSValue) Error!u32 {
    return error.NotSupported;
}
/// ECMAScript ToBoolean over the IDL arms. Only an engine makes a handle,
/// and this adapter has none: a handle is an object.
pub fn toBoolean(_: Context, value: JSValue) bool {
    return switch (value) {
        .undefined, .null => false,
        .boolean => |b| b,
        .number => |n| !(n == 0 or std.math.isNan(n)),
        .string => |text| text.data.len != 0,
        .handle, .instance => true,
    };
}
pub fn retainValue(_: Context, value: JSValue) Error!Owned {
    return switch (value) {
        // No engine resource: held by value (the protocol's contract).
        .undefined, .null, .boolean, .number => .{ .value = value },
        else => error.NotSupported,
    };
}
pub fn releaseValue(_: Owned) void {}
pub fn throwValue(_: Context, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn completionOf(_: Context, _: *const fn (data: ?*anyopaque) Error!void, _: ?*anyopaque) Error!?Owned {
    return error.NotSupported;
}
/// No engine: nothing is ever pending (throwValue is NotSupported); the
/// steps run.
pub fn withPendingExceptionSetAside(_: *engine.Agent, steps: *const fn (data: ?*anyopaque) void, data: ?*anyopaque) Error!void {
    steps(data);
}
pub fn parseJsonToValue(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
/// No engine: NotSupported.
pub fn parseJsonInNewGlobal(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn hasOwnProperty(_: Context, _: JSValue, _: []const u8) Error!bool {
    return error.NotSupported;
}
/// No engine values: nothing has a [[DateValue]].
pub fn thisTimeValue(_: Context, _: JSValue) ?f64 {
    return null;
}
/// No engine values: nothing is an Array exotic object.
pub fn isArrayExoticObject(_: Context, _: JSValue) bool {
    return false;
}
/// No engine values: no object has any of the internal slots.
pub fn objectKind(_: Context, _: JSValue) engine.ObjectKind {
    return .other;
}
pub fn collectionEntries(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createDate(_: Context, _: f64) Error!Owned {
    return error.NotSupported;
}
pub fn serializeJsonToBytes(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
/// No engine: no regular expressions.
pub fn matchesPatternAttribute(_: Context, _: []const u8, _: []const u8) error{ InvalidPattern, NotSupported, OutOfMemory }!bool {
    return error.NotSupported;
}
/// No engine: no regular expressions.
pub fn regExpCreateCheck(_: Context, _: []const u8, _: bool) error{ InvalidPattern, NotSupported, OutOfMemory }!void {
    return error.NotSupported;
}
/// No engine: no regular expressions.
pub fn regExpBuiltinExecCaptures(_: Context, _: []const u8, _: bool, _: []const u8, _: Allocator) error{ InvalidPattern, NotSupported, OutOfMemory }!?[]?[]u8 {
    return error.NotSupported;
}
/// No engine: no parser.
pub fn parseTextAsScript(_: *Agent, _: []const u8) error{ NotSupported, OutOfMemory }!bool {
    return error.NotSupported;
}

/// engine.scriptStream*: no streaming parse here - Fetch parses the whole
/// text with parseTextAsScript ([ruling orb1-18]). TODO(GH #569): the test adapter parses nothing.
pub fn scriptStreamBegin(_: *Agent) error{ NotSupported, Busy, OutOfMemory }!*engine.ScriptStream {
    return error.NotSupported;
}
// No stream is ever begun here: the rest answer as a parse that found
// errors would, and hold nothing.
pub fn scriptStreamPush(_: *engine.ScriptStream, _: []const u8) error{OutOfMemory}!void {}
pub fn scriptStreamEnd(_: *engine.ScriptStream) void {}
pub fn scriptStreamState(_: *engine.ScriptStream) engine.ScriptStreamState {
    return .rejected;
}
pub fn scriptStreamFinish(_: *Agent, _: *engine.ScriptStream, _: []const u8) error{OutOfMemory}!bool {
    return false;
}
pub fn scriptStreamRelease(_: *Agent, _: *engine.ScriptStream) void {}

// 4.6 WebIDL: ECMAScript to IDL
pub fn convertToDOMString(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn convertToUSVString(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn convertToUnrestrictedDouble(_: Context, _: JSValue) Error!f64 {
    return error.NotSupported;
}
pub fn convertToPlatformObject(_: Context, _: JSValue) ?*Instance {
    return null;
}
pub fn convertToSequenceOfPlatformObjects(_: Context, _: JSValue, _: Allocator) Error![]*Instance {
    return error.NotSupported;
}
pub fn convertToSequenceOfObjects(_: Context, _: JSValue, _: Allocator) Error![]Owned {
    return error.NotSupported;
}
pub fn convertToSequenceOfDOMStrings(_: Context, _: JSValue, _: Allocator) Error!?[][]u8 {
    return error.NotSupported;
}
pub fn convertToRecordOfStrings(_: Context, _: JSValue, _: engine.StringConversion, _: engine.StringConversion, _: Allocator) Error![]engine.StringRecordEntry {
    return error.NotSupported;
}
pub fn enumerableOwnPropertyKeys(_: Context, _: JSValue, _: Allocator) Error![][]u8 {
    return error.NotSupported;
}
pub fn getCopyOfBufferSourceBytes(_: Context, _: JSValue, _: Allocator) Error!?[]u8 {
    return error.NotSupported;
}
pub fn getCopyOfAllowSharedBufferSourceBytes(_: Context, _: JSValue, _: Allocator) Error!?[]u8 {
    return error.NotSupported;
}
pub fn borrowBufferSourceBytes(_: Context, _: JSValue) ?[]const u8 {
    return null;
}
pub fn convertToSequence(_: Context, _: JSValue, _: Allocator) Error![]Owned {
    return error.NotSupported;
}
pub fn convertToSequenceOfStringPairs(_: Context, _: JSValue, _: engine.StringConversion, _: Allocator) Error!?[]engine.StringRecordEntry {
    return error.NotSupported;
}
pub fn iterate(_: Context, _: JSValue, _: engine.IterateSteps, _: ?*anyopaque) Error!bool {
    return error.NotSupported;
}
pub fn getIterator(_: Context, _: JSValue, _: engine.IteratorKind) Error!*engine.IteratorRecord {
    return error.NotSupported;
}
pub fn iteratorNext(_: Context, _: *engine.IteratorRecord) Error!Owned {
    return error.NotSupported;
}
pub fn iteratorReturn(_: Context, _: *engine.IteratorRecord, _: JSValue) Error!?Owned {
    return error.NotSupported;
}
pub fn iteratorResult(_: Context, _: JSValue) Error!engine.IteratorResult {
    return error.NotSupported;
}
pub fn releaseIteratorRecord(_: *engine.IteratorRecord) void {}
pub fn keepIteratorRecordTraced(_: *Instance, _: *engine.IteratorRecord) Error!void {
    return error.NotSupported;
}
pub fn traceIteratorRecord(_: *Tracer, _: *const engine.IteratorRecord) void {}

// 4.7 WebIDL: IDL to ECMAScript
pub fn createSequenceOfValues(_: Context, _: []const JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createSequenceOfPlatformObjects(_: Context, _: []const *Instance) Error!Owned {
    return error.NotSupported;
}
pub fn createLocationObject(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createDictionaryObject(_: Context, _: []const engine.DictionaryMember) Error!Owned {
    return error.NotSupported;
}
pub fn createObservableArray(_: Context, _: engine.ObservableArrayOptions) Error!JSValue {
    return error.NotSupported;
}
pub fn observableArrayItems(_: JSValue, _: std.mem.Allocator, _: *std.ArrayList(*Instance)) Error!void {
    return error.NotSupported;
}
pub fn replaceObservableArrayItems(_: JSValue, _: []const JSValue) Error!void {
    return error.NotSupported;
}
pub fn createFrozenArray(_: Context, _: []const JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createAsyncIterator(_: Context, _: *const engine.AsyncIteratorSteps, _: ?*anyopaque) Error!Owned {
    return error.NotSupported;
}

// 4.8 Exceptions
pub fn createSimpleException(_: Context, _: engine.SimpleExceptionKind, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn createDOMException(_: Context, _: []const u8, _: []const u8) Error!Owned {
    return error.NotSupported;
}

// 4.9 Promises
pub fn createPromise(_: Context) Error!engine.PromiseCapability {
    return error.NotSupported;
}
pub fn resolvePromise(_: *engine.PromiseCapability, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn rejectPromise(_: *engine.PromiseCapability, _: JSValue) Error!void {
    return error.NotSupported;
}
pub fn releasePromiseCapability(_: *engine.PromiseCapability) void {}
pub fn capabilityPromise(_: *const engine.PromiseCapability) ?JSValue {
    return null;
}
/// Lane leak2: no capability is ever kept traced here - it keeps its strong
/// handles (the protocol's NotSupported answer).
pub fn keepPromiseCapabilityTraced(_: *Instance, _: *engine.PromiseCapability) Error!void {
    return error.NotSupported;
}
pub fn tracePromiseCapability(_: *Tracer, _: *const engine.PromiseCapability) void {}
pub fn keepPromiseCapabilityStrong(_: *engine.PromiseCapability) Error!void {}
pub fn createResolvedPromise(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn createRejectedPromise(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn promiseResolve(_: Context, _: JSValue) Error!engine.Completion {
    return error.NotSupported;
}
/// Fails: no step and no `dropped` ever runs, and the data stays the
/// caller's (engine.PromiseReactionSteps).
pub fn reactToPromise(_: Context, _: JSValue, _: *const engine.PromiseReactionSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}

pub fn queueRealmMicrotask(_: Context, _: *const engine.PromiseReactionSteps, _: ?*anyopaque) Error!void {
    return error.NotSupported;
}
pub fn markPromiseAsHandled(_: Context, _: JSValue) void {}
pub fn promiseIsHandled(_: Context, _: JSValue) bool {
    return false;
}

// 4.10 Buffers
pub fn createArrayBuffer(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn allocateArrayBuffer(_: Context, _: usize) Error!Owned {
    return error.NotSupported;
}
pub fn createArrayBufferView(_: Context, _: engine.ViewType, _: JSValue, _: usize, _: usize) Error!Owned {
    return error.NotSupported;
}
pub fn describeArrayBufferView(_: Context, _: JSValue) ?engine.ArrayBufferViewDescription {
    return null;
}
pub fn writeIntoArrayBufferView(_: Context, _: JSValue, _: []const u8, _: usize) Error!void {
    return error.NotSupported;
}
pub fn borrowArrayBufferBytes(_: Context, _: JSValue) ?[]u8 {
    return null;
}
pub fn isDetachedBuffer(_: Context, _: JSValue) bool {
    return false;
}
pub fn canTransferArrayBuffer(_: Context, _: JSValue) bool {
    return false;
}
pub fn transferArrayBuffer(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}
pub fn getViewedArrayBuffer(_: Context, _: JSValue) Error!Owned {
    return error.NotSupported;
}

// 4.11 Structured serialization
pub fn structuredSerializeForStorage(_: Context, _: JSValue, _: Allocator) Error![]u8 {
    return error.NotSupported;
}
pub fn structuredSerializeForStorageWithAttachments(_: Context, _: JSValue, _: Allocator) Error!engine.SerializedForStorage {
    return error.NotSupported;
}
pub fn structuredDeserialize(_: Context, _: []const u8) Error!Owned {
    return error.NotSupported;
}
pub fn structuredSerializeWithTransfer(_: Context, _: JSValue, _: []const JSValue, _: engine.TransferableCheck, _: ?*anyopaque, _: Allocator) Error!engine.SerializedWithTransfer {
    return error.NotSupported;
}
pub fn structuredDeserializeWithTransfer(_: Context, _: []const u8, _: []const []const u8, _: []const *Instance) Error!Owned {
    return error.NotSupported;
}
pub fn structuredDeserializeWithOptions(_: Context, _: []const u8, _: engine.StructuredDeserializeOptions) Error!Owned {
    return error.NotSupported;
}
pub fn retainSharedMemory(_: *engine.SharedMemory) void {
    @panic("this adapter cannot produce shared memory");
}
pub fn releaseSharedMemory(_: *engine.SharedMemory) void {
    @panic("this adapter cannot produce shared memory");
}

// 4.11a WebAssembly Web API 2 [webassembly_streaming]: unsupported, so the
// hook is never called and nothing is ever handed a compilation.
pub fn appendWebAssemblyResponseBytes(_: *engine.WebAssemblyResponseCompilation, _: []const u8) Error!void {
    return error.NotSupported;
}

pub fn finishWebAssemblyResponse(_: *engine.WebAssemblyResponseCompilation, _: []const u8) void {}

pub fn abortWebAssemblyResponse(_: *engine.WebAssemblyResponseCompilation, _: ?JSValue) void {}

// 4.12 Platform objects
pub fn hasWrapper(_: *Instance) bool {
    return false;
}
/// Nothing to record, so nothing can fail (engine.keepPlatformObjectAliveChecked).
pub fn keepPlatformObjectAliveChecked(_: *Instance) Error!void {}
pub fn releasePlatformObject(_: *Instance) void {}
pub fn platformObjectDestroyed(_: *Instance) void {}
/// No engine, no collector: no teardown to hold.
pub fn deferTeardowns(_: Context) void {}
pub fn resumeTeardowns(_: Context) void {}
/// No engine, no collector: nothing to keep.
/// Nothing to record, so nothing can fail (engine.traceChildChecked).
pub fn traceChildChecked(_: *Instance, _: *Instance, _: engine.TracedSlot) Error!void {}
pub fn forgetTracedChild(_: *Instance, _: engine.TracedSlot) void {}
/// No wrappers to hang an edge on (engine.traceChildFromWrappers): none.
pub fn traceChildFromWrappers(_: *Instance, _: *Instance, _: engine.TracedSlot) Error!engine.TracedFrom {
    return .none;
}
/// No traced values kept (the protocol's contract): the slot reads empty.
/// Nothing to record, so nothing can fail (engine.traceValueChecked).
pub fn traceValueChecked(_: *Instance, _: JSValue, _: engine.TracedSlot) Error!void {}
pub fn tracedValue(_: *Instance, _: engine.TracedSlot) ?Owned {
    return null;
}
/// No engine, no wrappers: no opaque root to keep.
pub fn joinOpaqueRoot(_: *Instance, _: *Instance) void {}
pub fn leaveOpaqueRoot(_: *Instance, _: *Instance) void {}
pub fn keepOpaqueRoot(_: *Instance, _: *Instance, _: engine.TracedSlot) void {}

/// No wrapper tracing: no collector consults the host (the wrapper
/// redesign's P5, design 3.3).
pub fn traceNodeWrapper(_: *Tracer, _: *const NodeWrapperSlot) void {}
/// engine.keepWrapperInYoungCollections: no wrapper is dropped in a
/// young collection here, so there is nothing to keep.
pub fn keepWrapperInYoungCollections(_: *Instance, _: bool) void {}

/// engine.TracedHold (refcount step 8). The test adapter traces no values: a hold would
/// be a strong one, kept until released - with no engine linked there is no
/// value to keep, so the hold is empty and reads undefined.
pub fn keepCallbackFunctionTraced(_: engine.BorrowedCallbackFunction) engine.TracedCallback {
    return .{ .hold = .{}, .context = null };
}
pub fn keepCallbackInterfaceTraced(_: engine.BorrowedCallbackInterface) engine.TracedCallback {
    return .{ .hold = .{}, .context = null };
}
pub fn keepValueTraced(_: Context, value: JSValue) Error!engine.TracedValueHold {
    return switch (value) {
        .undefined, .null, .boolean, .number => .{ .inline_value = value },
        else => error.NotSupported,
    };
}
pub fn noteUnwrappedTracedOwner(_: *Instance) Error!void {}
pub fn forgetUnwrappedTracedOwner(_: *Instance) void {}
pub fn tracedHoldValue(_: engine.TracedHold) JSValue {
    return JSValue.jsUndefined;
}
pub fn tracedHoldIsEmpty(_: engine.TracedHold) bool {
    return true;
}
pub fn releaseTracedHold(_: engine.TracedHold) void {}
/// No collector tracing (the holds are strong): nothing to trace.
pub fn traceHeld(_: *Tracer, _: engine.TracedHold) void {}

/// engine.WeakHold (lane rejprom1): NotSupported. The test adapter holds no value
/// weakly here; the one host that does (html.rejected_promises) runs only on
/// an engine with `promise_rejection_tracking`, which this one does not have.
pub fn keepValueWeak(_: Context, _: JSValue) Error!engine.WeakHold {
    return error.NotSupported;
}
pub fn weakHoldValue(_: Context, _: engine.WeakHold) Error!?Owned {
    return error.NotSupported;
}
pub fn weakHoldIs(_: Context, _: engine.WeakHold, _: JSValue) bool {
    return false;
}
pub fn weakHoldIsEmpty(_: engine.WeakHold) bool {
    return true;
}
pub fn releaseWeakHold(_: engine.WeakHold) void {}
pub fn traceWrapperOf(_: *Tracer, _: *Instance) void {}
pub fn traceVisitOnce(_: *Tracer, _: *const anyopaque) bool {
    return true;
}

// 4.13 Diagnostics tier
pub fn heapStatistics(_: *Agent) engine.HeapStatistics {
    return .{ .used = 0, .total = 0, .external = 0, .realm_count = 0, .detached_realm_count = 0 };
}
pub fn writeHeapSnapshot(_: *Agent, _: [:0]const u8) bool {
    return false;
}
/// [script_abort] is unsupported: never reached (the protocol gates it).
pub fn abortRunningScript(_: *Agent) void {}
pub fn resumeScripts(_: *Agent) void {}
/// [script_interrupt] is unsupported: never reached (the protocol gates it).
pub fn requestInterrupt(_: *Agent, _: engine.InterruptCallback, _: ?*anyopaque) void {}
pub fn interruptedInMicrotask(_: *Agent) bool {
    return false;
}
pub fn abortInterruptedScript(_: *Agent) void {}
/// [agent_kill] is unsupported: never reached (the protocol gates it).
pub fn killAgent(_: *Agent) void {}
pub fn diagnosticCounters(_: Allocator) Error![]engine.Counter {
    return error.NotSupported;
}
